import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_cohesion_surface.dart';
import 'droplet_material.dart';
import 'droplet_merged_surface.dart';
import 'droplet_source.dart';

/// A controlled optical geometry transition in one explicit-source canvas.
///
/// The ordered shape slots of [geometry] are the local visual identities.
/// Supply a new geometry to move/merge/split the same 1–5 slots. The current
/// displayed geometry is the start of any interrupted transition. No global
/// identity lookup, route transfer or implicit live capture takes place.
///
/// Changes to the slot count, [morphId] or [outputSize] start a new geometry
/// scope immediately; adding/removing shapes does not invent zero-size
/// primitives. To animate a merge/split, keep the count and move the slots
/// together/apart. Overlapping slots remain separate smooth-min inputs.
///
/// The child is a separate, stable foreground, not a shader input. Its
/// layout, keys, focus, semantics and hit testing follow normal Flutter
/// rules, including while the optical shader is loading or changes profile.
/// It is not resized, clipped to, or refracted through the moving geometry.
/// Use the same widget key and compatible child identity to retain state.
///
/// Source and material are supplied to [DropletCohesionSurface]: only a
/// valid explicit image region and one clear/frosted edge material without
/// reflection or press light are supported. The entire region maps to the
/// fixed [outputSize]; provide a new source when background pixels change.
/// Parent constraints must permit that exact size. The optical canvas clips
/// to its bounds, including any bridges and shadows.
class DropletAnimatedMorph extends StatefulWidget {
  const DropletAnimatedMorph({
    super.key,
    required this.geometry,
    required this.outputSize,
    required this.source,
    this.morphId,
    this.material,
    this.quality,
    this.shadow = DropletMergedShadow.none,
    this.motion,
    this.spring,
    this.snap = false,
    this.child,
  });

  /// Controlled destination geometry, in output-local logical pixels.
  final DropletCohesionGeometry geometry;
  final Size outputSize;
  final DropletImageSource source;

  /// Optional local ownership identity. Changing it snaps to the new target
  /// even if shape counts match. This does not key or reparent the child.
  final Object? morphId;
  final DropletMaterial? material;
  final DropletQuality? quality;
  final DropletMergedShadow shadow;
  final DropletMotion? motion;

  /// Optional spring for normalized geometry progress. The default uses the
  /// resolved motion's press spring. Progress is clamped to [0, 1] to keep
  /// bounds/radii/smoothness valid, even with an underdamped spring.
  final DropletSpringSpec? spring;

  /// Immediately display the target, also implied by reduced motion.
  final bool snap;
  final Widget? child;

  @override
  State<DropletAnimatedMorph> createState() => _DropletMorphState();
}

class _DropletMorphState extends State<DropletAnimatedMorph>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late DropletCohesionGeometry _displayed;
  late DropletCohesionGeometry _from;
  final _progress = DropletSpringState(1);
  Duration _last = Duration.zero;
  DropletSpringSpec _spring = DropletSpringSpec.press;

  @override
  void initState() {
    super.initState();
    _displayed = _from = widget.geometry;
    _ticker = createTicker(_tick);
  }

  void _snap() {
    _ticker.stop();
    _progress.snap(1);
    _displayed = _from = widget.geometry;
  }

  void _syncMotion() {
    final motion = widget.motion ?? DropletTheme.of(context).motion;
    _spring = widget.spring ?? motion.press;
    if (!_spring.omega.isFinite ||
        _spring.omega <= 0 ||
        !_spring.zeta.isFinite ||
        _spring.zeta <= 0) {
      throw ArgumentError.value(_spring, 'spring', 'Invalid morph spring');
    }
    if (widget.snap || !motion.enabled || dropletSystemReducedMotion(context)) {
      _snap();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(DropletAnimatedMorph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.morphId != widget.morphId ||
        oldWidget.outputSize != widget.outputSize ||
        _displayed.shapes.length != widget.geometry.shapes.length) {
      _snap();
    } else if (oldWidget.geometry != widget.geometry) {
      // Preserve the exact current geometry at a retarget. Starting a new
      // normalized segment resets velocity; no incompatible vector velocity
      // is transferred between different destination geometries.
      _ticker.stop();
      _from = _displayed;
      if (_from == widget.geometry) {
        _snap();
      } else {
        _progress.snap(0);
        _last = Duration.zero;
        _ticker.start();
      }
    }
    _syncMotion();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    final moving = _progress.step(1, _spring, dt);
    // Once a bounded transition reaches its endpoint, stop rather than
    // allowing an overshooting spring to pull the geometry away again.
    if (!moving || _progress.x >= 1) {
      _snap();
    } else {
      _displayed = DropletCohesionGeometry.lerp(
        _from,
        widget.geometry,
        _progress.x.clamp(0.0, 1.0),
      );
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    return SizedBox.fromSize(
      size: widget.outputSize,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: DropletCohesionSurface(
              outputSize: widget.outputSize,
              geometry: _displayed,
              source: widget.source,
              material: widget.material ?? theme.material,
              quality: widget.quality ?? theme.quality,
              shadow: widget.shadow,
            ),
          ),
          // Keep the foreground at the same element slot across every
          // geometry, source and shader update.
          widget.child ?? const SizedBox.expand(),
        ],
      ),
    );
  }
}
