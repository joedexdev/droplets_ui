// Independent explicit-source counterpart of tool/competitive_benchmark/original_trial.js.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:liquid_ui/liquid_ui.dart';

const _viewport = Size(320, 224);
const _phases = [0, 17, 30, 90];
const _pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86';
const _fragment =
    '481c4051eecc623b95cc6b5d89a220efed27587559e43257b416b92d4ab5c44a';
const _allowed = {
  'edge-isolated-1x',
  'edge-isolated-2x',
  'edge-default-1x',
  'edge-default-2x',
  'edge-frost-tint',
  'frost-isolated-1x',
  'radial-card',
  'bezel-spectral',
};

double _n(Object? n) => (n as num).toDouble();
List<double> _v(Object? v) => (v as List).map(_n).toList();

Map<String, Object> _stats(Iterable<int> values) {
  final sorted = values.toList()..sort();
  if (sorted.isEmpty) return {'count': 0};
  int quantile(double q) => sorted[(sorted.length * q).ceil() - 1];
  return {
    'count': sorted.length,
    'mean': sorted.reduce((a, b) => a + b) / sorted.length,
    'p50': quantile(.5),
    'p95': quantile(.95),
    'p99': quantile(.99),
    'max': sorted.last,
  };
}

class _Config {
  _Config(List<String> args) {
    final options = <String, String>{
      'fixture': 'edge-isolated-1x',
      'freshness': 'retained',
      'quality': 'reference',
      'seconds': '30',
      'warmup': '5',
    };
    final seen = <String>{};
    for (final arg in args) {
      final eq = arg.indexOf('=');
      if (!arg.startsWith('--fixture-') || eq <= 10) {
        throw FormatException('Expected --fixture-key=value', arg);
      }
      final k = arg.substring(10, eq), v = arg.substring(eq + 1);
      if (!{
            'fixture',
            'freshness',
            'quality',
            'seconds',
            'warmup',
            'manifest',
            'output',
          }.contains(k) ||
          !seen.add(k) ||
          v.isEmpty) {
        throw FormatException('Invalid or duplicate option', arg);
      }
      options[k] = v;
    }
    id = options['fixture']!;
    freshness = options['freshness']!;
    quality = LiquidQuality.values.byName(options['quality']!);
    seconds = int.parse(options['seconds']!);
    warmup = int.parse(options['warmup']!);
    if (!_allowed.contains(id) ||
        !{'retained', 'scroll'}.contains(freshness) ||
        quality == .auto ||
        seconds < 1 ||
        seconds > 120 ||
        warmup < 0 ||
        warmup > 30) {
      throw ArgumentError('Unsupported fixture/quality/freshness/duration');
    }
    manifest = File(
      options['manifest'] ??
          (throw ArgumentError('Specify --fixture-manifest')),
    );
    output = Directory(
      options['output'] ?? (throw ArgumentError('Specify --fixture-output')),
    );
    if (output.existsSync()) throw StateError('Use a new output directory');
  }
  late final String id, freshness;
  late final LiquidQuality quality;
  late final int seconds, warmup;
  late final File manifest;
  late final Directory output;
  bool get scroll => freshness == 'scroll';
}

class _Fixture {
  _Fixture(this.entry)
    : values = ((entry['layers'] as List).single as Map)['values'] as Map,
      dpr = _n(entry['dpr']) {
    if (entry['phase'] != 0 ||
        !_allowed.contains(entry['id']) ||
        !{1.0, 2.0}.contains(dpr) ||
        width != 320 * dpr ||
        height != 224 * dpr) {
      throw StateError('Unsupported reference fixture dimensions/phase');
    }
    if (bounds(0).isEmpty || bounds(30).right > 320 || bounds(90).left < 0) {
      throw StateError('Lens leaves viewport');
    }
  }
  final Map entry, values;
  final double dpr;
  int get width => entry['width'] as int;
  int get height => entry['height'] as int;
  double get unit => _n(values['uUnit']) / dpr;
  List<double> get corners =>
      _v(values['uCorners']).map((x) => x * unit).toList();
  Rect bounds(int phase) {
    final c = _v(values['uCenter']), h = _v(values['uHalf']);
    return Rect.fromCenter(
      center: Offset(
        c[0] * unit + 16 * math.sin(phase * math.pi / 60),
        c[1] * unit,
      ),
      width: 2 * h[0] * unit,
      height: 2 * h[1] * unit,
    );
  }

