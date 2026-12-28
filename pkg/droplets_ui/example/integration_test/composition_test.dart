import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';

const _reference = String.fromEnvironment('LIQUID_REFERENCE_DIR');
const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
double _num(Object? value) => (value as num).toDouble();
List<double> _vec(Object? value) => (value as List).map(_num).toList();

class _Layer {
  _Layer(this.v, this.dpr, {this.pressEnabled = true});
  final Map v;
  final double dpr;
  final bool pressEnabled;
  double get unit => _num(v['uUnit']) / dpr;
  List<double> get corners => _vec(v['uCorners']).map((x) => x * unit).toList();
  Rect get bounds {
    final c = _vec(v['uCenter']);
    final h = _vec(v['uHalf']);
    return Rect.fromCenter(
      center: Offset(c[0] * unit, c[1] * unit),
      width: h[0] * unit * 2,
      height: h[1] * unit * 2,
    );
  }

  BorderRadius get radii {
    final r = corners;
    return BorderRadius.only(
      topLeft: Radius.circular(r[0]),
      topRight: Radius.circular(r[1]),
      bottomRight: Radius.circular(r[2]),
      bottomLeft: Radius.circular(r[3]),
    );
  }

  bool get droplet => _vec(v['uDrop'])[1] > 0;
  DropletPressLight? get pressLight {
    final aim = _vec(v['uLightDir']);
    final glow = _vec(v['uGlow']);
    final white = _vec(v['uLight']);
    final mix = _num(v['uLightMix']);
    if (mix == 0 && glow[3] == 0 && white[3] == 0) return null;
    DropletLightSpot spot(List<double> a) => DropletLightSpot(
      center: Offset(a[0] * unit, a[1] * unit),
      radius: math.max(a[2] * unit, .001 * unit),
      amount: a[3],
    );
    final light = DropletPressLight(
      direction: Offset(aim[0], aim[1]),
      directionalMix: mix,
      glow: spot(glow),
      white: spot(white),
    );
    return pressEnabled ? light : light.unlit;
  }

  DropletMaterial get material {
    // Only edge optics are exercised here. Exterior shadows are reported
    // separately, never silently substituted.
    expect(droplet, isFalse);
    final color = _vec(v['uColor']);
    return DropletMaterial(
      tint: Color.from(
        alpha: _num(v['uFrost']),
        red: color[0],
        green: color[1],
        blue: color[2],
      ),
      blurSigma: _num(v['uFrostBlur']) * unit,
      optics: DropletOptics(
        refraction: _num(v['uRefract']) / 44,
        dispersion: _num(v['uDisp']),
        magnify: _num(v['uMag']),
        thickness: _num(v['uBevel']) * unit,
        saturation: _num(v['uSaturation']),
        light: _num(v['uRim']) / .55,
        bendCurve: _num(v['uBendCurve']),
        bendDepth: _num(v['uEdgeBand']) / .35,
        frostMix: _num(v['uFrostMix']),
        frostEdge: _num(v['uFrostEdge']),
        clearBlur: _num(v['uBlurCenter']),
        clearBlurEdge: _num(v['uBlurEdge']),
        pressLight: pressLight,
      ),
    );
  }

  double distance(double x, double y) {
    final b = bounds;
    final px = x - b.center.dx;
    final py = y - b.center.dy;
    final r = corners;
    final radius = px < 0 ? (py < 0 ? r[0] : r[3]) : (py < 0 ? r[1] : r[2]);
    final qx = px.abs() - b.width / 2 + radius;
    final qy = py.abs() - b.height / 2 + radius;
    final ox = math.max(qx, 0.0);
    final oy = math.max(qy, 0.0);
    final body =
        math.sqrt(ox * ox + oy * oy) + math.min(math.max(qx, qy), 0.0) - radius;
    if (!droplet) return body;
    final drop = _vec(v['uDrop']);
    final dx = px - drop[0] * unit;
    final d = math.sqrt(dx * dx + py * py) - drop[1] * unit;
    final k = math.max(drop[2] * unit, .001 * unit);
    final h = (.5 + .5 * (d - body) / k).clamp(0.0, 1.0);
    return d * (1 - h) + body * h - k * h * (1 - h);
  }
}

