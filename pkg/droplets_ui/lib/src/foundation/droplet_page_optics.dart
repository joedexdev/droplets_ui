// Isolated CPU reference for page optics. No Flutter or image ownership.
// Upstream MIT: bilalgursen/liquid-glass, pinned
// 54339a38f2c8df4fd52243ece1e813cc4eeeaa86.
import 'dart:math' as math;

typedef PagePoint = ({double x, double y});
typedef PageRect = ({double left, double top, double width, double height});

double pageUnit(double value) => value.clamp(0.0, 1.0);
double pageSmooth(double a, double b, double value) {
  final t = pageUnit((value - a) / (b - a));
  return t * t * (3 - 2 * t);
}

double _square(double x) => x * x;
double _length(double x, double y) => math.sqrt(x * x + y * y);
double _mix(double a, double b, double t) => a + (b - a) * t;
double _pow(double x, double y) => math.pow(x, y).toDouble();

double pageWaveReach(PageWaveField field, PagePoint origin, double tilt) {
  final squash = field.ring ? 1.0 : 1.4;
  final cs = math.cos(tilt), sn = math.sin(tilt);
  final w = field.width / field.scale, h = field.height / field.scale;
  var reach = 0.0;
  for (var i = 0; i < 4; i++) {
    final dx = ((i & 1) == 0 ? 0.0 : w) - origin.x;
    final dy = ((i & 2) == 0 ? 0.0 : h) - origin.y;
    reach = math.max(
      reach,
      _length((cs * dx + sn * dy) * squash, -sn * dx + cs * dy),
    );
  }
  return reach;
}

// Explicit finite bounds keep the CPU oracle out of overflow/degenerate
// domains. These are implementation safety limits, not upstream constants.
const double pageMaxExtent = 16384;
const int pageMaxSourcePixels = 9000000;
void _number(double value, double min, double max, String name) {
  if (!value.isFinite || value < min || value > max) {
    throw ArgumentError.value(value, name, 'Expected finite $min..$max');
  }
}

void _point(PagePoint p) {
  _number(p.x, -pageMaxExtent * 4, pageMaxExtent * 4, 'x');
  _number(p.y, -pageMaxExtent * 4, pageMaxExtent * 4, 'y');
}

void _rect(PageRect r) {
  _point((x: r.left, y: r.top));
  _number(r.width, 1e-6, pageMaxExtent, 'width');
  _number(r.height, 1e-6, pageMaxExtent, 'height');
}

/// Metadata for a caller-owned, immutable full-viewport snapshot. [identity]
/// is a fresh token for every capture; it is NOT the image itself.
/// A renderer must separately retain and release actual image handles.
/// No implicit sampling of the live foreground or arbitrary scene.
final class PageOpticalSource {
  PageOpticalSource({
    required this.identity,
    required this.logicalWidth,
    required this.logicalHeight,
    required this.pixelWidth,
    required this.pixelHeight,
  }) {
    _number(logicalWidth, 1, pageMaxExtent, 'logicalWidth');
    _number(logicalHeight, 1, pageMaxExtent, 'logicalHeight');
    if (pixelWidth < 1 ||
        pixelHeight < 1 ||
        pixelWidth > pageMaxSourcePixels ||
        pixelHeight > pageMaxSourcePixels ~/ pixelWidth) {
      throw ArgumentError('Snapshot exceeds the per-source pixel budget.');
    }
  }

  final Object identity;
  final double logicalWidth, logicalHeight;
  final int pixelWidth, pixelHeight;

  bool matchesViewport(PageOpticalSource other) =>
      logicalWidth == other.logicalWidth &&
      logicalHeight == other.logicalHeight;

  /// Normalized full snapshot coordinates; clamp like gather's texture read.
  PagePoint uv(PagePoint logical) {
    _point(logical);
    return (
      x: pageUnit(logical.x / logicalWidth),
      y: pageUnit(logical.y / logicalHeight),
    );
  }
}

