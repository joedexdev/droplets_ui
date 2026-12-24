import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_gpu/gpu.dart' as gpu;

const _warmupSeconds = int.fromEnvironment(
  'BENCH_WARMUP_SECONDS',
  defaultValue: 5,
);
const _trialSeconds = int.fromEnvironment(
  'BENCH_TRIAL_SECONDS',
  defaultValue: 30,
);
const _repetitions = int.fromEnvironment('BENCH_REPETITIONS', defaultValue: 3);
const _caseFilter = String.fromEnvironment('BENCH_CASE', defaultValue: '');
const _output = String.fromEnvironment(
  'BENCH_OUTPUT',
  defaultValue: 'windows_benchmark.json',
);
const _runtimeAsset = 'shaders/runtime_optics.frag';
const _gpuAsset = 'shaders/optics.shaderbundle';

enum _Backend { runtime, gpu }

class _Scenario {
  const _Scenario(
    this.name,
    this.logicalWidth,
    this.logicalHeight,
    this.dpr,
    this.lenses,
    this.freshSource,
    this.movingLens,
  );

  final String name;
  final int logicalWidth, logicalHeight, dpr, lenses;
  final bool freshSource, movingLens;

  int get width => logicalWidth * dpr;
  int get height => logicalHeight * dpr;

  double center(int frame, int lens) {
    final base = lenses == 1 ? 0.5 : 0.25 + lens * 0.25;
    return base +
        (movingLens ? 0.055 * math.sin(frame * math.pi / 60 + lens) : 0);
  }

  Map<String, Object> get metadata => {
    'name': name,
    'logicalWidth': logicalWidth,
    'logicalHeight': logicalHeight,
    'sourceDpr': dpr,
    'textureWidth': width,
    'textureHeight': height,
    'lensCount': lenses,
    'freshSource': freshSource,
    'movingLens': movingLens,
    'fullCanvasPassesPerCycle': lenses,
    'logicalLensWidth': logicalWidth * 0.48,
    'logicalLensHeight': logicalHeight * 0.44,
  };
}

const _scenarios = [
  _Scenario('small-retained', 320, 180, 1, 1, false, true),
  _Scenario('medium-retained', 640, 360, 1, 1, false, true),
  _Scenario('medium-scroll', 640, 360, 1, 1, true, true),
  _Scenario('dpr2-scroll-overlap', 320, 180, 2, 3, true, true),
  _Scenario('large-dpr2-overlap', 480, 270, 2, 3, true, true),
];

/// Same procedural scene, physical texture dimensions and phase for both adapters.
/// A retained scenario always captures phase zero; scrolling scenarios repaint.
Future<ui.Image> _capture(_Scenario s, int frame) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..scale(s.dpr.toDouble());
  final w = s.logicalWidth.toDouble();
  final h = s.logicalHeight.toDouble();
  final paint = ui.Paint();
  canvas.drawColor(const ui.Color(0xFF142238), ui.BlendMode.src);
  const colors = [
    ui.Color(0xFFB55A37),
    ui.Color(0xFF168A80),
    ui.Color(0xFF4846A6),
    ui.Color(0xFFF5AA2D),
  ];
  final offset = (frame % 120) * 2.0;
  for (var row = -2; row < h / 36 + 9; row++) {
    final y = row * 36.0 - offset;
    for (var column = 0; column < w / 80 + 1; column++) {
      final x = column * 80.0;
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(x + 2, y + 2, 76, 32),
          const ui.Radius.circular(5),
        ),
        paint..color = colors[(row + column) % colors.length],
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(x + 12, y + 10, 38, 2),
        paint..color = const ui.Color(0xFFF5F3E7),
      );
    }
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(s.width, s.height);
  } finally {
    picture.dispose();
  }
}

abstract class _Renderer {
  Future<ui.Image> draw(ui.Image source, _Scenario s, int frame, int lens);
  void dispose();
}

class _RuntimeRenderer implements _Renderer {
  _RuntimeRenderer(ui.FragmentProgram program, int lenses)
    : _shaders = List.generate(lenses, (_) => program.fragmentShader());

  final List<ui.FragmentShader> _shaders;

