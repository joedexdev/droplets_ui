import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import '../theme/droplet_theme.dart';

import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../physics/droplet_accessible_motion.dart';
import 'droplet_control_surface.dart';

/// Progress with an optional optical track plate.
class DropletLinearProgressIndicator extends StatelessWidget {
  const DropletLinearProgressIndicator({
    super.key,
    this.value,
    this.backgroundColor,
    this.color,
    this.valueColor,
    this.minHeight,
    this.semanticsLabel,
    this.semanticsValue,
    this.borderRadius,
    this.stopIndicatorColor,
    this.stopIndicatorRadius,
    this.trackGap,
    this.controller,
    this.material,
  }) : assert(value == null || controller == null),
       assert(minHeight == null || minHeight > 0);

  final double? value;
  final Color? backgroundColor;
  final Color? color;
  final Animation<Color?>? valueColor;
  final double? minHeight;
  final String? semanticsLabel;

  /// Native progress-bar value, expressed as a numeric percentage string.
  /// Use [semanticsLabel] for descriptive text rather than a value such as
  /// "42 percent"; the pinned Flutter semantics role requires numbers.
  final String? semanticsValue;
  final BorderRadiusGeometry? borderRadius;
  final Color? stopIndicatorColor;
  final double? stopIndicatorRadius;
  final double? trackGap;
  final AnimationController? controller;
  final DropletMaterial? material;

  @override
  Widget build(BuildContext context) {
    final palette = DropletPalette.of(context);
    final glass = material;
    final native = _MotionAwareProgress(
      value: value,
      controller: controller,
      builder: (controller) => DropletProgressTrack(
        value: value,
        backgroundColor:
            backgroundColor ??
            (glass == null
                ? palette.onSurface.withValues(alpha: .12)
                : const Color(0x00000000)),
        color: color ?? palette.primary,
        valueColor: valueColor,
        minHeight: minHeight,
        semanticsLabel: semanticsLabel,
        semanticsValue: semanticsValue,
        borderRadius: borderRadius,
        stopIndicatorColor: stopIndicatorColor,
        stopIndicatorRadius: stopIndicatorRadius,
        trackGap: trackGap,
        controller: controller,
      ),
    );
    if (glass == null) return native;
    return DropletControlSurface(
      material: glass,
      shape: RoundedRectangleBorder(
        borderRadius:
            borderRadius ?? const BorderRadius.all(Radius.circular(2)),
      ),
      child: native,
    );
  }
}

/// Circular progress with an optional glass plate behind the ring.
class DropletCircularProgressIndicator extends StatelessWidget {
  const DropletCircularProgressIndicator({
    super.key,
    this.value,
    this.backgroundColor,
    this.color,
    this.valueColor,
    this.strokeWidth,
    this.strokeAlign,
    this.strokeCap,
    this.constraints,
    this.trackGap,
    this.padding,
    this.semanticsLabel,
    this.semanticsValue,
    this.controller,
    this.material,
  }) : assert(value == null || controller == null);

  final double? value;
  final Color? backgroundColor;
  final Color? color;
  final Animation<Color?>? valueColor;
  final double? strokeWidth;
  final double? strokeAlign;
  final StrokeCap? strokeCap;
  final BoxConstraints? constraints;
  final double? trackGap;
  final EdgeInsetsGeometry? padding;
  final String? semanticsLabel;

  /// Numeric percentage string for the native progress-bar semantics role.
  /// Descriptive text belongs in [semanticsLabel].
  final String? semanticsValue;
  final AnimationController? controller;
  final DropletMaterial? material;

  @override
  Widget build(BuildContext context) {
    final palette = DropletPalette.of(context);
    final glass = material;
    final native = _MotionAwareProgress(
      value: value,
      controller: controller,
      builder: (controller) => DropletProgressTrack(
        circular: true,
        value: value,
        backgroundColor:
            backgroundColor ??
            (glass == null
                ? palette.onSurface.withValues(alpha: .12)
                : const Color(0x00000000)),
        color: color ?? palette.primary,
        valueColor: valueColor,
        strokeWidth: strokeWidth,
        strokeAlign: strokeAlign,
        strokeCap: strokeCap,
        constraints: constraints,
        trackGap: trackGap,
        padding: padding,
        semanticsLabel: semanticsLabel,
        semanticsValue: semanticsValue,
        controller: controller,
      ),
    );
    return glass == null
        ? native
        : DropletControlSurface(material: glass, child: native);
  }
}

/// Keep an indeterminate indicator indeterminate in the semantics tree even
/// when motion is disabled. A stationary native phase replaces its animation;
/// external controllers remain caller-owned and are never stopped/disposed.
class _MotionAwareProgress extends StatefulWidget {
  const _MotionAwareProgress({
    required this.value,
    required this.controller,
    required this.builder,
  });

  final double? value;
  final AnimationController? controller;
  final Widget Function(AnimationController?) builder;

  @override
  State<_MotionAwareProgress> createState() => _MotionAwareProgressState();
}