/// Gather constants and field geometry from glass-gather.ts:59–76,
/// 320–330, 386–400. All distances are logical output pixels.
final class PageGatherField {
  PageGatherField({
    required this.viewportWidth,
    required this.viewportHeight,
    required this.origin,
    double span = 420,
    this.above = 0,
    this.haze = 16,
    this.keep,
    double keepRadius = 0,
  }) : span = math.max(120, span),
       keepRadius = keep == null
           ? 0
           : math.min(keepRadius, math.min(keep.width, keep.height) / 2) {
    _number(viewportWidth, 1, pageMaxExtent, 'viewportWidth');
    _number(viewportHeight, 1, pageMaxExtent, 'viewportHeight');
    _number(origin.x, 0, viewportWidth, 'origin.x');
    _number(origin.y, 0, viewportHeight, 'origin.y');
    _number(span, 0, pageMaxExtent, 'span');
    _number(above, 0, viewportHeight, 'above');
    _number(haze, 0, 256, 'haze');
    _number(keepRadius, 0, pageMaxExtent, 'keepRadius');
    if (keep != null) _rect(keep!);
  }

  final double viewportWidth, viewportHeight, span, above, haze, keepRadius;
  final PagePoint origin;
  final PageRect? keep;
  double get reach => span * 1.15;
  double get scale => (span / 600).clamp(.25, 1.0);
  double get crestWidth => .5 * reach / math.sqrt(28);

  /// The upstream capture rectangle, clipped to the viewport. A null
  /// rectangle means upstream would decline a field smaller than 8 px.
  PageRect? get bounds {
    final left = math.max(0.0, (origin.x - reach).floorToDouble());
    final top = math.max(
      above.ceilToDouble(),
      (origin.y - reach).floorToDouble(),
    );
    final right = math.min(viewportWidth, (origin.x + reach).ceilToDouble());
    final bottom = math.min(viewportHeight, (origin.y + reach).ceilToDouble());
    if (right - left < 8 || bottom - top < 8) return null;
    return (left: left, top: top, width: right - left, height: bottom - top);
  }

  /// Map a gather texture tap to a complete explicit viewport snapshot.
  /// Upstream page() clamps to the cropped field, not the viewport.
  /// Apply this separately to every spiral/dispersion tap.
  PagePoint sampleUv(PageOpticalSource source, PagePoint tap) {
    if (source.logicalWidth != viewportWidth ||
        source.logicalHeight != viewportHeight) {
      throw ArgumentError('Source does not match gather viewport.');
    }
    _point(tap);
    final box = bounds;
    if (box == null) throw StateError('No gather field to sample.');
    return source.uv((
      x: tap.x.clamp(box.left, box.left + box.width),
      y: tap.y.clamp(box.top, box.top + box.height),
    ));
  }

