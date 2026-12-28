// Port of the AT_ONCE specialization of Distortion Waves 0.1.0.
// Distortion Waves, libraries.dev/waves (MIT).
// MIT License. Copyright (c) 2026 Jakub Antalik.
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
// associated documentation files (the "Software"), to deal in the Software without restriction,
// including without limitation the rights to use, copy, modify, merge, publish, distribute,
// sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in all copies or
// substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
// NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
// NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
// DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
// Pinned glass-wave-model.ts:194–270,469–478,482–637,642–651 and
// glass-sweep.ts:192–197,611–618,665–674,929–941.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'droplet_page_optics.dart';

typedef SweepLab = ({double l, double a, double b});
typedef SweepRgb = ({double r, double g, double b});
typedef SweepDot = ({double x, double y, double size, double alpha});
typedef SweepLump = ({double center, double length, double depth});
typedef SweepDecorationSample = ({
  double band,
  double rim,
  double hair,
  double alpha,
  SweepRgb rgb,
});

double _mix(double a, double b, double t) => a + (b - a) * t;
double _fract(double x) => x - x.floor();
double _square(double x) => x * x;
double _gauss(double x) => math.exp(-x * x);
double _unit(double x) => x.clamp(0.0, 1.0);
const _tau = math.pi * 2;

SweepRgb _rgbMix(SweepRgb a, SweepRgb b, double t) =>
    (r: _mix(a.r, b.r, t), g: _mix(a.g, b.g, t), b: _mix(a.b, b.b, t));
SweepLab _labMix(SweepLab a, SweepLab b, double t) =>
    (l: _mix(a.l, b.l, t), a: _mix(a.a, b.a, t), b: _mix(a.b, b.b, t));

SweepLab sweepOklab(SweepRgb c) {
  double lin(double v) =>
      v <= .04045 ? v / 12.92 : math.pow((v + .055) / 1.055, 2.4).toDouble();
  double root(double v) => math.pow(v, 1 / 3).toDouble();
  final r = lin(c.r), g = lin(c.g), b = lin(c.b);
  final l = root(.4122214708 * r + .5363325363 * g + .0514459929 * b);
  final m = root(.2119034982 * r + .6806995451 * g + .1073969566 * b);
  final s = root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
  return (
    l: .2104542553 * l + .793617785 * m - .0040720468 * s,
    a: 1.9779984951 * l - 2.428592205 * m + .4505937099 * s,
    b: .0259040371 * l + .7827717662 * m - .808675766 * s,
  );
}

SweepRgb sweepSrgb(SweepLab c) {
  double cube(double x) => x * x * x;
  double gamma(double x) {
    final v = _unit(x);
    return v <= .0031308
        ? 12.92 * v
        : 1.055 * math.pow(v, 1 / 2.4).toDouble() - .055;
  }

  final l = cube(c.l + .3963377774 * c.a + .2158037573 * c.b);
  final m = cube(c.l - .1055613458 * c.a - .0638541728 * c.b);
  final s = cube(c.l - .0894841775 * c.a - 1.291485548 * c.b);
  return (
    r: gamma(4.0767416621 * l - 3.3077115913 * m + .2309699292 * s),
    g: gamma(-1.2684380046 * l + 2.6097574011 * m - .3413193965 * s),
    b: gamma(-.0041960863 * l - .7034186147 * m + 1.707614701 * s),
  );
}

/// Seven cyclic stops, with ahead/behind colors, in OKLab. The four custom
/// inputs are ordered deep, vivid, light, pale (opaque sRGB).
final class SweepPalette {
  SweepPalette._(List<SweepRgb> rgb, SweepRgb ahead, SweepRgb behind)
    : stops = List.unmodifiable(rgb.map(sweepOklab)),
      ahead = sweepOklab(ahead),
      behind = sweepOklab(behind);

  factory SweepPalette.fromColors(List<ui.Color>? colors) {
    if (colors == null) return kit;
    if (colors.length != 4) {
      throw ArgumentError('Sweep palette requires four opaque sRGB colors.');
    }
    SweepRgb rgb(ui.Color c) {
      if (c.a != 1 || c.colorSpace != ui.ColorSpace.sRGB) {
        throw ArgumentError('Sweep palette requires opaque sRGB colors.');
      }
      return (r: c.r, g: c.g, b: c.b);
    }

    final deep = rgb(colors[0]), vivid = rgb(colors[1]);
    final light = rgb(colors[2]), pale = rgb(colors[3]);
    return SweepPalette._(
      [
        vivid,
        light,
        deep,
        pale,
        vivid,
        _rgbMix(light, pale, .5),
        _rgbMix(vivid, deep, .5),
      ],
      pale,
      deep,
    );
  }

