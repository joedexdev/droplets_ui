// Original Flutter validation feedback motion, selected independently for
// accessible, unobtrusive native input. No external demo code or keyframes.
import 'dart:math' as math;

/// Internal pose for the decorative error pill.
typedef ValidationPose = ({double dy, double scale, double opacity});

abstract final class ValidationMotion {
  static const shakeDuration = Duration(milliseconds: 260);
  static const shakeSeconds = .26;
  static const arrivalDuration = Duration(milliseconds: 220);
  static const dismissDuration = Duration(milliseconds: 180);
  static const rest = (dy: 0.0, scale: 1.0, opacity: 1.0);
  static const arrivalStart = (dy: -4.0, scale: .985, opacity: 0.0);
  static const dismissEnd = (dy: -2.0, scale: .99, opacity: 0.0);

  static Duration dwellDuration(int characterCount) => Duration(
    milliseconds: (2200 + 35 * characterCount).clamp(2400, 4200).toInt(),
  );

  static double _unit(double value) => value.clamp(0.0, 1.0).toDouble();

  static double progress(double unit) {
    final t = _unit(unit);
    return t * t * t * (10 + t * (-15 + 6 * t));
  }

  static double shakeOffset(double unit, {bool reducedMotion = false}) {
    if (reducedMotion) return 0;
    final t = _unit(unit);
    if (t == 0 || t == 1) return 0;
    final envelope = math.sin(math.pi * t);
    return 4 * envelope * envelope * math.sin(4 * math.pi * t);
  }

  static ValidationPose between(
    ValidationPose from,
    ValidationPose to,
    double unit,
  ) {
    final p = progress(unit);
    return (
      dy: from.dy + (to.dy - from.dy) * p,
      scale: from.scale + (to.scale - from.scale) * p,
      opacity: from.opacity + (to.opacity - from.opacity) * p,
    );
  }
}