  /// Upper bound on visible radius, upstream shownWithin:199–214.
  /// The renderer can clip its draw to this radius (+ 1 logical px), but
  /// must still sample the complete source region, not crop to this bound.
  double shownRadius(PageGatherFrame frame) {
    if (frame.ring > 0) return reach;
    final a = frame.gather.abs() * .16;
    final b = frame.haze.abs() * haze * scale;
    final l = .45 * span;
    const shows = .19;
    double most(double d) =>
        d * a * math.exp(-d / l) + b * math.exp(-2 * d / l);
    if (a * l / math.e + b * math.exp(-96 / l) < shows) return 0;
    if (most(reach) >= shows) return reach;
    var lo = math.min(l, reach), hi = reach;
    if (most(lo) < shows) return lo;
    for (var i = 0; i < 24; i++) {
      final mid = (lo + hi) / 2;
      if (most(mid) >= shows) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return hi;
  }

  /// Fragment oracle: glass-gather.ts:134–186. Returns logical sample
  /// coordinates, blur radius and chromatic split (not rendered colors).
  PageGatherSample sample(PagePoint point, PageGatherFrame frame) {
    _point(point);
    _number(frame.front, 0, reach, 'front');
    final box = bounds;
    if (box == null ||
        point.x < box.left ||
        point.y < box.top ||
        point.x >= box.left + box.width ||
        point.y >= box.top + box.height) {
      return (source: point, blur: 0, split: (x: 0, y: 0), shown: 0);
    }
    final dx = point.x - origin.x, dy = point.y - origin.y;
    final dist = _length(dx, dy);
    final nx = dist > .001 ? dx / dist : 0.0;
    final ny = dist > .001 ? dy / dist : 0.0;
    final within = 1 - pageSmooth(.6 * reach, reach, dist);
    final near = math.exp(-dist / (.45 * span));
    final u = (dist - frame.front) / crestWidth;
    final crest = math.exp(-u * u);
    final trough = math.exp(-_square((u + 2.6) / 1.4));
    final ripple = (crest * 22 - trough * 8) * frame.ring * scale;
    final mx = (dx * frame.gather * .16 * near - nx * ripple) * within;
    final my = (dy * frame.gather * .16 * near - ny * ripple) * within;
    final blur =
        (frame.haze *
                haze *
                scale *
                near *
                near *
                pageSmooth(48, 48 + .22 * span, dist) +
            14 * scale * frame.ring * math.exp(-_square((u * .5 + .2) / .9))) *
        within;
    var shown = pageSmooth(.2, 1.2, _length(mx, my) + blur);
    final kept = keep;
    if (kept != null) {
      final qx =
          (point.x - kept.left - kept.width / 2).abs() -
          kept.width / 2 +
          keepRadius;
      final qy =
          (point.y - kept.top - kept.height / 2).abs() -
          kept.height / 2 +
          keepRadius;
      final d =
          _length(math.max(qx, 0), math.max(qy, 0)) +
          math.min(math.max(qx, qy), 0) -
          keepRadius;
      shown *= pageSmooth(-.5, .5, d);
    }
    final split = crest * frame.ring * 2 * scale * within;
    return (
      source: (x: point.x + mx, y: point.y + my),
      blur: blur,
      split: (x: nx * split, y: ny * split),
      shown: shown,
    );
  }
}

typedef PageGatherSample = ({
  PagePoint source,
  double blur,
  PagePoint split,
  double shown,
});

final class PageGatherFrame {
  PageGatherFrame({
    required this.gather,
    required this.haze,
    this.front = 0,
    this.ring = 0,
  }) {
    _number(gather, 0, 2, 'gather');
    _number(haze, 0, 1, 'haze');
    _number(front, 0, pageMaxExtent * 1.15, 'front');
    _number(ring, 0, 2, 'ring');
  }

  final double gather, haze, front, ring;

  /// The standalone 360 ms lean, 220 ms release, 1100 ms ripple.
  /// Exact upstream wall-clock curves (514–529); at the phase boundary
  /// use the analytically reached peak, not a frame-rate-dependent top0.
  static PageGatherFrame? at(
    Duration elapsed,
    double reach, {
    double from = 0,
  }) {
    _number(from, 0, 2, 'from');
    _number(reach, 1e-6, pageMaxExtent * 1.15, 'reach');
    if (elapsed.isNegative) throw ArgumentError.value(elapsed, 'elapsed');
    final t = elapsed.inMicroseconds / 1000;
    if (t < 360) {
      final p = t / 360;
      final lean = from + (1 - from) * pageSmooth(0, 1, p) * p;
      return PageGatherFrame(gather: lean, haze: pageUnit(lean));
    }
    final since = t - 360;
    final k = pageUnit(since / 1100);
    if (k >= 1) return null;
    final lean = _square(math.max(0, 1 - since / 220));
    final front = (.08 + .92 * (1 - _pow(1 - k, 2.4))) * reach;
    final ring =
        _pow(1 - k, 1.2) *
        pageSmooth(0, 140, since) *
        pageSmooth(0, 120, since);
    return PageGatherFrame(gather: lean, haze: lean, front: front, ring: ring);
  }
}

/// Upstream soft() samples: center plus 15 golden-angle spiral offsets.
/// LOD is an oracle value only: Flutter FragmentShader's sampler contract
/// does not provide the upstream custom mip chain. A future implementation
/// must validate a real blur alternative rather than silently ignoring LOD.
List<PagePoint> pageGatherBlurOffsets(double radius) {
  _number(radius, 0, pageMaxExtent, 'radius');
  return [
    (x: 0.0, y: 0.0),
    if (radius >= .4)
      for (var i = 1; i < 16; i++)
        (
          x: math.cos(i * 2.39996) * math.sqrt(i / 16) * radius,
          y: math.sin(i * 2.39996) * math.sqrt(i / 16) * radius,
        ),
  ];
}

double pageGatherLod(double radius, double dpr) {
  _number(radius, 0, pageMaxExtent, 'radius');
  _number(dpr, 1e-6, 2, 'dpr');
  return radius < .4 ? 0 : math.max(0, math.log(radius * dpr / 5) / math.ln2);
}

enum PageWaveFrom { top, bottom, left, right, center }

/// Fixed pinned sweep wave defaults. The upstream sweep suppresses wave
/// anticipation, pull, inhale and gatherGlow (glass-sweep.ts:554, 665–669)
/// because the separate Gather field supplies that phase.
/// No unbounded custom style or particle allocations in this reference.
final class PageWaveField {
  PageWaveField({
    required this.width,
    required this.height,
    required this.origin,
    required this.from,
    this.under,
  }) {
    _number(width, 1, pageMaxExtent, 'width');
    _number(height, 1, pageMaxExtent, 'height');
    _number(origin.x, 0, width, 'origin.x');
    _number(origin.y, 0, height, 'origin.y');
    if (under != null) _rect(under!);
    // Upstream vertical source width would be negative on tiny viewports.
    // Reject rather than silently change the pinned geometry.
    if (!ring && !sideways && width <= 48 * scale) {
      throw ArgumentError('Viewport too narrow for upstream wave source.');
    }
  }