  static final SweepPalette kit = _kit();
  static SweepPalette _kit() {
    SweepRgb at(double t) => (
      r: _unit(.3868 + .3987 * math.cos(_tau * (.5 * t + .4333))),
      g: _unit(.4775 + .2431 * math.cos(_tau * (.5 * t + .0268))),
      b: _unit(.9051 + .0931 * math.cos(_tau * (.5 * t + .7671))),
    );
    return SweepPalette._(
      List.generate(7, (i) => at(i / 7)),
      _rgbMix(at(.2), (r: 1, g: 1, b: 1), .45),
      _rgbMix(at(.7), (r: 0, g: 0, b: 0), .3),
    );
  }

  final List<SweepLab> stops;
  final SweepLab ahead, behind;

  SweepLab at(double u) {
    final x = _fract(u) * 7, i = (_fract(u) * 7).floor();
    final m = _fract(x);
    return _labMix(stops[i], stops[(i + 1) % 7], m * m * (3 - 2 * m));
  }

  Iterable<double> get uniforms sync* {
    for (final c in [...stops, ahead, behind]) {
      yield c.l;
      yield c.a;
      yield c.b;
    }
  }
}

double _rimEase(double x) {
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  double bez(double t, double a, double b) =>
      3 * _square(1 - t) * t * a + 3 * (1 - t) * t * t * b + t * t * t;
  var lo = 0.0, hi = 1.0;
  for (var i = 0; i < 24; i++) {
    final t = (lo + hi) / 2;
    if (bez(t, .42, .58) < x) {
      lo = t;
    } else {
      hi = t;
    }
  }
  return bez((lo + hi) / 2, 0, 1);
}

/// Independent rim/hair timeline without changing the public front record.
final class SweepDecorationFrame {
  SweepDecorationFrame(this.field, this.front) {
    final src = field.source;
    final start = math.min(src.width, src.height) / 2;
    final squash = field.ring ? 1.0 : 1.4;
    final cs = math.cos(front.tilt), sn = math.sin(front.tilt);
    var reach = 0.0;
    for (var i = 0; i < 4; i++) {
      final dx = ((i & 1) == 0 ? 0.0 : width) - front.origin.x;
      final dy = ((i & 2) == 0 ? 0.0 : height) - front.origin.y;
      reach = math.max(
        reach,
        math.sqrt(
          _square((cs * dx + sn * dy) * squash) + _square(-sn * dx + cs * dy),
        ),
      );
    }
    final from = start - softness,
        to = reach + (softness + field.swell) * squash;
    clearRadius = _mix(
      from,
      to,
      _rimEase((front.time + .35) / (field.ring ? 2.51 : 3.03)),
    );
    hairClearRadius = _mix(
      from,
      to,
      _rimEase((front.time + .35 - (field.ring ? .96 : .47)) / 3),
    );
    rim =
        (field.ring ? .6 : .82) *
        pageSmooth(0, .1, front.time / field.travel) *
        (1 - pageSmooth(.9, 1, front.time / field.duration));
    // Reference uploads a Float32Array, including large drifting centers.
    final packed = Float32List(21);
    final perimeter = 2 * (width + height), t = front.time;
    for (var i = 0; i < 7; i++) {
      double hash(double a, double b) =>
          _fract(math.sin(i * a + b) * 43758.5453);
      final a = hash(12.9898, 1.3),
          b = hash(78.233, 4.1),
          c = hash(39.425, 2.7);
      packed[3 * i] = perimeter * (i + .35 * a) / 7 + t * (-22 + 44 * b) * 2.2;
      packed[3 * i + 1] = perimeter / 7 * (.2 + .25 * c);
      packed[3 * i + 2] =
          (.2 + 2.6 * b) *
          (1 + (.25 + .3 * .6) * math.sin(t * (1.1 + 1.2 * a) * 1.6 + i * 2.4));
    }
    lumps = List.unmodifiable(
      List.generate(
        7,
        (i) => (
          center: packed[i * 3],
          length: packed[i * 3 + 1],
          depth: packed[i * 3 + 2],
        ),
      ),
    );
  }
  final PageWaveField field;
  final PageWaveFront front;
  late final double clearRadius, hairClearRadius, rim;
  late final List<SweepLump> lumps;
  double get width => field.width / field.scale;
  double get height => field.height / field.scale;
  double get softness => field.ring ? 205.8 : 343;
  double get hairWidth => 1.5 / math.sqrt(field.scale);
  Iterable<double> get uniforms sync* {
    yield clearRadius;
    yield hairClearRadius;
    yield rim;
    yield softness;
    yield hairWidth;
    for (final lump in lumps) {
      yield lump.center;
      yield lump.length;
      yield lump.depth;
    }
  }

