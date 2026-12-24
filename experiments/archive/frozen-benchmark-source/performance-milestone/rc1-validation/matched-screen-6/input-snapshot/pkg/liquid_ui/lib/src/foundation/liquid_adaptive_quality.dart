import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../physics/liquid_motion.dart';

/// Scoped quality policy. Only surfaces requesting [LiquidQuality.auto]
/// participate. Explicit quality requests always bypass this policy.
///
/// The controller uses frame build/raster durations, not hardware GPU timing.
/// It can be driven by recorded samples independently of the frame scheduler.
class LiquidQualityController extends ChangeNotifier {
  LiquidQualityController({
    this.frameBudget = const Duration(microseconds: 16667),
    this.windowSize = 30,
    this.downWindows = 2,
    this.upWindows = 4,
    this.minimum = LiquidQuality.balanced,
    LiquidQuality initial = LiquidQuality.high,
  }) : _quality = initial {
    if (frameBudget.inMicroseconds <= 0 ||
        windowSize < 5 ||
        downWindows < 1 ||
        upWindows < 1 ||
        !_tiers.contains(minimum) ||
        !_tiers.contains(initial) ||
        _tiers.indexOf(initial) < _tiers.indexOf(minimum)) {
      throw ArgumentError('Invalid liquid adaptive quality policy');
    }
  }

  static const _tiers = [
    LiquidQuality.efficient,
    LiquidQuality.balanced,
    LiquidQuality.high,
  ];
  final Duration frameBudget;
  final int windowSize, downWindows, upWindows;
  final LiquidQuality minimum;
  LiquidQuality _quality;
  LiquidQuality get quality => _quality;
  final _samples = <int>[];
  int _bad = 0, _good = 0;

  /// Non-overlapping p90 windows and asymmetric thresholds prevent oscillation.
  /// Downgrades require sustained pressure; recovery is intentionally slower.
  void recordFrame(Duration build, Duration raster) {
    if (build.isNegative || raster.isNegative) {
      throw ArgumentError('Negative frame duration');
    }
    _samples.add(math.max(build.inMicroseconds, raster.inMicroseconds));
    if (_samples.length < windowSize) return;
    _samples.sort();
    final p90 = _samples[(windowSize * .9).ceil() - 1];
    _samples.clear();
    final budget = frameBudget.inMicroseconds;
    if (p90 > budget * .95) {
      _bad++;
      _good = 0;
    } else if (p90 < budget * .65) {
      _good++;
      _bad = 0;
    } else {
      _bad = _good = 0;
    }
    final index = _tiers.indexOf(_quality);
    if (_bad >= downWindows) {
      _bad = 0;
      if (index > _tiers.indexOf(minimum)) {
        _quality = _tiers[index - 1];
        notifyListeners();
      }
    } else if (_good >= upWindows) {
      _good = 0;
      if (index < _tiers.length - 1) {
        _quality = _tiers[index + 1];
        notifyListeners();
      }
    }
  }
}

/// Opt-in adaptive rendering scope. The caller owns the controller. Disable
/// observation to supply deterministic timing samples yourself. Unscoped auto
/// retains its previous high-quality behavior.
class LiquidAdaptiveQuality extends StatefulWidget {
  const LiquidAdaptiveQuality({
    super.key,
    required this.controller,
    this.observeFrames = true,
    required this.child,
  });

  final LiquidQualityController controller;
  final bool observeFrames;
  final Widget child;

  static LiquidQuality resolve(BuildContext context, LiquidQuality requested) {
    if (requested != .auto) return requested;
    return context
            .dependOnInheritedWidgetOfExactType<_QualityScope>()
            ?.quality ??
        LiquidQuality.high;
  }

  @override
  State<LiquidAdaptiveQuality> createState() => _LiquidAdaptiveQualityState();
}

class _LiquidAdaptiveQualityState extends State<LiquidAdaptiveQuality> {
  void _frames(List<ui.FrameTiming> timings) {
    for (final timing in timings) {
      widget.controller.recordFrame(
        timing.buildDuration,
        timing.rasterDuration,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.observeFrames) {
      SchedulerBinding.instance.addTimingsCallback(_frames);
    }
  }

  @override
  void didUpdateWidget(LiquidAdaptiveQuality oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.observeFrames != widget.observeFrames) {
      if (widget.observeFrames) {
        SchedulerBinding.instance.addTimingsCallback(_frames);
      } else {
        SchedulerBinding.instance.removeTimingsCallback(_frames);
      }
    }
  }

  @override
  void dispose() {
    if (widget.observeFrames) {
      SchedulerBinding.instance.removeTimingsCallback(_frames);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    child: widget.child,
    builder: (context, child) =>
        _QualityScope(quality: widget.controller.quality, child: child!),
  );
}

class _QualityScope extends InheritedWidget {
  const _QualityScope({required this.quality, required super.child});
  final LiquidQuality quality;
  @override
  bool updateShouldNotify(_QualityScope oldWidget) =>
      quality != oldWidget.quality;
}
