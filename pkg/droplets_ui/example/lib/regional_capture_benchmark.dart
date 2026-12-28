// Profile-mode benchmark comparing full-source DropletScene capture against
// 16-px aligned tight and bucketed (32/64 px) regional capture across
// localized animated and static-moving workloads.
//
// Desktop:
//   flutter run --profile -d macos -t lib/regional_capture_benchmark.dart
// Physical Android:
//   flutter build apk --profile --target-platform android-arm64 \
//     -t lib/regional_capture_benchmark.dart --dart-define=LIQUID_PHONE_TRIAL=true
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';
// Internal config used before deciding on public API promotion.
// ignore: implementation_imports
import 'package:droplets_ui/src/foundation/droplet_scene.dart';

const _phone = bool.fromEnvironment('LIQUID_PHONE_TRIAL');
const _onlyCase = String.fromEnvironment('LIQUID_REGIONAL_CASE');
const _width = _phone ? 360.0 : 768.0;
const _height = _phone ? 640.0 : 544.0;

enum _Case { localizedAnimated, localizedMovingAnimated, localizedStaticMoving }

enum _Mode { full, regionalTight, regionalBucket32, regionalBucket64 }

const _frost = DropletMaterial(
  tint: Color(0x28FFFFFF),
  blurSigma: 6,
  optics: DropletOptics(
    refraction: 1.0,
    dispersion: 0.35,
    frostEdge: 1.0,
    frostMix: 1.0,
  ),
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kProfileMode) throw StateError('Run in profile mode');
  await DropletSurface.precache(_frost, explicitSource: true);
  runApp(
    const Directionality(textDirection: TextDirection.ltr, child: _Bench()),
  );
}

class _Bench extends StatefulWidget {
  const _Bench();

  @override
  State<_Bench> createState() => _BenchState();
}