  /// CPU oracle for MAIN_FRAG:332–403 (zero-corner Sweep specialization).
  /// Returns undithered color/coverage, before the independent dot pass.
  /// Not used by the runtime painter; native tests compare it with shader
  /// pixels and separately generated reference vectors.
  SweepDecorationSample sample(PagePoint point, SweepPalette palette) {
    if (front.done || !front.launched) {
      return (band: 0, rim: 0, hair: 0, alpha: 0, rgb: (r: 0, g: 0, b: 0));
    }
    final x = (field.flipX ? field.width - point.x : point.x) / field.scale;
    final y = (field.flipY ? field.height - point.y : point.y) / field.scale;
    final rx = x - front.origin.x, ry = y - front.origin.y;
    final cs = math.cos(front.tilt), sn = math.sin(front.tilt);
    final qx = cs * rx + sn * ry, qy = -sn * rx + cs * ry;
    final vx = math.max((qx * front.squash).abs() - front.spine, 0.0);
    final length = math.max(math.sqrt(vx * vx + qy * qy), .001);
    final gx = vx * qx.sign * front.squash / length, gy = qy / length;
    final g = math.max(math.sqrt(gx * gx + gy * gy), .001);
    final lens = field.sample(point, front, twoSources: false);
    final d = lens.distance / field.scale;
    final band = lens.bandAlpha;
    final cx = x - width / 2, cy = y - height / 2;
    final inset = math.max(
      0.0,
      math.min(width / 2 - cx.abs(), height / 2 - cy.abs()),
    );
    final t = front.time, lead = field.ring ? 78.0 : 130.0;
    var rimA = 0.0, hairA = 0.0, shimmer = .5;
    if (rim > 0 && inset < math.max(14 * 2.2 * 2.9, hairWidth * .5 + .75)) {
      final perimeter = 2 * (width + height);
      final side = (width / 2 - cx.abs()) < (height / 2 - cy.abs());
      final edge = side
          ? (cx >= 0
                ? width / 2 + cy + height / 2
                : 3 * width / 2 + 3 * height / 2 - cy)
          : (cy < 0 ? (cx >= 0 ? cx : perimeter + cx) : width + height - cx);
      var thickness = .08;
      for (final lump in lumps) {
        var ds = edge - lump.center;
        ds -= perimeter * (ds / perimeter + .5).floor();
        thickness += lump.depth * _gauss(ds / lump.length);
      }
      thickness = math.max(thickness / 1.0498, .04);
      final reached = 1 - pageSmooth(-lead * .7, lead * .5, d);
      final kept = pageSmooth(
        -softness,
        softness,
        d + (front.radius - clearRadius) / g,
      );
      shimmer = .5 + .5 * math.sin(t * 3.4 - edge / perimeter * 4 * math.pi);
      rimA =
          _gauss(inset / (14 * thickness)) *
          reached *
          kept *
          rim *
          _mix(1, .7 + .3 * shimmer, .6);
      final line = 1 - pageSmooth(hairWidth * .5, hairWidth * .5 + .75, inset);
      final hairKept = pageSmooth(
        -softness,
        softness,
        d + (front.radius - hairClearRadius) / g,
      );
      hairA =
          line *
          reached *
          hairKept *
          rim *
          .9 *
          _mix(.5, 1, pageSmooth(.1, 1.5, thickness)) *
          _mix(1, .55 + .45 * shimmer, .6);
    }
    final a = 1 - (1 - band) * (1 - rimA), total = 1 - (1 - a) * (1 - hairA);
    final turn = math.atan2(qy, qx), along = qx * .0068;
    final flow =
        .62 +
        (field.ring ? turn / _tau : along * .2) +
        t * .13 +
        d * .0015 +
        (field.ring ? 0 : .05 * math.sin(qy * .009 + t));
    var lab = palette.at(flow);
    lab = _labMix(lab, palette.ahead, .5 * _gauss((d - 30) / 50));
    lab = _labMix(lab, palette.behind, .5 * _gauss((d + 84) / 72));
    lab = (l: lab.l, a: lab.a * 1.22, b: lab.b * 1.22);
    lab = _labMix(lab, (l: .99, a: 0, b: 0), .7 * _gauss((d + 8) / 26));
    var rimLab = palette.at(
      math.atan2(cy / height, cx / width) / _tau +
          t * (.12 + .25 * .6) +
          inset * .0012,
    );
    rimLab = (l: rimLab.l, a: rimLab.a * 1.1, b: rimLab.b * 1.1);
    lab = _labMix(lab, rimLab, rimA / (rimA + band + 1e-4));
    var rgb = sweepSrgb(lab);
    if (hairA > 0 && total > 0) {
      final hair = _rgbMix(sweepSrgb(rimLab), (
        r: 1,
        g: 1,
        b: 1,
      ), .95 * (.5 + .5 * shimmer));
      double composite(double c, double h) =>
          (c * a * (1 - hairA) + h * hairA) / total;
      rgb = (
        r: composite(rgb.r, hair.r),
        g: composite(rgb.g, hair.g),
        b: composite(rgb.b, hair.b),
      );
    }
    return (band: band, rim: rimA, hair: hairA, alpha: total, rgb: rgb);
  }
}

