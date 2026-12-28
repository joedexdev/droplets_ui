import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';

double _smooth(double a, double b, double value) {
  final t = ((value - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Pinned glass-layer.tsx:842,904–908,930–944. Both shapes are in one
/// source coordinate system; the trailing circle does not translate.
final class DropletInputGeometry {
  DropletInputGeometry({
    required Size size,
    required double apart,
    required double closing,
    required TextDirection direction,
    required ShapeBorder shape,
  }) {
    final t = apart.clamp(0.0, 1.06);
    final rtl = direction == TextDirection.rtl;
    // Keep enough room for the editable body on narrow layouts.
    final h = math.min(size.height, size.width / 2.4);
    final pull = h * 1.25 * t;
    final y = (size.height - h) / 2;
    final body = Rect.fromLTWH(rtl ? pull : 0, y, size.width - pull, h);
    final corners = shape is RoundedRectangleBorder
        ? shape.borderRadius.resolve(direction)
        : BorderRadius.circular(h / 2);
    // The cohesion shader accepts circular radii only.
    Radius circular(Radius radius) =>
        Radius.circular(math.min(radius.x, radius.y));
    final radius = BorderRadius.only(
      topLeft: circular(corners.topLeft),
      topRight: circular(corners.topRight),
      bottomLeft: circular(corners.bottomLeft),
      bottomRight: circular(corners.bottomRight),
    );
    drop = Rect.fromCircle(
      center: Offset(rtl ? h / 2 : size.width - h / 2, size.height / 2),
      radius: h / 2,
    );
    final bridge = h * .34 * _smooth(0, .15, t) * (1 - _smooth(.8, 1, t));
    final dip = math.sqrt(h * h / 4 + pull * pull / 4) - h / 2;
    final softness =
        bridge + (math.min(bridge, 4 * dip) - bridge) * closing.clamp(0.0, 1.0);
    geometry = DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.roundedRect(body, corners: radius),
        if (t > .001)
          DropletCohesionShape.circle(center: drop.center, radius: h / 2),
      ],
      smoothness: t > .001 ? softness : 0,
      opticalFrame: Offset.zero & size,
    );
    reserve = pull;
  }

  late final DropletCohesionGeometry geometry;
  late final Rect drop;
  late final double reserve;
}
