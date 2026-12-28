import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'droplet_cohesion_surface.dart';

/// The three pinned popup outline families. Grow has one body, morph
/// absorbs the trigger, stretch retains a trigger and releases a neck.
enum DropletAnchoredUnfoldKind { morph, grow, stretch }

/// Local geometry for one bounded anchor-to-panel optical body. The leading
/// dimension, cross dimension and corner progress follow independent springs.
/// The smaller attached shape remains connected to the main shape; it merges
/// through the actual cohesion SDF, not a painted connector.
///
/// Pinned glass-popup.tsx:628–661 / engine.ts MORPH. Native placement owns
/// the final rectangle, so this also works for flipped and offset panels.
@immutable
final class DropletAnchoredUnfoldGeometry {
  const DropletAnchoredUnfoldGeometry({
    required this.anchor,
    required this.panel,
    required this.lead,
    required this.cross,
    required this.calm,
    required this.drop,
    required this.opening,
    this.panelRadius = 26,
    this.fromTop = false,
    this.recoil = 0,
    this.kind = DropletAnchoredUnfoldKind.morph,
    this.anchorRadius,
    this.stretchBridge,
    this.stretchRecoil = 0,
  });

  final Rect anchor, panel;
  final double lead, cross, calm, drop, panelRadius, recoil;
  final bool opening, fromTop;
  final DropletAnchoredUnfoldKind kind;
  final double? anchorRadius;

  /// Actual independent GOOEY coordinates, supplied by the stretch engine.
  /// Null preserves the legacy scalar geometry for explicit callers.
  final double? stretchBridge;
  final double stretchRecoil;

  double get _lead => lead.clamp(0.0, 1.08);
  double get _cross => cross.clamp(0.0, 1.12);
  double get _calm => calm.clamp(0.0, 1.0);
  static double _mix(double a, double b, double t) => a + (b - a) * t;