  BorderRadius get radii {
    final r = corners;
    return BorderRadius.only(
      topLeft: Radius.circular(r[0]),
      topRight: Radius.circular(r[1]),
      bottomRight: Radius.circular(r[2]),
      bottomLeft: Radius.circular(r[3]),
    );
  }

  double distance(Offset p, int phase) {
    final b = bounds(phase), q = p - b.center, r = corners;
    final radius = q.dx < 0
        ? (q.dy < 0 ? r[0] : r[3])
        : (q.dy < 0 ? r[1] : r[2]);
    final x = q.dx.abs() - b.width / 2 + radius,
        y = q.dy.abs() - b.height / 2 + radius;
    return Offset(math.max(x, 0.0), math.max(y, 0.0)).distance +
        math.min(math.max(x, y), 0.0) -
        radius;
  }

  LiquidMaterial get material {
    // Same manifest-to-material expressions as integration_test/profile_test.dart.
    final color = _v(values['uColor']),
        bezel = _v(values['uBezel']),
        radial = _v(values['uRadial']);
    final mirror = _v(values['uMirror']);
    final mode = bezel[0] > 0
        ? LiquidBendMode.bezel
        : radial.any((v) => v != 0)
        ? LiquidBendMode.radial
        : LiquidBendMode.edge;
    final refraction = switch (mode) {
      .bezel => 2 * bezel[1] / bezel[0],
      .radial => radial[0] * unit / (width / dpr * .065),
      .edge => _n(values['uRefract']) / 44,
    };
    if (mode == .radial &&
        (radial[1] * unit - height / dpr * .065 * refraction).abs() > 1e-6) {
      throw StateError('Unsupported anisotropic radial fixture');
    }
    return LiquidMaterial(
      tint: Color.from(
        alpha: _n(values['uFrost']),
        red: color[0],
        green: color[1],
        blue: color[2],
      ),
      blurSigma: _n(values['uFrostBlur']) * unit,
      optics: LiquidOptics(
        bendMode: mode,
        refraction: refraction,
        dispersion: mode == .bezel ? bezel[3] / .2 : _n(values['uDisp']),
        magnify: _n(values['uMag']),
        thickness: _n(values['uBevel']) * unit,
        saturation: _n(values['uSaturation']),
        light: _n(values['uRim']) / .55,
        bendCurve: _n(values['uBendCurve']),
        bendDepth: _n(values['uEdgeBand']) / .35,
        frostMix: _n(values['uFrostMix']),
        clearBlur: _n(values['uBlurCenter']),
        clearBlurEdge: _n(values['uBlurEdge']),
        frostEdge: _n(values['uFrostEdge']),
        bezelDepth: bezel[0] * unit,
        bezelZoom: bezel[2],
        bezelShine: _n(values['uBezelShine']),
        reflection: mirror[0],
        reflectionReach: _n(values['uReach']) * unit,
      ),
    );
  }
}

Future<Uint8List> _rgba(ui.Image image) async {
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
}