class _BenchState extends State<_Bench> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  );
  DropletSceneController _scene = DropletSceneController();
  final _frames = <ui.FrameTiming>[];
  _Case _case = _Case.localizedAnimated;
  _Mode _mode = _Mode.full;

  bool _measuring = false;
  int _fullPixels = 0;
  int _lastSeenCaptures = 0;
  int _measuredCaptureCount = 0;
  int _measuredCaptureUsSum = 0;
  int _measuredCapturePixelSum = 0;
  int _measuredFullCaptureCount = 0;

  @override
  void initState() {
    super.initState();
    _clock.addListener(_onTick);
    SchedulerBinding.instance.addTimingsCallback(_frames.addAll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  void _recordNewCaptures() {
    final count = _scene.captureCount;
    if (_measuring && count > _lastSeenCaptures) {
      final delta = count - _lastSeenCaptures;
      final capSize = _scene.capturePixelSize;
      final capPixels = capSize == null
          ? 0
          : capSize.width.toInt() * capSize.height.toInt();
      _measuredCaptureCount += delta;
      _measuredCaptureUsSum += _scene.lastCaptureDuration.inMicroseconds;
      _measuredCapturePixelSum += capPixels * delta;
      if (_fullPixels > 0 && capPixels >= _fullPixels) {
        _measuredFullCaptureCount += delta;
      }
    }
    _lastSeenCaptures = count;
  }

  void _onTick() {
    _recordNewCaptures();
    if (_case != _Case.localizedStaticMoving) {
      _scene.invalidate();
    }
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
    for (var i = 0; i < 30 && view.physicalSize.isEmpty; i++) {
      await binding.endOfFrame;
      if (!mounted) return;
    }
    final logicalW = view.physicalSize.width / view.devicePixelRatio;
    final logicalH = view.physicalSize.height / view.devicePixelRatio;
    if (logicalW < _width || logicalH < _height) {
      throw StateError(
        'Viewport ${view.physicalSize} at ${view.devicePixelRatio}x too small '
        'for $_width x $_height',
      );
    }
    final cases = _onlyCase.isEmpty
        ? _Case.values
        : _Case.values.where((c) => c.name == _onlyCase).toList();
    if (cases.isEmpty) {
      throw StateError('Unknown LIQUID_REGIONAL_CASE=$_onlyCase');
    }
    const modes = _Mode.values;
    final fullPixels =
        (_width * view.devicePixelRatio).ceil() *
        (_height * view.devicePixelRatio).ceil();
    _fullPixels = fullPixels;
    final metadata = {
      'platform': defaultTargetPlatform.name,
      'dpr': view.devicePixelRatio,
      'refreshHz': view.display.refreshRate,
      'width': _width,
      'height': _height,
      'fullPixels': fullPixels,
      'rounds': 4,
      'warmupSeconds': 1,
      'measureSeconds': 3,
    };
    debugPrint('REGIONAL_START ${jsonEncode(metadata)}');
    final reports = <Map<String, Object?>>[];
    var interruptions = 0;

    for (final testCase in cases) {
      for (var round = 0; round < 4; round++) {
        for (var i = 0; i < modes.length; i++) {
          final mode = modes[(i + round) % modes.length];
          if (!mounted) return;
          final oldController = _scene;
          final nextController = DropletSceneController();
          setState(() {
            _scene = nextController;
            _case = testCase;
            _mode = mode;
          });
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => oldController.dispose(),
          );
          _measuring = false;
          _clock
            ..value = 0
            ..repeat();
          await Future<void>.delayed(const Duration(seconds: 1));
          await binding.endOfFrame;
          _frames.clear();
          _lastSeenCaptures = _scene.captureCount;
          _measuredCaptureCount = 0;
          _measuredCaptureUsSum = 0;
          _measuredCapturePixelSum = 0;
          _measuredFullCaptureCount = 0;
          _measuring = true;
          final startCaptures = _scene.captureCount;
          final start = binding.currentSystemFrameTimeStamp.inMicroseconds;
          await Future<void>.delayed(const Duration(seconds: 3));
          await binding.endOfFrame;
          final end = binding.currentSystemFrameTimeStamp.inMicroseconds;
          _recordNewCaptures();
          _measuring = false;
          _clock.stop();
          final captures = _scene.captureCount - startCaptures;
          final capSize = _scene.capturePixelSize;
          final capW = capSize?.width.toInt() ?? 0;
          final capH = capSize?.height.toInt() ?? 0;
          final capPixels = capW * capH;
          if (_phone) {
            debugPrint('REGIONAL_IDLE ${testCase.name} ${mode.name} $round');
          }
          await Future<void>.delayed(const Duration(milliseconds: 1200));
          final sample = _frames.where((frame) {
            final t = frame.timestampInMicroseconds(ui.FramePhase.vsyncStart);
            return t >= start && t < end;
          }).toList();
          if (end - start > 3500000) {
            _frames.clear();
            if (++interruptions > 6) {
              throw StateError('Keep benchmark visible during measurement');
            }
            debugPrint(
              'REGIONAL_INTERRUPTED ${testCase.name} ${mode.name} round=$round',
            );
            i--;
            continue;
          }
          if (sample.isEmpty) {
            throw StateError('No Flutter timings for ${testCase.name}/$mode');
          }
          int p95(Duration Function(ui.FrameTiming) get) {
            final sorted = sample.map((f) => get(f).inMicroseconds).toList()
              ..sort();
            return sorted[(sorted.length * 0.95).ceil() - 1];
          }

          int p50(Duration Function(ui.FrameTiming) get) {
            final sorted = sample.map((f) => get(f).inMicroseconds).toList()
              ..sort();
            return sorted[sorted.length ~/ 2];
          }

          final result = <String, Object?>{
            'case': testCase.name,
            'mode': mode.name,
            'round': round,
            'frames': sample.length,
            'elapsedUs': end - start,
            'captures': captures,
            'captureAvgUs': _measuredCaptureCount == 0
                ? 0
                : (_measuredCaptureUsSum / _measuredCaptureCount).round(),
            'captureWidth': capW,
            'captureHeight': capH,
            'capturePixels': capPixels,
            'fullPixels': fullPixels,
            'areaFraction': fullPixels == 0 ? 0.0 : capPixels / fullPixels,
            'avgCapturePixels': _measuredCaptureCount == 0
                ? 0
                : (_measuredCapturePixelSum / _measuredCaptureCount).round(),
            'avgAreaFraction': _measuredCaptureCount == 0 || fullPixels == 0
                ? 0.0
                : (_measuredCapturePixelSum / _measuredCaptureCount) /
                      fullPixels,
            'fullFallbackCaptures': _measuredFullCaptureCount,
            'buildP50Us': p50((f) => f.buildDuration),
            'buildP95Us': p95((f) => f.buildDuration),
            'rasterP50Us': p50((f) => f.rasterDuration),
            'rasterP95Us': p95((f) => f.rasterDuration),
            'totalP95Us': p95((f) => f.totalSpan),
            'overBudget': sample
                .where(
                  (f) =>
                      f.rasterDuration.inMicroseconds *
                              view.display.refreshRate >
                          1000000 ||
                      f.buildDuration.inMicroseconds *
                              view.display.refreshRate >
                          1000000,
                )
                .length,
          };
          reports.add(result);
          debugPrint('REGIONAL_TRIAL ${jsonEncode(result)}');
          _frames.clear();
        }
      }
    }
    debugPrint(
      'REGIONAL_RESULTS ${jsonEncode({...metadata, 'interruptions': interruptions, 'samples': reports})}',
      wrapWidth: null,
    );
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      await ServicesBinding.instance.exitApplication(ui.AppExitType.required);
    }
  }

  @override
  Widget build(BuildContext context) {
    final regionalEnabled = _mode != _Mode.full;
    final bucketPixels = switch (_mode) {
      _Mode.full || _Mode.regionalTight => null,
      _Mode.regionalBucket32 => 32,
      _Mode.regionalBucket64 => 64,
    };
    final bgPhase = _case == _Case.localizedStaticMoving ? null : _clock;
    return Center(
      child: SizedBox(
        width: _width,
        height: _height,
        child: DropletSceneRegionalConfig(
          enabled: regionalEnabled,
          bucketPixels: bucketPixels,
          child: DropletScene(
            key: ValueKey((_case, _mode)),
            controller: _scene,
            buttonCohesion: false,
            background: RepaintBoundary(
              child: CustomPaint(painter: _RichBackground(bgPhase)),
            ),
            child: AnimatedBuilder(
              animation: _clock,
              builder: (context, _) => _overlay(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overlay() {
    if (_case == _Case.localizedAnimated) {
      final barW = _phone ? 304.0 : 360.0;
      const barH = 56.0;
      return Stack(
        children: [
          Positioned(
            left: (_width - barW) / 2,
            bottom: 16,
            width: barW,
            height: barH,
            child: const DropletSurface(
              material: _frost,
              child: Center(
                child: Text(
                  'Home   Explore   Library   Profile',
                  style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 13),
                ),
              ),
            ),
          ),
        ],
      );
    }
    final cardW = _phone ? 128.0 : 160.0;
    final cardH = _phone ? 72.0 : 96.0;
    final t = _clock.value * 2 * math.pi;
    final dx = _case == _Case.localizedStaticMoving
        ? 0.25 * (_width - cardW) * math.sin(t)
        : 0.16 * (_width - cardW) * math.sin(t * 2);
    final dy = _case == _Case.localizedStaticMoving
        ? 0.18 * (_height - cardH) * math.cos(t * 0.5)
        : 0.12 * (_height - cardH) * math.cos(t * 2);
    return Stack(
      children: [
        Positioned(
          left: (_width - cardW) / 2 + dx,
          top: (_height - cardH) / 2 + dy,
          width: cardW,
          height: cardH,
          child: const DropletSurface(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(24)),
            ),
            material: _frost,
            child: Center(
              child: Text(
                'Regional Glass',
                style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 14),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RichBackground extends CustomPainter {
  _RichBackground(this.clock) : super(repaint: clock);
  final Animation<double>? clock;

  @override
  void paint(Canvas canvas, Size size) {
    final t = (clock?.value ?? 0.0) * 2 * math.pi;
    final drift = 24.0 * math.sin(t);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, drift),
          Offset(size.width, size.height - drift),
          const [Color(0xFF0E1D3B), Color(0xFF1E526E), Color(0xFFD88438)],
          const [0.0, 0.55, 1.0],
        ),
    );
    final tile = Paint();
    final cols = _phone ? 2 : 4;
    final rows = _phone ? 7 : 5;
    final gap = 12.0;
    final cellW = (size.width - gap * (cols + 1)) / cols;
    final cellH = (size.height - gap * (rows + 1)) / rows;
    final scrollY = clock == null ? 0.0 : (clock!.value * 84.0) % (cellH + gap);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var r = -1; r <= rows; r++) {
      for (var c = 0; c < cols; c++) {
        final x = gap + c * (cellW + gap);
        final y = gap + r * (cellH + gap) - scrollY;
        final hue = (r * 37 + c * 61 + 40) % 256;
        tile.color = Color.fromARGB(
          230,
          40 + hue ~/ 2,
          90 + (hue * 3) % 140,
          120 + (hue * 5) % 120,
        );
        final rect = Rect.fromLTWH(x, y, cellW, cellH);
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(14)),
          tile,
        );
        tile.color = const Color(0x55FFFFFF);
        canvas.drawCircle(Offset(x + 22, y + 22), 11, tile);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + 42, y + 16, cellW - 56, 10),
            const Radius.circular(5),
          ),
          tile,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RichBackground oldDelegate) => oldDelegate.clock != clock;
}
