import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';
import 'droplet_action_contour.dart';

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
  Path contour(Size size) => dropletActionContourPath(geometry, size);
}
