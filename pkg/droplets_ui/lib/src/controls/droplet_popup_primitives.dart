import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_surface.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../physics/droplet_pull.dart';
import '../theme/droplet_theme.dart';
import 'droplet_button_shadow.dart';

/// Shared upstream glass popup tokens (pinned glass-popup.tsx / glass-card.tsx).
abstract final class DropletPopupGlass {
  /// Upstream CARD glass material for unfolded cohesion panels (`edge` bend so
  /// it works seamlessly with `DropletCohesionSurface`).
  static DropletMaterial cardEdgeMaterial(Brightness brightness) =>
      DropletMaterial(
        tint: brightness == Brightness.dark
            ? const Color(0x99000000)
            : const Color(0x99FFFFFF),
        blurSigma: 10.25,
        optics: const DropletOptics(
          bendMode: DropletBendMode.edge,
          frostMix: 0.89,
          frostEdge: 1.15,
          saturation: 1.5,
          light: 0,
          bendDepth: 0.7,
          bendCurve: 12,
          dispersion: 0,
        ),
      );

  /// Upstream CARD glass material for radial-bend panels (`DropletSurface` /
  /// `DropletCard` fallback & submenus).
  static DropletMaterial cardRadialMaterial(Brightness brightness) =>
      DropletMaterial(
        tint: brightness == Brightness.dark
            ? const Color(0x99000000)
            : const Color(0x99FFFFFF),
        blurSigma: 10.25,
        optics: const DropletOptics(
          bendMode: DropletBendMode.radial,
          frostMix: 0.89,
          frostEdge: 1.15,
          saturation: 1.5,
          refraction: 1.0,
          bendDepth: 0.7,
          bendCurve: 12,
          dispersion: 0,
          magnify: 0,
          light: 0,
        ),
      );

  /// Upstream 0.3px glass hairline border (`black/8%` light, `white/79%` dark).
  static BorderSide hairlineSide(Brightness brightness) => BorderSide(
    color: brightness == Brightness.dark
        ? const Color(0xC9FFFFFF)
        : const Color(0x14000000),
    width: 0.3,
  );

  // The pinned CSS menu item is 15px/22.5px Geist, medium. CSS distributes
  // line leading equally rather than in proportion to font ascent/descent.
  static const rowTextStyle = TextStyle(
    fontSize: 15,
    height: 1.5,
    leadingDistribution: TextLeadingDistribution.even,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  );

  static Color rowInk(bool dark, bool enabled) {
    final ink = dark ? const Color(0xffffffff) : const Color(0xff171717);
    return enabled ? ink : ink.withValues(alpha: .4);
  }

  static List<BoxShadow> boxShadows(Brightness brightness) =>
      brightness == Brightness.dark
      ? const [
          BoxShadow(
            color: Color(0x57000000),
            blurRadius: 55,
            offset: Offset(0, 22),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x1B000000),
            blurRadius: 48,
            offset: Offset(0, 20),
          ),
          BoxShadow(
            color: Color(0x0B000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ];

  /// Upstream Tailwind red-600 (light) / red-400 (dark) for destructive rows.
  static Color destructiveColor(Brightness brightness) =>
      brightness == Brightness.dark
      ? const Color(0xFFFF6467)
      : const Color(0xFFE7000B);
}

/// Interactive liquid-glass trigger backing for anchored popups (Select,
/// Dropdown Menu, Menu, Popover). Provides upstream hover swell (capped at
/// `MAX_GROW_PX = 6`), press scale (`1.08`), elastic pull, press `GLOW` flash,
/// cursor-aimed specular rim, neighbor mirror reflection, and exterior shadow
/// while suppressing raw Material `InkWell` hover/splash artifacts.
class DropletGlassTrigger extends StatefulWidget {
  const DropletGlassTrigger({
    super.key,
    required this.child,
    required this.shape,
    this.material,
    this.hidden = false,
    this.enabled = true,
  });