  @override
  Future<ui.Image> draw(
    ui.Image source,
    _Scenario s,
    int frame,
    int lens,
  ) async {
    final shader = _shaders[lens]
      ..setFloat(0, s.width.toDouble())
      ..setFloat(1, s.height.toDouble())
      ..setFloat(2, s.center(frame, lens))
      ..setFloat(3, 24.0 * s.dpr)
      ..setFloat(4, 0.7)
      ..setFloat(5, 0)
      ..setImageSampler(0, source);
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, s.width.toDouble(), s.height.toDouble()),
      ui.Paint()..shader = shader,
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(s.width, s.height);
    } finally {
      picture.dispose();
    }
  }

  @override
  void dispose() {
    for (final shader in _shaders) {
      shader.dispose();
    }
  }
}

class _GpuRenderer implements _Renderer {
  _GpuRenderer(gpu.ShaderLibrary library)
    : _fragment = library['OpticsFragment']!,
      _vertex = library['OpticsVertex']! {
    _pipeline = _context.createRenderPipeline(_vertex, _fragment);
    _vertexBuffer = _context.createDeviceBufferWithCopy(
      ByteData.sublistView(_vertices),
    );
  }

  final _context = gpu.gpuContext;
  final gpu.Shader _vertex, _fragment;
  late final gpu.RenderPipeline _pipeline;
  late final gpu.DeviceBuffer _vertexBuffer;
  static final _vertices = Float32List.fromList([
    -1,
    1,
    0,
    0,
    -1,
    -1,
    0,
    1,
    1,
    1,
    1,
    0,
    1,
    1,
    1,
    0,
    -1,
    -1,
    0,
    1,
    1,
    -1,
    1,
    1,
  ]);

  @override
  Future<ui.Image> draw(
    ui.Image source,
    _Scenario s,
    int frame,
    int lens,
  ) async {
    final input = gpu.Texture.fromImage(_context, source);
    // Fresh outputs are required because the previous image can still be in
    // use by Flutter's compositor. No unsafe render-target overwrite.
    final target = _context.createTexture(
      gpu.StorageMode.devicePrivate,
      s.width,
      s.height,
    );
    final params = Float32List.fromList([
      s.width.toDouble(),
      s.height.toDouble(),
      s.center(frame, lens),
      24.0 * s.dpr,
      0.7,
      0,
      0,
      0,
    ]);
    final uniform = _context.createDeviceBufferWithCopy(
      ByteData.sublistView(params),
    );
    final commands = _context.createCommandBuffer();
    final pass = commands.createRenderPass(
      gpu.RenderTarget.singleColor(gpu.ColorAttachment(texture: target)),
    );
    pass
      ..bindPipeline(_pipeline)
      ..bindVertexBuffer(
        gpu.BufferView(
          _vertexBuffer,
          offsetInBytes: 0,
          lengthInBytes: _vertices.lengthInBytes,
        ),
      )
      ..bindUniform(
        _fragment.getUniformSlot('Params'),
        gpu.BufferView(
          uniform,
          offsetInBytes: 0,
          lengthInBytes: params.lengthInBytes,
        ),
      )
      ..bindTexture(
        _fragment.getUniformSlot('uInput'),
        input,
        sampler: gpu.SamplerOptions(
          minFilter: gpu.MinMagFilter.nearest,
          magFilter: gpu.MinMagFilter.nearest,
        ),
      )
      ..draw(6);
    final complete = Completer<bool>();
    commands.submit(completionCallback: complete.complete);
    if (!await complete.future.timeout(const Duration(seconds: 10))) {
      throw StateError('Native optical draw did not complete');
    }
    return target.asImage();
  }

  // Flutter GPU wrappers own native resources via their engine lifetimes.
  @override
  void dispose() {}
}

Future<ui.Image> _render(
  _Renderer renderer,
  ui.Image source,
  _Scenario scenario,
  int frame,
) async {
  var current = source;
  try {
    for (var lens = 0; lens < scenario.lenses; lens++) {
      final next = await renderer.draw(current, scenario, frame, lens);
      if (!identical(current, source)) current.dispose();
      current = next;
    }
    return current;
  } catch (_) {
    if (!identical(current, source)) current.dispose();
    rethrow;
  }
}

