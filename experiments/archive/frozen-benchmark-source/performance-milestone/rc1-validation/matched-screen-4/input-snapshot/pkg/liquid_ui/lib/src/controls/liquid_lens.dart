import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_source.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';

/// A passive, spring-driven optical lens in the local coordinate system of
/// [child]. The child establishes layout and is painted once, above the lens.
/// [target] is a rectangle in logical pixels; null hides the lens.
///
/// Geometry, not a scaled screenshot, is sent to LiquidSurface. The surface
/// inherits a compatible LiquidScene automatically, or chooses its normal
/// standalone backend. Foreground widgets remain crisp: this does not refract
/// arbitrary labels or implement the upstream selected-text clipping effect.
class LiquidLens extends StatefulWidget {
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
  }) : assert(cornerRadius == null || cornerRadius >= 0),
       assert(hoverExpansion >= 0);

  final Rect? target;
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

class _LiquidLensState extends State<LiquidLens>
    with SingleTickerProviderStateMixin {
  final _x = LiquidSpringState(0);
  final _y = LiquidSpringState(0);
  final _w = LiquidSpringState(0);
  final _h = LiquidSpringState(0);
  final _radius = LiquidSpringState(0);
  final _open = LiquidSpringState(0);
  final _hover = LiquidSpringState(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  LiquidMotion _motion = LiquidMotion.elastic;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _snapGeometry();
  }

  Rect? get _target {
    final rect = widget.target;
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
    if (target != null) {
      _x.snap(target.center.dx);
      _y.snap(target.center.dy);
      _w.snap(target.width);
      _h.snap(target.height);
      _radius.snap(_targetRadius(target));
    }
    _open.snap(0);
    _hover.snap(0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(LiquidLens oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target == null) _snapGeometry();
    _sync();
  }

  void _sync() {
    if (!widget.pressScale.isFinite ||
        widget.pressScale.width < 1 ||
        widget.pressScale.height < 1) {
      throw ArgumentError.value(widget.pressScale, 'pressScale');
    }
    _motion = widget.motion ?? LiquidTheme.of(context).motion;
    _reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final target = _target;
    if (target == null || widget.snap || _reduced || !_motion.enabled) {
      _ticker.stop();
      _snapGeometry();
      return;
    }
    final changed =
        _x.x != target.center.dx ||
        _y.x != target.center.dy ||
        _w.x != target.width ||
        _h.x != target.height ||
        _radius.x != _targetRadius(target) ||
        _open.x != (widget.pressed || widget.dragging ? 1 : 0) ||
        _hover.x != (widget.hovered ? 1 : 0);
    if (changed && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final target = _target;
    if (target == null) {
      _ticker.stop();
      return;
    }
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    final spec = widget.dragging
        ? LiquidSpringSpec.drag
        : LiquidSpringSpec.slide;
    final a = _x.step(target.center.dx, spec, dt);
    final b = _y.step(target.center.dy, spec, dt);
    final c = _w.step(target.width, spec, dt);
    final d = _h.step(target.height, spec, dt);
    final e = _radius.step(_targetRadius(target), spec, dt);
    final moving =
        widget.swellOnTravel &&
        (Offset(_x.x, _y.x) - target.center).distance > target.width * 0.06;
    final f = _open.step(
      moving || widget.pressed || widget.dragging ? 1 : 0,
      _motion.press,
      dt,
      absoluteVelocityThreshold: true,
    );
    final g = _hover.step(
      widget.hovered ? 1 : 0,
      _motion.hoverX,
      dt,
      absoluteVelocityThreshold: true,
    );
    if (!(a || b || c || d || e || f || g)) _ticker.stop();
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final target = _target;
    final theme = LiquidTheme.of(context);
    final material = widget.material ?? theme.material;
    final amount = _open.x.clamp(0.0, 1.15);
    final hover = _hover.x.clamp(0.0, 1.15) * widget.hoverExpansion;
    final width = math.max(
      0.01,
      _w.x * (1 + (widget.pressScale.width - 1) * amount) + _h.x * hover,
    );
    final height = math.max(
      0.01,
      _h.x * (1 + (widget.pressScale.height - 1) * amount) + _h.x * hover,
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
            widget.pressed ||
            widget.dragging ||
            (_ticker.isActive &&
                (_x.x != target?.center.dx ||
                    _y.x != target?.center.dy ||
                    _w.x != target?.width ||
                    _h.x != target?.height)));
    // Keep the specialized edge press program selected for optical frames,
    // including a zero-strength light at rest. Respect custom light settings.
    // The spring envelope is intentionally not the upstream stacked-flash timer.
    final optics = material.optics;
    final supportsLight =
        !material.isSolid &&
        optics.bendMode == LiquidBendMode.edge &&
        optics.reflection == 0;
    final relativeLight = (widget.lightPosition ?? rect.center) - rect.center;
    final opticalMaterial = supportsLight && optics.pressLight == null
        ? material.copyWith(
            optics: optics.copyWith(
              pressLight: LiquidPressLight(
                direction: relativeLight,
                directionalMix: widget.lightPosition == null
                    ? 0
                    : amount.clamp(0.0, 1.0) * 0.35,
                glow: LiquidLightSpot(
                  center: relativeLight,
                  radius: math.max(1.0, height * 1.65),
                  amount: amount.clamp(0.0, 1.0) * 0.45,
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
              (_radius.x * (1 + (widget.pressScale.height - 1) * amount)).clamp(
                0.0,
                rect.shortestSide / 2,
              ),
            ),
          );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (target != null)
          Positioned.fromRect(
            rect: rect,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: LiquidSurface(
                  material: effective,
                  shape: shape,
                  renderer: widget.renderer,
                  quality: widget.quality,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        widget.child,
      ],
    );
  }
}