  final Widget child;
  final ShapeBorder shape;
  final DropletMaterial? material;
  final bool hidden;
  final bool enabled;

  @override
  State<DropletGlassTrigger> createState() => _DropletGlassTriggerState();
}

class _DropletGlassTriggerState extends State<DropletGlassTrigger>
    with SingleTickerProviderStateMixin {
  final _hoverX = DropletSpringState(0);
  final _hoverY = DropletSpringState(0);
  final _press = DropletSpringState(0);
  final _pull = DropletPullState();
  late final _pullTracking = DropletPullTracking(
    _pull,
    box: () => mounted ? _hitBox : null,
    wake: _wake,
  );
  final _frame = ValueNotifier<int>(0);
  final _hitKey = GlobalKey();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _hovered = false;
  bool _pressed = false;
  bool _reduced = false;
  DropletMotion _motion = DropletMotion.elastic;
  int? _pointer;
  Offset? _lightPoint;
  double _hoverAimMix = 0;
  double _glowTarget = 0;
  double _glowAmount = 0;
  double _glowSpread = 0;
  double _glowHold = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = DropletTheme.of(context).motion;
    _reduced =
        dropletSystemReducedMotion(context) ||
        !_motion.enabled ||
        (MediaQuery.maybeHighContrastOf(context) ?? false);
    if (_reduced) _snapRest();
  }

  void _snapRest() {
    _hoverX.snap(0);
    _hoverY.snap(0);
    _press.snap(0);
    _pull.reset();
    _pointer = null;
    _pressed = false;
    _hoverAimMix = 0;
    _glowTarget = _glowAmount = _glowSpread = _glowHold = 0;
    _ticker.stop();
  }

  void _wake() {
    if (_reduced || !widget.enabled) {
      _snapRest();
      _frame.value++;
      return;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1000000).clamp(0.0, 0.05);
    _last = elapsed;
    final h = widget.enabled && _hovered && !widget.hidden ? 1.0 : 0.0;
    final p = widget.enabled && (_pressed || _pull.held) && !widget.hidden
        ? 1.0
        : 0.0;
    final a = _hoverX.step(h, _motion.hoverX, dt);
    final b = _hoverY.step(h, _motion.hoverY, dt);
    final c = _press.step(p, _motion.press, dt);
    final d = _pull.step(dt);
    var e = false;
    if (_glowHold > 0) {
      _glowHold = math.max(0.0, _glowHold - dt);
      e = true;
    } else if (_glowTarget > 0) {
      _glowTarget = 0;
    }
    if (_glowTarget > _glowAmount) {
      _glowAmount += (_glowTarget - _glowAmount) * math.min(1.0, dt * 60.0);
      e = true;
    } else if (_glowAmount > 0.002) {
      _glowAmount *= math.exp(-dt * 5.5);
      _glowSpread += (1.0 - _glowSpread) * math.min(1.0, dt * 5.0);
      e = true;
    } else if (_glowAmount != 0 || _glowSpread != 0) {
      _glowAmount = _glowSpread = 0;
    }
    final aimGoal = (h > 0 || p > 0) && _lightPoint != null ? 1.0 : 0.0;
    if ((aimGoal - _hoverAimMix).abs() > 0.002) {
      _hoverAimMix += (aimGoal - _hoverAimMix) * math.min(1.0, dt * 10.0);
      e = true;
    } else {
      _hoverAimMix = aimGoal;
    }
    if (!(a || b || c || d || e)) _ticker.stop();
    _frame.value++;
  }

  RenderBox? get _hitBox {
    final ro = _hitKey.currentContext?.findRenderObject();
    return ro is RenderBox && ro.attached && ro.hasSize ? ro : null;
  }