  final double width, height;
  final PagePoint origin;
  final PageWaveFrom from;
  final PageRect? under;
  bool get ring => from == PageWaveFrom.center;
  bool get sideways => from == PageWaveFrom.left || from == PageWaveFrom.right;
  bool get flipX => from == PageWaveFrom.right;
  bool get flipY => from == PageWaveFrom.top;
  double get scale => math.sqrt(width * height / (393 * 852)).clamp(.6, 2.2);
  double get travel => ring ? 3.43 : 2.28;
  double get duration => ring ? 3.93 : 3.12; // duration(style), AT_ONCE.
  double get swell => ring ? 13.2 : 22;
  double get lensWidth => ring ? 90 : 150;
  double get amplitude => ring ? 20.4 : 34;
  double get aberration => ring ? 0 : .78;
  double get blur => ring ? 10.8 : 18;
  double get blurAhead => ring ? 54 : 90;
  double get blurBehind => ring ? 144 : 240;

  PagePoint _design(PagePoint point) => (
    x: (flipX ? width - point.x : point.x) / scale,
    y: (flipY ? height - point.y : point.y) / scale,
  );
  PagePoint _logical(PagePoint point) => (
    x: flipX ? width - point.x * scale : point.x * scale,
    y: flipY ? height - point.y * scale : point.y * scale,
  );

  /// Upstream wave side() clamps taps half a design unit from the edge.
  /// This maps the unmirrored logical tap to a full viewport snapshot.
  PagePoint sampleUv(PageOpticalSource source, PagePoint tap) {
    if (source.logicalWidth != width || source.logicalHeight != height) {
      throw ArgumentError('Source does not match wave viewport.');
    }
    _point(tap);
    final dx = math.min(.5 * scale, width / 2);
    final dy = math.min(.5 * scale, height / 2);
    return source.uv((
      x: tap.x.clamp(dx, width - dx),
      y: tap.y.clamp(dy, height - dy),
    ));
  }

  /// Source geometry in mirrored design coordinates (glass-sweep.ts:656–693).
  PageRect get source {
    final p = _design(origin);
    if (ring) {
      final r = under;
      if (r != null) {
        return (
          left: r.left / scale,
          top: r.top / scale,
          width: r.width / scale,
          height: r.height / scale,
        );
      }
      return (left: p.x - 29, top: p.y - 29, width: 58, height: 58);
    }
    if (sideways) {
      final length = math.min(height / scale * .5, 240.0);
      return (left: -20, top: p.y - length / 2, width: 40, height: length);
    }
    final length = math.min(width / scale - 48, 345.0);
    return (
      left: p.x - length / 2,
      top: height / scale - 20,
      width: length,
      height: 40,
    );
  }