class _Fixture {
  _Fixture(this.entry) : dpr = _num(entry['dpr']);
  final Map entry;
  final double dpr;
  String get id => entry['id'] as String;
  int get w => entry['width'] as int;
  int get h => entry['height'] as int;
  List<_Layer> get layers => (entry['layers'] as List)
      .map((e) => _Layer((e as Map)['values'] as Map, dpr))
      .toList();
  String file(String key) => (entry[key] as Map)['file'] as String;
}

Future<ui.Image> _load(String file) async {
  final codec = await ui.instantiateImageCodec(
    await File('$_reference/$file').readAsBytes(),
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<ByteData> _pixels(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
Future<void> _save(ui.Image image, String file) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File('$_output/$file').writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Future<ui.Image> _capture(
  WidgetTester tester,
  _Fixture f,
  ui.Image background,
  List<_Layer> layers,
  List<ui.Image> sources, {
  bool transparent = false,
  bool live = false,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(devicePixelRatio: f.dpr),
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: f.w / f.dpr,
              height: f.h / f.dpr,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!transparent)
                    RawImage(
                      image: background,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.none,
                    ),
                  for (var i = 0; i < layers.length; i++)
                    Positioned.fromRect(
                      rect: layers[i].bounds,
                      child: DropletSurface(
                        renderer: live ? .backdrop : .explicit,
                        material: layers[i].material,
                        quality: .reference,
                        shape: RoundedRectangleBorder(
                          borderRadius: layers[i].radii,
                        ),
                        source: live
                            ? null
                            : DropletImageSource(
                                sources[i],
                                rect: Rect.fromLTRB(
                                  layers[i].bounds.left * f.dpr,
                                  layers[i].bounds.top * f.dpr,
                                  layers[i].bounds.right * f.dpr,
                                  layers[i].bounds.bottom * f.dpr,
                                ),
                              ),
                        child: const SizedBox.expand(),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    for (final layer in layers) {
      await DropletShaderPrograms.load(layer.material, explicit: !live);
    }
  });
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final result = (await tester.runAsync(
    () => boundary.toImage(pixelRatio: f.dpr),
  ))!;
  await tester.pumpWidget(const SizedBox());
  expect([result.width, result.height], [f.w, f.h]);
  return result;
}

double _luma(ByteData data, int i) =>
    .2126 * data.getUint8(i) +
    .7152 * data.getUint8(i + 1) +
    .0722 * data.getUint8(i + 2);

class _Error {
  final hist = List<int>.filled(256, 0);
  int count = 0, total = 0, maxError = 0;
  void add(int value) {
    count++;
    total += value;
    hist[value]++;
    maxError = math.max(maxError, value);
  }

  Map<String, Object?> report() {
    if (count == 0) {
      return {'samples': 0, 'mae': null, 'p95': null, 'max': null};
    }
    var sum = 0, p95 = 255;
    for (var i = 0; i < 256; i++) {
      sum += hist[i];
      if (sum >= count * .95) {
        p95 = i;
        break;
      }
    }
    return {
      'samples': count,
      'mae': total / count,
      'p95': p95,
      'max': maxError,
    };
  }
}

/// Non-overlapping 8x8 luma windows, sample covariance, C1=(.01*255)^2,
/// C2=(.03*255)^2. Interior uses only fully interior windows.
Map<String, Object?> _ssim(
  _Fixture f,
  ByteData ref,
  ByteData actual,
  Float64List distances,
) {
  var all = 0.0, interior = 0.0, n = 0, ni = 0;
  for (var y = 0; y + 8 <= f.h; y += 8) {
    for (var x = 0; x + 8 <= f.w; x += 8) {
      var sa = 0.0, sb = 0.0, saa = 0.0, sbb = 0.0, sab = 0.0;
      var inside = true;
      for (var dy = 0; dy < 8; dy++) {
        for (var dx = 0; dx < 8; dx++) {
          final p = (y + dy) * f.w + x + dx;
          inside = inside && distances[p] < -2 / f.dpr;
          final a = _luma(ref, p * 4), b = _luma(actual, p * 4);
          sa += a;
          sb += b;
          saa += a * a;
          sbb += b * b;
          sab += a * b;
        }
      }
      final ma = sa / 64, mb = sb / 64;
      final va = math.max(0.0, (saa - sa * sa / 64) / 63);
      final vb = math.max(0.0, (sbb - sb * sb / 64) / 63);
      final cov = (sab - sa * sb / 64) / 63;
      const c1 = 6.5025, c2 = 58.5225;
      final score =
          ((2 * ma * mb + c1) * (2 * cov + c2)) /
          ((ma * ma + mb * mb + c1) * (va + vb + c2));
      all += score;
      n++;
      if (inside) {
        interior += score;
        ni++;
      }
    }
  }
  return {
    'fullFrame': n == 0 ? null : all / n,
    'interior': ni == 0 ? null : interior / ni,
    'fullWindows': n,
    'interiorWindows': ni,
  };
}

Float64List _distances(_Fixture f, List<_Layer> layers) {
  final out = Float64List(f.w * f.h);
  for (var y = 0; y < f.h; y++) {
    for (var x = 0; x < f.w; x++) {
      final px = (x + .5) / f.dpr, py = (y + .5) / f.dpr;
      out[y * f.w + x] = layers.map((l) => l.distance(px, py)).reduce(math.min);
    }
  }
  return out;
}

Uint8List _alphaMask(ByteData data, int count) => Uint8List.fromList(
  List.generate(count, (i) => data.getUint8(i * 4 + 3) >= 128 ? 1 : 0),
);
Uint8List _geometryMask(Float64List d) =>
    Uint8List.fromList(d.map((v) => v <= 0 ? 1 : 0).toList());

Map<String, Object?> _maskStats(_Fixture f, Uint8List mask) {
  var count = 0, sx = 0.0, sy = 0.0, l = f.w, r = -1, t = f.h, b = -1;
  for (var y = 0; y < f.h; y++) {
    for (var x = 0; x < f.w; x++) {
      if (mask[y * f.w + x] == 0) continue;
      count++;
      sx += x + .5;
      sy += y + .5;
      l = math.min(l, x);
      r = math.max(r, x);
      t = math.min(t, y);
      b = math.max(b, y);
    }
  }
  return {
    'pixels': count,
    'areaLogical': count / (f.dpr * f.dpr),
    'centroidLogical': count == 0
        ? null
        : [sx / count / f.dpr, sy / count / f.dpr],
    'boundsLogical': count == 0
        ? null
        : [l / f.dpr, t / f.dpr, (r + 1) / f.dpr, (b + 1) / f.dpr],
  };
}

Map<String, Object?> _maskCompare(_Fixture f, Uint8List ref, Uint8List actual) {
  var intersection = 0, union = 0, fp = 0, fn = 0;
  for (var i = 0; i < ref.length; i++) {
    if (ref[i] != 0 || actual[i] != 0) union++;
    if (ref[i] != 0 && actual[i] != 0) intersection++;
    if (ref[i] == 0 && actual[i] != 0) fp++;
    if (ref[i] != 0 && actual[i] == 0) fn++;
  }
  final a = _maskStats(f, actual), b = _maskStats(f, ref);
  final ac = a['centroidLogical'] as List<double>?,
      bc = b['centroidLogical'] as List<double>?;
  return {
    'iou': union == 0 ? null : intersection / union,
    'falsePositivePixels': fp,
    'falseNegativePixels': fn,
    'actual': a,
    'reference': b,
    'centroidErrorLogical': ac == null || bc == null
        ? null
        : math.sqrt(math.pow(ac[0] - bc[0], 2) + math.pow(ac[1] - bc[1], 2)),
  };
}

Map<String, Object?> _metrics(
  _Fixture f,
  Float64List d,
  ByteData source,
  ByteData ref,
  ByteData actual,
) {
  final full = _Error(),
      interior = _Error(),
      outside = _Error(),
      refOutside = _Error(),
      overlap = _Error();
  final layers = f.layers;
  var changed = 0, alphaMaxError = 0;
  for (var y = 0; y < f.h; y++) {
    for (var x = 0; x < f.w; x++) {
      final p = y * f.w + x;
      final px = (x + .5) / f.dpr, py = (y + .5) / f.dpr;
      final inOverlap =
          layers.length > 1 &&
          layers.every((l) => l.distance(px, py) < -2 / f.dpr);
      final i = p * 4;
      alphaMaxError = math.max(
        alphaMaxError,
        (ref.getUint8(i + 3) - actual.getUint8(i + 3)).abs(),
      );
      for (var c = 0; c < 3; c++) {
        final a = actual.getUint8(i + c),
            s = source.getUint8(i + c),
            r = ref.getUint8(i + c);
        final error = (a - r).abs();
        full.add(error);
        if (d[p] < -2 / f.dpr) {
          interior.add(error);
          if ((a - s).abs() > 12) changed++;
        }
        if (inOverlap) overlap.add(error);
        if (d[p] > 2 / f.dpr) {
          outside.add((a - s).abs());
          refOutside.add((r - s).abs());
        }
      }
    }
  }
  return {
    'fullFrame': full.report(),
    'interior': interior.report(),
    'overlapInterior': overlap.report(),
    'outsideVsSource': outside.report(),
    'upstreamOutsideVsSource': refOutside.report(),
    'changedInteriorChannels': changed,
    'alphaMaxError': alphaMaxError,
    'ssim': _ssim(f, ref, actual, d),
  };
}

Future<void> _panel(_Fixture f, String name, List<ui.Image> images) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (var i = 0; i < images.length; i++) {
    canvas.drawImage(images[i], Offset((i * f.w).toDouble(), 0), Paint());
  }
  final picture = recorder.endRecording();
  try {
    final panel = await picture.toImage(f.w * images.length, f.h);
    try {
      await _save(panel, '$name-panel.png');
    } finally {
      panel.dispose();
    }
  } finally {
    picture.dispose();
  }
}

Future<Map<String, Object?>> _report(
  WidgetTester tester,
  _Fixture f,
  ui.Image source,
  ui.Image reference,
  ui.Image actual,
  String mode,
  Float64List distances,
) async {
  return (await tester.runAsync(() async {
    final name = '${f.id}-$mode';
    await _save(actual, '$name.png');
    await _panel(f, name, [source, reference, actual]);
    return {
      'fixture': f.id,
      'mode': mode,
      ..._metrics(
        f,
        distances,
        await _pixels(source),
        await _pixels(reference),
        await _pixels(actual),
      ),
    };
  }))!;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  test('press material is immutable and keeps an opt-in asset at rest', () {
    const light = DropletPressLight(
      direction: Offset(-4, -3),
      directionalMix: 1,
      glow: DropletLightSpot(
        center: Offset(-40.5, -7.2),
        radius: 85.5,
        amount: .35,
      ),
      white: DropletLightSpot(
        center: Offset(-40.5, -7.2),
        radius: 99,
        amount: .22,
      ),
    );
    const active = DropletOptics(pressLight: light);
    final rest = active.copyWith(pressLight: light.unlit);
    final mid = DropletOptics.lerp(rest, active, .5);
    expect(light.normalizedDirection.dx, closeTo(-.8, 1e-12));
    expect(light.normalizedDirection.dy, closeTo(-.6, 1e-12));
    expect(mid.pressLight!.glow.amount, closeTo(.175, 1e-12));
    expect(mid.pressLight!.white.amount, closeTo(.11, 1e-12));
    expect(mid.pressLight!.directionalMix, .5);
    expect(rest.pressLight!.glow.center, light.glow.center);
    expect(rest.pressLight!.white.radius, light.white.radius);
    expect(active.copyWith(), active);
    expect(active.copyWith().hashCode, active.hashCode);
    expect(DropletOptics.lerp(rest, active, 0), rest);
    expect(DropletOptics.lerp(rest, active, 1), active);
    expect(active.copyWith(clearPressLight: true).pressLight, isNull);
    String asset(
      DropletOptics optics, {
      double sigma = 0,
      bool explicit = true,
    }) => DropletShaderPrograms.assetFor(
      DropletMaterial(
        tint: const Color(0x29FFFFFF),
        blurSigma: sigma,
        optics: optics,
      ),
      explicit: explicit,
    );
    expect(asset(rest), endsWith('surface_edge_clear_press.frag'));
    expect(asset(active), asset(rest));
    expect(asset(active, sigma: 7), endsWith('surface_edge_frost_press.frag'));
    expect(
      asset(active.copyWith(clearPressLight: true)),
      endsWith('surface_edge_clear.frag'),
    );
    for (final explicit in [false, true]) {
      expect(
        () => asset(active.copyWith(bendMode: .radial), explicit: explicit),
        throwsArgumentError,
      );
      expect(
        () => asset(active.copyWith(reflection: .2), explicit: explicit),
        throwsArgumentError,
      );
    }
  });
  testWidgets('pinned composition and motion snapshots with actual coverage', (
    tester,
  ) async {
    if (_reference.isEmpty || _output.isEmpty) {
      markTestSkipped('Set LIQUID_REFERENCE_DIR and LIQUID_RESULT_DIR');
      return;
    }
    Directory(_output).createSync(recursive: true);
    final manifest = jsonDecode(
      await File('$_reference/manifest.json').readAsString(),
    ) as Map;
    expect(
      (manifest['upstream'] as Map)['commit'],
      '54339a38f2c8df4fd52243ece1e813cc4eeeaa86',
    );
    expect(
      (manifest['upstream'] as Map)['fragmentSha256'],
      '481c4051eecc623b95cc6b5d89a220efed27587559e43257b416b92d4ab5c44a',
    );
    final reports = <Map<String, Object?>>[];
    final motion = <String, Map<String, Object?>>{};
    for (final id in [
      'overlap-ordered',
      'moving-press-a',
      'moving-press-b',
      'droplet-melt',
    ]) {
      final f = _Fixture(
        (manifest['captures'] as List).cast<Map>().singleWhere(
          (e) => e['id'] == id,
        ),
      );
      final layers = f.layers;
      final source = (await tester.runAsync(() => _load(f.file('source'))))!;
      final ref = (await tester.runAsync(() => _load(f.file('composite'))))!;
      final refLayer = (await tester.runAsync(() => _load(f.file('layer'))))!;
      final d = _distances(f, layers);
      try {
        expect(
          [
            source.width,
            source.height,
            ref.width,
            ref.height,
            refLayer.width,
            refLayer.height,
          ],
          [f.w, f.h, f.w, f.h, f.w, f.h],
        );
        final refMask = (await tester.runAsync(
          () async => _alphaMask(await _pixels(refLayer), f.w * f.h),
        ))!;
        final shadow = (layers.map((l) => _num(l.v['uShadow'])).toList());
        if (layers.any((l) => l.droplet)) {
          // Reference-only: compare actual upstream alpha silhouette with
          // its exact smooth union. Never render an unrelated Flutter pill.
          reports.add({
            'fixture': id,
            'mode': 'reference-only',
            'status': 'unsupported production smooth-union geometry',
            'upstreamShadow': shadow,
            'geometryVsUpstreamAlpha': _maskCompare(
              f,
              refMask,
              _geometryMask(d),
            ),
          });
          await tester.runAsync(
            () => _panel(f, '$id-reference-only', [source, ref, refLayer]),
          );
          continue;
        }
        final shared = await _capture(
          tester,
          f,
          source,
          layers,
          List.filled(layers.length, source),
        );
        final coverage = await _capture(
          tester,
          f,
          source,
          layers,
          List.filled(layers.length, source),
          transparent: true,
        );
        try {
          final report = await _report(
            tester,
            f,
            source,
            ref,
            shared,
            'shared-source',
            d,
          );
          final actualMask = (await tester.runAsync(() async {
            await _save(coverage, '$id-production-coverage.png');
            return _alphaMask(await _pixels(coverage), f.w * f.h);
          }))!;
          report['upstreamShadow'] = shadow;
          report['silhouetteReference'] = layers.length == 1
              ? 'actual upstream layer alpha >= 128'
              : 'analytic union of manifest SDFs; upstream PNG contains last layer only';
          report['silhouette'] = _maskCompare(
            f,
            layers.length == 1 ? refMask : _geometryMask(d),
            actualMask,
          );
          if (id == 'moving-press-b') {
            final layer = layers.single;
            final unlitLayer = _Layer(layer.v, f.dpr, pressEnabled: false);
            final litAsset = DropletShaderPrograms.assetFor(
              layer.material,
              explicit: true,
            );
            final unlitAsset = DropletShaderPrograms.assetFor(
              unlitLayer.material,
              explicit: true,
            );
            expect(litAsset, endsWith('surface_edge_clear_press.frag'));
            expect(unlitAsset, litAsset);
            final unlit = await _capture(
              tester,
              f,
              source,
              [unlitLayer],
              [source],
            );
            final unlitCoverage = await _capture(
              tester,
              f,
              source,
              [unlitLayer],
              [source],
              transparent: true,
            );
            try {
              report['pressComparison'] = (await tester.runAsync(() async {
                final s = await _pixels(source), r = await _pixels(ref);
                final a = await _pixels(shared), b = await _pixels(unlit);
                final aa = await _pixels(coverage),
                    ba = await _pixels(unlitCoverage);
                final light = layer.pressLight!;
                final spot = layer.bounds.center + light.glow.center;
                final activeError = _Error(), inactiveError = _Error();
                var alphaMax = 0, exteriorDelta = 0, roiCount = 0;
                var luminanceDelta = 0.0;
                for (var y = 0; y < f.h; y++) {
                  for (var x = 0; x < f.w; x++) {
                    final p = y * f.w + x, i = p * 4;
                    alphaMax = math.max(
                      alphaMax,
                      (aa.getUint8(i + 3) - ba.getUint8(i + 3)).abs(),
                    );
                    if (d[p] > 2 / f.dpr) {
                      for (var c = 0; c < 3; c++) {
                        exteriorDelta = math.max(
                          exteriorDelta,
                          (a.getUint8(i + c) - b.getUint8(i + c)).abs(),
                        );
                      }
                    }
                    // Deep interior avoids edge-direction changes and isolates
                    // the localized brightening near the shared press center.
                    final point = Offset((x + .5) / f.dpr, (y + .5) / f.dpr);
                    if (d[p] < -20 && (point - spot).distance < 25) {
                      roiCount++;
                      luminanceDelta += _luma(a, i) - _luma(b, i);
                      for (var c = 0; c < 3; c++) {
                        activeError.add(
                          (a.getUint8(i + c) - r.getUint8(i + c)).abs(),
                        );
                        inactiveError.add(
                          (b.getUint8(i + c) - r.getUint8(i + c)).abs(),
                        );
                      }
                    }
                  }
                }
                await _save(unlit, '$id-same-program-unlit.png');
                await _save(unlitCoverage, '$id-unlit-coverage.png');
                await _panel(f, '$id-press-active-vs-unlit', [
                  ref,
                  unlit,
                  shared,
                ]);
                return <String, Object?>{
                  'asset': litAsset,
                  'baseline': 'same press program and geometry, zero glow/white/aim strengths',
                  'unlitMetrics': _metrics(f, d, s, r, b),
                  'centralActive': activeError.report(),
                  'centralUnlit': inactiveError.report(),
                  'centralRoiPixels': roiCount,
                  'centralMeanLuminanceIncrease': roiCount == 0
                      ? null
                      : luminanceDelta / roiCount,
                  'transparentCoverageAlphaDeltaMax': alphaMax,
                  'exteriorDeltaMax': exteriorDelta,
                };
              }))!;
            } finally {
              unlit.dispose();
              unlitCoverage.dispose();
            }
          }
          reports.add(report);
          debugPrint('COMPOSITION $report');
          if (id.startsWith('moving-press')) {
            motion[id] = {
              'actual': _maskStats(f, actualMask),
              'reference': _maskStats(f, refMask),
              'phase': f.entry['phase'],
            };
          }
          if (layers.length == 2) {
            // Explicit ordered resampling: the second source is the actual
            // full-frame output of the first production surface, not upstream.
            final first = await _capture(
              tester,
              f,
              source,
              [layers.first],
              [source],
            );
            try {
              final ordered = await _capture(
                tester,
                f,
                first,
                [layers.last],
                [first],
              );
              final lastCoverage = await _capture(
                tester,
                f,
                first,
                [layers.last],
                [first],
                transparent: true,
              );
              try {
                final result = await _report(
                  tester,
                  f,
                  source,
                  ref,
                  ordered,
                  'ordered-prior-layer',
                  d,
                );
                result['upstreamShadow'] = shadow;
                result['lastLayerSilhouette'] = (await tester.runAsync(
                  () async {
                    await _save(first, '$id-first-production-layer.png');
                    await _save(
                      lastCoverage,
                      '$id-last-production-coverage.png',
                    );
                    return _maskCompare(
                      f,
                      refMask,
                      _alphaMask(await _pixels(lastCoverage), f.w * f.h),
                    );
                  },
                ))!;
                final delta = (await tester.runAsync(() async {
                  final a = await _pixels(shared), b = await _pixels(ordered);
                  final errors = _Error();
                  for (var y = 0; y < f.h; y++) {
                    for (var x = 0; x < f.w; x++) {
                      if (!layers.every(
                        (l) =>
                            l.distance((x + .5) / f.dpr, (y + .5) / f.dpr) <
                            -2 / f.dpr,
                      )) {
                        continue;
                      }
                      final i = (y * f.w + x) * 4;
                      for (var c = 0; c < 3; c++) {
                        errors.add(
                          (a.getUint8(i + c) - b.getUint8(i + c)).abs(),
                        );
                      }
                    }
                  }
                  return errors.report();
                }))!;
                result['sharedVsOrderedOverlapDelta'] = delta;
                reports.add(result);
                debugPrint('COMPOSITION $result');
              } finally {
                ordered.dispose();
                lastCoverage.dispose();
              }
            } finally {
              first.dispose();
            }
            if (DropletCapabilities.supportsBackdrop) {
              final live = await _capture(
                tester,
                f,
                source,
                layers,
                [],
                live: true,
              );
              try {
                final result = await _report(
                  tester,
                  f,
                  source,
                  ref,
                  live,
                  'live-ordered-backdrop',
                  d,
                );
                result['upstreamShadow'] = shadow;
                result['silhouette'] = 'Not measured: opaque live input cannot isolate coverage without changing semantics.';
                reports.add(result);
                debugPrint('COMPOSITION $result');
              } finally {
                live.dispose();
              }
            } else {
              reports.add({
                'fixture': id,
                'mode': 'live-ordered-backdrop',
                'status': 'capability unavailable',
              });
            }
          }
        } finally {
          shared.dispose();
          coverage.dispose();
        }
      } finally {
        source.dispose();
        ref.dispose();
        refLayer.dispose();
      }
    }
    List<double> shift(String kind) {
      final a =
          (motion['moving-press-a']![kind] as Map)['centroidLogical']
              as List<double>;
      final b =
          (motion['moving-press-b']![kind] as Map)['centroidLogical']
              as List<double>;
      return [b[0] - a[0], b[1] - a[1]];
    }

    final a = shift('actual'), b = shift('reference');
    await File('$_output/composition-comparisons.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'upstream': manifest['upstream'],
        'method': {
          'rgb': '8-bit channels, full frame and manifest SDF interior >2 device pixels; overlap interior requires both layers',
          'ssim': '8x8 non-overlapping luma blocks, sample covariance; fully interior blocks reported separately',
          'silhouette': 'threshold alpha >=128 on transparent production capture and upstream last-layer PNG; analytic union only where upstream combined alpha unavailable',
          'motion': 'two discrete manifest states with changed source phase; centroid shift is geometric, not optical flow, timing or animation parity',
          'shadow': 'upstream external shadow retained in full-frame error; production exterior shadow unsupported',
          'panels': 'source, upstream, production; droplet panel source, upstream composite, upstream transparent layer only',
        },
        'motionSnapshots': motion,
        'centroidDisplacementLogical': {
          'actual': a,
          'reference': b,
          'error': math.sqrt(
            math.pow(a[0] - b[0], 2) + math.pow(a[1] - b[1], 2),
          ),
        },
        'results': reports,
      }),
    );
    // Persist diagnostic evidence before applying the regression gates.
    for (final report in reports) {
      if (report.containsKey('status')) continue;
      final reason = '${report['fixture']} ${report['mode']}';
      expect(
        report['changedInteriorChannels'],
        greaterThan(100),
        reason: reason,
      );
      expect(
        (report['outsideVsSource'] as Map)['max'],
        lessThanOrEqualTo(1),
        reason: reason,
      );
      final silhouette = report['silhouette'];
      if (silhouette is Map) {
        expect(silhouette['iou'], greaterThan(.97), reason: reason);
      }
      final last = report['lastLayerSilhouette'];
      if (last is Map) expect(last['iou'], greaterThan(.97), reason: reason);
      final delta = report['sharedVsOrderedOverlapDelta'];
      if (delta is Map) expect(delta['max'], greaterThan(0), reason: reason);
      final press = report['pressComparison'];
      if (press is Map) {
        final active = report['interior'] as Map;
        final inactive = (press['unlitMetrics'] as Map)['interior'] as Map;
        expect(active['mae'], lessThanOrEqualTo(3), reason: reason);
        expect(active['p95'], lessThanOrEqualTo(10), reason: reason);
        expect(active['mae'], lessThan(inactive['mae'] as num), reason: reason);
        expect(press['centralRoiPixels'], greaterThan(100), reason: reason);
        expect(
          press['centralMeanLuminanceIncrease'],
          greaterThan(0),
          reason: reason,
        );
        expect(
          (press['centralActive'] as Map)['mae'],
          lessThan((press['centralUnlit'] as Map)['mae'] as num),
          reason: reason,
        );
        expect(press['transparentCoverageAlphaDeltaMax'], 0, reason: reason);
        expect(press['exteriorDeltaMax'], 0, reason: reason);
      }
    }
    expect(a[0], closeTo(b[0], .25));
    expect(a[1], closeTo(b[1], .25));
  });
}
