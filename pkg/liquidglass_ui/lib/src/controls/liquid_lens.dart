import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_source.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_accessible_motion.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';

/// Optional programmatic controller for [LiquidLens]. Allows imperative
/// updates to lens bounds, interaction state, and brief landing glow without
/// rebuilding unrelated subtrees.
class LiquidLensController extends ChangeNotifier {
  LiquidLensController({
    this._target,
    this._pressed = false,
    this._dragging = false,
    this._hovered = false,
    this._lightPosition,
  });

  Rect? _target;
  bool _pressed, _dragging, _hovered;
  Offset? _lightPosition;
  int _glowEpoch = 0;
  double _glowIntensity = 0;

  Rect? get target => _target;
  bool get pressed => _pressed;
  bool get dragging => _dragging;
  bool get hovered => _hovered;
  Offset? get lightPosition => _lightPosition;
  int get _pulseEpoch => _glowEpoch;
  double get _pulseIntensity => _glowIntensity;

  set target(Rect? value) {
    if (_target == value) return;
    _target = value;
    notifyListeners();
  }

  set pressed(bool value) {
    if (_pressed == value) return;
    _pressed = value;
    notifyListeners();
  }

  set dragging(bool value) {
    if (_dragging == value) return;
    _dragging = value;
    notifyListeners();
  }

  set hovered(bool value) {
    if (_hovered == value) return;
    _hovered = value;
    notifyListeners();
  }

  set lightPosition(Offset? value) {
    if (_lightPosition == value) return;
    _lightPosition = value;
    notifyListeners();
  }

