import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Native progress with an optional optical track plate. Without [material],
/// all native appearance defaults are preserved.
class LiquidLinearProgressIndicator extends StatelessWidget {
  const LiquidLinearProgressIndicator({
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
  final LiquidMaterial? material;

  @override
  Widget build(BuildContext context) {
    final progressTheme = ProgressIndicatorTheme.of(context);
    final glass = material;
    final native = _MotionAwareProgress(
      value: value,
      controller: controller,
      builder: (controller) => LinearProgressIndicator(
        value: value,
        backgroundColor:
            backgroundColor ??
            (glass == null
                ? null
                : progressTheme.linearTrackColor ?? Colors.transparent),
        color: color,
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
    return LiquidControlSurface(
      material: glass,
      shape: RoundedRectangleBorder(
        borderRadius:
            borderRadius ??
            progressTheme.borderRadius ??
            (Theme.of(context).useMaterial3
                ? const BorderRadius.all(Radius.circular(2))
                : BorderRadius.zero),
      ),
      child: native,
    );
  }
}

/// Native circular progress with an optional glass plate behind the ring.
/// The native stroke, padding, sizing and progress semantics remain intact.
class LiquidCircularProgressIndicator extends StatelessWidget {
  const LiquidCircularProgressIndicator({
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
  final LiquidMaterial? material;

  @override
  Widget build(BuildContext context) {
    final progressTheme = ProgressIndicatorTheme.of(context);
    final glass = material;
    final native = _MotionAwareProgress(
      value: value,
      controller: controller,
      builder: (controller) => CircularProgressIndicator(
        value: value,
        backgroundColor:
            backgroundColor ??
            (glass == null
                ? null
                : progressTheme.circularTrackColor ?? Colors.transparent),
        color: color,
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
        : LiquidControlSurface(material: glass, child: native);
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
  AnimationController? _still;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    final reduce =
        media?.disableAnimations == true || media?.accessibleNavigation == true;
    final still = reduce && widget.value == null;
    final controller = still
        ? (_still ??= AnimationController(vsync: this, value: 0.35))
        : widget.controller;
    return TickerMode(enabled: !reduce, child: widget.builder(controller));
  }

  @override
  void dispose() {
    _still?.dispose();
    super.dispose();
  }
}
