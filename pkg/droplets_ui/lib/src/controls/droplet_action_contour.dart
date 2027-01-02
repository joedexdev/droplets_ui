import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';

bool _isCapsule(DropletCohesionShape shape) {
  final r = shape.bounds.height / 2;
  final c = shape.corners;
  return shape.bounds.width >= shape.bounds.height &&
      c.topLeft.x >= r &&
      c.topRight.x >= r &&
      c.bottomLeft.x >= r &&
      c.bottomRight.x >= r;
}

/// Traces the smooth-min zero contour for action-button shapes symmetric about
/// one horizontal axis within [size], without overlapping alpha plates or
/// pretending to refract a backdrop.
Path dropletActionContourPath(DropletCohesionGeometry geometry, Size size) {
  final path = Path();
  if (size.isEmpty || !size.isFinite) return path;
  final shapes = geometry.shapes;
  final k = geometry.smoothness;
  if (k == 0) {
    // Exact disconnected/merged endpoints without polygon approximation.
    if (shapes.length > 1 && shapes.first.bounds.overlaps(shapes.last.bounds)) {
      Path? union;
      for (final shape in shapes) {
        final next = Path()..addRRect(shape.corners.toRRect(shape.bounds));
        union = union == null
            ? next
            : Path.combine(PathOperation.union, union, next);
      }
      return union ?? path;
    }
    for (final shape in shapes) {
      path.addRRect(shape.corners.toRRect(shape.bounds));
    }
    return path;
  }
  final firstBounds = shapes.first.bounds;
  final centerY = firstBounds.top + firstBounds.height / 2;
  assert(
    shapes.every((s) => (s.bounds.center.dy - centerY).abs() < 1e-6),
    'Action contour shapes must share one horizontal centerline.',
  );
  final bounds = geometry.bounds;
  final left = math.max(0.0, bounds.left);
  final right = math.min(size.width, bounds.right);
  if (left >= right) return path;
  final top = math.min(
    math.min(centerY, size.height - centerY),
    math.max(centerY - bounds.top, bounds.bottom - centerY),
  );
  if (top <= 0) return path;
  final lastBounds = shapes.last.bounds;
  final firstCenterX = firstBounds.center.dx;
  final lastCenterX = lastBounds.center.dx;
  final sampler = _ContourColumn(geometry, firstBounds, lastBounds);
  final samples = <double>{
    left,
    right,
    for (var i = 1; i < 128; i++) left + (right - left) * i / 128,
    for (final s in shapes) ...[
      s.bounds.left,
      s.bounds.left + s.bounds.width / 2.0,
      s.bounds.right,
    ],
    (firstCenterX + lastCenterX) / 2,
  }.where((x) => x >= left && x <= right).toList()..sort();
  final upper = <Offset>[];
  void flush() {
    if (upper.length < 2) {
      upper.clear();
      return;
    }
    path.moveTo(upper.first.dx, upper.first.dy);
    for (var i = 1; i < upper.length; i++) {
      final p = upper[i];
      path.lineTo(p.dx, p.dy);
    }
    for (var i = upper.length - 1; i >= 0; i--) {
      final p = upper[i];
      path.lineTo(p.dx, 2 * centerY - p.dy);
    }
    path.close();
    upper.clear();
  }

  double edge(double a, double b) {
    sampler.setX(a);
    final insideA = sampler.distance(0) <= 0;
    for (var i = 0; i < 12; i++) {
      final mid = (a + b) / 2;
      sampler.setX(mid);
      if ((sampler.distance(0) <= 0) == insideA) {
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
    sampler.setX(x);
    final inside = sampler.distance(0) <= 0;
    if (inside != wasInside) {
      upper.add(Offset(edge(prior, x), centerY));
      if (!inside) flush();
      sampler.setX(x);
    }
    if (inside) {
      var lo = 0.0, hi = top;
      for (var i = 0; i < 12; i++) {
        final mid = (lo + hi) / 2;
        if (sampler.distance(mid) <= 0) {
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

// Reuse the horizontal distance for all twelve steps down each column.
// Narrow buttons can have a vertical capsule and use the general field.
final class _ContourColumn {
  _ContourColumn(this.geometry, Rect a, Rect b)
    : capsules =
          geometry.shapes.length == 2 && geometry.shapes.every(_isCapsule),
      k = geometry.smoothness,
      centerY = a.center.dy,
      x1 = a.center.dx,
      x2 = b.center.dx,
      width1 = a.width / 2,
      width2 = b.width / 2,
      r1 = a.height / 2,
      r2 = b.height / 2;

  final DropletCohesionGeometry geometry;
  final bool capsules;
  final double k, centerY, x1, x2, width1, width2, r1, r2;
  double column = 0, dx1Squared = 0, dx2Squared = 0;

  void setX(double x) {
    if (!capsules) {
      column = x;
      return;
    }
    final a = math.max(0.0, (x - x1).abs() - width1 + r1);
    final b = math.max(0.0, (x - x2).abs() - width2 + r2);
    dx1Squared = a * a;
    dx2Squared = b * b;
  }

  double distance(double dy) {
    if (!capsules) return geometry.distanceTo(Offset(column, centerY + dy));
    final yy = dy * dy;
    final a = math.sqrt(dx1Squared + yy) - r1;
    final b = math.sqrt(dx2Squared + yy) - r2;
    final h = (.5 + .5 * (b - a) / k).clamp(0.0, 1.0);
    return b * (1 - h) + a * h - k * h * (1 - h);
  }
}