  /// waveFront:405–479, specialized to the upstream sweep's no-focus,
  /// AT_ONCE configuration. Radius, tilt and spine remain in design units.
  PageWaveFront at(Duration elapsed) {
    if (elapsed.isNegative) throw ArgumentError.value(elapsed, 'elapsed');
    final t = math.min(duration, elapsed.inMicroseconds / 1000000);
    final x = pageUnit(t / travel);
    final moved = _bezier(x, .22, 1, .36, 1);
    final src = source;
    final ox = src.left + src.width / 2, oy = src.top + src.height / 2;
    final start = math.min(src.width, src.height) / 2;
    final length = sideways ? src.height : src.width;
    final tilt = sideways ? math.pi / 2 : 0.0;
    final squash = ring ? 1.0 : 1.4;
    final reach = pageWaveReach(this, (x: ox, y: oy), tilt);
    final crossed = reach + (swell + 60) * squash;
    final radius = _mix(start, crossed + 100, moved);
    final settling = 1 - pageSmooth(.2, .55, x);
    return (
      origin: (x: ox, y: oy),
      time: t,
      tilt: tilt,
      radius: radius,
      spine: ring
          ? 0
          : math.max(0, length / 2 - start) * (1 - pageSmooth(0, .45, moved)),
      squash: 1 + (squash - 1) * pageSmooth(0, .5, moved),
      energy: pageSmooth(0, .05, x) * settling,
      swell: swell * pageSmooth(0, .3, moved),
      glow: pageSmooth(0, .07, x) * settling,
      hold: ring ? start : 0,
      moved: moved,
      launched: t > 0,
      hasCleared: radius > crossed,
      done: t >= duration,
    );
  }

