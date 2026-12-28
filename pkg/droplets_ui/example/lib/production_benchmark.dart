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
import 'package:droplets_ui/diagnostics.dart';

const _defaultMode = String.fromEnvironment(
  'BENCH_MODE',
  defaultValue: 'explicit',
);
const _defaultCase = String.fromEnvironment(
  'BENCH_CASE',
  defaultValue: 'small',
);
const _defaultSeconds = int.fromEnvironment('BENCH_SECONDS', defaultValue: 30);
const _defaultWarmup = int.fromEnvironment('BENCH_WARMUP', defaultValue: 5);
const _defaultQuality = String.fromEnvironment(
  'BENCH_QUALITY',
  defaultValue: 'reference',
);
const _defaultOutput = String.fromEnvironment(
  'BENCH_OUTPUT',
  defaultValue: 'production_benchmark.json',
);

// The generated Windows runner forwards UTF-8 command-line arguments to
// Dart's entrypoint. One AOT profile bundle can therefore run every trial.
late final String _modeName, _caseName, _qualityName, _output;
late final int _seconds, _warmup;
late final List<String> _entrypointArgs;

void _configure(List<String> args) {
  final options = <String, String>{
    'mode': _defaultMode,
    'case': _defaultCase,
    'quality': _defaultQuality,
    'seconds': '$_defaultSeconds',
    'warmup': '$_defaultWarmup',
    'output': _defaultOutput,
  };
  final seen = <String>{};
  for (final arg in args) {
    final separator = arg.indexOf('=');
    if (!arg.startsWith('--bench-') || separator <= 8) {
      throw FormatException('Expected --bench-key=value', arg);
    }
    final name = arg.substring(8, separator);
    final value = arg.substring(separator + 1);
    if (!options.containsKey(name) || !seen.add(name) || value.isEmpty) {
      throw FormatException(
        'Unknown, repeated or empty benchmark argument',
        arg,
      );
    }
    options[name] = value;
  }
  final mode = options['mode']!;
  final caseName = options['case']!;
  final quality = options['quality']!;
  final seconds = int.parse(options['seconds']!);
  final warmup = int.parse(options['warmup']!);
  final output = options['output']!;
  // Validate before creating the window or writing any report.
  _Mode.values.byName(mode);
  DropletQuality.values.byName(quality);
  if (!_cases.containsKey(caseName) ||
      seconds < 1 ||
      warmup < 0 ||
      output.trim().isEmpty) {
    throw ArgumentError('Invalid benchmark case, durations or output');
  }
  _modeName = mode;
  _caseName = caseName;
  _qualityName = quality;
  _seconds = seconds;
  _warmup = warmup;
  _output = File(output).absolute.path;
  _entrypointArgs = List.unmodifiable(args);
}

enum _Mode { explicit, live, baseline, directLive, directBaseline, scene }

class _Case {
  const _Case(this.width, this.height, this.count, this.moving);
  final double width, height;
  final int count;
  final bool moving;
  Rect bounds(int index, int phase) {
    final columns = count == 1 ? 1 : 2;
    final rows = (count / columns).ceil();
    final cellW = width / columns;
    final cellH = height / rows;
    final w = math.min(cellW * .72, 230.0);
    final h = math.min(cellH * .65, 124.0);
    final x =
        cellW * (index % columns + .5) +
        cellW * .07 * math.sin(phase * math.pi / 60 + index);
    final y = cellH * (index ~/ columns + .5);
    return Rect.fromCenter(center: Offset(x, y), width: w, height: h);
  }
}

const _cases = {
  'small': _Case(320, 240, 1, true),
  'large': _Case(640, 360, 1, true),
  'multi': _Case(640, 360, 4, true),
  'mobileMulti': _Case(320, 360, 4, true),
  'retained': _Case(640, 360, 4, false),
};

const _material = DropletMaterial(
  tint: Color(0x28FFFFFF),
  blurSigma: 3,
  optics: DropletOptics(),
);
final _quality = DropletQuality.values.byName(_qualityName);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(24)),
);