class _MotionAwareProgressState extends State<_MotionAwareProgress>
    with SingleTickerProviderStateMixin {
  AnimationController? _clock;

  @override
  Widget build(BuildContext context) {
    final still =
        dropletSystemReducedMotion(context) ||
        !DropletTheme.of(context).motion.enabled ||
        !TickerMode.valuesOf(context).enabled;
    final own = widget.value == null && (still || widget.controller == null);
    if (own) {
      final clock = _clock ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1450),
      );
      if (still) {
        clock.stop();
        clock.value = .35;
      } else if (!clock.isAnimating) {
        clock.repeat();
      }
      return widget.builder(clock);
    }
    _clock?.stop();
    return widget.builder(widget.controller);
  }

  @override
  void dispose() {
    _clock?.dispose();
    super.dispose();
  }
}

// Internal resolved track. Animation ticks repaint only this render object.
class DropletProgressTrack extends StatelessWidget {
  const DropletProgressTrack({
    super.key,
    required this.backgroundColor,
    required this.color,
    required this.value,
    required this.controller,
    this.circular = false,
    this.valueColor,
    this.semanticsLabel,
    this.semanticsValue,
    this.minHeight,
    this.borderRadius,
    this.stopIndicatorColor,
    this.stopIndicatorRadius,
    this.strokeWidth,
    this.strokeCap,
    this.strokeAlign,
    this.constraints,
    this.padding,
    this.trackGap,
  });

  final AnimationController? controller;
  final double? value,
      minHeight,
      stopIndicatorRadius,
      strokeWidth,
      strokeAlign,
      trackGap;
  final StrokeCap? strokeCap;
  final BoxConstraints? constraints;
  final EdgeInsetsGeometry? padding;
  final BorderRadiusGeometry? borderRadius;
  final String? semanticsLabel, semanticsValue;
  final Animation<Color?>? valueColor;
  final Color backgroundColor, color;
  final Color? stopIndicatorColor;
  final bool circular;

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final paint = CustomPaint(
      painter: _ProgressPaint(this, direction),
      size: circular
          ? const Size.square(36)
          : Size(double.infinity, minHeight ?? 4),
    );
    return Semantics(
      role: value == null
          ? SemanticsRole.loadingSpinner
          : SemanticsRole.progressBar,
      minValue: value == null ? null : '0',
      maxValue: value == null ? null : '100',
      label: semanticsLabel,
      value:
          semanticsValue ??
          (value == null
              ? null
              : (100 * value!.clamp(0.0, 1.0)).round().toString()),
      child: RepaintBoundary(
        child: circular
            ? ConstrainedBox(
                constraints:
                    constraints ??
                    const BoxConstraints(minWidth: 36, minHeight: 36),
                child: Padding(
                  padding: padding ?? EdgeInsets.zero,
                  child: paint,
                ),
              )
            : paint,
      ),
    );
  }
}

class _ProgressPaint extends CustomPainter {
  _ProgressPaint(this.track, this.direction)
    : super(repaint: Listenable.merge([track.controller, track.valueColor]));
  final DropletProgressTrack track;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = track.controller?.value ?? 0;
    final fraction = track.value?.clamp(0.0, 1.0);
    final paint = Paint()..color = track.backgroundColor;
    final active = track.valueColor?.value ?? track.color;
    final gap = math.max(0.0, track.trackGap ?? 0);
    if (track.circular) {
      final width = track.strokeWidth ?? 4;
      final radius =
          (size.shortestSide + width * (track.strokeAlign ?? -1)) / 2;
      if (radius <= 0) return;
      final rect = Rect.fromCircle(
        center: size.center(Offset.zero),
        radius: radius,
      );
      const turn = 2 * math.pi;
      final start = t * turn - math.pi / 2;
      final sweep = turn * (fraction ?? (.38 - .24 * math.cos(turn * t)));
      final cut = sweep == 0 ? 0.0 : gap / radius;
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = track.strokeCap ?? StrokeCap.round;
      if (turn > sweep + 2 * cut) {
        canvas.drawArc(
          rect,
          start + sweep + cut,
          turn - sweep - 2 * cut,
          false,
          paint,
        );
      }
      if (sweep > 0) {
        canvas.drawArc(rect, start, sweep, false, paint..color = active);
      }
      return;
    }
    if (direction == TextDirection.rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final radius =
        track.borderRadius?.resolve(direction) ??
        BorderRadius.circular(size.height / 2);
    void span(double x, double end) {
      final left = math.max(0.0, x), right = math.min(end, size.width);
      if (right > left) {
        canvas.drawRRect(
          radius.toRRect(Rect.fromLTRB(left, 0, right, size.height)),
          paint,
        );
      }
    }

    final left = fraction == null ? (1.4 * t - .4) * size.width : 0.0;
    final right = fraction == null
        ? left + .4 * size.width
        : size.width * fraction;
    span(0, left - gap);
    span(right + (right > 0 ? gap : 0), size.width);
    paint.color = active;
    span(left, right);
    final dot = track.stopIndicatorRadius ?? 0;
    if (dot > 0 && right < size.width - 2 * dot) {
      canvas.drawCircle(
        Offset(size.width - size.height / 2, size.height / 2),
        dot,
        paint..color = track.stopIndicatorColor ?? active,
      );
    }
  }

  @override
  bool shouldRepaint(_ProgressPaint oldDelegate) =>
      track != oldDelegate.track || direction != oldDelegate.direction;
}