/// Deterministic particle model. No time integration, random numbers,
/// timers, capture or unbounded buffers. Scatter seeds are fixed by index.
final class SweepParticles {
  SweepParticles(this.field);
  final PageWaveField field;

  Iterable<SweepDot> at(PageWaveFront front) sync* {
    if (!front.launched || front.done) return;
    final source = field.source;
    final start = math.min(source.width, source.height) / 2;
    final t = front.time, spread = field.ring ? .64 : 1.0;
    final cs = math.cos(front.tilt), sn = math.sin(front.tilt);
    final packed = Float32List(3);
    for (var i = 1; i <= (field.ring ? 89 : 64); i++) {
      double scatter(double step) => _fract(i * step);
      final column = (scatter(.7548776662) * 2 - 1) * .92;
      final pace = .35 + .72 * math.sqrt(scatter(.8191725134));
      final drift = 15 + 50 * scatter(.6710436067);
      final phase = scatter(.6180339887) * _tau;
      final life =
          (field.ring ? 3.93 : 2.19) * (.4 + .6 * scatter(.6457513111));
      final twinkle =
          .5 + .5 * math.sin(t * (8 + 12 * scatter(.2360679775)) + phase);
      final alpha =
          (1 - pageSmooth(.55 * life, life, t)) *
          (.3 + .7 * scatter(.6055512755)) *
          (.7 + .3 * twinkle);
      if (alpha <= .002) continue;
      final sway =
          (3 + 11 * scatter(.4142135624)) *
          math.sin((2.5 + 3.5 * scatter(.7320508076)) * t + phase) *
          math.min(t / .25, 1);
      double x, y;
      if (field.ring) {
        final heading = scatter(.7548776662) * _tau;
        final dx = math.cos(heading), dy = math.sin(heading);
        final d = start + ((front.radius - start) * pace + drift * t) * spread;
        x = front.origin.x + dx * d - dy * sway;
        y = front.origin.y + dy * d + dx * sway;
      } else {
        final xx =
            column *
                (field.sideways ? source.height : source.width) /
                2 *
                (1 + .22 * front.moved * pace) +
            sway;
        final h =
            (start + (front.radius - start) * pace) *
                (1 - .3 * column * column) +
            drift * t;
        x = front.origin.x + cs * xx + sn * h;
        y = front.origin.y + sn * xx - cs * h;
      }
      final size =
          1.8 /
          math.sqrt(field.scale) *
          (.55 + .45 * _square(scatter(.5497004779)));
      packed[0] = x;
      packed[1] = y;
      packed[2] = (size * 10).floor() + math.min(alpha, .999);
      yield (
        x: field.flipX
            ? field.width - packed[0] * field.scale
            : packed[0] * field.scale,
        y: field.flipY
            ? field.height - packed[1] * field.scale
            : packed[1] * field.scale,
        size: packed[2].floor() / 10 * field.scale,
        alpha: _fract(packed[2]),
      );
    }
  }
}