  static double smooth(double a, double b, double value) {
    final t = ((value - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// The actual primary panel geometry, in the same coordinates as anchor.
  Rect get body {
    if (kind == DropletAnchoredUnfoldKind.grow) {
      final apartY =
          panel.top >= anchor.bottom - .5 || panel.bottom <= anchor.top + .5;
      final apartX =
          panel.left >= anchor.right - .5 || panel.right <= anchor.left + .5;
      final offX = (panel.center.dx - anchor.center.dx).abs() / panel.width;
      final offY = (panel.center.dy - anchor.center.dy).abs() / panel.height;
      final alongY = apartY == apartX ? offY >= offX : apartY;
      final p = _lead;
      double ease(bool leads) => p >= 1
          ? p
          : leads
          ? 1 - math.pow(1 - p, 1.6).toDouble()
          : math.pow(p, 1.4).toDouble();
      final x = ease(!alongY), y = ease(alongY);
      return Rect.fromCenter(
        center: Offset(
          _mix(anchor.center.dx, panel.center.dx, x),
          _mix(anchor.center.dy, panel.center.dy, y),
        ),
        width: math.max(1.0, _mix(anchor.width, panel.width, x)),
        height: math.max(1.0, _mix(anchor.height, panel.height, y)),
      );
    }
    if (kind == DropletAnchoredUnfoldKind.stretch) {
      final p = _lead;
      final down = _stretchDirection > 0;
      final dir = down ? 1.0 : -1.0;
      final edge = down ? anchor.bottom : anchor.top;
      final near = _mix(
        edge - dir * 6,
        (down ? panel.top : panel.bottom) - dir * 11 * _neck,
        smooth(0, stretchBridge == null ? .68 : .3, p),
      );
      final far = _mix(edge - dir, down ? panel.bottom : panel.top, p);
      final width = math.max(
        1.0,
        _mix(anchor.width * .6, panel.width, p) * (1 - .012 * _recoil),
      );
      return Rect.fromCenter(
        center: Offset(
          _mix(anchor.center.dx, panel.center.dx, p),
          (near + far) / 2,
        ),
        width: width,
        height: math.max(1.0, (far - near).abs()),
      );
    }
    final tall =
        (panel.height - anchor.height).abs() >=
        (panel.width - anchor.width).abs();
    final x = tall ? _cross : _lead;
    final y = tall ? _lead : _cross;
    // MORPH.throw is quantized to 1/128, as in the source. Keep the
    // remaining drop on reversal so an interrupted opening cannot jump.
    final way = fromTop ? 1.0 : -1.0;
    final thrown = way * 80 * (recoil * 128).round() / 128;
    final departure = way * 60 * math.max(0.0, _lead.clamp(0.0, 1.0) - drop);
    return Rect.fromCenter(
      center: Offset(
        _mix(anchor.center.dx, panel.center.dx, x),
        _mix(anchor.center.dy + thrown, panel.center.dy, y) - departure,
      ),
      width: math.max(1.0, _mix(anchor.width, panel.width, x)),
      height: math.max(1.0, _mix(anchor.height, panel.height, y)),
    );
  }

  double get _neck =>
      stretchBridge?.clamp(0.0, 1.1) ?? (1 - smooth(.1, .85, _lead));

  double get _recoil =>
      stretchBridge == null ? 0 : (stretchRecoil * 128).roundToDouble() / 128;

  double get _stretchDirection =>
      (stretchBridge == null
          ? panel.center.dy >= anchor.center.dy
          : panel.top >= anchor.top)
      ? 1.0
      : -1.0;

  /// Pinned glass-popup.tsx:562–622. Static native foreground is retained;
  /// the optical trigger sags and squeezes independently of that layout.
  Rect get stretchTrigger {
    if (stretchBridge == null) return anchor;
    final hold = _neck * smooth(0, .6, _lead);
    return Rect.fromCenter(
      center: anchor.center + Offset(0, _stretchDirection * 6 * hold),
      width: math.max(1.0, anchor.width - 3 * hold + 6.4 * _recoil),
      height: math.max(1.0, anchor.height + 2 * hold - 4 * _recoil),
    );
  }

  double get _stretchSoftness {
    final small = 1 - smooth(2, 2.4, anchor.width / anchor.height);
    final dir = _stretchDirection;
    final extension =
        dir *
        ((dir > 0 ? body.bottom : body.top) -
            (dir > 0 ? anchor.bottom : anchor.top));
    return _mix(50, 14, small) * _neck * smooth(0, 90, extension);
  }

  /// Same facing-edge criterion used by the pinned snap impulse. The SDF
  /// itself remains the renderer's real smooth-min union, not a drawn neck.
  bool get stretchJoined {
    if (kind != DropletAnchoredUnfoldKind.stretch || _lead <= .0001) {
      return false;
    }
    final dir = _stretchDirection;
    final gap =
        dir *
        ((dir > 0 ? body.top : body.bottom) -
            (dir > 0 ? stretchTrigger.bottom : stretchTrigger.top));
    return math.max(_stretchSoftness, .05) > 2 * math.max(gap, 0.0);
  }

  double get radius {
    final half = body.shortestSide / 2;
    final initial = anchorRadius ?? anchor.shortestSide / 2;
    if (kind == DropletAnchoredUnfoldKind.grow) {
      final p = _lead.clamp(0.0, 1.0);
      final own = _mix(initial, math.min(panelRadius, half), p);
      final round = math.min(half, math.max(own, .68 * half));
      return math.min(half, _mix(own, round, 1 - smooth(.35, .8, p)));
    }
    if (kind == DropletAnchoredUnfoldKind.stretch) {
      return math.min(half, _mix(panelRadius, panelRadius * 1.8, _neck));
    }
    return math.min(half, _mix(half, panelRadius, smooth(.3, 1, _calm)));
  }

  double get shadowProgress {
    final rect = body;
    final growth = kind == DropletAnchoredUnfoldKind.stretch
        ? (_stretchDirection > 0
              ? rect.bottom - anchor.bottom
              : anchor.top - rect.top)
        : math.max(rect.width - anchor.width, rect.height - anchor.height);
    return smooth(0, 48, growth);
  }

  double get contentBlur => kind == DropletAnchoredUnfoldKind.morph
      ? 5.5 * (1 - smooth(0, 1, _calm))
      : 6 * (1 - contentOpacity);

  // Pinned MORPH.zoom. Follow the body in both dimensions while keeping
  // text stretch within six percent of the geometric mean.
  Offset get contentScale {
    if (kind != DropletAnchoredUnfoldKind.morph || panel.isEmpty) {
      return const Offset(1, 1);
    }
    final rect = body;
    final x = rect.width / panel.width, y = rect.height / panel.height;
    final mean = math.sqrt(x * y);
    double limit(double ratio) =>
        ratio.clamp(mean / 1.06, mean * 1.06).clamp(.1, 1.5);
    final zoom = Offset(limit(x), limit(y));
    // glass-popup.tsx ride(): the list keeps fitting into the animated
    // corners until all four springs have settled, not just the corners.
    if ((lead - 1).abs() < .001 &&
        (cross - 1).abs() < .001 &&
        calm > .999 &&
        drop > .9995) {
      return const Offset(1, 1);
    }
    if (_calm == 0) return zoom;
    // glass-popup.tsx fitIn: fit the centered padded list inside the
    // rounded glass instead of cutting off the first and last rows.
    final inset = fromTop ? 6.0 : 16.0;
    final w = (panel.width / 2 - inset) * zoom.dx;
    final h = (panel.height / 2 - inset) * zoom.dy;
    final r = radius;
    bool inside(double k) {
      final dx = math.max(0.0, k * w - rect.width / 2 + r);
      final dy = math.max(0.0, k * h - rect.height / 2 + r);
      return dx * dx + dy * dy <= (r + .5) * (r + .5);
    }

    if (inside(1)) return zoom;
    var low = .2, high = 1.0;
    for (var i = 0; i < 12; i++) {
      final mid = (low + high) / 2;
      if (inside(mid)) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return zoom * low;
  }

  double get contentOpacity => switch (kind) {
    DropletAnchoredUnfoldKind.grow => smooth(.4, .9, _lead),
    DropletAnchoredUnfoldKind.stretch => smooth(.85, 1, _lead),
    DropletAnchoredUnfoldKind.morph => smooth(0, .75, _calm),
  };

  /// Conservative paint envelope, clipped by the host's source and viewport.
  static Rect envelope(Rect anchor, Rect panel) => anchor
      .expandToInclude(panel)
      .inflate(84 + .12 * math.max(panel.longestSide, anchor.longestSide));

  DropletCohesionGeometry geometry({Offset origin = Offset.zero}) {
    final primary = DropletCohesionShape.roundedRect(
      body.shift(-origin),
      corners: BorderRadius.circular(radius),
    );
    if (kind == DropletAnchoredUnfoldKind.grow) {
      return DropletCohesionGeometry(
        shapes: [primary],
        smoothness: 0,
        opticalFrame: primary.bounds,
      );
    }
    if (kind == DropletAnchoredUnfoldKind.stretch) {
      final trigger = DropletCohesionShape.roundedRect(
        stretchTrigger.shift(-origin),
        corners: BorderRadius.circular(
          math.min(
            stretchTrigger.shortestSide / 2,
            anchorRadius ?? stretchTrigger.shortestSide / 2,
          ),
        ),
      );
      if (_lead <= .0001) {
        return DropletCohesionGeometry(
          shapes: [trigger],
          smoothness: 0,
          opticalFrame: trigger.bounds,
        );
      }
      // Real smooth-min coupling between the facing edges, falling to a
      // hard union as the list lets go. No fake painted bridge.
      final softness = _stretchSoftness;
      return DropletCohesionGeometry(
        shapes: [trigger, primary],
        smoothness: softness,
        opticalFrame: trigger.bounds.expandToInclude(primary.bounds),
      );
    }
    final p = _calm;
    if (p <= .0001 || p >= .9999) {
      return DropletCohesionGeometry(
        shapes: [primary],
        smoothness: 0,
        opticalFrame: primary.bounds,
      );
    }

    // Keep an attached, progressively absorbed remnant of the trigger. Both
    // inscribed circles overlap even when native collision placement shifts
    // the panel away from the anchor. This bounds the neck and prevents an
    // unrelated floating blob in the gap between the two controls.
    final remnantSize = Size(
      anchor.width * (1 - .75 * p),
      anchor.height * (1 - .75 * p),
    );
    final towardsAnchor = anchor.center - body.center;
    final distance = towardsAnchor.distance;
    final maximum = body.shortestSide / 2 + remnantSize.shortestSide * .20;
    final center = distance == 0
        ? body.center
        : body.center +
              towardsAnchor *
                  (math.min(distance * (1 - p), maximum) / distance);
    final remnant = DropletCohesionShape.roundedRect(
      Rect.fromCenter(
        center: center - origin,
        width: remnantSize.width,
        height: remnantSize.height,
      ),
      corners: BorderRadius.circular(remnantSize.shortestSide / 2),
    );
    return DropletCohesionGeometry(
      shapes: [primary, remnant],
      smoothness: 18 * math.sin(math.pi * p),
      opticalFrame: primary.bounds,
    );
  }
}
