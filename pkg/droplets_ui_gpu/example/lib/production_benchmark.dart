import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_gpu/droplets_ui_gpu.dart';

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
const _terminationChannel = MethodChannel('droplets_ui_gpu/terminate');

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
  final selectedMode = _Mode.values.byName(mode);
  final selectedQuality = DropletQuality.values.byName(quality);
  if (selectedQuality == DropletQuality.auto && selectedMode != _Mode.widget) {
    throw ArgumentError(
      'Auto is diagnostic widget mode only; matched cohorts require fixed quality',
    );
  }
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

enum _Mode { explicit, baseline, gpu, atlas, widget }

class _Case {
  const _Case(
    this.width,
    this.height,
    this.count,
    this.moving, {
    this.overlap = false,
    this.stationary = false,
  });
  final double width, height;
  final int count;
  final bool moving;
  final bool overlap;
  final bool stationary;
  Rect bounds(int index, int phase) {
    if (stationary) phase = 0;
    if (overlap) {
      // Four independent explicit lenses: deliberately overlap and resize.
      // They all sample the same immutable background, never preceding glass.
      final angle = phase * math.pi / 60 + index * .7;
      return Rect.fromCenter(
        center: Offset(
          width / 2 + (index % 2 == 0 ? -48 : 48) + 24 * math.sin(angle),
          height / 2 + (index ~/ 2 == 0 ? -36 : 36) + 16 * math.cos(angle),
        ),
        width: 210 + 34 * math.sin(angle + .8),
        height: 112 + 24 * math.cos(angle + .3),
      );
    }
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
  'direct': _Case(640, 360, 4, true),
  'pipelined': _Case(640, 360, 4, true),
  'zeroCopy': _Case(640, 360, 4, true),
  'stationary': _Case(640, 360, 4, false, stationary: true),
  'retained': _Case(640, 360, 4, false),
  'overlap': _Case(640, 360, 4, true, overlap: true),
  'overlapRetained': _Case(640, 360, 4, false, overlap: true),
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

Future<Never> _exitCleanly() async {
  if (Platform.isMacOS) {
    try {
      await _terminationChannel
          .invokeMethod<void>('terminate')
          .timeout(const Duration(seconds: 2));
      // NSApplication.terminate should end the process cleanly; wait briefly
      // before falling back so AppKit can finish its normal termination path.
      await Future<void>.delayed(const Duration(seconds: 2));
    } catch (_) {
      // Fall through to the direct exit if the runner cannot handle it.
    }
  }
  exit(0);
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
  final _qualityController = DropletQualityController(
    minimum: DropletQuality.efficient,
  );
  final _widgetKeys = List.generate(4, (_) => GlobalKey());
  final _widgetErrors = <String>[];
  bool _observeQuality = false;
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
  ui.Image? _backing;
  bool get _direct => _caseName == 'direct';
  bool get _pipelined => _caseName == 'pipelined';
  bool get _zeroCopy => _caseName == 'zeroCopy';
  int? _preparedPhase;
  int _sourceRevision = 0;
  int _sourcePhase = 0;
  DropletGpuRenderer? _gpuRenderer;
  bool _gpuSourceSet = false;
  List<({ui.Image image, Rect? tile})> _gpuFrames = const [];
  int _phase = 0;
  bool _effect = true;
  bool _initialized = false;
  double _dpr = 1;
  Size? _initialPhysicalSize;

  bool get _baseline => _mode == _Mode.baseline;
  bool get _gpu => _mode == _Mode.gpu || _mode == _Mode.atlas;
  bool get _widget => _mode == _Mode.widget;

  // Count real mounted GPU image widgets, not submissions, elapsed time or
  // guessed presentation. The foreground contains text only.
  int _visibleGpuSurfaces() {
    var count = 0;
    for (var i = 0; i < _case.count; i++) {
      final root = _widgetKeys[i].currentContext;
      if (root == null) continue;
      var hasGpu = false;
      void visit(Element element) {
        final widget = element.widget;
        if (widget is RawImage && widget.image != null) {
          final image = widget.image!;
          final expected = _boundsFor(i, _phase).size;
          if (hasGpu ||
              image.width != (expected.width * _dpr).round() ||
              image.height != (expected.height * _dpr).round()) {
            throw StateError(
              'Unexpected mounted GPU frame geometry at phase $_phase',
            );
          }
          hasGpu = true;
        }
        element.visitChildren(visit);
      }

      (root as Element).visitChildren(visit);
      if (hasGpu) count++;
    }
    return count;
  }

  Future<void> _waitForWidgetGpu() async {
    if (!_widget) return;
    final limit = Stopwatch()..start();
    while (_visibleGpuSurfaces() != _case.count &&
        _widgetErrors.isEmpty &&
        limit.elapsed < const Duration(seconds: 30)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await WidgetsBinding.instance.endOfFrame;
    }
    if (_widgetErrors.isNotEmpty || _visibleGpuSurfaces() != _case.count) {
      throw StateError('Widget GPU did not converge: $_widgetErrors');
    }
  }

  // Snap every cohort to the same physical pixel grid, including fractional
  // host DPR. GPU targets require integral physical extents.
  Rect _boundsFor(int index, int phase) {
    final bounds = _case.bounds(index, phase);
    double snap(double value) => (value * _dpr).round() / _dpr;
    return Rect.fromLTRB(
      snap(bounds.left),
      snap(bounds.top),
      snap(bounds.right),
      snap(bounds.bottom),
    );
  }

  Rect _regionFor(ui.Image image, Rect rect) => Rect.fromLTRB(
    rect.left * image.width / _case.width,
    rect.top * image.height / _case.height,
    rect.right * image.width / _case.width,
    rect.bottom * image.height / _case.height,
  );

  Rect _viewportFor(int phase) {
    final offset = _offsetFor(_case.moving ? phase : 0);
    return Rect.fromLTWH(
      0,
      offset * _dpr,
      _case.width * _dpr,
      _case.height * _dpr,
    );
  }

  Rect _zeroCopyRegion(Rect rect, double offset) => Rect.fromLTRB(
    rect.left * _dpr,
    (rect.top + offset) * _dpr,
    rect.right * _dpr,
    (rect.bottom + offset) * _dpr,
  );

  Rect _sourceRegion(ui.Image image, Rect rect, int phase) {
    if (!_zeroCopy) return _regionFor(image, rect);
    final offset = _offsetFor(_case.moving ? phase : 0);
    return _zeroCopyRegion(rect, offset);
  }

  Future<List<({ui.Image image, Rect? tile})>> _renderGpu(
    ui.Image source,
    int phase, {
    required bool fresh,
    Rect? viewportClamp,
    double offsetY = 0,
  }) async {
    final renderer = _gpuRenderer!;
    if (fresh) renderer.setSource(source);
    Rect regionFor(Rect rect) =>
        _zeroCopy ? _zeroCopyRegion(rect, offsetY) : _regionFor(source, rect);
    if (_mode == _Mode.atlas) {
      final atlas = await renderer.renderAtlas(
        retain: _case.stationary,
        lenses: [
          for (var i = 0; i < _case.count; i++)
            (
              region: regionFor(_boundsFor(i, phase)),
              size: _boundsFor(i, phase).size,
            ),
        ],
        dpr: _dpr,
        shape: _shape,
        material: _material,
        quality: _quality,
        viewportClamp: viewportClamp,
      );
      return [
        for (var i = 0; i < atlas.tiles.length; i++)
          (
            image: i == 0 ? atlas.image : atlas.image.clone(),
            tile: atlas.tiles[i],
          ),
      ];
    }
    final frames = <({ui.Image image, Rect? tile})>[];
    try {
      for (var i = 0; i < _case.count; i++) {
        final rect = _boundsFor(i, phase);
        frames.add((
          tile: null,
          image: await renderer.render(
            region: regionFor(rect),
            size: rect.size,
            dpr: _dpr,
            shape: _shape,
            material: _material,
            quality: _quality,
            viewportClamp: viewportClamp,
          ),
        ));
      }
      return frames;
    } catch (_) {
      for (final frame in frames) {
        frame.image.dispose();
      }
      rethrow;
    }
  }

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

  // Triangle wave avoids abrupt jumps at the end of the scroll cycle.
  double _offsetFor(int phase) {
    final period = phase % 240;
    return (period <= 120 ? period : 240 - period) * 2.0;
  }

  // The direct path always crops a new viewport. No previous phase is reused.
  Future<ui.Image> _viewport(double offset) {
    final viewport = Rect.fromLTWH(
      0,
      offset * _dpr,
      _case.width * _dpr,
      _case.height * _dpr,
    );
    return DropletImageSource(_backing!, rect: viewport).cropToImage();
  }

  /// Publish the new source, lens positions and visible background together.
  Future<Map<String, int>> _step(int phase) async {
    final view = View.of(context);
    if (view.devicePixelRatio != _dpr ||
        view.physicalSize != _initialPhysicalSize) {
      throw StateError('Host viewport changed during the trial');
    }
    final timer = Stopwatch()..start();
    final scrollPhase = _case.moving ? phase : 0;
    final offset = _offsetFor(scrollPhase);
    var captureUs = 0;
    var captureFrameUs = 0;
    var composeUs = 0;
    var gpuRenderUs = 0;
    {
      if (_zeroCopy) {
        final backing = _backing;
        if (backing == null) {
          throw StateError('Zero-copy backing was not prepared');
        }
        final viewport = _viewportFor(phase);
        final oldFrames = _gpuFrames;
        List<({ui.Image image, Rect? tile})> nextFrames = const [];
        if (_gpu) {
          final gpuStart = timer.elapsedMicroseconds;
          final firstCall = !_gpuSourceSet;
          nextFrames = await _renderGpu(
            backing,
            phase,
            fresh: firstCall,
            viewportClamp: viewport,
            offsetY: offset,
          );
          _gpuSourceSet = true;
          gpuRenderUs = timer.elapsedMicroseconds - gpuStart;
        }
        final composeStart = timer.elapsedMicroseconds;
        setState(() {
          _source = backing;
          _sourceRevision++;
          _sourcePhase = scrollPhase;
          _gpuFrames = nextFrames;
          _phase = phase;
        });
        await WidgetsBinding.instance.endOfFrame;
        composeUs = timer.elapsedMicroseconds - composeStart;
        // The backing image is retained across phases; only release old GPU
        // frames, never the backing itself.
        for (final frame in oldFrames) {
          frame.image.dispose();
        }
      } else if (_source == null || _case.moving) {
        final ui.Image next;
        if (_direct) {
          next = await _viewport(offset);
        } else {
          if (!_pipelined || _preparedPhase != phase) {
            // Cold start, seek, or the first measured step after warmup.
            _scroll.jumpTo(offset);
            await WidgetsBinding.instance.endOfFrame;
            captureFrameUs = timer.elapsedMicroseconds;
          }
          if ((_scroll.offset - offset).abs() > 1e-6) {
            throw StateError(
              'Scroll did not reach requested source phase $scrollPhase',
            );
          }
          next = await _capture(_captureKey);
        }
        captureUs = timer.elapsedMicroseconds - captureFrameUs;
        final old = _source;
        final oldFrames = _gpuFrames;
        List<({ui.Image image, Rect? tile})> nextFrames = const [];
        if (_gpu) {
          final gpuStart = timer.elapsedMicroseconds;
          try {
            nextFrames = await _renderGpu(next, phase, fresh: true);
          } catch (_) {
            next.dispose();
            rethrow;
          }
          gpuRenderUs = timer.elapsedMicroseconds - gpuStart;
        }
        final composeStart = timer.elapsedMicroseconds;
        // The benchmark knows the next scroll position. Paint its ListView
        // behind the complete, opaque current image during this very frame.
        // The next step still captures the real list, with no previous pixels.
        if (_pipelined) _scroll.jumpTo(_offsetFor(phase + 1));
        setState(() {
          _source = next;
          _sourceRevision++;
          _sourcePhase = scrollPhase;
          _gpuFrames = nextFrames;
          _phase = phase;
        });
        await WidgetsBinding.instance.endOfFrame;
        composeUs = timer.elapsedMicroseconds - composeStart;
        if (_pipelined) _preparedPhase = phase + 1;
        old?.dispose();
        for (final frame in oldFrames) {
          frame.image.dispose();
        }
      } else {
        final oldFrames = _gpuFrames;
        List<({ui.Image image, Rect? tile})> nextFrames = const [];
        if (_gpu) {
          final gpuStart = timer.elapsedMicroseconds;
          nextFrames = await _renderGpu(_source!, phase, fresh: false);
          gpuRenderUs = timer.elapsedMicroseconds - gpuStart;
        }
        final composeStart = timer.elapsedMicroseconds;
        setState(() {
          _gpuFrames = nextFrames;
          _phase = phase;
        });
        await WidgetsBinding.instance.endOfFrame;
        composeUs = timer.elapsedMicroseconds - composeStart;
        for (final frame in oldFrames) {
          frame.image.dispose();
        }
      }
    }
    if (_widgetErrors.isNotEmpty) {
      throw StateError('Widget GPU failure: $_widgetErrors');
    }
    return {
      'phase': phase,
      'sourceRevision': _sourceRevision,
      'sourcePhase': _sourcePhase,
      'scrollStageUs': captureFrameUs,
      'captureUs': captureUs,
      if (!_widget) 'gpuRenderUs': gpuRenderUs,
      'compositionUiUs': composeUs,
      'cycleUs': timer.elapsedMicroseconds,
      if (_widget) 'gpuVisibleSurfaces': _visibleGpuSurfaces(),
      if (_widget)
        'requestedTier':
            (_quality == .auto ? _qualityController.quality : _quality).index,
    };
  }

  Future<void> _settleFrames() async {
    // Allow each DropletSurface's asynchronous packaged shader loading to
    // complete before checking real pixels. No timing samples are taken here.
    if (!_baseline && !_gpu) {
      await DropletSurface.precache(_material, explicitSource: true);
    }
    for (var i = 0; i < 4; i++) {
      setState(() {});
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<void> _preflight(int phase) async {
    await _step(phase);
    // Do not unmount still-submitting GPU widgets merely to capture baseline.
    await _waitForWidgetGpu();
    setState(() => _effect = false);
    await WidgetsBinding.instance.endOfFrame;
    final baseline = await _capture(_displayKey);
    ui.Image? effect;
    try {
      setState(() => _effect = true);
      await _settleFrames();
      await _waitForWidgetGpu();
      effect = await _capture(_displayKey);
      final a = (await baseline.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final b = (await effect.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      var changedInside = 0;
      var outsideMax = 0;
      final bounds = [
        for (var i = 0; i < _case.count; i++) _boundsFor(i, phase),
      ];
      for (var y = 0; y < effect.height; y++) {
        for (var x = 0; x < effect.width; x++) {
          final p = Offset((x + .5) / _dpr, (y + .5) / _dpr);
          final inside = bounds.any((r) => r.deflate(2).contains(p));
          final outside = !bounds.any((r) => r.inflate(2).contains(p));
          final pos = (y * effect.width + x) * 4;
          var maxError = 0;
          for (var c = 0; c < 3; c++) {
            maxError = math.max(
              maxError,
              (a.getUint8(pos + c) - b.getUint8(pos + c)).abs(),
            );
          }
          if (inside && maxError > 12) changedInside++;
          if (outside) outsideMax = math.max(outsideMax, maxError);
        }
      }
      final prefix = phase == 30
          ? '$_output.preflight'
          : '$_output.preflight-$phase';
      final file = File('$prefix.rgba');
      await file.parent.create(recursive: true);
      final baselineFile = File('$prefix-baseline.rgba');
      final sourceFile = File('$prefix-source.rgba');
      ui.Image? cropped;
      late final int sourceWidth;
      late final int sourceHeight;
      try {
        final ui.Image source;
        if (_zeroCopy) {
          cropped = await DropletImageSource(
            _backing!,
            rect: _viewportFor(phase),
          ).cropToImage();
          source = cropped;
        } else {
          source = _source!;
        }
        sourceWidth = source.width;
        sourceHeight = source.height;
        final sourceData = (await source.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        await sourceFile.writeAsBytes(
          sourceData.buffer.asUint8List(
            sourceData.offsetInBytes,
            sourceData.lengthInBytes,
          ),
        );
      } finally {
        cropped?.dispose();
      }
      await baselineFile.writeAsBytes(
        a.buffer.asUint8List(a.offsetInBytes, a.lengthInBytes),
      );
      await file.writeAsBytes(
        b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes),
      );
      final png = (await effect.toByteData(format: ui.ImageByteFormat.png))!;
      await File('$prefix.png').writeAsBytes(
        png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
      );
      final record = <String, Object?>{
        'phase': phase,
        'width': effect.width,
        'height': effect.height,
        'changedInside': changedInside,
        'outsideMax': outsideMax,
        'passed':
            (_baseline ? changedInside == 0 : changedInside > 100) &&
            outsideMax <= 1,
        'rgbaFile': file.absolute.path,
        'baselineRgbaFile': baselineFile.absolute.path,
        'sourceRgbaFile': sourceFile.absolute.path,
        'sourceWidth': sourceWidth,
        'sourceHeight': sourceHeight,
        'sourceRevision': _sourceRevision,
        'sourcePhase': _sourcePhase,
        if (_widget) 'gpuVisibleSurfaces': _visibleGpuSurfaces(),
        'note': 'Optical activity gate, not proof of upstream fidelity. Compare matched modes across processes.',
      };
      if (phase == 30) _report['preflight'] = record;
      (_report.putIfAbsent('preflights', () => <Object>[]) as List<Object>).add(
        record,
      );
      if ((_baseline ? changedInside != 0 : changedInside <= 100) ||
          outsideMax > 1) {
        throw StateError('Preflight failed: $record');
      }
    } finally {
      effect?.dispose();
      baseline.dispose();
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
      // Android can schedule the warm-up frame before the first surface
      // metrics arrive. Record the real display for every matched process.
      if (view.physicalSize.isEmpty) {
        await WidgetsBinding.instance.waitUntilFirstFrameRasterized.timeout(
          const Duration(seconds: 15),
        );
      }
      _dpr = view.devicePixelRatio;
      _initialPhysicalSize = view.physicalSize;
      final refresh = view.display.refreshRate;
      final budget = refresh.isFinite && refresh > 0 ? 1000000 / refresh : null;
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
        'animatedLenses': !_case.stationary,
        'sourcePolicy': _zeroCopy
            ? 'retained backing with viewport clamp'
            : _direct
            ? 'crop from retained background'
            : _pipelined
            ? 'capture list prepared during previous composition'
            : 'matched committed capture',
        'scrollbars': false,
        'overlap': _case.overlap,
        'resizing': _case.overlap,
        'overlapPolicy': 'independent explicit source, ordinary stack order',
        'widgetDiagnostic': _widget,
        'pixelSnappedGeometry': true,
      };
      _report['supportsLive'] = DropletCapabilities.supportsBackdrop;
      final startup = Stopwatch()..start();
      if (_gpu) {
        final setup = Stopwatch()..start();
        // A GPU trial must actually load the GPU context/pipeline. It never
        // silently falls back to runtime shader rendering.
        _gpuRenderer = await DropletGpuRenderer.load();
        _report['gpuSetupUs'] = setup.elapsedMicroseconds;
      } else if (!_baseline) {
        final setup = Stopwatch()..start();
        await DropletSurface.precache(_material, explicitSource: true);
        _report['runtimePrecacheUs'] = setup.elapsedMicroseconds;
      }
      if (view.physicalSize.width / _dpr < _case.width ||
          view.physicalSize.height / _dpr < _case.height) {
        throw StateError(
          'Window must fit the requested logical scene without scaling',
        );
      }
      setState(() => _initialized = true);
      await WidgetsBinding.instance.endOfFrame;
      if (_direct || _zeroCopy) {
        // The fixture advances in two-logical-pixel steps. Do not round
        // fractional origins and silently compare different backgrounds.
        if ((_dpr * 2) % 1 != 0) {
          throw UnsupportedError(
            'Direct viewport requires integral scroll steps',
          );
        }
        final prepare = Stopwatch()..start();
        final backing = _backing = await _capture(_captureKey);
        _report['backing'] = {
          'width': backing.width,
          'height': backing.height,
          'captureUs': prepare.elapsedMicroseconds,
        };
      }
      final cold = await _step(0);
      _report['coldCycle'] = cold;
      await _settleFrames();
      await _preflight(30);
      await _preflight(91);
      _report['startupThroughPreflightUs'] = startup.elapsedMicroseconds;
      await _save();

      if (_widget && _quality == .auto) {
        setState(() => _observeQuality = true);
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
      final trial = Stopwatch()..start();
      final recovery = Stopwatch();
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
        if (_widget) recovery.start();
        rss.add({'phase': phase, 'bytes': ProcessInfo.currentRss});
        if (_widget) {
          // Freeze adaptive policy at the end of pressure, then measure
          // convergence from the actual last committed phase, not after
          // an arbitrary idle drain. Callback frame samples in this
          // diagnostic mode may include this recovery interval.
          setState(() => _observeQuality = false);
          await WidgetsBinding.instance.endOfFrame;
          await _waitForWidgetGpu();
          recovery.stop();
        }
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      } finally {
        SchedulerBinding.instance.removeTimingsCallback(timings);
      }
      _report['elapsedUs'] = trial.elapsedMicroseconds;
      _report['cycles'] = cycles;
      _report['frameTimings'] = frames;
      _report['rss'] = rss;
      if (_widget) {
        _report['widgetDiagnostic'] = {
          'sampledGpuSurfaceSlots': cycles.fold<int>(
            0,
            (sum, c) => sum + c['gpuVisibleSurfaces']!,
          ),
          'sampledTotalSurfaceSlots': cycles.length * _case.count,
          'samplesAllGpu': cycles
              .where((c) => c['gpuVisibleSurfaces'] == _case.count)
              .length,
          'qualityTierSamples': {
            for (final tier in DropletQuality.values)
              tier.name: cycles
                  .where((c) => c['requestedTier'] == tier.index)
                  .length,
          },
          'recoveryToAllGpuUs': recovery.elapsedMicroseconds,
          'recoveryGpuSurfaces': _visibleGpuSurfaces(),
          'note': 'Mounted image observations after phase commit, not presented frames or GPU-only throughput. Frame-timing callbacks may include final recovery and drain.',
        };
      }
      _report['summary'] = {
        for (final key in [
          'scrollStageUs',
          'captureUs',
          if (!_widget) 'gpuRenderUs',
          'compositionUiUs',
          'cycleUs',
        ])
          key: _stats(cycles.map((c) => c[key]!).toList(), budget: budget),
        for (final key in ['buildUs', 'rasterUs', 'totalUs'])
          key: _stats(frames.map((f) => f[key]!).toList(), budget: budget),
        'rssBytes': _stats(rss.map((r) => r['bytes']!).toList()),
        (_widget ? 'sceneUpdatesPerSecond' : 'committedPhasesPerSecond'):
            cycles.length * 1000000 / trial.elapsedMicroseconds,
      };
      _report['status'] = 'completed';
      _report['completedUtc'] = DateTime.now().toUtc().toIso8601String();
      await _save();
      debugPrint('PRODUCTION_BENCH_DONE ${File(_output).absolute.path}');
      await _exitCleanly();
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
    // Platform scroll indicators are time-dependent overlays. Keep them
    // outside the sampled fixture in every variant.
    child: ScrollConfiguration(
      behavior: const ScrollBehavior().copyWith(scrollbars: false),
      child: ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.zero,
        itemExtent: 56,
        itemCount: 100,
        physics: const ClampingScrollPhysics(),
        itemBuilder: (context, index) => _row(index),
      ),
    ),
  );

  // Same rows as the live list. Prepare only the reachable scroll range.
  // Remove this subtree once the first viewport image is available.
  Widget _backingContent() {
    const rowHeight = 56.0;
    final rows = ((_case.height + 240) / rowHeight).ceil();
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: RepaintBoundary(
        key: _captureKey,
        child: Column(
          children: [
            for (var i = 0; i < rows; i++)
              SizedBox(height: rowHeight, child: _row(i)),
          ],
        ),
      ),
    );
  }

  Widget _row(int index) => Row(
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
                style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 13),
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
    final rect = _boundsFor(i, _phase);
    final image = _zeroCopy ? _backing : _source;
    final child = _foreground(i);
    return Positioned.fromRect(
      rect: rect,
      child: !_effect || _baseline || image == null
          ? child
          : _gpu
          ? DropletGpuFrame(
              image: _gpuFrames[i].image,
              tile: _gpuFrames[i].tile,
              shape: _shape,
              child: child,
            )
          : _widget
          ? DropletGpuSurface(
              key: _widgetKeys[i],
              size: rect.size,
              material: _material,
              quality: _quality,
              shape: _shape,
              source: DropletImageSource(
                image,
                rect: _sourceRegion(image, rect, _phase),
              ),
              onGpuError: (error, stack) => _widgetErrors.add('$error'),
              child: child,
            )
          : DropletSurface(
              renderer: DropletRenderMode.explicit,
              material: _material,
              quality: _quality,
              shape: _shape,
              source: DropletImageSource(
                image,
                rect: _sourceRegion(image, rect, _phase),
              ),
              child: child,
            ),
    );
  }

  @override
  Widget build(BuildContext context) => DropletAdaptiveQuality(
    controller: _qualityController,
    observeFrames: _observeQuality,
    child: Directionality(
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
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_zeroCopy && _backing == null) _backingContent(),
                        if (_zeroCopy && _backing != null)
                          CustomPaint(
                            painter: _ViewportImagePainter(
                              _backing!,
                              _viewportFor(_phase),
                            ),
                          ),
                        if (!_zeroCopy) ...[
                          if (!_direct) _scrollBackground,
                          if (_direct && _source == null) _backingContent(),
                          if (_source != null)
                            RawImage(
                              image: _source,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.none,
                            ),
                        ],
                        for (var i = 0; i < _case.count; i++) _surface(i),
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
    _scroll.dispose();
    _qualityController.dispose();
    _backing?.dispose();
    if (!identical(_source, _backing)) _source?.dispose();
    for (final frame in _gpuFrames) {
      frame.image.dispose();
    }
    _gpuRenderer?.close();
    super.dispose();
  }
}

class _ViewportImagePainter extends CustomPainter {
  _ViewportImagePainter(this.image, this.viewport);

  final ui.Image image;
  final Rect viewport;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      viewport,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.none,
    );
  }

  @override
  bool shouldRepaint(covariant _ViewportImagePainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.viewport != viewport;
}