Future<ui.Image> _decode(Uint8List bytes, int w, int h) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final desc = ui.ImageDescriptor.raw(
      buffer,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    try {
      final codec = await desc.instantiateCodec();
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } finally {
      desc.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

// Independent integer implementation of the pinned reference driver's backdrop.
// Verify the retained PNG's decoded pixels, not PNG encoder bytes.
Uint8List _expected(_Fixture f, int shift) {
  final w = f.width,
      h = f.height,
      d = f.dpr.round(),
      data = Uint8List(w * h * 4);
  for (var py = 0; py < h; py++) {
    final y = py ~/ d;
    for (var px = 0; px < w; px++) {
      final x = (px ~/ d + shift) % 320, tile = (x ~/ 40 + y ~/ 32) % 2;
      var r = 30 + x * 170 ~/ 319 + 35 * tile;
      var g = 35 + y * 155 ~/ 223 + 25 * (1 - tile);
      var b = 210 - x * 125 ~/ 319 + 25 * tile;
      if (x % 32 < 2 || y % 28 < 2) {
        r = 244;
        g = 240;
        b = 224;
      }
      if (x >= 112 && x < 136) {
        r = 220;
        g = 40;
        b = 75;
      }
      if (x >= 192 && x < 216) {
        r = 35;
        g = 185;
        b = 140;
      }
      if (y >= 146 && y < 164) {
        r = 35;
        g = 45;
        b = 95;
      }
      final i = 4 * (py * w + px);
      data[i] = r;
      data[i + 1] = g;
      data[i + 2] = b;
      data[i + 3] = 255;
    }
  }
  return data;
}

void main(List<String> args) {
  try {
    final config = _Config(args);
    WidgetsFlutterBinding.ensureInitialized();
    runApp(_App(config));
  } catch (error) {
    stderr.writeln('COMPETITIVE_FIXTURE_INVALID $error');
    exit(1);
  }
}

class _App extends StatefulWidget {
  const _App(this.config);
  final _Config config;
  @override
  State<_App> createState() => _State();
}

class _State extends State<_App> {
  final _stageKey = GlobalKey(),
      _layerKey = GlobalKey(),
      _backgroundKey = GlobalKey();
  final _clock = Stopwatch()..start();
  final _report = <String, Object?>{
    'schema': 1,
    'status': 'failed',
    'scope': 'Synthetic explicit-source LiquidSurface, no foreground; not full upstream application, no presentation or GPU-time equivalence.',
  };
  late _Fixture _fixture;
  late LiquidMaterial _material;
  late Size _windowPhysical;
  ui.Image? _base, _current;
  Uint8List? _baseBytes;
  int _phase = 0;
  _Config get c => widget.config;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  Future<void> _saveReport() async {
    await c.output.create(recursive: true);
    await File('${c.output.path}/report.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert(_report),
      flush: true,
    );
  }

  Future<ui.Image> _capture(GlobalKey key) async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: _fixture.dpr);
    if (image.width != _fixture.width || image.height != _fixture.height) {
      image.dispose();
      throw StateError('Unexpected captured physical size');
    }
    return image;
  }

  Future<void> _png(ui.Image image, String name) async {
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    await File('${c.output.path}/$name.png').writeAsBytes(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      flush: true,
    );
  }

  Future<Map<String, int>> _step(int phase) async {
    final view = View.of(context);
    if (view.devicePixelRatio != _fixture.dpr ||
        view.physicalSize != _windowPhysical) {
      throw StateError('Window size or physical DPR changed during trial');
    }
    final timer = Stopwatch()..start();
    final old = _current;
    var copyUs = 0, decodeUs = 0;
    ui.Image next = _base!;
    if (c.scroll) {
      final f = _fixture, w = f.width, h = f.height;
      final rowBytes = w * 4,
          shiftBytes = ((phase * 2) % 320) * f.dpr.round() * 4;
      final src = _baseBytes!, dst = Uint8List(src.length);
      for (var y = 0; y < h; y++) {
        final start = y * rowBytes, tail = rowBytes - shiftBytes;
        dst.setRange(start, start + tail, src, start + shiftBytes);
        dst.setRange(start + tail, start + rowBytes, src, start);
      }
      copyUs = timer.elapsedMicroseconds;
      next = await _decode(dst, w, h);
      decodeUs = timer.elapsedMicroseconds - copyUs;
    }
    final stageUs = timer.elapsedMicroseconds;
    setState(() {
      _phase = phase;
      _current = next;
    });
    final publishUs = timer.elapsedMicroseconds - stageUs;
    await WidgetsBinding.instance.endOfFrame;
    final endUs = timer.elapsedMicroseconds;
    // The widget clones its image; the previous frame retains its own engine
    // references. Don't dispose the shared base until shutdown.
    if (old != null && !identical(old, _base) && !identical(old, next)) {
      old.dispose();
    }
    return {
      'phase': phase,
      'wrapLogical': c.scroll ? (phase * 2) % 320 : 0,
      'sourceCopyUs': copyUs,
      'sourceDecodeUs': decodeUs,
      'sourceStageUs': stageUs,
      'setStateSubmitUs': publishUs,
      'waitToEndOfFrameUs': endUs - stageUs - publishUs,
      'committedCycleUs': endUs,
    };
  }

  Future<Map<String, Object>> _preflight(int phase) async {
    await _step(phase);
    // No image readbacks in measured trials. These captures verify actual
    // source paint and transparent optical layer as well as the composite.
    final source = await _capture(_backgroundKey);
    ui.Image? layer, composite;
    try {
      layer = await _capture(_layerKey);
      composite = await _capture(_stageKey);
      final a = await _rgba(source),
          b = await _rgba(composite),
          l = await _rgba(layer);
      final exact = listEquals(
        a,
        _expected(_fixture, c.scroll ? (phase * 2) % 320 : 0),
      );
      var changed = 0, outside = 0, outsideAlpha = 0, insideAlphaMin = 255;
      for (var y = 0; y < _fixture.height; y++) {
        for (var x = 0; x < _fixture.width; x++) {
          final d = _fixture.distance(
            Offset((x + .5) / _fixture.dpr, (y + .5) / _fixture.dpr),
            phase,
          );
          final i = (y * _fixture.width + x) * 4;
          if (d < -2 / _fixture.dpr) {
            insideAlphaMin = math.min(insideAlphaMin, l[i + 3]);
            for (var k = 0; k < 3; k++) {
              if ((a[i + k] - b[i + k]).abs() > 12) changed++;
            }
          } else if (d > 2 / _fixture.dpr) {
            outsideAlpha = math.max(outsideAlpha, l[i + 3]);
            for (var k = 0; k < 3; k++) {
              outside = math.max(outside, (a[i + k] - b[i + k]).abs());
            }
          }
        }
      }
      await _png(source, 'phase-$phase-source');
      await _png(layer, 'phase-$phase-layer');
      await _png(composite, 'phase-$phase-composite');
      final rect = _fixture.bounds(phase);
      final passed =
          exact &&
          changed > 100 &&
          outside <= 1 &&
          outsideAlpha <= 1 &&
          insideAlphaMin >= 254;
      return {
        'phase': phase,
        'sourcePixelsExact': exact,
        'changedInteriorChannels': changed,
        'outsideMax': outside,
        'outsideLayerAlphaMax': outsideAlpha,
        'interiorLayerAlphaMin': insideAlphaMin,
        'boundsLogical': [rect.left, rect.top, rect.right, rect.bottom],
        'wrapLogical': c.scroll ? (phase * 2) % 320 : 0,
        'passed': passed,
      };
    } finally {
      source.dispose();
      layer?.dispose();
      composite?.dispose();
    }
  }

  Future<void> _run() async {
    try {
      if (!kProfileMode) throw StateError('Run with a profile AOT build');
      await c.output.create(recursive: true);
      final manifest = jsonDecode(await c.manifest.readAsString()) as Map;
      final upstream = manifest['upstream'] as Map;
      if (upstream['commit'] != _pin ||
          upstream['fragmentSha256'] != _fragment) {
        throw StateError('Unexpected reference pin');
      }
      _fixture = _Fixture(
        (manifest['captures'] as List).cast<Map>().singleWhere(
          (e) => e['id'] == c.id,
        ),
      );
      _material = _fixture.material;
      if (!mounted) throw StateError('Unmounted');
      final view = View.of(context);
      _windowPhysical = view.physicalSize;
      if ((view.devicePixelRatio - _fixture.dpr).abs() > 1e-6 ||
          view.physicalSize.width / _fixture.dpr < 320 ||
          view.physicalSize.height / _fixture.dpr < 224) {
        throw StateError(
          'Actual window must fit 320x224 at exact fixture DPR ${_fixture.dpr}; actual ${view.devicePixelRatio}',
        );
      }
      _report.addAll({
        'upstream': upstream,
        'fixture': c.id,
        'fixtureEntry': _fixture.entry,
        'freshness': c.freshness,
        'quality': c.quality.name,
        'dpr': _fixture.dpr,
        'width': _fixture.width,
        'height': _fixture.height,
        'measurementSeconds': c.seconds,
        'warmupSeconds': c.warmup,
        'profile': kProfileMode,
        'sdk': Platform.version,
        'os': Platform.operatingSystemVersion,
        'pid': pid,
        'executable': Platform.resolvedExecutable,
        'windowPhysical': [view.physicalSize.width, view.physicalSize.height],
        'refreshHz': view.display.refreshRate.isFinite
            ? view.display.refreshRate
            : null,
        'sourcePolicy': c.scroll
            ? 'CPU wrapped row copy + new immutable ui.Image decode per phase'
            : 'one immutable ui.Image',
        'timingScope': 'endOfFrame is framework commit, not GPU completion or actual presentation. Decode/texture upload may be asynchronous. FrameTiming is engine wall-time, not WebGL query time.',
        'upstreamShadow': _fixture.values['uShadow'],
        'shadowPolicy': 'LiquidSurface has no upstream exterior shader shadow; compare interior separately, do not claim full-frame equivalence.',
        'startedUtc': DateTime.now().toUtc().toIso8601String(),
      });
      final sourcePath = (_fixture.entry['source'] as Map)['file'] as String;
      final codec = await ui.instantiateImageCodec(
        await File('${c.manifest.parent.path}/$sourcePath').readAsBytes(),
      );
      try {
        _base = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      if (_base!.width != _fixture.width || _base!.height != _fixture.height) {
        throw StateError('Source size mismatch');
      }
      _baseBytes = await _rgba(_base!);
      if (!listEquals(_baseBytes, _expected(_fixture, 0))) {
        throw StateError('Pinned source pixels differ from reference driver');
      }
      await LiquidSurface.precache(_material, explicitSource: true);
      setState(() {
        _current = _base;
        _ready = true;
      });
      for (var i = 0; i < 4; i++) {
        await WidgetsBinding.instance.endOfFrame;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        if (i < 3) setState(() {});
      }
      final preflight = <Map<String, Object>>[];
      for (final phase in _phases) {
        preflight.add(await _preflight(phase));
        _report['preflightPhases'] = preflight;
      }
      _report['setupThroughPreflightUs'] = _clock.elapsedMicroseconds;
      await _saveReport();
      if (preflight.any((r) => r['passed'] != true)) {
        throw StateError('Pixel activity/source preflight failed');
      }
      final warm = Stopwatch()..start();
      var phase = 0;
      while (warm.elapsed < Duration(seconds: c.warmup)) {
        await _step(phase++);
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final frames = <Map<String, int>>[], cycles = <Map<String, int>>[];
      final scheduler = SchedulerBinding.instance;
      final firstBoundary =
          scheduler.currentSystemFrameTimeStamp.inMicroseconds;
      void timing(List<ui.FrameTiming> batch) {
        for (final f in batch) {
          frames.add({
            'vsyncUs': f.timestampInMicroseconds(ui.FramePhase.vsyncStart),
            'buildUs': f.buildDuration.inMicroseconds,
            'rasterUs': f.rasterDuration.inMicroseconds,
            'totalUs': f.totalSpan.inMicroseconds,
          });
        }
      }

      scheduler.addTimingsCallback(timing);
      final trial = Stopwatch()..start();
      phase = 0;
      final rssStart = ProcessInfo.currentRss;
      late final int endBoundary;
      try {
        while (trial.elapsed < Duration(seconds: c.seconds)) {
          cycles.add(await _step(phase++));
        }
        trial.stop();
        endBoundary = scheduler.currentSystemFrameTimeStamp.inMicroseconds;
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      } finally {
        scheduler.removeTimingsCallback(timing);
      }
      // Retain raw callback batches and report a timestamp-window subset;
      // never pair these with individual cycles by list index.
      final selected = frames
          .where(
            (f) =>
                f['vsyncUs']! > firstBoundary && f['vsyncUs']! <= endBoundary,
          )
          .toList();
      if (cycles.isEmpty || selected.isEmpty) {
        throw StateError('Missing committed phase or engine timing evidence');
      }
      _report.addAll({
        'elapsedUs': trial.elapsedMicroseconds,
        'cycles': cycles,
        'frameTimingCallbackRows': frames,
        'frameTimingWindowRows': selected,
        'frameTimingWindow': {
          'afterUs': firstBoundary,
          'throughUs': endBoundary,
          'note': 'engine vsync timestamps; may include other scheduled frames; not 1:1 per committed phase',
        },
        'committedPhasesPerSecond':
            cycles.length * 1e6 / trial.elapsedMicroseconds,
        'summary': {
          'cycleWallUs': _stats(cycles.map((row) => row['committedCycleUs']!)),
          'sourceStageUs': _stats(cycles.map((row) => row['sourceStageUs']!)),
          'sourceCopyUs': _stats(cycles.map((row) => row['sourceCopyUs']!)),
          'sourceDecodeUs': _stats(cycles.map((row) => row['sourceDecodeUs']!)),
          'frameworkWaitUs': _stats(
            cycles.map((row) => row['waitToEndOfFrameUs']!),
          ),
          for (final key in ['buildUs', 'rasterUs', 'totalUs'])
            'frameTiming_$key': _stats(selected.map((row) => row[key]!)),
        },
        'processRssStartBytes': rssStart,
        'processRssEndBytes': ProcessInfo.currentRss,
        'status': 'completed',
        'completedUtc': DateTime.now().toUtc().toIso8601String(),
      });
      await _saveReport();
      stdout.writeln('COMPETITIVE_FIXTURE_COMPLETED ${c.output.path}');
      exit(0);
    } catch (error, stack) {
      _report['status'] = 'failed';
      _report['error'] = '$error';
      _report['stack'] = '$stack';
      await _saveReport();
      stderr.writeln('COMPETITIVE_FIXTURE_FAILED $error');
      exit(1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _current;
    if (!_ready || image == null) {
      return const Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox.expand(),
      );
    }
    final rect = _fixture.bounds(_phase), d = _fixture.dpr;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(
          key: _stageKey,
          child: SizedBox.fromSize(
            size: _viewport,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  key: _backgroundKey,
                  child: RawImage(
                    image: image,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.none,
                  ),
                ),
                RepaintBoundary(
                  key: _layerKey,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fromRect(
                        rect: rect,
                        child: LiquidSurface(
                          renderer: .explicit,
                          quality: c.quality,
                          material: _material,
                          shape: RoundedRectangleBorder(
                            borderRadius: _fixture.radii,
                          ),
                          source: LiquidImageSource(
                            image,
                            rect: Rect.fromLTRB(
                              rect.left * d,
                              rect.top * d,
                              rect.right * d,
                              rect.bottom * d,
                            ),
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