  /// CPU lens oracle for wave-renderer.ts:130–160, 278–319. Use [at]
  /// to obtain a matching front. Distances and blur returned in logical
  /// units; oldCover is old-screen mixing weight. Ownership is the
  /// transparent-overlay formula, floor=0 and caller-supplied release
  /// in design units (upstream sweep uses 60 + swell + 12).
  /// Includes the band alpha and progressive blur mix weights; palette,
  /// rim, particles and image filtering are NOT implemented.
  PageWaveSample sample(
    PagePoint point,
    PageWaveFront front, {
    bool twoSources = true,
    double release = 0,
  }) {
    _number(point.x, 0, width, 'point.x');
    _number(point.y, 0, height, 'point.y');
    _number(release, 0, pageMaxExtent, 'release');
    if (front.done) {
      return (
        source: point,
        split: (x: 0, y: 0),
        blur: 0,
        oldCover: 0,
        ownership: 0,
        distance: 0,
        bandAlpha: 0,
        nearMix: 0,
        farMix: 0,
      );
    }
    final p = _design(point);
    final rawX = p.x - front.origin.x, rawY = p.y - front.origin.y;
    final cs = math.cos(front.tilt), sn = math.sin(front.tilt);
    final qx = cs * rawX + sn * rawY, qy = -sn * rawX + cs * rawY;
    final mx = qx * front.squash;
    final vx = math.max(mx.abs() - front.spine, 0.0);
    final l = math.max(_length(vx, qy), .001);
    final gx = vx * qx.sign * front.squash / l, gy = qy / l;
    final g = math.max(_length(gx, gy), .001);
    final a = ring ? math.atan2(qy, qx) : mx * .0058;
    final bend = ring
        ? .62 * math.sin(2 * a + front.time * 1.1) +
              .38 * math.sin(3 * a - front.time * 1.5 + 1.7)
        : .62 * math.sin(a + front.time * 1.1) +
              .38 * math.sin(a * 2.1 - front.time * 1.5 + 1.7);
    final d = (l - front.radius) / g + front.swell * bend;
    final nx = cs * gx / g - sn * gy / g, ny = sn * gx / g + cs * gy / g;
    final held = front.hold > 0
        ? pageSmooth(front.hold * .9, front.hold * 1.8, _length(rawX, rawY))
        : 1.0;
    final u = d / (lensWidth * (d > 0 ? .85 : 1.5));
    final lift = front.energy * amplitude * math.exp(-u * u) * held;
    final sx = nx * lift, sy = ny * lift;
    final bu = d / (d > 0 ? blurAhead : blurBehind);
    final blurRadius = front.energy * blur * math.exp(-bu * bu) * held;
    // Upstream mixes sharp/near/far images; near sigma is supplied by the
    // renderer. Expose weights separately via waveBlurMix below.
    final split = _length(sx, sy) * aberration;
    final cover = front.launched ? pageSmooth(-60, 60, d) : 1.0;
    var own = math.max(
      math.max(
        pageSmooth(.03, .4, _length(sx, sy)),
        pageSmooth(.03, .4, split),
      ),
      pageSmooth(0, .6, blurRadius),
    );
    final kept = release > 0 ? pageSmooth(-release - 40, -release, d) : 1.0;
    if (twoSources) own = math.max(own, (1 - pageSmooth(.9, 1, cover)) * kept);
    final lead = ring ? 78.0 : 130.0, tail = ring ? 180.0 : 300.0;
    final inset = math.min(
      math.min(p.x, width / scale - p.x),
      math.min(p.y, height / scale - p.y),
    );
    final turn = math.atan2(qy, qx), along = qx * .0068;
    final lobes = ring
        ? .5 +
              .5 *
                  math.sin(2 * turn + front.time * 1.4) *
                  math.cos(turn - front.time * .7 + 1.2)
        : .5 +
              .5 *
                  math.sin(along * 1.3 + front.time * 1.4) *
                  math.cos(along * .6 - front.time * .7 + 1.2);
    var band = 0.0;
    if (front.glow > 0 && d < lead) {
      if (d >= 0) {
        final k = 1 - d / lead;
        band = k * k * k * (k * (k * 6 - 15) + 10);
      } else {
        band = _pow(1 - pageUnit(-d / (tail * _mix(.6, 1.3, lobes))), 2.3);
      }
      band *=
          front.glow *
          (ring ? .6 : .92) *
          _mix(.6, 1, math.exp(-inset / 140)) *
          held;
    }
    // NEAR=7, wave-renderer.ts:512,708,871.
    final mix = waveBlurMix(blurRadius, 7, blur);
    return (
      source: _logical((x: p.x - sx, y: p.y - sy)),
      split: (
        x: sx * aberration * scale * (flipX ? -1 : 1),
        y: sy * aberration * scale * (flipY ? -1 : 1),
      ),
      blur: blurRadius * scale,
      oldCover: cover,
      ownership: own,
      distance: d * scale,
      bandAlpha: band,
      nearMix: mix.near,
      farMix: mix.far,
    );
  }
}

typedef PageWaveFront = ({
  PagePoint origin,
  double time,
  double tilt,
  double radius,
  double spine,
  double squash,
  double energy,
  double swell,
  double glow,
  double hold,
  double moved,
  bool launched,
  bool hasCleared,
  bool done,
});

typedef PageWaveSample = ({
  PagePoint source,
  PagePoint split,
  double blur,
  double oldCover,
  double ownership,
  double distance,
  double bandAlpha,
  double nearMix,
  double farMix,
});

/// Progressive blur interpolation from wave-renderer.ts:294–300. This
/// computes mixing weights only. The caller must supply real blurred images.
({double near, double far}) waveBlurMix(
  double radius,
  double near,
  double far,
) {
  _number(radius, 0, pageMaxExtent, 'radius');
  _number(near, 0, pageMaxExtent, 'near');
  _number(far, near, pageMaxExtent, 'far');
  return (
    near: pageSmooth(0, math.max(near, .001), radius),
    far: pageSmooth(0, math.max(far - near, .001), radius - near),
  );
}

// 24 iterations match glass-wave-model.ts:280–296.
double _bezier(double x, double x1, double y1, double x2, double y2) {
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  double b(double s, double a, double c) =>
      3 * _square(1 - s) * s * a + 3 * (1 - s) * s * s * c + s * s * s;
  var lo = 0.0, hi = 1.0;
  for (var i = 0; i < 24; i++) {
    final s = (lo + hi) / 2;
    if (b(s, x1, x2) < x) {
      lo = s;
    } else {
      hi = s;
    }
  }
  return b((lo + hi) / 2, y1, y2);
}