  /// Atomically updates target geometry and optional interaction state.
  void moveTo(
    Rect? target, {
    bool? pressed,
    bool? dragging,
    bool? hovered,
    Offset? lightPosition,
  }) {
    var changed = false;
    if (_target != target) {
      _target = target;
      changed = true;
    }
    if (pressed != null && _pressed != pressed) {
      _pressed = pressed;
      changed = true;
    }
    if (dragging != null && _dragging != dragging) {
      _dragging = dragging;
      changed = true;
    }
    if (hovered != null && _hovered != hovered) {
      _hovered = hovered;
      changed = true;
    }
    if (lightPosition != null && _lightPosition != lightPosition) {
      _lightPosition = lightPosition;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Triggers a brief landing glow flash (upstream `GLOW_BRIEF` timing).
  void pulseGlow({double intensity = 1.6}) {
    assert(intensity.isFinite && intensity >= 0 && intensity <= 12);
    _glowIntensity = intensity;
    _glowEpoch++;
    notifyListeners();
  }
}

/// A passive, spring-driven optical lens in the local coordinate system of
/// [child]. The child establishes layout and is painted once, above the lens.
/// [target] is a rectangle in logical pixels; null hides the lens.
///
/// Geometry, not a scaled screenshot, is sent to LiquidSurface. The surface
/// inherits a compatible LiquidScene automatically, or chooses its normal
/// standalone backend. Foreground widgets remain crisp: this does not refract
/// arbitrary labels or implement the upstream selected-text clipping effect.
class LiquidLens extends StatefulWidget {
  /// Whether the nearest lens is traveling between options or held open.
  /// Use below [child] to adjust foreground contrast. Dependents rebuild
  /// at phase changes, independently of the spring's per-frame updates.
  /// Returns false outside a lens and when decorative motion is disabled.
  static bool isTravelingOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_LensTravel>()
          ?.notifier
          ?.value ??
      false;

  const LiquidLens({
    super.key,
    required this.target,
    required this.child,
    this.cornerRadius,
    this.material,
    this.restingColor,
    this.motion,
    this.pressed = false,
    this.dragging = false,
    this.hovered = false,
    this.snap = false,
    this.swellOnTravel = true,
    this.pressScale = const Size(1.12, 1.35),
    this.hoverExpansion = 0,
    this.lightPosition,
    this.renderer = LiquidRenderMode.auto,
    this.quality,
    this.controller,
  }) : assert(cornerRadius == null || cornerRadius >= 0),
       assert(hoverExpansion >= 0);

  /// Creates a [LiquidLens] driven imperatively by a [LiquidLensController]
  /// without needing to pass [target] directly.
  const LiquidLens.controlled({
    super.key,
    required LiquidLensController this.controller,
    required this.child,
    this.cornerRadius,
    this.material,
    this.restingColor,
    this.motion,
    this.snap = false,
    this.swellOnTravel = true,
    this.pressScale = const Size(1.12, 1.35),
    this.hoverExpansion = 0,
    this.renderer = LiquidRenderMode.auto,
    this.quality,
  }) : target = null,
       pressed = false,
       dragging = false,
       hovered = false,
       lightPosition = null,
       assert(cornerRadius == null || cornerRadius >= 0),
       assert(hoverExpansion >= 0);

  final Rect? target;
  final LiquidLensController? controller;
  final Widget child;

  /// Null uses a capsule, otherwise a spring-interpolated circular radius.
  final double? cornerRadius;
  final LiquidMaterial? material;

  /// Optional flat resting highlight. When moving the optical material is used.
  final Color? restingColor;
  final LiquidMotion? motion;
  final bool pressed, dragging, hovered, snap, swellOnTravel;
  final Size pressScale;

  /// Extra hover width/height as a fraction of the target height.
  final double hoverExpansion;

  /// Optional pointer position in the same local coordinates as [target].
  final Offset? lightPosition;
  final LiquidRenderMode renderer;
  final LiquidQuality? quality;

  @override
  State<LiquidLens> createState() => _LiquidLensState();
}

class _LensTravel extends InheritedNotifier<ValueNotifier<bool>> {
  const _LensTravel({required super.notifier, required super.child});
}

class _LiquidLensState extends State<LiquidLens>
    with SingleTickerProviderStateMixin {
  final _traveling = ValueNotifier(false);
  final _x = LiquidSpringState(0);
  final _y = LiquidSpringState(0);
  final _w = LiquidSpringState(0);
  final _h = LiquidSpringState(0);
  final _radius = LiquidSpringState(0);
  final _open = LiquidSpringState(0);
  final _hover = LiquidSpringState(0);
  final _frame = ValueNotifier<int>(0);
  double _briefGlow = 0;
  int _lastPulseEpoch = 0;
  Rect? _lastEffectiveTarget;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  LiquidMotion _motion = LiquidMotion.elastic;
  bool _reduced = false;

  bool get _pressed => widget.controller?.pressed ?? widget.pressed;
  bool get _dragging => widget.controller?.dragging ?? widget.dragging;
  bool get _hovered => widget.controller?.hovered ?? widget.hovered;
  Offset? get _lightPosition =>
      widget.controller?.lightPosition ?? widget.lightPosition;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    widget.controller?.addListener(_controllerChanged);
    _lastPulseEpoch = widget.controller?._pulseEpoch ?? 0;
    _snapGeometry();
  }

  void _controllerChanged() {
    if (!mounted) return;
    final ctrl = widget.controller;
    if (ctrl != null && ctrl._pulseEpoch != _lastPulseEpoch) {
      _lastPulseEpoch = ctrl._pulseEpoch;
      if (!_reduced && _motion.enabled) {
        _briefGlow = math.max(_briefGlow, ctrl._pulseIntensity);
      }
    }
    if (_lastEffectiveTarget == null && _target != null) {
      _snapGeometry();
    }
    _sync();
    _frame.value++;
  }

  Rect? get _target {
    final rect = widget.controller?.target ?? widget.target;
    if (rect == null) return null;
    if (!rect.isFinite || rect.isEmpty) {
      throw ArgumentError.value(
        rect,
        'target',
        'Expected a finite nonempty rect',
      );
    }
    return rect;
  }

  double _targetRadius(Rect rect) => math.min(
    widget.cornerRadius ?? rect.shortestSide / 2,
    rect.shortestSide / 2,
  );

  void _snapGeometry() {
    final target = _target;
    _lastEffectiveTarget = target;
    if (target != null) {
      _x.snap(target.center.dx);
      _y.snap(target.center.dy);
      _w.snap(target.width);
      _h.snap(target.height);
      _radius.snap(_targetRadius(target));
    }
    _open.snap(0);
    _traveling.value = false;
    _hover.snap(0);
    _briefGlow = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(LiquidLens oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_controllerChanged);
      widget.controller?.addListener(_controllerChanged);
      _lastPulseEpoch = widget.controller?._pulseEpoch ?? 0;
    }
    if (_lastEffectiveTarget == null && _target != null) _snapGeometry();
    _sync();
  }