Map<String, Object?> _stats(List<int> samples, {double? budget}) {
  if (samples.isEmpty) return {'count': 0};
  final sorted = [...samples]..sort();
  int percentile(double p) => sorted[(sorted.length * p).ceil() - 1];
  return {
    'count': sorted.length,
    'mean': sorted.reduce((a, b) => a + b) / sorted.length,
    'p50': percentile(.5),
    'p95': percentile(.95),
    'p99': percentile(.99),
    'max': sorted.last,
    if (budget != null) 'overBudget': sorted.where((s) => s > budget).length,
  };
}

void main(List<String> args) {
  try {
    _configure(args);
  } catch (error) {
    stderr.writeln('PRODUCTION_BENCH_INVALID_ARGUMENTS $error');
    exit(1);
  }
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _App());
}

class _App extends StatefulWidget {
  const _App();
  @override
  State<_App> createState() => _State();
}

class _State extends State<_App> {
  final _captureKey = GlobalKey();
  final _displayKey = GlobalKey();
  final _scroll = ScrollController();
  final _sceneController = DropletSceneController();
  late final Widget _scrollBackground = _background();
  final _report = <String, Object?>{
    'schema': 1,
    'mode': _modeName,
    'case': _caseName,
    'quality': _qualityName,
    'material': {'tintArgb': '28ffffff', 'blurSigma': 3, 'optics': 'default'},
    'startedUtc': DateTime.now().toUtc().toIso8601String(),
    'sdk': Platform.version,
    'os': Platform.operatingSystemVersion,
    'profile': kProfileMode,
    'pid': pid,
    'resolvedExecutable': Platform.resolvedExecutable,
    'entrypointArgs': _entrypointArgs,
    'output': _output,
    'measurementSeconds': _seconds,
    'warmupSeconds': _warmup,
  };
  late final _Mode _mode;
  late final _Case _case;
  ui.Image? _source;
  int _phase = 0;
  bool _effect = true;
  bool _initialized = false;
  double _dpr = 1;
  DropletQualityController? _adaptive;
  bool _observeAdaptive = false;
  final _adaptiveTransitions = <Map<String, Object>>[];
  final _adaptiveClock = Stopwatch();

  void _qualityChanged() {
    _adaptiveTransitions.add({
      'elapsedUs': _adaptiveClock.elapsedMicroseconds,
      'phase': _phase,
      'quality': _adaptive!.quality.name,
    });
  }

