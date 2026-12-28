// Run with flutter run --profile -d macos -t lib/portable_scene_benchmark.dart.
// One process rotates all modes. Measure actual engine frames only. The
// captured scene can lag the wallpaper and has different freshness semantics.
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

// The phone fixture fits a 360 logical pixel viewport without cropping the
// rightmost column. The default fixture stays comparable to prior desktop runs.
const _phone = bool.fromEnvironment('LIQUID_PHONE_TRIAL');
const _width = _phone ? 360.0 : 480.0;
const _height = 220.0;

enum _Mode { independent, grouped, captured, painted, paintedLimited }

const _frost = DropletMaterial(tint: Color(0x33ffffff), blurSigma: 6);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kProfileMode) throw StateError('Run in profile mode');
  await DropletSurface.precache(_frost, explicitSource: true);
  if (DropletCapabilities.supportsBackdrop) {
    await DropletSurface.precache(_frost);
  }
  runApp(
    const Directionality(textDirection: TextDirection.ltr, child: _Trial()),
  );
}

class _Trial extends StatefulWidget {
  const _Trial();
  @override
  State<_Trial> createState() => _TrialState();
}

class _TrialState extends State<_Trial> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );
  late final _bands = _Bands(_clock);
  final _scene = DropletSceneController();
  final _frames = <ui.FrameTiming>[];
  _Mode _mode = _Mode.painted;

  @override
  void initState() {
    super.initState();
    _clock.addListener(_invalidate);
    SchedulerBinding.instance.addTimingsCallback(_frames.addAll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  void _invalidate() {
    if (_mode == _Mode.captured) _scene.invalidate();
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_frames.addAll);
    _clock.dispose();
    _scene.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final binding = SchedulerBinding.instance;
    final view = View.of(context);
    final modes = [
      if (DropletCapabilities.supportsBackdrop) ...[
        _Mode.independent,
        _Mode.grouped,
      ],
      _Mode.captured,
      _Mode.painted,
      if (_phone) _Mode.paintedLimited,
    ];
    // Android may deliver the first metrics after the initial empty frame.
    for (var i = 0; i < 30 && view.physicalSize.isEmpty; i++) {
      await binding.endOfFrame;
      if (!mounted) return;
    }
    if (view.physicalSize.width / view.devicePixelRatio < _width ||
        view.physicalSize.height / view.devicePixelRatio < _height) {
      throw StateError(
        'Viewport ${view.physicalSize} at ${view.devicePixelRatio}x too small for $_width x $_height',
      );
    }
    final metadata = {
      'platform': defaultTargetPlatform.name,
      'dpr': view.devicePixelRatio,
      'refreshHz': view.display.refreshRate,
      'width': _width,
      'height': _height,
      'lenses': 8,
      'warmupSeconds': 1,
      'measureSeconds': 3,
    };
    debugPrint('PORTABLE_START ${jsonEncode(metadata)}');
    final reports = <Map<String, Object>>[];
    var interruptions = 0;
    for (var round = 0; round < modes.length; round++) {
      for (var i = 0; i < modes.length; i++) {
        final mode = modes[(i + round) % modes.length];
        if (!mounted) return;
        setState(() => _mode = mode);
        _clock
          ..value = 0
          ..repeat();
        await Future<void>.delayed(const Duration(seconds: 1));
        await binding.endOfFrame;
        final start = binding.currentSystemFrameTimeStamp.inMicroseconds;
        final count = _scene.captureCount;
        await Future<void>.delayed(const Duration(seconds: 3));
        await binding.endOfFrame;
        final end = binding.currentSystemFrameTimeStamp.inMicroseconds;
        _clock.stop();
        final captures = _scene.captureCount - count;
        if (_phone) debugPrint('PORTABLE_IDLE ${mode.name} $round');
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        final sample = _frames.where((frame) {
          final t = frame.timestampInMicroseconds(ui.FramePhase.vsyncStart);
          return t >= start && t < end;
        }).toList();
        // Occluded macOS windows can stop receiving vsync entirely. Retry
        // interrupted windows without rejecting slow individual frames.
        if (end - start > 3500000) {
          _frames.clear();
          if (++interruptions > 3) {
            throw StateError('Keep the benchmark visible throughout the run');
          }
          debugPrint('PORTABLE_INTERRUPTED ${mode.name} round=$round');
          i--;
          continue;
        }
        if (sample.isEmpty) throw StateError('No Flutter timings for $mode');
        int p95(Duration Function(ui.FrameTiming) get) {
          final sorted = sample.map((f) => get(f).inMicroseconds).toList()
            ..sort();
          return sorted[(sorted.length * .95).ceil() - 1];
        }

        final result = {
          'mode': mode.name,
          'round': round,
          'frames': sample.length,
          'elapsedUs': end - start,
          'captures': captures,
          'buildP95Us': p95((f) => f.buildDuration),
          'rasterP95Us': p95((f) => f.rasterDuration),
          'totalP95Us': p95((f) => f.totalSpan),
          'overBudget': sample
              .where(
                (f) =>
                    f.rasterDuration.inMicroseconds * view.display.refreshRate >
                        1000000 ||
                    f.buildDuration.inMicroseconds * view.display.refreshRate >
                        1000000,
              )
              .length,
        };
        reports.add(result);
        debugPrint('PORTABLE_TRIAL ${jsonEncode(result)}');
        _frames.clear();
      }
    }
    debugPrint(
      'PORTABLE_RESULTS ${jsonEncode({...metadata, 'interruptions': interruptions, 'samples': reports})}',
      wrapWidth: null,
    );
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      await ServicesBinding.instance.exitApplication(ui.AppExitType.required);
    }
  }

  static final lenses = Stack(
    children: [
      for (var i = 0; i < 8; i++)
        Positioned(
          left: _phone ? 9 + 90.0 * (i % 4) : 14 + 118.0 * (i % 4),
          top: 22 + 102.0 * (i ~/ 4),
          width: _phone ? 72 : 96,
          height: 72,
          child: const DropletSurface(
            material: _frost,
            child: SizedBox.expand(),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final background = CustomPaint(painter: _bands);
    return Center(
      child: SizedBox(
        width: _width,
        height: _height,
        child: switch (_mode) {
          _Mode.independent || _Mode.grouped => Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(child: background),
              if (_mode == _Mode.grouped)
                DropletGroup.disjoint(child: lenses)
              else
                DropletGroup(child: lenses),
            ],
          ),
          _Mode.captured => DropletScene(
            controller: _scene,
            background: background,
            child: lenses,
          ),
          _Mode.painted || _Mode.paintedLimited => DropletScene.painted(
            pixelRatio: _mode == _Mode.paintedLimited
                ? View.of(context).devicePixelRatio.clamp(0.1, 1.5)
                : null,
            controller: _scene,
            painter: _bands,
            child: lenses,
          ),
        },
      ),
    );
  }
}

class _Bands extends CustomPainter {
  _Bands(this.clock) : super(repaint: clock);
  final Animation<double> clock;
  @override
  void paint(Canvas canvas, Size size) {
    final start = clock.value * 32;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(start, 0),
          Offset(start + 16, 8),
          const [Color(0xff13264c), Color(0xffeaab38)],
          null,
          TileMode.mirror,
        ),
    );
  }

  @override
  bool shouldRepaint(_Bands oldDelegate) => oldDelegate.clock != clock;
}
