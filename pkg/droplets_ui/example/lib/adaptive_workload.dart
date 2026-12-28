import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

// Diagnostic public-widget workload: identical retained input, heavy animated
// independent glass surfaces followed by a light recovery stage. No injected
// frame times, readbacks during measurement, or claim of ordered composition.
const _size = Size(640, 360);
const _material = DropletMaterial(
  tint: Color(0x22ffffff),
  blurSigma: 7,
  optics: DropletOptics(magnify: .08),
);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(24)),
);
late final String _output;
late final DropletQuality _quality;
late final int _seconds;

void main(List<String> args) {
  if (!kProfileMode || args.length != 3) {
    stderr.writeln(
      'Profile only: <new report.json> <auto|high> <seconds per stage>',
    );
    exit(2);
  }
  _output = File(args[0]).absolute.path;
  _quality = DropletQuality.values.byName(args[1]);
  _seconds = int.parse(args[2]);
  if (!{DropletQuality.auto, DropletQuality.high}.contains(_quality) ||
      _seconds < 5 ||
      File(_output).existsSync()) {
    throw ArgumentError('Invalid quality, duration or existing output');
  }
  runApp(const _App());
}

class _App extends StatefulWidget {
  const _App();
  @override
  State<_App> createState() => _State();
}

class _State extends State<_App> {
  final _key = GlobalKey();
  final _fixedKey = GlobalKey();
  final _clock = Stopwatch();
  final _transitions = <Map<String, Object>>[];
  final _frames = <Map<String, Object>>[];
  final _cycles = <Map<String, Object>>[];
  late final DropletQualityController _controller;
  ui.Image? _image;
  Widget? _fixed;
  int _fixedBuilds = 0;
  int _phase = 0;
  bool _pressure = true;
  bool _observe = false;
  bool _collect = false;
  String _stage = 'setup';
  double _dpr = 1;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  Future<ui.Image> _source() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_dpr);
    canvas.drawColor(const Color(0xff253750), BlendMode.src);
    for (var y = 0; y < 360; y += 20) {
      for (var x = 0; x < 640; x += 20) {
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), y.toDouble(), 20, 20),
          Paint()
            ..color = Color(
              0xff000000 |
                  ((x * 13 + y * 7) % 180 + 25) << 16 |
                  ((x * 3 + y * 11) % 180 + 25) << 8 |
                  ((x * 17 + y * 5) % 180 + 25),
            ),
        );
      }
    }
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(
        (_size.width * _dpr).round(),
        (_size.height * _dpr).round(),
      );
    } finally {
      picture.dispose();
    }
  }

  DropletImageSource _region(Rect r) => DropletImageSource(
    _image!,
    rect: Rect.fromLTRB(
      r.left * _image!.width / _size.width,
      r.top * _image!.height / _size.height,
      r.right * _image!.width / _size.width,
      r.bottom * _image!.height / _size.height,
    ),
  );

  void _changed() => _transitions.add({
    'stage': _stage,
    'phase': _phase,
    'elapsedUs': _clock.elapsedMicroseconds,
    'quality': _controller.quality.name,
  });

  void _timings(List<ui.FrameTiming> batch) {
    if (!_collect) return;
    for (final frame in batch) {
      _frames.add({
        'callbackStage': _stage,
        'callbackQuality': _controller.quality.name,
        'vsyncUs': frame.timestampInMicroseconds(ui.FramePhase.vsyncStart),
        'buildUs': frame.buildDuration.inMicroseconds,
        'rasterUs': frame.rasterDuration.inMicroseconds,
        'totalUs': frame.totalSpan.inMicroseconds,
      });
    }
  }

  Future<void> _settle() async {
    for (var i = 0; i < 6; i++) {
      setState(() {});
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
  }

  Future<Uint8List> _capture(GlobalKey key, String name) async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _dpr);
    try {
      final rgba = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await File('$_output.$name.png').writeAsBytes(
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      );
      return Uint8List.fromList(
        rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  }

  Future<void> _stageRun(
    String label,
    int seconds,
    bool pressure, {
    bool measure = true,
  }) async {
    _collect = false;
    _stage = label;
    setState(() {
      _pressure = pressure;
      _phase = 0;
    });
    await WidgetsBinding.instance.endOfFrame;
    // Drain delayed timing callbacks from preceding setup or stage. The
    // policy observes actual timings continuously once enabled.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    _collect = measure;
    final watch = Stopwatch()..start();
    while (watch.elapsed < Duration(seconds: seconds)) {
      final cycle = Stopwatch()..start();
      setState(() => _phase++);
      await WidgetsBinding.instance.endOfFrame;
      if (measure) {
        _cycles.add({
          'stage': label,
          'phase': _phase,
          'elapsedUs': watch.elapsedMicroseconds,
          'cycleUs': cycle.elapsedMicroseconds,
          'quality': _quality == .auto
              ? _controller.quality.name
              : _quality.name,
          if (_phase % 30 == 0) 'rssBytes': ProcessInfo.currentRss,
        });
      }
    }
    // Drain last batch before changing attribution stage.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    _collect = false;
  }

  Map<String, Object> _stats(List<int> values) {
    if (values.isEmpty) return {'count': 0};
    values.sort();
    int p(double q) => values[(values.length * q).ceil() - 1];
    return {
      'count': values.length,
      'p50': p(.5),
      'p95': p(.95),
      'p99': p(.99),
      'max': values.last,
    };
  }

  Future<void> _run() async {
    final report = <String, Object?>{
      'schema': 1,
      'profile': kProfileMode,
      'quality': _quality.name,
      'secondsPerStage': _seconds,
      'pid': pid,
      'executable': Platform.resolvedExecutable,
      'sourcePolicy': 'one retained explicit image; independent overlaps; no captures in timed stages',
    };
    try {
      final view = View.of(context);
      await File(_output).parent.create(recursive: true);
      _dpr = view.devicePixelRatio;
      final refresh = view.display.refreshRate;
      final budget = refresh.isFinite && refresh > 0
          ? (1000000 / refresh).round()
          : 16667;
      if (view.physicalSize.width / _dpr < _size.width ||
          view.physicalSize.height / _dpr < _size.height) {
        throw StateError('Window must fit 640x360 without scaling');
      }
      report['display'] = {
        'dpr': _dpr,
        'refreshHz': refresh.isFinite && refresh > 0 ? refresh : null,
        'physicalWidth': view.physicalSize.width,
        'physicalHeight': view.physicalSize.height,
      };
      _controller = DropletQualityController(
        frameBudget: Duration(microseconds: budget),
        minimum: .efficient,
      )..addListener(_changed);
      report['policy'] = {
        'frameBudgetUs': budget,
        'windowSize': _controller.windowSize,
        'downWindows': _controller.downWindows,
        'upWindows': _controller.upWindows,
        'source': 'actual Flutter FrameTiming callbacks',
      };
      _image = await _source();
      await DropletSurface.precache(_material, explicitSource: true);
      await DropletCohesionSurface.precache(_material);
      const witness = Rect.fromLTWH(490, 242, 140, 104);
      _fixed = Positioned.fromRect(
        rect: witness,
        child: RepaintBoundary(
          key: _fixedKey,
          child: Builder(
            builder: (context) {
              _fixedBuilds++;
              return DropletSurface(
                material: _material,
                shape: _shape,
                quality: .reference,
                source: _region(witness),
                renderer: .explicit,
                child: const SizedBox.expand(),
              );
            },
          ),
        ),
      );
      setState(() => _initialized = true);
      await _settle();
      final before = await _capture(_fixedKey, 'fixed-before');
      final initialBuilds = _fixedBuilds;
      await _capture(_key, 'initial');
      _clock.start();
      SchedulerBinding.instance.addTimingsCallback(_timings);
      try {
        setState(() => _observe = _quality == .auto);
        await _stageRun('warmup', 5, true, measure: false);
        await _stageRun('pressure', _seconds, true);
        await _capture(_key, 'pressure');
        await _stageRun('recovery', _seconds, false);
        await _capture(_key, 'recovery');
      } finally {
        SchedulerBinding.instance.removeTimingsCallback(_timings);
      }
      final after = await _capture(_fixedKey, 'fixed-after');
      report['fixedWitness'] = {
        'bytesIdentical': listEquals(before, after),
        'buildsBefore': initialBuilds,
        'buildsAfter': _fixedBuilds,
      };
      report['transitions'] = _transitions;
      report['frameTimings'] = _frames;
      report['cycles'] = _cycles;
      report['summary'] = {
        for (final stage in ['pressure', 'recovery'])
          stage: {
            'committedCycles': _cycles.where((c) => c['stage'] == stage).length,
            'rasterUs': _stats(
              _frames
                  .where((f) => f['callbackStage'] == stage)
                  .map((f) => f['rasterUs'] as int)
                  .toList(),
            ),
            'buildUs': _stats(
              _frames
                  .where((f) => f['callbackStage'] == stage)
                  .map((f) => f['buildUs'] as int)
                  .toList(),
            ),
            'cycleUs': _stats(
              _cycles
                  .where((c) => c['stage'] == stage)
                  .map((c) => c['cycleUs'] as int)
                  .toList(),
            ),
          },
      };
      report['status'] = 'completed';
      await File(_output).writeAsString(
        const JsonEncoder.withIndent('  ').convert(report),
        flush: true,
      );
      exit(0);
    } catch (error, stack) {
      report['status'] = 'failed';
      report['error'] = '$error';
      report['stack'] = '$stack';
      await File(_output).writeAsString(jsonEncode(report), flush: true);
      exit(1);
    }
  }

  Rect _bounds(int i) => Rect.fromCenter(
    center: Offset(
      125 + (i % 3) * 145 + math.sin(_phase / 12 + i) * 24,
      86 + (i ~/ 3) * 48 + math.cos(_phase / 13 + i) * 12,
    ),
    width: 200,
    height: 110,
  );

  Widget _lens(int i) {
    final rect = _bounds(i);
    return Positioned.fromRect(
      rect: rect,
      child: DropletSurface(
        shape: _shape,
        material: _material,
        renderer: .explicit,
        source: _region(rect),
        quality: _quality,
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _cohesion() => Positioned.fill(
    child: DropletCohesionSurface(
      outputSize: _size,
      source: DropletImageSource(_image!),
      quality: _quality,
      material: _material,
      geometry: DropletCohesionGeometry(
        shapes: [
          DropletCohesionShape.roundedRect(
            const Rect.fromLTWH(34, 280, 140, 52),
            corners: BorderRadius.circular(24),
          ),
          DropletCohesionShape.circle(
            center: Offset(178 + math.sin(_phase / 12) * 12, 306),
            radius: 24,
          ),
        ],
        smoothness: 16,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xff182435),
      child: !_initialized
          ? const SizedBox.expand()
          : Center(
              child: DropletAdaptiveQuality(
                controller: _controller,
                observeFrames: _observe,
                child: RepaintBoundary(
                  key: _key,
                  child: SizedBox.fromSize(
                    size: _size,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RawImage(
                          image: _image,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.none,
                        ),
                        for (var i = 0; i < (_pressure ? 9 : 1); i++) _lens(i),
                        _cohesion(),
                        _fixed!,
                      ],
                    ),
                  ),
                ),
              ),
            ),
    ),
  );

  @override
  void dispose() {
    if (_initialized) {
      _controller.removeListener(_changed);
      _controller.dispose();
    }
    _image?.dispose();
    super.dispose();
  }
}
