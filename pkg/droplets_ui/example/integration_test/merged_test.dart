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

const _reference = String.fromEnvironment('LIQUID_REFERENCE_DIR');
const _output = String.fromEnvironment('LIQUID_RESULT_DIR');

double _num(Object? value) => (value as num).toDouble();
List<double> _vec(Object? value) => (value as List).map(_num).toList();

Future<ui.Image> _load(String name) async {
  final codec = await ui.instantiateImageCodec(
    await File('$_reference/$name').readAsBytes(),
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<void> _save(ui.Image image, String name) async {
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File('$_output/$name').writeAsBytes(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
}

Future<ByteData> _pixels(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

class _Fixture {
  _Fixture(this.entry)
    : v = ((entry['layers'] as List).single as Map)['values'] as Map,
      dpr = _num(entry['dpr']);
  final Map entry, v;
  final double dpr;
  int get width => entry['width'] as int;
  int get height => entry['height'] as int;
  Size get outputSize => Size(width / dpr, height / dpr);
  double get unit => _num(v['uUnit']) / dpr;
  String file(String kind) => (entry[kind] as Map)['file'] as String;

  DropletMergedGeometry get geometry {
    final center = _vec(v['uCenter']);
    final half = _vec(v['uHalf']);
    final corners = _vec(v['uCorners'])
        .map((r) => Radius.circular(r * unit))
        .toList();
    final drop = _vec(v['uDrop']);
    final origin = Offset(center[0] * unit, center[1] * unit);
    expect(_num(v['uBodyX']), 0);
    expect(drop[1], greaterThan(0));
    return DropletMergedGeometry(
      body: Rect.fromCenter(
        center: origin,
        width: half[0] * unit * 2,
        height: half[1] * unit * 2,
      ),
      corners: BorderRadius.only(
        topLeft: corners[0],
        topRight: corners[1],
        bottomRight: corners[2],
        bottomLeft: corners[3],
      ),
      circleCenter: origin + Offset(drop[0] * unit, 0),
      circleRadius: drop[1] * unit,
      smoothness: drop[2] * unit,
      fieldBand: _num(v['uBand']) * unit,
    );
  }

  DropletMaterial get material {
    final color = _vec(v['uColor']);
    expect(_num(v['uFrostBlur']), 0);
    expect(_vec(v['uMirror']).first, 0);
    expect(_num(v['uGlow'] is List ? (v['uGlow'] as List).last : 0), 0);
    return DropletMaterial(
      tint: Color.from(
        alpha: _num(v['uFrost']),
        red: color[0],
        green: color[1],
        blue: color[2],
      ),
      optics: DropletOptics(
        refraction: _num(v['uRefract']) / 44,
        dispersion: _num(v['uDisp']),
        magnify: _num(v['uMag']),
        thickness: _num(v['uBevel']) * unit,
        saturation: _num(v['uSaturation']),
        light: _num(v['uRim']) / .55,
        bendCurve: _num(v['uBendCurve']),
        bendDepth: _num(v['uEdgeBand']) / .35,
        clearBlur: _num(v['uBlurCenter']),
        clearBlurEdge: _num(v['uBlurEdge']),
      ),
    );
  }

  DropletMergedShadow get shadow => DropletMergedShadow(
    opacity: _num(v['uShadow']),
    softness: _num(v['uShadowSoft']) * unit,
    offset: _num(v['uShadowOffset']) * unit,
    flush: _num(v['uShadowFlush']) > .5,
  );
}

Future<ui.Image> _capture(
  WidgetTester tester,
  _Fixture fixture,
  ui.Image source, {
  required bool transparent,
  required DropletMergedShadow shadow,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(devicePixelRatio: fixture.dpr),
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.fromSize(
              size: fixture.outputSize,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!transparent)
                    RawImage(
                      image: source,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.none,
                    ),
                  DropletMergedSurface(
                    outputSize: fixture.outputSize,
                    geometry: fixture.geometry,
                    source: DropletImageSource(source),
                    material: fixture.material,
                    shadow: shadow,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(
    () => ui.FragmentProgram.fromAsset(
      'packages/droplets_ui/shaders/merged_edge.frag',
    ),
  );
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final result = (await tester.runAsync(
    () => boundary.toImage(pixelRatio: fixture.dpr),
  ))!;
  await tester.pumpWidget(const SizedBox());
  expect([result.width, result.height], [fixture.width, fixture.height]);
  return result;
}

double _bodyDistance(DropletMergedGeometry g, Offset point) {
  final p = point - g.body.center;
  final r = p.dx < 0
      ? (p.dy < 0 ? g.corners.topLeft.x : g.corners.bottomLeft.x)
      : (p.dy < 0 ? g.corners.topRight.x : g.corners.bottomRight.x);
  final qx = p.dx.abs() - g.body.width / 2 + r;
  final qy = p.dy.abs() - g.body.height / 2 + r;
  final ox = math.max(qx, 0.0), oy = math.max(qy, 0.0);
  return math.sqrt(ox * ox + oy * oy) + math.min(math.max(qx, qy), 0.0) - r;
}

double _unionDistance(DropletMergedGeometry g, Offset p) {
  final a = _bodyDistance(g, p);
  final b = (p - g.circleCenter).distance - g.circleRadius;
  final k = g.smoothness;
  if (k == 0) return math.min(a, b);
  final h = (.5 + .5 * (b - a) / k).clamp(0.0, 1.0);
  return b * (1 - h) + a * h - k * h * (1 - h);
}

class _Errors {
  final bins = List<int>.filled(256, 0);
  int total = 0, count = 0, maxError = 0;
  void add(int value) {
    bins[value]++;
    total += value;
    count++;
    maxError = math.max(maxError, value);
  }

  Map<String, Object?> report() {
    if (count == 0) {
      return {'samples': 0, 'mae': null, 'p95': null, 'max': null};
    }
    var sum = 0, p95 = 255;
    for (var i = 0; i < bins.length; i++) {
      sum += bins[i];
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

Map<String, Object?> _measure(
  _Fixture f,
  ByteData source,
  ByteData expected,
  ByteData actual,
  ByteData expectedLayer,
  ByteData actualLayer,
  ByteData noShadowLayer,
) {
  final g = f.geometry;
  final frame = _Errors(),
      inside = _Errors(),
      droplet = _Errors(),
      neck = _Errors(),
      alpha = _Errors(),
      shadow = _Errors();
  var intersection = 0,
      union = 0,
      expectedArea = 0,
      actualArea = 0,
      beyondBody = 0,
      expectedBeyondBody = 0,
      changed = 0,
      exteriorLeak = 0,
      blackShadowLeak = 0;
  var sx = 0.0, sy = 0.0, rx = 0.0, ry = 0.0;
  for (var y = 0; y < f.height; y++) {
    for (var x = 0; x < f.width; x++) {
      final p = Offset((x + .5) / f.dpr, (y + .5) / f.dpr);
      final body = _bodyDistance(g, p);
      final d = _unionDistance(g, p);
      final circle = (p - g.circleCenter).distance - g.circleRadius;
      final i = (y * f.width + x) * 4;
      final a = actualLayer.getUint8(i + 3), r = expectedLayer.getUint8(i + 3);
      final am = a >= 128, rm = r >= 128;
      if (am || rm) union++;
      if (am && rm) intersection++;
      if (am) {
        actualArea++;
        sx += p.dx;
        sy += p.dy;
        if (body > 0) beyondBody++;
      }
      if (rm) {
        expectedArea++;
        rx += p.dx;
        ry += p.dy;
        if (body > 0) expectedBeyondBody++;
      }
      alpha.add((a - r).abs());
      if (d > 2 / f.dpr) {
        shadow.add((a - r).abs());
        exteriorLeak = math.max(exteriorLeak, noShadowLayer.getUint8(i + 3));
        for (var c = 0; c < 3; c++) {
          blackShadowLeak = math.max(
            blackShadowLeak,
            actualLayer.getUint8(i + c),
          );
        }
      }
      for (var c = 0; c < 3; c++) {
        final v = actual.getUint8(i + c), e = expected.getUint8(i + c);
        final err = (v - e).abs();
        frame.add(err);
        if (d < -2 / f.dpr) {
          inside.add(err);
          if ((v - source.getUint8(i + c)).abs() > 12) changed++;
          if (body > 2 / f.dpr) droplet.add(err);
          // Interior pixels outside BOTH original shapes are the optical
          // bridge, so this cannot be passed by drawing independent shapes.
          if (body > 0 && circle > 0) neck.add(err);
        }
      }
    }
  }
  final actualCenter = [sx / actualArea, sy / actualArea];
  final expectedCenter = [rx / expectedArea, ry / expectedArea];
  return {
    'fullFrame': frame.report(),
    'interior': inside.report(),
    'dropletInteriorOutsideBody': droplet.report(),
    'bridgeInteriorOutsideBoth': neck.report(),
    'layerAlpha': alpha.report(),
    'exteriorShadowAlpha': shadow.report(),
    'maskIoU': union == 0 ? 0 : intersection / union,
    'actualAreaPixels': actualArea,
    'referenceAreaPixels': expectedArea,
    'actualBeyondBodyPixels': beyondBody,
    'referenceBeyondBodyPixels': expectedBeyondBody,
    'actualCentroidLogical': actualArea == 0 ? null : actualCenter,
    'referenceCentroidLogical': expectedArea == 0 ? null : expectedCenter,
    'changedInteriorChannels': changed,
    'outsideNoShadowAlphaMax': exteriorLeak,
    'outsideShadowRgbMax': blackShadowLeak,
  };
}

Future<void> _panel(_Fixture f, List<ui.Image> images, String name) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (var i = 0; i < images.length; i++) {
    canvas.drawImage(images[i], Offset((i * f.width).toDouble(), 0), Paint());
  }
  final picture = recorder.endRecording();
  try {
    final panel = await picture.toImage(f.width * images.length, f.height);
    try {
      await _save(panel, name);
    } finally {
      panel.dispose();
    }
  } finally {
    picture.dispose();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'production merged surface matches pinned droplet silhouette and optics',
    (tester) async {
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
      final fixture = _Fixture(
        (manifest['captures'] as List).cast<Map>().singleWhere(
          (f) => f['id'] == 'droplet-melt',
        ),
      );
      final images = <ui.Image>[];
      try {
        Future<ui.Image> load(String kind) async {
          final result = (await tester.runAsync(
            () => _load(fixture.file(kind)),
          ))!;
          images.add(result);
          expect(
            [result.width, result.height],
            [fixture.width, fixture.height],
          );
          return result;
        }

        final source = await load('source'),
            expected = await load('composite'),
            expectedLayer = await load('layer');
        final actual = await _capture(
          tester,
          fixture,
          source,
          transparent: false,
          shadow: fixture.shadow,
        );
        images.add(actual);
        final layer = await _capture(
          tester,
          fixture,
          source,
          transparent: true,
          shadow: fixture.shadow,
        );
        images.add(layer);
        final noShadow = await _capture(
          tester,
          fixture,
          source,
          transparent: true,
          shadow: DropletMergedShadow.none,
        );
        images.add(noShadow);
        final report = (await tester.runAsync(() async {
          await _save(actual, 'droplet-melt-merged.png');
          await _save(layer, 'droplet-melt-merged-layer.png');
          await _save(noShadow, 'droplet-melt-merged-no-shadow-layer.png');
          await _panel(fixture, [
            source,
            expected,
            actual,
          ], 'droplet-melt-merged-comparison.png');
          await _panel(fixture, [
            expectedLayer,
            layer,
            noShadow,
          ], 'droplet-melt-merged-alpha-comparison.png');
          final results = _measure(
            fixture,
            await _pixels(source),
            await _pixels(expected),
            await _pixels(actual),
            await _pixels(expectedLayer),
            await _pixels(layer),
            await _pixels(noShadow),
          );
          await File('$_output/merged-comparison.json').writeAsString(
            const JsonEncoder.withIndent('  ').convert({
              'upstream': manifest['upstream'],
              'fixture': fixture.entry,
              'renderer': 'DropletMergedSurface explicit edge overlay',
              'metrics': results,
              'roi': 'interior >2 physical pixels; bridge inside union but outside both component shapes',
              'silhouette': 'actual transparent layer alpha >=128; shadow excluded by threshold',
              'targets': {
                'maskIoU': .99,
                'interiorMae': 3,
                'interiorP95': 10,
                'outsideNoShadowAlphaMax': 0,
              },
              'panelOrder': ['source', 'upstream', 'Flutter'],
              'alphaPanelOrder': [
                'upstream layer',
                'Flutter layer',
                'Flutter layer without shadow',
              ],
            }),
          );
          return results;
        }))!;
        debugPrint('UPSTREAM_MERGED $report');
        expect(report['referenceAreaPixels'], 15066);
        expect(report['referenceBeyondBodyPixels'], 3266);
        expect(report['maskIoU'], greaterThanOrEqualTo(.99));
        expect(report['actualBeyondBodyPixels'], greaterThan(3000));
        expect(
          (report['bridgeInteriorOutsideBoth'] as Map)['samples'],
          greaterThan(0),
        );
        expect(report['changedInteriorChannels'], greaterThan(100));
        expect(report['outsideNoShadowAlphaMax'], 0);
        expect(report['outsideShadowRgbMax'], 0);
        expect((report['interior'] as Map)['mae'], lessThanOrEqualTo(3));
        expect((report['interior'] as Map)['p95'], lessThanOrEqualTo(10));
      } finally {
        for (final image in images) {
          image.dispose();
        }
      }
    },
  );
}