  void _sync() {
    if (!widget.pressScale.isFinite ||
        widget.pressScale.width < 1 ||
        widget.pressScale.height < 1) {
      throw ArgumentError.value(widget.pressScale, 'pressScale');
    }
    _motion = widget.motion ?? LiquidTheme.of(context).motion;
    _reduced = liquidSystemReducedMotion(context);
    final target = _target;
    _lastEffectiveTarget = target;
    if (target == null || widget.snap || _reduced || !_motion.enabled) {
      _ticker.stop();
      _snapGeometry();
      return;
    }
    _traveling.value = _isOpen(target);
    final changed =
        _x.x != target.center.dx ||
        _y.x != target.center.dy ||
        _w.x != target.width ||
        _h.x != target.height ||
        _radius.x != _targetRadius(target) ||
        _open.x != (_pressed || _dragging ? 1 : 0) ||
        _hover.x != (_hovered ? 1 : 0) ||
        _briefGlow > 0.002;
    if (changed && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  bool _isOpen(Rect target) =>
      _pressed ||
      _dragging ||
      (widget.swellOnTravel &&
          (Offset(_x.x, _y.x) - target.center).distance > target.width * .06);

  void _tick(Duration elapsed) {
    final target = _target;
    if (target == null) {
      _ticker.stop();
      return;
    }
    final dt = ((elapsed - _last).inMicroseconds / 1000000).clamp(0.0, 0.05);
    _last = elapsed;
    final spec = _dragging ? LiquidSpringSpec.drag : LiquidSpringSpec.slide;
    final a = _x.step(target.center.dx, spec, dt);
    final b = _y.step(target.center.dy, spec, dt);
    final c = _w.step(target.width, spec, dt);
    final d = _h.step(target.height, spec, dt);
    final e = _radius.step(_targetRadius(target), spec, dt);
    _traveling.value = _isOpen(target);
    final f = _open.step(
      _traveling.value ? 1 : 0,
      _motion.press,
      dt,
      absoluteVelocityThreshold: true,
    );
    final g = _hover.step(
      _hovered ? 1 : 0,
      _motion.hoverX,
      dt,
      absoluteVelocityThreshold: true,
    );
    var h = false;
    if (_briefGlow > 0.002) {
      _briefGlow *= math.exp(-dt * 6.5);
      h = true;
    } else if (_briefGlow != 0) {
      _briefGlow = 0;
    }
    if (!(a || b || c || d || e || f || g || h)) _ticker.stop();
    _frame.value++;
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_controllerChanged);
    _ticker.dispose();
    _traveling.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = LiquidTheme.of(context);
    final material = widget.material ?? theme.material;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _frame,
                builder: (context, _) {
                  final target = _target;
                  if (target == null) return const SizedBox.shrink();
                  final amount = _open.x.clamp(0.0, 1.15);
                  final hover =
                      _hover.x.clamp(0.0, 1.15) * widget.hoverExpansion;
                  final width = math.max(
                    0.01,
                    _w.x * (1 + (widget.pressScale.width - 1) * amount) +
                        _h.x * hover,
                  );
                  final height = math.max(
                    0.01,
                    _h.x * (1 + (widget.pressScale.height - 1) * amount) +
                        _h.x * hover,
                  );
                  final rect = Rect.fromCenter(
                    center: Offset(_x.x, _y.x),
                    width: width,
                    height: height,
                  );
                  final resting = widget.restingColor;
                  final moving =
                      !_reduced &&
                      _motion.enabled &&
                      !widget.snap &&
                      (amount > 0 ||
                          _briefGlow > 0.002 ||
                          _pressed ||
                          _dragging ||
                          (_ticker.isActive &&
                              (_x.x != target.center.dx ||
                                  _y.x != target.center.dy ||
                                  _w.x != target.width ||
                                  _h.x != target.height)));
                  final optics = material.optics;
                  final supportsLight =
                      !material.isSolid &&
                      optics.bendMode == LiquidBendMode.edge &&
                      optics.reflection == 0;
                  final lightPos = _lightPosition;
                  final relativeLight = (lightPos ?? rect.center) - rect.center;
                  final glowStrength =
                      (amount.clamp(0.0, 1.0) * 0.45 + _briefGlow).clamp(
                        0.0,
                        12.0,
                      );
                  final opticalMaterial =
                      supportsLight && optics.pressLight == null
                      ? material.copyWith(
                          optics: optics.copyWith(
                            pressLight: LiquidPressLight(
                              direction: relativeLight,
                              directionalMix: lightPos == null
                                  ? 0
                                  : amount.clamp(0.0, 1.0) * 0.35,
                              glow: LiquidLightSpot(
                                center: relativeLight,
                                radius: math.max(1.0, height * 1.65),
                                amount: glowStrength,
                              ),
                            ),
                          ),
                        )
                      : material;
                  final effective = resting == null || moving
                      ? opticalMaterial
                      : LiquidMaterial.solid(resting);
                  final shape = widget.cornerRadius == null
                      ? const StadiumBorder()
                      : RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            (_radius.x *
                                    (1 +
                                        (widget.pressScale.height - 1) *
                                            amount))
                                .clamp(0.0, rect.shortestSide / 2),
                          ),
                        );
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fromRect(
                        rect: rect,
                        child: LiquidSurface(
                          material: effective,
                          shape: shape,
                          renderer: widget.renderer,
                          quality: widget.quality,
                          // Restore the highlight as the lens closes. Waiting
                          // for the geometry ticker to settle causes a flash
                          // and leaves dark text on clear glass after landing.
                          child:
                              moving &&
                                  resting != null &&
                                  amount < 1 &&
                                  widget.swellOnTravel &&
                                  _briefGlow == 0
                              ? ColoredBox(
                                  color: resting.withValues(
                                    alpha: resting.a * (1 - amount),
                                  ),
                                )
                              : const SizedBox.expand(),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        _LensTravel(notifier: _traveling, child: widget.child),
      ],
    );
  }
}