Map<String, Object?> _distribution(List<int> values, {double? budgetUs}) {
  if (values.isEmpty) return {'count': 0};
  final sorted = [...values]..sort();
  int pct(double p) => sorted[(sorted.length * p).ceil() - 1];
  return {
    'count': sorted.length,
    'mean': sorted.reduce((a, b) => a + b) / sorted.length,
    'p50': pct(0.5),
    'p90': pct(0.9),
    'p95': pct(0.95),
    'p99': pct(0.99),
    'max': sorted.last,
    if (budgetUs != null)
      'overBudget': sorted.where((v) => v > budgetUs).length,
  };
}

/// Kernel and user CPU consumption for the whole Windows process. This is
/// independent of Flutter's wall-clock UI and raster thread timings.
class _ProcessCpu {
  _ProcessCpu() {
    final dll = ffi.DynamicLibrary.open('kernel32.dll');
    _heap = dll.lookupFunction<ffi.IntPtr Function(), int Function()>(
      'GetProcessHeap',
    )();
    _free = dll
        .lookupFunction<
          ffi.Int32 Function(ffi.IntPtr, ffi.Uint32, ffi.Pointer<ffi.Void>),
          int Function(int, int, ffi.Pointer<ffi.Void>)
        >('HeapFree');
    _getTimes = dll
        .lookupFunction<
          ffi.Int32 Function(
            ffi.IntPtr,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
          ),
          int Function(
            int,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
            ffi.Pointer<ffi.Uint64>,
          )
        >('GetProcessTimes');
    _handle = dll.lookupFunction<ffi.IntPtr Function(), int Function()>(
      'GetCurrentProcess',
    )();
    final allocate = dll
        .lookupFunction<
          ffi.Pointer<ffi.Void> Function(ffi.IntPtr, ffi.Uint32, ffi.IntPtr),
          ffi.Pointer<ffi.Void> Function(int, int, int)
        >('HeapAlloc');
    _buffer = allocate(_heap, 0, 32).cast<ffi.Uint64>();
    if (_buffer.address == 0) throw StateError('HeapAlloc failed');
  }

  late final int _handle, _heap;
  late final ffi.Pointer<ffi.Uint64> _buffer;
  late final int Function(int, int, ffi.Pointer<ffi.Void>) _free;
  late final int Function(
    int,
    ffi.Pointer<ffi.Uint64>,
    ffi.Pointer<ffi.Uint64>,
    ffi.Pointer<ffi.Uint64>,
    ffi.Pointer<ffi.Uint64>,
  )
  _getTimes;

  ({int kernel, int user})? sample() {
    if (_getTimes(_handle, _buffer, _buffer + 1, _buffer + 2, _buffer + 3) ==
        0) {
      return null;
    }
    // FILETIME units are 100 ns; convert to microseconds.
    return (kernel: _buffer[2] ~/ 10, user: _buffer[3] ~/ 10);
  }

  void dispose() => _free(_heap, 0, _buffer.cast<ffi.Void>());
}

