import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';

/// Scoped quality policy. Only surfaces requesting [DropletQuality.auto]
/// participate. Explicit quality requests always bypass this policy.
///
/// The controller uses frame build/raster durations, not hardware GPU timing.
/// It can be driven by recorded samples independently of the frame scheduler.
///
/// When [shedEffectsFirst] is enabled, sustained pressure sheds optional
/// effects in three stages before lowering the quality tier:
/// 1. disables reflection,
/// 2. additionally suppresses press light,
/// 3. additionally reduces frost taps.
/// Effects stay shed across tier changes and are restored only after the
/// highest tier has recovered, avoiding effect flicker. With the default
/// `false`, tiers change directly as before and no effects are shed.
class DropletQualityController extends ChangeNotifier {
  DropletQualityController({
    this._frameBudget = const Duration(microseconds: 16667),
    this.windowSize = 30,
    this.downWindows = 2,
    this.upWindows = 4,
    this.minimum = DropletQuality.balanced,
    this.shedEffectsFirst = false,
    DropletQuality initial = DropletQuality.high,
  }) : _quality = initial {
    if (_frameBudget.inMicroseconds <= 0 ||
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
    DropletQuality.efficient,
    DropletQuality.balanced,
    DropletQuality.high,
  ];
  final int windowSize, downWindows, upWindows;
  final DropletQuality minimum;

  /// Whether optional effects are shed in stages before lowering the tier.
  /// Defaults to `false`, preserving direct tier changes.
  final bool shedEffectsFirst;

  Duration _frameBudget;

  /// Current frame budget. Defaults to one 60 Hz frame and is retargeted by
  /// [updateRefreshRate].
  Duration get frameBudget => _frameBudget;

  DropletQuality _quality;
  DropletQuality get quality => _quality;

  int _effectReduction = 0;

  /// Current shed stage in `0..3`: 1 disables reflection, 2 additionally
  /// suppresses press light, and 3 additionally reduces frost taps. Always
  /// zero unless [shedEffectsFirst] is enabled.
  int get effectReduction => _effectReduction;

  final _samples = <int>[];
  int _bad = 0, _good = 0;

  /// Retargets [frameBudget] to one frame at [hz], rounded to microseconds.
  ///
  /// Tier, effect stage, pending samples and hysteresis counters are retained
  /// so policy state survives display refresh-rate changes. Throws
  /// [ArgumentError] unless [hz] is finite, positive and yields a finite
  /// frame budget.
  void updateRefreshRate(double hz) {
    if (!hz.isFinite || hz <= 0) {
      throw ArgumentError.value(hz, 'hz', 'Invalid refresh rate');
    }
    final micros = Duration.microsecondsPerSecond / hz;
    if (!micros.isFinite) {
      throw ArgumentError.value(hz, 'hz', 'Invalid refresh rate');
    }
    _frameBudget = Duration(microseconds: micros < 1 ? 1 : micros.round());
  }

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
    final budget = _frameBudget.inMicroseconds;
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
      if (shedEffectsFirst && _effectReduction < 3) {
        _effectReduction++;
        notifyListeners();
      } else if (index > _tiers.indexOf(minimum)) {
        _quality = _tiers[index - 1];
        notifyListeners();
      }
    } else if (_good >= upWindows) {
      _good = 0;
      if (index < _tiers.length - 1) {
        _quality = _tiers[index + 1];
        notifyListeners();
      } else if (shedEffectsFirst && _effectReduction > 0) {
        _effectReduction--;
        notifyListeners();
      }
    }
  }
}

/// Opt-in adaptive rendering scope. The caller owns the controller. Disable
/// observation to supply deterministic timing samples yourself. Unscoped auto
/// retains its previous high-quality behavior.
///
/// Auto consumers can read the active optional-effect stage through
/// [effectReduction]. Explicit quality requests bypass both resolution and
/// effect shedding.
class DropletAdaptiveQuality extends StatefulWidget {
  const DropletAdaptiveQuality({
    super.key,
    required this.controller,
    this.observeFrames = true,
    this.followDisplayRefreshRate = false,
    required this.child,
  });

  final DropletQualityController controller;
  final bool observeFrames;

  /// Use the current view's display refresh rate as the controller budget.
  /// Keeps the current tier and hysteresis across display changes. Leave
  /// disabled when supplying an application-specific frame budget.
  final bool followDisplayRefreshRate;
  final Widget child;

  static DropletQuality resolve(
    BuildContext context,
    DropletQuality requested,
  ) {
    if (requested != .auto) return requested;
    return context
            .dependOnInheritedWidgetOfExactType<_QualityScope>()
            ?.quality ??
        DropletQuality.high;
  }

  /// Returns the optional-effect stage for [requested] in `0..3`: 1 disables
  /// reflection, 2 additionally suppresses press light, and 3 additionally
  /// reduces frost taps. Explicit requests and unscoped auto widgets return
  /// zero.
  static int effectReduction(BuildContext context, DropletQuality requested) {
    if (requested != DropletQuality.auto) return 0;
    return context
            .dependOnInheritedWidgetOfExactType<_QualityScope>()
            ?.effectReduction ??
        0;
  }

  @override
  State<DropletAdaptiveQuality> createState() => _DropletAdaptiveQualityState();
}

class _DropletAdaptiveQualityState extends State<DropletAdaptiveQuality>
    with WidgetsBindingObserver {
  ui.FlutterView? _view;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncView();
  }

  void _syncView() {
    _view = widget.followDisplayRefreshRate ? View.maybeOf(context) : null;
    didChangeMetrics();
  }

  @override
  void didChangeMetrics() {
    final hz = _view?.display.refreshRate;
    if (hz != null && hz.isFinite && hz > 0) {
      widget.controller.updateRefreshRate(hz);
    }
  }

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
    if (widget.followDisplayRefreshRate) {
      WidgetsBinding.instance.addObserver(this);
    }
    if (widget.observeFrames) {
      SchedulerBinding.instance.addTimingsCallback(_frames);
    }
  }

  @override
  void didUpdateWidget(DropletAdaptiveQuality oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.followDisplayRefreshRate != widget.followDisplayRefreshRate) {
      if (widget.followDisplayRefreshRate) {
        WidgetsBinding.instance.addObserver(this);
      } else {
        WidgetsBinding.instance.removeObserver(this);
      }
    }
    if (widget.controller != oldWidget.controller ||
        widget.followDisplayRefreshRate != oldWidget.followDisplayRefreshRate) {
      _syncView();
    }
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
    if (widget.followDisplayRefreshRate) {
      WidgetsBinding.instance.removeObserver(this);
    }
    if (widget.observeFrames) {
      SchedulerBinding.instance.removeTimingsCallback(_frames);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    child: widget.child,
    builder: (context, child) => _QualityScope(
      quality: widget.controller.quality,
      effectReduction: widget.controller.effectReduction,
      child: child!,
    ),
  );
}

class _QualityScope extends InheritedWidget {
  const _QualityScope({
    required this.quality,
    required this.effectReduction,
    required super.child,
  });
  final DropletQuality quality;
  final int effectReduction;
  @override
  bool updateShouldNotify(_QualityScope oldWidget) =>
      quality != oldWidget.quality ||
      effectReduction != oldWidget.effectReduction;
}
