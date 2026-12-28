import 'dart:math' as math;

/// CPU reference for the shader's signed-distance field, in logical pixels.
/// Negative distance is inside. At a non-differentiable point the gradient
/// uses a deterministic subgradient; smooth unions retain the raw gradient.
typedef DropletField = ({double distance, double dx, double dy});
typedef DropletBounds = ({
  double left,
  double top,
  double right,
  double bottom,
});

abstract final class DropletGeometry {
  /// Rounded-box SDF: upstream engine.ts:1011–1019 (MIT, revision
  /// 54339a38f2c8df4fd52243ece1e813cc4eeeaa86).
  static DropletField roundedRect({
    required double x,
    required double y,
    required double halfWidth,
    required double halfHeight,
    required double radius,
  }) {
    if (![x, y, halfWidth, halfHeight, radius].every((v) => v.isFinite) ||
        halfWidth < 0 ||
        halfHeight < 0 ||
        radius < 0 ||
        radius > math.min(halfWidth, halfHeight)) {
      throw ArgumentError('Invalid rounded rectangle');
    }
    final qx = x.abs() - halfWidth + radius;
    final qy = y.abs() - halfHeight + radius;
    final ox = math.max(qx, 0.0);
    final oy = math.max(qy, 0.0);
    final length = math.sqrt(ox * ox + oy * oy);
    final sx = x < 0 ? -1.0 : 1.0;
    final sy = y < 0 ? -1.0 : 1.0;
    return (
      distance: length + math.min(math.max(qx, qy), 0.0) - radius,
      dx: length > 0 ? ox / length * sx : (qx > qy ? sx : 0.0),
      dy: length > 0 ? oy / length * sy : (qx > qy ? 0.0 : sy),
    );
  }

  static DropletField circle({
    required double x,
    required double y,
    required double radius,
  }) {
    return roundedRect(
      x: x,
      y: y,
      halfWidth: radius,
      halfHeight: radius,
      radius: radius,
    );
  }

  /// Polynomial smooth union, upstream engine.ts:1020–1023. The derivative
  /// of the interpolation weight cancels the derivative of the correction.
  static DropletField melt(DropletField a, DropletField b, double softness) {
    if (!softness.isFinite || softness < 0) {
      throw ArgumentError.value(softness, 'softness');
    }
    if (softness == 0) return a.distance <= b.distance ? a : b;
    final h = (0.5 + 0.5 * (a.distance - b.distance) / softness).clamp(
      0.0,
      1.0,
    );
    return (
      distance:
          a.distance + (b.distance - a.distance) * h - softness * h * (1 - h),
      dx: a.dx + (b.dx - a.dx) * h,
      dy: a.dy + (b.dy - a.dy) * h,
    );
  }

  /// Upstream engine.ts:575–598, for the shorter of two button heights.
  static double cohesionSoftness(double height) {
    if (!height.isFinite || height < 0) {
      throw ArgumentError.value(height, 'height');
    }
    return (1.2 * height).clamp(2.0, 6.0);
  }

  /// Conservative logical sampling envelope for one shape. A smooth union
  /// can extend a field by at most k/4 per binary union; pass their sum here.
  static DropletBounds samplingBounds({
    required DropletBounds bounds,
    double deformation = 0,
    double unionExpansion = 0,
    double antialias = 1,
    double blurSupport = 0,
    double opticalReach = 0,
    double shadowReach = 0,
    double shadowOffsetX = 0,
    double shadowOffsetY = 0,
  }) {
    final reach = [
      deformation,
      unionExpansion,
      antialias,
      blurSupport,
      opticalReach,
      shadowReach,
    ];
    if (reach.any((v) => !v.isFinite || v < 0) ||
        !shadowOffsetX.isFinite ||
        !shadowOffsetY.isFinite ||
        ![
          bounds.left,
          bounds.top,
          bounds.right,
          bounds.bottom,
        ].every((v) => v.isFinite) ||
        bounds.right < bounds.left ||
        bounds.bottom < bounds.top) {
      throw ArgumentError('Invalid sampling bounds');
    }
    final padding = deformation + unionExpansion + antialias;
    final x = math.max(
      blurSupport + opticalReach,
      shadowReach + shadowOffsetX.abs(),
    );
    final y = math.max(
      blurSupport + opticalReach,
      shadowReach + shadowOffsetY.abs(),
    );
    return (
      left: bounds.left - padding - x,
      top: bounds.top - padding - y,
      right: bounds.right + padding + x,
      bottom: bounds.bottom + padding + y,
    );
  }
}
