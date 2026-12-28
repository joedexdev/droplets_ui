import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';

double _smooth(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Internal Action Button geometry. One shared field, not independent
/// optical plates. Pinned upstream 54339a38f2c8df4fd52243ece1e813cc4eeeaa86:
/// glass-layer.tsx:215,835–849,904–908,930–944.
///
/// The host is intentionally bounded: a 2px inset leaves room for the
/// success swell without sampling outside the caller's explicit source.
/// The upstream host's animated width and exterior canvas are not assumed.
final class DropletActionGeometry {
  DropletActionGeometry({
    required Size size,
    required double apart,
    required double closing,
    required bool rtl,
    double swell = 0,
  }) {
    final t = apart.clamp(0.0, 1.06);
    final inset =
        math.min(2.0, size.shortestSide / 8) * (1 - swell.clamp(0.0, 1.0));
    final w = size.width - inset * 2;
    // At narrow widths preserve a nonempty pill even at maximum overshoot.
    final h = math.min(size.height - inset * 2, w / 2.4);
    final pull = h * 1.25 * t;
    final body = Rect.fromLTWH(
      inset + (rtl ? pull : 0),
      (size.height - h) / 2,
      w - pull,
      h,
    );
    iconCenter = Offset(
      rtl ? inset + h / 2 : size.width - inset - h / 2,
      size.height / 2,
    );
    final bridge = h * .34 * _smooth(0, .15, t) * (1 - _smooth(.8, 1, t));
    final dip = math.sqrt(h * h / 4 + pull * pull / 4) - h / 2;
    final softness =
        bridge + (math.min(bridge, 4 * dip) - bridge) * closing.clamp(0.0, 1.0);
    geometry = DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.roundedRect(
          body,
          corners: BorderRadius.circular(h / 2),
        ),
        if (t > .001)
          DropletCohesionShape.circle(center: iconCenter, radius: h / 2),
      ],
      smoothness: t > .001 ? softness : 0,
      // A common, stable design frame throughout the merge.
      opticalFrame: Offset.zero & size,
    );
  }

  late final DropletCohesionGeometry geometry;
  late final Offset iconCenter;

  /// Bounded non-optical fallback. Both primitives are horizontal capsules
  /// symmetric about one horizontal axis, so each x has at most one
  /// vertical interval. Trace the same smooth-min zero contour, without
  /// overlapping alpha plates or pretending to refract a backdrop.
  Path contour(Size size) {
    final shapes = geometry.shapes;
    final centerY = size.height / 2;
    final k = geometry.smoothness;
    double distance(double x, double y) {
      double capsule(Rect r) {
        final radius = r.height / 2;
        final dx = math.max(
          0.0,
          (x - r.center.dx).abs() - r.width / 2 + radius,
        );
        return math.sqrt(dx * dx + y * y) - radius;
      }

      final a = capsule(shapes.first.bounds);
      if (shapes.length == 1) return a;
      final b = capsule(shapes.last.bounds);
      if (k <= 0) return math.min(a, b);
      final t = (.5 + .5 * (b - a) / k).clamp(0.0, 1.0);
      return b * (1 - t) + a * t - k * t * (1 - t);
    }

    final path = Path();
    if (k == 0) {
      // Exact disconnected/merged endpoints without polygon approximation.
      for (final shape in shapes) {
        path.addRRect(shape.corners.toRRect(shape.bounds));
      }
      return path;
    }
    final bounds = geometry.bounds;
    final left = math.max(0.0, bounds.left);
    final right = math.min(size.width, bounds.right);
    final top = math.min(centerY, bounds.height / 2);
    final samples = <double>{
      left,
      right,
      for (var i = 1; i < 128; i++) left + (right - left) * i / 128,
      for (final s in shapes) ...[
        s.bounds.left,
        s.bounds.center.dx,
        s.bounds.right,
      ],
      (shapes.first.bounds.center.dx + shapes.last.bounds.center.dx) / 2,
    }.where((x) => x >= left && x <= right).toList()..sort();
    final upper = <Offset>[];
    void flush() {
      if (upper.length < 2) {
        upper.clear();
        return;
      }
      path.moveTo(upper.first.dx, upper.first.dy);
      for (final p in upper.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      for (final p in upper.reversed) {
        path.lineTo(p.dx, 2 * centerY - p.dy);
      }
      path.close();
      upper.clear();
    }

    double edge(double a, double b) {
      final insideA = distance(a, 0) <= 0;
      for (var i = 0; i < 12; i++) {
        final mid = (a + b) / 2;
        if ((distance(mid, 0) <= 0) == insideA) {
          a = mid;
        } else {
          b = mid;
        }
      }
      return (a + b) / 2;
    }

    var prior = left;
    var wasInside = false;
    for (final x in samples) {
      final inside = distance(x, 0) <= 0;
      if (inside != wasInside) {
        upper.add(Offset(edge(prior, x), centerY));
        if (!inside) flush();
      }
      if (inside) {
        var lo = 0.0, hi = top;
        for (var i = 0; i < 12; i++) {
          final mid = (lo + hi) / 2;
          if (distance(x, mid) <= 0) {
            lo = mid;
          } else {
            hi = mid;
          }
        }
        upper.add(Offset(x, centerY - (lo + hi) / 2));
      }
      prior = x;
      wasInside = inside;
    }
    flush();
    return path;
  }
}
