import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';
import '../physics/droplet_motion.dart';

/// Internal bounded Search geometry from pinned GlassSearch + BUD.
/// Five core shape slots include the body and up to four reference droplets.
final class DropletSearchGeometry {
  static const height = 48.0, gap = 8.0, stride = height + gap;
  static const bodyMin = 120.0;
  static const maxDroplets = DropletCohesionGeometry.maxShapes - 1;
  static const bodySpring = DropletSpringSpec(omega: 9, zeta: .6);
  static const outSpring = DropletSpringSpec(omega: 10.8, zeta: .75);
  static const inSpring = DropletSpringSpec(omega: 31.46, zeta: 1);
  static const meltDuration = Duration(milliseconds: 91);
  static const meltSeconds = .091;

  static int fit(double width, int layers) {
    final count = math.min(
      maxDroplets,
      math.min(layers, ((width - bodyMin) / stride).floor()),
    );
    return count < 2 ? 0 : count;
  }

  static double delay(int index) =>
      .117 + (index == 0 ? 0 : .05 + (index - 1) * .02);

  static double _smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  /// Source treats every zeta >= .9995 as a critical spring; retain
  /// that approximation rather than exact overdamped closing here.
  static DropletSpringSpec heightSpring(bool open, bool quick) {
    final mass = quick
        ? 1.0
        : open
        ? 7.0
        : 4.0;
    final stiffness = quick ? (open ? 545.0 : 841.0) : (open ? 586.0 : 307.0);
    final damping = quick ? (open ? 47.0 : 58.0) : 132.0;
    return DropletSpringSpec(
      omega: math.sqrt(stiffness / mass),
      zeta: math.min(1.0, damping / (2 * math.sqrt(stiffness * mass))),
    );
  }

  DropletSearchGeometry({
    required this.size,
    required this.count,
    required double bodyProgress,
    required List<double> drops,
    required double closing,
    required this.rtl,
  }) {
    assert(count >= 0 && count <= maxDroplets && drops.length >= count);
    final room = count * stride;
    // The reference canvas is larger than its host. Keep this local
    // field within the supplied viewport and cap overshoot at its edge.
    bodyWidth = (size.width - room * bodyProgress.clamp(0.0, 1.2)).clamp(
      math.min(bodyMin, size.width),
      size.width,
    );
    final body = Rect.fromLTWH(
      rtl ? size.width - bodyWidth : 0,
      0,
      bodyWidth,
      size.height,
    );
    final shapes = [
      DropletCohesionShape.roundedRect(
        body,
        corners: BorderRadius.circular(height / 2),
      ),
    ];
    final first = size.width - room + gap + height / 2;
    double softness = 0;
    for (var i = 0; i < count; i++) {
      final d = drops[i].clamp(0.0, 1.06);
      final scale = _lerp(.35, 1, _smooth(0, .55 + i * .05, d));
      final rest = first + i * stride;
      final x = _lerp(
        _lerp(first, rest, .5),
        rest,
        d,
      ).clamp(height * scale / 2, size.width - height * scale / 2);
      final center = Offset(rtl ? size.width - x : x, height / 2);
      final iconFocus = ((d - .7) / (.99 - .7)).clamp(0.0, 1.0);
      droplets.add((center: center, scale: scale, focus: iconFocus));
      if (d <= .001) continue;
      shapes.add(
        DropletCohesionShape.circle(center: center, radius: height * scale / 2),
      );
      softness = math.max(
        softness,
        height *
            .26 *
            _smooth(0, .15, d) *
            (1 - _smooth(.8, 1, d)) *
            (1 - .6 * closing),
      );
    }
    // Core supports a single smooth-min softness, not one for each fold.
    // Keep the rest-height unit stable even as the field grows.
    geometry = DropletCohesionGeometry(
      shapes: shapes,
      smoothness: softness,
      opticalFrame: Rect.fromCenter(
        center: body.center,
        width: body.width,
        height: height,
      ),
    );
  }

  final Size size;
  final int count;
  final bool rtl;
  late final double bodyWidth;
  late final DropletCohesionGeometry geometry;
  final droplets = <({Offset center, double scale, double focus})>[];

  /// One non-refracting SDF contour for an absent/unsupported source.
  /// At every x, all of our axis-aligned shapes intersect the header's
  /// centerline if they intersect at all. Trace the top and bottom edges.
  Path contour() {
    final shapes = geometry.shapes;
    if (geometry.smoothness == 0) {
      Path? result;
      for (final shape in shapes) {
        final path = Path()..addRRect(shape.corners.toRRect(shape.bounds));
        result = result == null
            ? path
            : Path.combine(PathOperation.union, result, path);
      }
      return result!;
    }
    final k = geometry.smoothness;
    final rounded = [
      for (final s in shapes)
        (
          center: s.bounds.center,
          halfW: s.bounds.width / 2,
          halfH: s.bounds.height / 2,
          r: math.min(s.corners.topLeft.x, s.bounds.shortestSide / 2),
        ),
    ];
    double distance(double x, double y) {
      double d = double.infinity;
      for (final s in rounded) {
        final dx = (x - s.center.dx).abs() - s.halfW + s.r;
        final dy = (y - s.center.dy).abs() - s.halfH + s.r;
        final b =
            math.sqrt(
              math.pow(math.max(0.0, dx), 2) + math.pow(math.max(0.0, dy), 2),
            ) +
            math.min(0.0, math.max(dx, dy)) -
            s.r;
        if (!d.isFinite) {
          d = b;
          continue;
        }
        final h = (.5 + .5 * (b - d) / k).clamp(0.0, 1.0);
        d = _lerp(b, d, h) - k * h * (1 - h);
      }
      return d;
    }

    const mid = height / 2;
    final path = Path();
    final upper = <Offset>[], lower = <Offset>[];
    void flush() {
      if (upper.length > 1) {
        path.moveTo(upper.first.dx, upper.first.dy);
        for (final p in upper.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        for (final p in lower.reversed) {
          path.lineTo(p.dx, p.dy);
        }
        path.close();
      }
      upper.clear();
      lower.clear();
    }

    double edge(double x, double a, double b) {
      final insideA = distance(x, a) <= 0;
      for (var i = 0; i < 10; i++) {
        final m = (a + b) / 2;
        if ((distance(x, m) <= 0) == insideA) {
          a = m;
        } else {
          b = m;
        }
      }
      return (a + b) / 2;
    }

    final xs = <double>{
      for (var i = 0; i <= 128; i++) size.width * i / 128,
      for (final s in shapes) ...[
        s.bounds.left.clamp(0.0, size.width),
        s.bounds.center.dx,
        s.bounds.right.clamp(0.0, size.width),
      ],
    }.toList()..sort();
    var prev = xs.first;
    var inside = false;
    for (final x in xs) {
      final hit = distance(x, mid) <= 0;
      if (hit != inside) {
        var a = prev, b = x;
        for (var i = 0; i < 10; i++) {
          final m = (a + b) / 2;
          if ((distance(m, mid) <= 0) == inside) {
            a = m;
          } else {
            b = m;
          }
        }
        final p = Offset((a + b) / 2, mid);
        upper.add(p);
        lower.add(p);
        if (!hit) flush();
      }
      if (hit) {
        upper.add(Offset(x, edge(x, mid, -k)));
        lower.add(Offset(x, edge(x, mid, size.height + k)));
      }
      inside = hit;
      prev = x;
    }
    flush();
    return path;
  }
}