  bool get _matched =>
      _mode == _Mode.explicit || _mode == _Mode.live || _mode == _Mode.baseline;
  bool get _baseline =>
      _mode == _Mode.baseline || _mode == _Mode.directBaseline;
  bool get _live => _mode == _Mode.live || _mode == _Mode.directLive;
  bool get _scene => _mode == _Mode.scene;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  Future<void> _save() async {
    final file = File(_output);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(_report), flush: true);
  }

  Future<ui.Image> _capture(GlobalKey key) {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return boundary.toImage(pixelRatio: _dpr);
  }

  /// Commit the scrolling phase first; matched modes retain their last complete
  /// scene on top while the new background pixels are captured underneath.
  /// Then publish the new source, glass positions and visible background together.
  Future<Map<String, int>> _step(int phase) async {
    final timer = Stopwatch()..start();
    final scrollPhase = _case.moving ? phase : 0;
    // Triangle wave avoids abrupt jumps at the end of the scroll cycle.
    final period = scrollPhase % 240;
    final offset = (period <= 120 ? period : 240 - period) * 2.0;
    var captureUs = 0;
    var captureFrameUs = 0;
    var scrollUs = 0;
    var composeUs = 0;
    final countBefore = _sceneController.captureCount;
    if (_matched) {
      if (_source == null || _case.moving) {
        _scroll.jumpTo(offset);
        await WidgetsBinding.instance.endOfFrame;
        captureFrameUs = timer.elapsedMicroseconds;
        final next = await _capture(_captureKey);
        captureUs = timer.elapsedMicroseconds - captureFrameUs;
        final old = _source;
        final composeStart = timer.elapsedMicroseconds;
        setState(() {
          _source = next;
          _phase = phase;
        });
        await WidgetsBinding.instance.endOfFrame;
        composeUs = timer.elapsedMicroseconds - composeStart;
        old?.dispose();
      } else {
        setState(() => _phase = phase);
        await WidgetsBinding.instance.endOfFrame;
        composeUs = timer.elapsedMicroseconds;
      }
    } else {
      _scroll.jumpTo(offset);
      if (_scene && _case.moving) _sceneController.invalidate();
      scrollUs = timer.elapsedMicroseconds;
      setState(() => _phase = phase);
      await WidgetsBinding.instance.endOfFrame;
      composeUs = timer.elapsedMicroseconds - scrollUs;
    }
    return {
      'phase': phase,
      'scrollStageUs': captureFrameUs + scrollUs,
      'captureUs': captureUs,
      'compositionUiUs': composeUs,
      'cycleUs': timer.elapsedMicroseconds,
      if (_adaptive != null) 'qualityIndex': _adaptive!.quality.index,
      if (_scene) 'sceneCaptureCount': _sceneController.captureCount,
      if (_scene)
        'sceneCapturesSinceStepStart':
            _sceneController.captureCount - countBefore,
      if (_scene)
        'sceneLastCaptureUs':
            _sceneController.lastCaptureDuration.inMicroseconds,
    };
  }

  Future<void> _settleFrames() async {
    // Allow each DropletSurface's asynchronous packaged shader loading to
    // complete before checking real pixels. No timing samples are taken here.
    if (!_baseline) {
      await DropletSurface.precache(_material, explicitSource: !_live);
    }
    for (var i = 0; i < 4; i++) {
      setState(() {});
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<Map<String, Object?>> _preflightPhase(int phase) async {
    await _step(phase);
    if (_scene) {
      // Wait for the production coordinator to publish a successful capture
      // at a fixed scroll position. Timed trials intentionally do not wait.
      final before = _sceneController.captureCount;
      final lag = Stopwatch()..start();
      _sceneController.invalidate();
      while (_sceneController.captureCount <= before &&
          lag.elapsed < const Duration(seconds: 5)) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      if (_sceneController.captureCount <= before) {
        throw StateError('Scene did not publish a capture');
      }
      if (phase == 30) {
        _report['sceneFirstPublicationAfterInvalidationUs'] =
            lag.elapsedMicroseconds;
      }
      await _settleFrames();
    }
    setState(() => _effect = false);
    await _settleFrames();
    final baseline = await _capture(_displayKey);
    ui.Image? effect;
    ui.Image? baselineRepeat;
    try {
      setState(() => _effect = true);
      await _settleFrames();
      effect = await _capture(_displayKey);
      final a = (await baseline.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final b = (await effect.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      setState(() => _effect = false);
      await _settleFrames();
      baselineRepeat = await _capture(_displayKey);
      final repeat = (await baselineRepeat.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      setState(() => _effect = true);
      await _settleFrames();
      var changedInside = 0;
      var outsideMax = 0;
      var baselineRepeatMax = 0;
      final bounds = [
        for (var i = 0; i < _case.count; i++) _case.bounds(i, phase),
      ];
      for (var y = 0; y < effect.height; y++) {
        for (var x = 0; x < effect.width; x++) {
          final p = Offset((x + .5) / _dpr, (y + .5) / _dpr);
          final inside = bounds.any((r) => r.deflate(2).contains(p));
          final outside = !bounds.any((r) => r.inflate(2).contains(p));
          final pos = (y * effect.width + x) * 4;
          var maxError = 0;
          for (var c = 0; c < 3; c++) {
            baselineRepeatMax = math.max(
              baselineRepeatMax,
              (a.getUint8(pos + c) - repeat.getUint8(pos + c)).abs(),
            );
            maxError = math.max(
              maxError,
              (a.getUint8(pos + c) - b.getUint8(pos + c)).abs(),
            );
          }
          if (inside && maxError > 12) changedInside++;
          if (outside) outsideMax = math.max(outsideMax, maxError);
        }
      }
      // Preserve the phase-30 artifact names for old result readers.
      final prefix = phase == 30
          ? '$_output.preflight'
          : '$_output.phase-$phase';
      final file = File('$prefix.rgba');
      await file.parent.create(recursive: true);
      await File('$prefix.baseline.rgba')
          .writeAsBytes(a.buffer.asUint8List(a.offsetInBytes, a.lengthInBytes));
      await File('$prefix.baseline-repeat.rgba').writeAsBytes(
        repeat.buffer.asUint8List(repeat.offsetInBytes, repeat.lengthInBytes),
      );
      await file.writeAsBytes(
        b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes),
      );
      final png = (await effect.toByteData(format: ui.ImageByteFormat.png))!;
      await File('$prefix.png').writeAsBytes(
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      );
      final report = <String, Object?>{
        'phase': phase,
        'width': effect.width,
        'height': effect.height,
        'changedInside': changedInside,
        'outsideMax': outsideMax,
        'baselineRepeatMax': baselineRepeatMax,
        'passed':
            (_baseline ? changedInside == 0 : changedInside > 100) &&
            outsideMax <= 1 &&
            baselineRepeatMax <= 1,
        'rgbaFile': file.absolute.path,
        'note': 'Optical activity gate, not proof of upstream fidelity. Compare matched modes across processes.',
      };
      if (report['passed'] != true) {
        _report['failedPreflight'] = report;
        throw StateError('Preflight failed: $report');
      }
      return report;
    } finally {
      effect?.dispose();
      baselineRepeat?.dispose();
      baseline.dispose();
    }
  }

  Future<void> _preflight() async {
    final reports = <Map<String, Object?>>[];
    // Static retained input has a different freshness contract. Keep its
    // historical preflight/capture count unchanged for matched comparisons.
    for (final phase in _case.moving ? [0, 30, 90] : [30]) {
      final report = await _preflightPhase(phase);
      reports.add(report);
      _report['preflightPhases'] = reports;
      if (phase == 30) _report['preflight'] = report;
    }
  }

  Future<void> _run() async {
    try {
      if (!kProfileMode || _seconds < 1 || _warmup < 0) {
        throw StateError('Run in profile mode with positive BENCH_SECONDS');
      }
      _mode = _Mode.values.byName(_modeName);
      _case =
          _cases[_caseName] ??
          (throw ArgumentError('Unknown BENCH_CASE: $_caseName'));
      final view = View.of(context);
      // Android can deliver the warm-up frame before its window metrics.
      final metricsWait = Stopwatch()..start();
      while (view.physicalSize.isEmpty &&
          metricsWait.elapsed < const Duration(seconds: 5)) {
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
      if (view.physicalSize.isEmpty) {
        throw StateError('The platform did not publish window metrics');
      }
      _dpr = view.devicePixelRatio;
      final refresh = view.display.refreshRate;
      final budget = refresh.isFinite && refresh > 0 ? 1000000 / refresh : null;
      if (_quality == .auto && !_baseline) {
        _adaptive = DropletQualityController(
          frameBudget: Duration(microseconds: budget?.round() ?? 16667),
          minimum: .efficient,
        )..addListener(_qualityChanged);
        _report['adaptivePolicy'] = {
          'initial': _adaptive!.quality.name,
          'minimum': _adaptive!.minimum.name,
          'windowSize': _adaptive!.windowSize,
          'downWindows': _adaptive!.downWindows,
          'upWindows': _adaptive!.upWindows,
          'frameBudgetUs': _adaptive!.frameBudget.inMicroseconds,
          'sampleSource': 'Flutter FrameTiming build/raster durations',
          'preflightObserved': false,
        };
      }
      _report['display'] = {
        'dpr': _dpr,
        'width': view.physicalSize.width,
        'height': view.physicalSize.height,
        'refreshHz': budget == null ? null : refresh,
      };
      _report['scene'] = {
        'width': _case.width,
        'height': _case.height,
        'surfaces': _case.count,
        'scrolling': _case.moving,
        'animatedLenses': true,
        'sourcePolicy': _matched
            ? 'matched committed capture'
            : (_scene ? 'asynchronous scene capture' : 'direct compositor'),
        'overlap': false,
      };
      _report['supportsLive'] = DropletCapabilities.supportsBackdrop;
      _report['diagnosticsEnabled'] = DropletRenderDiagnostics.enabled;
      if (_live && !DropletCapabilities.supportsBackdrop) {
        _report['status'] = 'unsupported-live-capability';
        await _save();
        exit(2);
      }
      if (view.physicalSize.width / _dpr < _case.width ||
          view.physicalSize.height / _dpr < _case.height) {
        throw StateError(
          'Window must fit the requested logical scene without scaling',
        );
      }
      setState(() => _initialized = true);
      await WidgetsBinding.instance.endOfFrame;
      final cold = await _step(0);
      _report['coldCycle'] = cold;
      await _settleFrames();
      await _preflight();
      await _save();

      if (_adaptive != null) {
        _adaptiveClock.start();
        setState(() => _observeAdaptive = true);
        await WidgetsBinding.instance.endOfFrame;
      }

      final warm = Stopwatch()..start();
      var phase = 0;
      while (warm.elapsed < Duration(seconds: _warmup)) {
        await _step(phase++);
      }
      await Future<void>.delayed(const Duration(milliseconds: 1500));

      final cycles = <Map<String, int>>[];
      final frames = <Map<String, int>>[];
      final rss = <Map<String, int>>[];
      void timings(List<ui.FrameTiming> batch) {
        for (final frame in batch) {
          frames.add({
            'vsyncUs': frame.timestampInMicroseconds(ui.FramePhase.vsyncStart),
            'buildUs': frame.buildDuration.inMicroseconds,
            'rasterUs': frame.rasterDuration.inMicroseconds,
            'totalUs': frame.totalSpan.inMicroseconds,
          });
        }
      }

      SchedulerBinding.instance.addTimingsCallback(timings);
      if (DropletRenderDiagnostics.enabled) DropletRenderDiagnostics.reset();
      final trial = Stopwatch()..start();
      phase = 0;
      rss.add({'phase': 0, 'bytes': ProcessInfo.currentRss});
      try {
        while (trial.elapsed < Duration(seconds: _seconds)) {
          cycles.add(await _step(phase++));
          if (phase % 30 == 0) {
            rss.add({'phase': phase, 'bytes': ProcessInfo.currentRss});
          }
        }
        trial.stop();
        if (DropletRenderDiagnostics.enabled) {
          _report['diagnostics'] = DropletRenderDiagnostics.snapshot();
          _report['diagnosticsWindow'] = 'Measurement loop only, before callback drain; no warmup/preflight. In-flight capture completions can cross the window.';
        }
        rss.add({'phase': phase, 'bytes': ProcessInfo.currentRss});
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      } finally {
        SchedulerBinding.instance.removeTimingsCallback(timings);
      }
      _report['elapsedUs'] = trial.elapsedMicroseconds;
      _report['cycles'] = cycles;
      _report['frameTimings'] = frames;
      _report['rss'] = rss;
      if (_adaptive != null) {
        _report['adaptiveTransitions'] = _adaptiveTransitions;
        _report['adaptiveFinalTier'] = _adaptive!.quality.name;
        _report['adaptiveElapsedUs'] = _adaptiveClock.elapsedMicroseconds;
        _report['adaptiveCycleTiers'] = {
          for (final tier in [
            DropletQuality.efficient,
            DropletQuality.balanced,
            DropletQuality.high,
          ])
            tier.name: cycles
                .where((c) => c['qualityIndex'] == tier.index)
                .length,
        };
      }
      if (_scene) {
        _report['sceneCaptureCount'] = _sceneController.captureCount;
        _report['sceneCapturePixelSize'] = _sceneController.capturePixelSize
            ?.toString();
      }
      _report['summary'] = {
        for (final key in [
          'scrollStageUs',
          'captureUs',
          'compositionUiUs',
          'cycleUs',
        ])
          key: _stats(cycles.map((c) => c[key]!).toList(), budget: budget),
        for (final key in ['buildUs', 'rasterUs', 'totalUs'])
          key: _stats(frames.map((f) => f[key]!).toList(), budget: budget),
        'rssBytes': _stats(rss.map((r) => r['bytes']!).toList()),
        'committedPhasesPerSecond':
            cycles.length * 1000000 / trial.elapsedMicroseconds,
      };
      _report['status'] = 'completed';
      _report['completedUtc'] = DateTime.now().toUtc().toIso8601String();
      await _save();
      debugPrint('PRODUCTION_BENCH_DONE ${File(_output).absolute.path}');
      exit(0);
    } catch (error, stack) {
      _report['status'] = 'failed';
      _report['error'] = '$error';
      _report['stack'] = '$stack';
      await _save();
      debugPrint('PRODUCTION_BENCH_FAILED $error');
      exit(1);
    }
  }

  Widget _background() => RepaintBoundary(
    key: _captureKey,
    child: ScrollConfiguration(
      // A desktop scrollbar fades after jumpTo even when source geometry is
      // frozen. Keep the synthetic source deterministic, rather than measure
      // a different scrollbar opacity as a refraction/exterior error.
      behavior: const ScrollBehavior().copyWith(scrollbars: false),
      child: ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.zero,
        itemExtent: 56,
        itemCount: 100,
        physics: const ClampingScrollPhysics(),
        itemBuilder: (context, index) => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: List.generate(
            4,
            (column) => Expanded(
              child: ColoredBox(
                color: const [
                  Color(0xFFBF5748),
                  Color(0xFF2B9C91),
                  Color(0xFF394E91),
                  Color(0xFFE6A84A),
                ][(index + column) % 4],
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      '$index / $column',
                      style: const TextStyle(
                        color: Color(0xFFFFFFFF),
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _foreground(int i) => Center(
    child: Text(
      'Control ${i + 1}',
      style: const TextStyle(
        color: Color(0xFFFFFFFF),
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _surface(int i) {
    final rect = _case.bounds(i, _phase);
    final image = _source;
    final mode = _mode == _Mode.explicit || _scene
        ? DropletRenderMode.explicit
        : DropletRenderMode.backdrop;
    final child = _foreground(i);
    return Positioned.fromRect(
      rect: rect,
      child: !_effect || _baseline || (_matched && image == null)
          ? child
          : DropletSurface(
              renderer: mode,
              material: _material,
              quality: _quality,
              shape: _shape,
              source: mode == DropletRenderMode.explicit && image != null
                  ? DropletImageSource(
                      image,
                      rect: Rect.fromLTRB(
                        rect.left * image.width / _case.width,
                        rect.top * image.height / _case.height,
                        rect.right * image.width / _case.width,
                        rect.bottom * image.height / _case.height,
                      ),
                    )
                  : null,
              child: child,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = _content();
    final adaptive = _adaptive;
    return adaptive == null
        ? content
        : DropletAdaptiveQuality(
            controller: adaptive,
            observeFrames: _observeAdaptive,
            child: content,
          );
  }

  Widget _content() => Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xFF182435),
      child: !_initialized
          ? const SizedBox.expand()
          : Center(
              child: SizedBox(
                width: _case.width,
                height: _case.height,
                child: RepaintBoundary(
                  key: _displayKey,
                  child: _scene
                      ? DropletScene(
                          controller: _sceneController,
                          background: _scrollBackground,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              for (var i = 0; i < _case.count; i++) _surface(i),
                            ],
                          ),
                        )
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            _scrollBackground,
                            if (_matched && _source != null)
                              RawImage(
                                image: _source,
                                fit: BoxFit.fill,
                                filterQuality: FilterQuality.none,
                              ),
                            for (var i = 0; i < _case.count; i++) _surface(i),
                          ],
                        ),
                ),
              ),
            ),
    ),
  );

  @override
  void dispose() {
    _adaptive?.removeListener(_qualityChanged);
    _adaptive?.dispose();
    _scroll.dispose();
    _sceneController.dispose();
    _source?.dispose();
    super.dispose();
  }
}