  @override
  void dispose() {
    _pullTracking.dispose();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final baseMaterial =
        widget.material ?? theme.buttonMaterial ?? DropletMaterial.clear;
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (event) {
        if (!_hovered) {
          _hovered = true;
          final box = _hitBox;
          if (box != null) {
            _lightPoint =
                box.globalToLocal(event.position) -
                box.size.center(Offset.zero);
          }
          _wake();
        }
      },
      onHover: (event) {
        final box = _hitBox;
        if (box != null) {
          _lightPoint =
              box.globalToLocal(event.position) - box.size.center(Offset.zero);
          _wake();
        }
      },
      onExit: (_) {
        if (_hovered) {
          _hovered = false;
          _wake();
        }
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          if (!widget.enabled || _pointer != null) return;
          _pointer = event.pointer;
          _pressed = true;
          final box = _hitBox;
          if (box != null) {
            final local = box.globalToLocal(event.position);
            _lightPoint = local - box.size.center(Offset.zero);
            _pullTracking.begin(event.position);
          }
          _glowTarget = math.min(_glowTarget + 3.55, 10.65);
          _glowHold = 0.2;
          _glowSpread = 0;
          _wake();
        },
        onPointerMove: (event) {
          if (_pointer != event.pointer) return;
          final box = _hitBox;
          if (box != null) {
            final local = box.globalToLocal(event.position);
            _lightPoint = local - box.size.center(Offset.zero);
            _pullTracking.move(event.position);
            _wake();
          }
        },
        onPointerUp: (event) {
          if (_pointer != event.pointer) return;
          _pointer = null;
          _pressed = false;
          _pullTracking.release();
          _wake();
        },
        onPointerCancel: (event) {
          if (_pointer != event.pointer) return;
          _pointer = null;
          _pressed = false;
          _pullTracking.release();
          _wake();
        },
        child: KeyedSubtree(
          key: _hitKey,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: widget.hidden ? 0 : 1,
                      child: LayoutBuilder(
                        builder: (context, constraints) => AnimatedBuilder(
                          animation: _frame,
                          builder: (context, _) {
                            final w = constraints.maxWidth;
                            final h = constraints.maxHeight;
                            if (w <= 0 ||
                                h <= 0 ||
                                !w.isFinite ||
                                !h.isFinite) {
                              return const SizedBox.shrink();
                            }
                            final press = _press.x.clamp(-0.12, 1.15);
                            final hoverGrowPx = math.min(0.16 * h, 12.0);
                            final sx =
                                1 +
                                math.min(0.08, 12.0 / w) * press +
                                (hoverGrowPx / w) * _hoverX.x;
                            final sy =
                                1 +
                                math.min(0.08, 12.0 / w) * press +
                                (hoverGrowPx / h) * _hoverY.x;
                            final width = w * sx * _pull.stretch.dx;
                            final height = h * sy * _pull.stretch.dy;
                            final point =
                                (_lightPoint ?? Offset.zero) - _pull.offset;
                            final sceneFrame = DropletSceneFrame.maybeOf(
                              context,
                            )?.value;
                            final autoReflect =
                                !baseMaterial.isSolid &&
                                baseMaterial.blurSigma <= 0.01 &&
                                baseMaterial.tint.a < 0.35 &&
                                baseMaterial.optics.bendMode ==
                                    DropletBendMode.edge &&
                                baseMaterial.optics.reflection == 0 &&
                                (sceneFrame?.hasNeighbors ?? false);
                            final eligible =
                                !baseMaterial.isSolid &&
                                baseMaterial.optics.bendMode ==
                                    DropletBendMode.edge &&
                                baseMaterial.optics.pressLight == null;
                            final glowRadius =
                                math.max(h, 24.0) * (1.65 + 3.0 * _glowSpread);
                            final effectiveMaterial = eligible
                                ? baseMaterial.copyWith(
                                    optics: baseMaterial.optics.copyWith(
                                      reflection: autoReflect
                                          ? 1.0
                                          : baseMaterial.optics.reflection,
                                      reflectionReach: autoReflect
                                          ? (h * 0.85).clamp(24.0, 48.0)
                                          : baseMaterial.optics.reflectionReach,
                                      pressLight: DropletPressLight(
                                        direction: point,
                                        directionalMix: _hoverAimMix.clamp(
                                          0.0,
                                          1.0,
                                        ),
                                        glow: DropletLightSpot(
                                          center: point,
                                          radius: glowRadius.clamp(24.0, 480.0),
                                          amount: _glowAmount.clamp(0.0, 12.0),
                                        ),
                                        white: DropletLightSpot(
                                          center: point,
                                          radius: (w * 0.9).clamp(36.0, 180.0),
                                          amount:
                                              press.clamp(0.0, 1.0) *
                                              (dark ? 0.16 : 0.30),
                                        ),
                                      ),
                                    ),
                                  )
                                : baseMaterial;
                            return Transform.translate(
                              offset: _pull.offset,
                              child: OverflowBox(
                                minWidth: width,
                                maxWidth: width,
                                minHeight: height,
                                maxHeight: height,
                                child: DropletButtonShadow(
                                  shape: widget.shape,
                                  restSize: Size(w, h),
                                  bodySize: Size(width, height),
                                  press: press,
                                  enabled: !baseMaterial.isSolid,
                                  child: DropletSurface(
                                    shape: widget.shape,
                                    material: effectiveMaterial,
                                    child: const SizedBox.expand(),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedBuilder(
                animation: _frame,
                child: widget.child,
                builder: (context, child) {
                  if (_reduced) return child!;
                  final press = _press.x.clamp(-0.12, 1.15);
                  final scale = 1 + 0.03 * press;
                  return Transform.translate(
                    offset: _pull.offset,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.diagonal3Values(
                        scale * _pull.stretch.dx,
                        scale * _pull.stretch.dy,
                        1.0,
                      ),
                      child: child,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Animate the fallback and its ink together. Keep the child mounted when
/// the measured overlay takes over, including any focused menu items.
class DropletAnimatedGlassPanel extends StatelessWidget {
  const DropletAnimatedGlassPanel({
    super.key,
    required this.shape,
    required this.material,
    required this.child,
    required this.unfolding,
  });

  final ShapeBorder shape;
  final DropletMaterial material;
  final Widget child;
  final bool unfolding;

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final animated =
        !unfolding && !material.isSolid && !dropletReducedMotion(context);
    final radius = shape is RoundedRectangleBorder
        ? (shape as RoundedRectangleBorder).borderRadius
        : BorderRadius.circular(24);
    final hairline = RoundedRectangleBorder(
      borderRadius: radius,
      side: DropletPopupGlass.hairlineSide(brightness),
    );
    return TweenAnimationBuilder<double>(
      duration: animated ? const Duration(milliseconds: 280) : Duration.zero,
      tween: Tween(begin: animated ? 0.0 : 1.0, end: 1.0),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          if (!unfolding)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: hairline,
                    shadows: material.isSolid
                        ? const []
                        : DropletPopupGlass.boxShadows(brightness),
                  ),
                  child: DropletSurface(
                    shape: hairline,
                    material: material,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ClipRRect(
            key: const ValueKey('panel-content'),
            clipBehavior: unfolding ? Clip.none : Clip.antiAlias,
            borderRadius: radius.resolve(Directionality.of(context)),
            child: child,
          ),
        ],
      ),
      builder: (context, progress, panel) {
        final p = animated ? progress : 1.0;
        final t = const Cubic(.22, 1, .36, 1).transform(p);
        final blur = (1 - t) * 4.5;
        return Opacity(
          opacity: (p * 2.2).clamp(0.0, 1.0),
          alwaysIncludeSemantics: true,
          child: Transform.scale(
            scale: .92 + .08 * t,
            alignment: Alignment.topCenter,
            transformHitTests: false,
            child: ImageFiltered(
              enabled: blur > .15,
              imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: panel,
            ),
          ),
        );
      },
    );
  }
}