Future<Map<String, Object>> _preflight(
  _Renderer runtime,
  _Renderer native,
  _Scenario s,
  int frame,
) async {
  final source = await _capture(s, s.freshSource ? frame : 0);
  ui.Image? a, b;
  try {
    a = await _render(runtime, source, s, frame);
    b = await _render(native, source, s, frame);
    final base = (await source.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final ra = (await a.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final rb = (await b.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final hist = List<int>.filled(256, 0);
    var sum = 0, count = 0, changed = 0;
    for (var i = 0; i < ra.lengthInBytes; i += 4) {
      // Restrict error to pixels where either output changed from the input,
      // so the unaffected background cannot hide optical disagreement.
      var differs = false;
      for (var c = 0; c < 3; c++) {
        if (ra.getUint8(i + c) != base.getUint8(i + c) ||
            rb.getUint8(i + c) != base.getUint8(i + c)) {
          differs = true;
        }
      }
      if (!differs) continue;
      changed++;
      for (var c = 0; c < 3; c++) {
        final error = (ra.getUint8(i + c) - rb.getUint8(i + c)).abs();
        hist[error]++;
        sum += error;
        count++;
      }
    }
    var p95 = 0, seen = 0;
    for (; p95 < hist.length; p95++) {
      seen += hist[p95];
      if (seen >= count * 0.95) break;
    }
    final mae = count == 0 ? double.infinity : sum / count;
    return {
      'frame': frame,
      'changedPixels': changed,
      'mae': count == 0 ? -1.0 : mae,
      'p95': p95,
      'passed': changed > 0 && mae <= 3 && p95 <= 10,
    };
  } finally {
    a?.dispose();
    b?.dispose();
    source.dispose();
  }
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _BenchmarkApp());
}

class _BenchmarkApp extends StatefulWidget {
  const _BenchmarkApp();
  @override
  State<_BenchmarkApp> createState() => _BenchmarkAppState();
}

class _BenchmarkAppState extends State<_BenchmarkApp> {
  ui.Image? _displayed;
  _Scenario? _scenario;
  late ui.FragmentProgram _program;
  late gpu.ShaderLibrary _library;
  _ProcessCpu? _processCpu;

  final _report = <String, Object?>{
    'schema': 1,
    'mode': kProfileMode ? 'profile' : (kReleaseMode ? 'release' : 'debug'),
    'startedUtc': DateTime.now().toUtc().toIso8601String(),
    'os': Platform.operatingSystemVersion,
    'dart': Platform.version,
    'processors': Platform.numberOfProcessors,
    'warmupSeconds': _warmupSeconds,
    'trialSeconds': _trialSeconds,
    'repetitions': _repetitions,
    'timingSemantics': {
      'captureUs':
          'picture recording and toImage future, zero for retained source',
      'renderUs': 'all optical passes; GPU submit completion + asImage, runtime picture.toImage future; different fence semantics',
      'compositionUiUs': 'setState to endOfFrame; UI scheduling/recording, not display presentation',
      'cycleUs':
          'serialized capture + render + widget composition UI wall time',
      'frameTiming': 'Flutter engine build/raster/total timings, not hardware GPU time; phase callback window, not one-to-one with cycles',
      'overBudget': 'duration exceeds reported display refresh interval; not actual dropped frames',
      'rssBytes': 'whole-process resident bytes, not dedicated GPU VRAM',
      'processCpu': 'GetProcessTimes user/kernel CPU time delta for whole process; not exclusive renderer thread cost',
      'estimatedSkippedRefreshIntervals': 'diagnostic from consecutive engine vsync timestamps and nominal display rate; not observed dropped/presented frames',
    },
    'scenarios': <Object>[],
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_run()));
  }

  _Renderer _renderer(_Backend b, _Scenario s) => b == _Backend.runtime
      ? _RuntimeRenderer(_program, s.lenses)
      : _GpuRenderer(_library);

  Future<void> _write() async {
    final file = File(_output);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(_report), flush: true);
  }

  Future<void> _run() async {
    try {
      if (!kProfileMode || !Platform.isWindows) {
        throw StateError('Use Windows profile mode with --enable-flutter-gpu');
      }
      if (_trialSeconds < 1 || _warmupSeconds < 0 || _repetitions < 1) {
        throw ArgumentError('Invalid benchmark durations/repetitions');
      }
      try {
        _processCpu = _ProcessCpu();
      } catch (error) {
        _report['processCpuUnavailable'] = '$error';
      }
      final view = View.of(context);
      final refresh = view.display.refreshRate;
      _report['display'] = {
        'actualDpr': view.devicePixelRatio,
        'physicalWidth': view.physicalSize.width,
        'physicalHeight': view.physicalSize.height,
        'refreshHz': refresh.isFinite && refresh > 0 ? refresh : null,
      };
      final budget = refresh.isFinite && refresh > 0 ? 1000000 / refresh : null;
      final watch = Stopwatch()..start();
      _program = await ui.FragmentProgram.fromAsset(_runtimeAsset);
      final runtimeLoad = watch.elapsedMicroseconds;
      watch.reset();
      _library = (await gpu.ShaderLibrary.fromAsset(_gpuAsset))!;
      _report['firstAssetLoadUs'] = {
        'runtime': runtimeLoad,
        'gpu': watch.elapsedMicroseconds,
      };
      final selected = _scenarios
          .where((s) => _caseFilter.isEmpty || s.name == _caseFilter)
          .toList();
      if (selected.isEmpty) {
        throw ArgumentError('Unknown BENCH_CASE: $_caseFilter');
      }

      for (final (index, s) in selected.indexed) {
        final trials = <Object>[];
        final entry = <String, Object>{...s.metadata, 'trials': trials};
        (_report['scenarios']! as List<Object>).add(entry);

        // Cold first-use samples precede pixel preflight and warmup. Assets
        // have already been loaded; subsequent scenarios share engine caches.
        final cold = <String, Object>{};
        final initialOrder = index.isEven
            ? _Backend.values
            : _Backend.values.reversed;
        for (final backend in initialOrder) {
          final setup = Stopwatch()..start();
          final renderer = _renderer(backend, s);
          final setupUs = setup.elapsedMicroseconds;
          try {
            final sample = await _cycle(renderer, s, 0, null);
            cold[backend.name] = {'adapterSetupUs': setupUs, ...sample};
          } finally {
            renderer.dispose();
          }
          await _clearDisplay();
        }
        entry['coldFirstFrame'] = cold;

        final runtime = _renderer(_Backend.runtime, s);
        final native = _renderer(_Backend.gpu, s);
        final parity = <Map<String, Object>>[];
        try {
          for (final phase in [0, 30]) {
            parity.add(await _preflight(runtime, native, s, phase));
          }
        } finally {
          runtime.dispose();
          native.dispose();
        }
        entry['preflight'] = parity;
        await _write();
        if (parity.any((p) => p['passed'] != true)) {
          throw StateError('Matched output preflight failed for ${s.name}');
        }

        for (var repetition = 0; repetition < _repetitions; repetition++) {
          final order = (repetition + index).isEven
              ? _Backend.values
              : _Backend.values.reversed;
          for (final backend in order) {
            final trial = await _trial(backend, s, repetition, budget);
            trials.add(trial);
            await _write();
            debugPrint(
              'BENCH ${s.name} ${backend.name} #$repetition: ${trial['summary']}',
            );
          }
        }
      }
      _report['completedUtc'] = DateTime.now().toUtc().toIso8601String();
      await _write();
      debugPrint('BENCH_DONE ${File(_output).absolute.path}');
      _processCpu?.dispose();
      exit(0);
    } catch (error, stack) {
      _report['failure'] = '$error';
      _report['stack'] = '$stack';
      await _write();
      debugPrint('BENCH_FAILED $error');
      _processCpu?.dispose();
      exit(1);
    }
  }

  Future<void> _clearDisplay() async {
    final old = _displayed;
    setState(() => _displayed = null);
    await WidgetsBinding.instance.endOfFrame;
    old?.dispose();
  }

  Future<Map<String, int>> _cycle(
    _Renderer renderer,
    _Scenario s,
    int frame,
    ui.Image? retained,
  ) async {
    final timer = Stopwatch()..start();
    final source = retained ?? await _capture(s, s.freshSource ? frame : 0);
    final captureUs = retained != null ? 0 : timer.elapsedMicroseconds;
    ui.Image? image;
    try {
      final renderStart = timer.elapsedMicroseconds;
      image = await _render(renderer, source, s, frame);
      final renderUs = timer.elapsedMicroseconds - renderStart;
      final old = _displayed;
      final composeStart = timer.elapsedMicroseconds;
      setState(() {
        _scenario = s;
        _displayed = image;
      });
      await WidgetsBinding.instance.endOfFrame;
      final cycleUs = timer.elapsedMicroseconds;
      old?.dispose();
      return {
        'frame': frame,
        'captureUs': captureUs,
        'renderUs': renderUs,
        'compositionUiUs': cycleUs - composeStart,
        'cycleUs': cycleUs,
      };
    } finally {
      if (retained == null) source.dispose();
      if (!identical(_displayed, image)) image?.dispose();
    }
  }

  Future<Map<String, Object?>> _trial(
    _Backend backend,
    _Scenario s,
    int repetition,
    double? budgetUs,
  ) async {
    final setup = Stopwatch()..start();
    final renderer = _renderer(backend, s);
    final setupUs = setup.elapsedMicroseconds;
    setup.reset();
    final retained = s.freshSource ? null : await _capture(s, 0);
    final retainedCaptureUs = retained == null ? 0 : setup.elapsedMicroseconds;
    final frames = <Map<String, int>>[];
    final timings = <Map<String, int>>[];
    final rss = <Map<String, int>>[];

    void receive(List<ui.FrameTiming> batch) {
      for (final timing in batch) {
        timings.add({
          'vsyncStartUs': timing.timestampInMicroseconds(
            ui.FramePhase.vsyncStart,
          ),
          'buildUs': timing.buildDuration.inMicroseconds,
          'rasterUs': timing.rasterDuration.inMicroseconds,
          'vsyncOverheadUs': timing.vsyncOverhead.inMicroseconds,
          'totalUs': timing.totalSpan.inMicroseconds,
        });
      }
    }

    try {
      var phase = Stopwatch()..start();
      var frame = 0;
      while (phase.elapsed < const Duration(seconds: _warmupSeconds)) {
        await _cycle(renderer, s, frame++, retained);
      }
      // Flutter profile timings are delivered in batches. No animation or
      // benchmark frames are scheduled during this drain period.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      SchedulerBinding.instance.addTimingsCallback(receive);
      var elapsedUs = 0;
      ({int kernel, int user})? cpuStart, cpuEnd;
      try {
        cpuStart = _processCpu?.sample();
        phase = Stopwatch()..start();
        frame = 0;
        rss.add({'frame': frame, 'bytes': ProcessInfo.currentRss});
        while (phase.elapsed < const Duration(seconds: _trialSeconds)) {
          frames.add(await _cycle(renderer, s, frame++, retained));
          if (frame % 30 == 0) {
            rss.add({'frame': frame, 'bytes': ProcessInfo.currentRss});
          }
        }
        elapsedUs = phase.elapsedMicroseconds;
        cpuEnd = _processCpu?.sample();
        rss.add({'frame': frame, 'bytes': ProcessInfo.currentRss});
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      } finally {
        SchedulerBinding.instance.removeTimingsCallback(receive);
      }
      final vsyncs = timings.map((f) => f['vsyncStartUs']!).toSet().toList()
        ..sort();
      final vsyncGaps = [
        for (var i = 1; i < vsyncs.length; i++) vsyncs[i] - vsyncs[i - 1],
      ];
      final cpuKernel = cpuStart == null || cpuEnd == null
          ? null
          : cpuEnd.kernel - cpuStart.kernel;
      final cpuUser = cpuStart == null || cpuEnd == null
          ? null
          : cpuEnd.user - cpuStart.user;
      final summary = <String, Object?>{
        for (final key in [
          'captureUs',
          'renderUs',
          'compositionUiUs',
          'cycleUs',
        ])
          key: _distribution(
            frames.map((f) => f[key]!).toList(),
            budgetUs: budgetUs,
          ),
        for (final key in ['buildUs', 'rasterUs', 'vsyncOverheadUs', 'totalUs'])
          key: _distribution(
            timings.map((f) => f[key]!).toList(),
            budgetUs: budgetUs,
          ),
        'completedCyclesPerSecond': frames.length * 1000000 / elapsedUs,
        'rssBytes': _distribution(rss.map((r) => r['bytes']!).toList()),
        'engineTimingSamples': timings.length,
        'engineTimingSamplesDifferFromCycles': timings.length != frames.length,
        'vsyncGapUs': _distribution(vsyncGaps),
        'estimatedSkippedRefreshIntervals':
            budgetUs == null || vsyncGaps.isEmpty
            ? null
            : vsyncGaps.fold<int>(
                0,
                (sum, gap) => sum + math.max(0, (gap / budgetUs).round() - 1),
              ),
        'processCpuKernelUs': cpuKernel,
        'processCpuUserUs': cpuUser,
        'processCpuCoreEquivalent': cpuKernel == null || cpuUser == null
            ? null
            : (cpuKernel + cpuUser) / elapsedUs,
      };
      return {
        'backend': backend.name,
        'repetition': repetition,
        'adapterSetupUs': setupUs,
        'retainedCaptureUs': retainedCaptureUs,
        'elapsedUs': elapsedUs,
        'frameBudgetUs': budgetUs,
        'summary': summary,
        'cycles': frames,
        'frameTimings': timings,
        'rssSamples': rss,
      };
    } finally {
      await _clearDisplay();
      retained?.dispose();
      renderer.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xFF142238),
      child: Center(
        child: RawImage(
          image: _displayed,
          width: _scenario?.logicalWidth.toDouble(),
          height: _scenario?.logicalHeight.toDouble(),
          fit: BoxFit.fill,
          filterQuality: FilterQuality.none,
        ),
      ),
    ),
  );
}
