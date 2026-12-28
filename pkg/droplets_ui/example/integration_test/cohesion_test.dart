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
const _size = Size(320, 224);
double _number(Object? n) => (n as num).toDouble();
List<double> _vector(Object? n) => (n as List).map(_number).toList();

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

Future<ByteData> _pixels(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
Future<void> _save(ui.Image image, String name) async {
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File('$_output/$name.png').writeAsBytes(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
}

class _Harness {
  _Harness(this.tester, this.source);
  final WidgetTester tester;
  final ui.Image source;
  final key = GlobalKey();
  final surfaceKey = GlobalKey();
  Future<ui.Image> capture(
    DropletCohesionGeometry geometry,
    DropletMaterial material, {
    double dpr = 1,
    DropletMergedShadow shadow = DropletMergedShadow.none,
    bool composite = false,
  }) async {
    await tester.runAsync(() => DropletCohesionSurface.precache(material));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(devicePixelRatio: dpr),
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox.fromSize(
                size: _size,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (composite)
                      RawImage(
                        image: source,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.none,
                      ),
                    DropletCohesionSurface(
                      key: surfaceKey,
                      outputSize: _size,
                      geometry: geometry,
                      source: DropletImageSource(source),
                      material: material,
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
    await tester.pumpAndSettle();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final result = (await tester.runAsync(
      () => boundary.toImage(pixelRatio: dpr),
    ))!;
    expect(
      [result.width, result.height],
      [(320 * dpr).round(), (224 * dpr).round()],
    );
    return result;
  }
}

Map<String, Object> _coverage(
  ui.Image image,
  ByteData data,
  DropletCohesionGeometry geometry,
  double dpr,
) {
  var actualArea = 0,
      expectedArea = 0,
      intersection = 0,
      union = 0,
      bridge = 0,
      bridgeCovered = 0,
      outsideAlpha = 0,
      outsideRgb = 0,
      shadowPixels = 0;
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final point = Offset((x + .5) / dpr, (y + .5) / dpr);
      final distance = geometry.distanceTo(point);
      final i = (y * image.width + x) * 4, a = data.getUint8(i + 3);
      final actual = a >= 128, expected = distance <= 0;
      if (actual) actualArea++;
      if (expected) expectedArea++;
      if (actual && expected) intersection++;
      if (actual || expected) union++;
      if (distance < -2 / dpr &&
          geometry.shapes.every((s) => s.distanceTo(point) > 0)) {
        bridge++;
        if (actual) bridgeCovered++;
      }
      if (distance > 2 / dpr) {
        outsideAlpha = math.max(outsideAlpha, a);
        if (a > 0) shadowPixels++;
        for (var c = 0; c < 3; c++) {
          outsideRgb = math.max(outsideRgb, data.getUint8(i + c));
        }
      }
    }
  }
  return {
    'iou': intersection / union,
    'actualArea': actualArea,
    'expectedArea': expectedArea,
    'deepBridgePixels': bridge,
    'coveredDeepBridgePixels': bridgeCovered,
    'exteriorAlphaMax': outsideAlpha,
    'exteriorRgbMax': outsideRgb,
    'exteriorShadowPixels': shadowPixels,
  };
}

Map<String, Object> _referenceErrors(
  ByteData actual,
  ByteData reference,
  DropletCohesionGeometry geometry,
) {
  var total = 0, count = 0, frame = 0;
  final bins = List<int>.filled(256, 0);
  for (var y = 0; y < 224; y++) {
    for (var x = 0; x < 320; x++) {
      final inside = geometry.distanceTo(Offset(x + .5, y + .5)) < -2;
      for (var c = 0; c < 3; c++) {
        final i = (y * 320 + x) * 4 + c,
            e = (actual.getUint8(i) - reference.getUint8(i)).abs();
        frame += e;
        if (inside) {
          total += e;
          count++;
          bins[e]++;
        }
      }
    }
  }
  var sum = 0, p95 = 255;
  for (var i = 0; i < 256; i++) {
    sum += bins[i];
    if (sum >= .95 * count) {
      p95 = i;
      break;
    }
  }
  return {
    'interiorMae': total / count,
    'interiorP95': p95,
    'frameMae': frame / (320 * 224 * 3),
  };
}

DropletCohesionGeometry _group({bool moved = false}) => DropletCohesionGeometry(
  smoothness: 40,
  opticalFrame: const Rect.fromLTWH(30, 65, 260, 95),
  shapes: [
    DropletCohesionShape.roundedRect(
      const Rect.fromLTRB(30, 82, 120, 142),
      corners: BorderRadius.circular(22),
    ),
    DropletCohesionShape.circle(
      center: Offset(145, moved ? 68 : 112),
      radius: 20,
    ),
    DropletCohesionShape.roundedRect(
      const Rect.fromLTRB(173, 80, 235, 144),
      corners: const BorderRadius.only(
        topLeft: Radius.circular(18),
        topRight: Radius.circular(28),
        bottomRight: Radius.circular(12),
        bottomLeft: Radius.circular(20),
      ),
    ),
    DropletCohesionShape.circle(
      center: Offset(moved ? 278 : 262, 112),
      radius: 22,
    ),
  ],
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  test('ordered immutable cohesion geometry, analytic hit regions', () {
    final a = _group(),
        b = _group(moved: true),
        mid = DropletCohesionGeometry.lerp(a, b, .5);
    expect(a.shapes.length, 4);
    expect(mid.shapes[1].bounds.center.dy, 90);
    expect(a.contains(const Offset(122, 112)), isTrue);
    expect(
      a.shapes.every((s) => s.distanceTo(const Offset(122, 112)) > 0),
      isTrue,
    );
    expect(a.contains(const Offset(2, 2)), isFalse);
    expect(() => a.shapes.clear(), throwsUnsupportedError);
    expect(DropletCohesionGeometry.lerp(a, b, 0), a);
    expect(DropletCohesionGeometry.lerp(a, b, 1), b);
    expect(
      () => DropletCohesionGeometry(shapes: [], smoothness: 0),
      throwsArgumentError,
    );
    expect(
      () => DropletCohesionGeometry(
        shapes: List.filled(5, a.shapes.first),
        smoothness: 0,
      ),
      throwsArgumentError,
    );
  });

  testWidgets('actual four-shape clear/frost cohesion and pinned droplet', (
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
    final fixture = (manifest['captures'] as List).cast<Map>().singleWhere(
      (e) => e['id'] == 'droplet-melt',
    );
    final values = ((fixture['layers'] as List).single as Map)['values'] as Map;
    final unit = _number(values['uUnit']) / _number(fixture['dpr']);
    final center = _vector(values['uCenter']),
        half = _vector(values['uHalf']),
        radii = _vector(values['uCorners']),
        drop = _vector(values['uDrop']);
    final origin = Offset(center[0] * unit, center[1] * unit);
    final body = Rect.fromCenter(
      center: origin,
      width: 2 * half[0] * unit,
      height: 2 * half[1] * unit,
    );
    Radius radius(int i) => Radius.circular(radii[i] * unit);
    final droplet = DropletCohesionGeometry(
      smoothness: drop[2] * unit,
      opticalFrame: body,
      shapes: [
        DropletCohesionShape.roundedRect(
          body,
          corners: BorderRadius.only(
            topLeft: radius(0),
            topRight: radius(1),
            bottomRight: radius(2),
            bottomLeft: radius(3),
          ),
        ),
        DropletCohesionShape.circle(
          center: origin + Offset(drop[0] * unit, 0),
          radius: drop[1] * unit,
        ),
      ],
    );
    expect(_number(values['uBand']), 0);
    final color = _vector(values['uColor']);
    final material = DropletMaterial(
      tint: Color.from(
        alpha: _number(values['uFrost']),
        red: color[0],
        green: color[1],
        blue: color[2],
      ),
      optics: DropletOptics(
        refraction: _number(values['uRefract']) / 44,
        dispersion: _number(values['uDisp']),
        magnify: _number(values['uMag']),
        thickness: _number(values['uBevel']) * unit,
        light: _number(values['uRim']) / .55,
        saturation: _number(values['uSaturation']),
        bendCurve: _number(values['uBendCurve']),
        bendDepth: _number(values['uEdgeBand']) / .35,
        clearBlur: _number(values['uBlurCenter']),
        clearBlurEdge: _number(values['uBlurEdge']),
      ),
    );
    final shadow = DropletMergedShadow(
      opacity: _number(values['uShadow']),
      softness: _number(values['uShadowSoft']) * unit,
      offset: _number(values['uShadowOffset']) * unit,
      flush: _number(values['uShadowFlush']) > .5,
    );
    final source = (await tester.runAsync(
      () => _load((fixture['source'] as Map)['file'] as String),
    ))!;
    final reference = (await tester.runAsync(
      () => _load((fixture['composite'] as Map)['file'] as String),
    ))!;
    final harness = _Harness(tester, source);
    final reports = <Map<String, Object>>[];
    try {
      final actual = await harness.capture(
        droplet,
        material,
        shadow: shadow,
        composite: true,
      );
      try {
        reports.add(
          (await tester.runAsync(() async {
            await _save(actual, 'cohesion-pinned-droplet');
            return {
              'case': 'pinned-droplet',
              ..._referenceErrors(
                await _pixels(actual),
                await _pixels(reference),
                droplet,
              ),
            };
          }))!,
        );
      } finally {
        actual.dispose();
      }
      final a = _group(), b = _group(moved: true);
      for (final dpr in [1.0, 2.0]) {
        // Same mounted surface, changed declarative geometry; no recapture.
        for (final entry in [
          ('clear-a', a, material, DropletMergedShadow.none),
          (
            'clear-mid',
            DropletCohesionGeometry.lerp(a, b, .5),
            material,
            DropletMergedShadow.none,
          ),
          ('clear-b', b, material, DropletMergedShadow.none),
          (
            'frost-a',
            a,
            material.copyWith(blurSigma: 7),
            DropletMergedShadow.none,
          ),
          ('shadow-a', a, material, shadow),
        ]) {
          final (name, g, m, s) = entry;
          final image = await harness.capture(g, m, dpr: dpr, shadow: s);
          try {
            reports.add(
              (await tester.runAsync(() async {
                await _save(image, 'cohesion-$name-${dpr.toInt()}x');
                return {
                  'case': name,
                  'dpr': dpr,
                  ..._coverage(image, await _pixels(image), g, dpr),
                };
              }))!,
            );
          } finally {
            image.dispose();
          }
        }
        final clear = await harness.capture(a, material, dpr: dpr);
        final frost = await harness.capture(
          a,
          material.copyWith(blurSigma: 7),
          dpr: dpr,
        );
        try {
          reports.add(
            (await tester.runAsync(() async {
              final c = await _pixels(clear), f = await _pixels(frost);
              var alpha = 0, changes = 0;
              for (var i = 0; i < clear.width * clear.height; i++) {
                alpha = math.max(
                  alpha,
                  (c.getUint8(i * 4 + 3) - f.getUint8(i * 4 + 3)).abs(),
                );
                if (c.getUint8(i * 4 + 3) >= 250) {
                  for (var j = 0; j < 3; j++) {
                    if ((c.getUint8(i * 4 + j) - f.getUint8(i * 4 + j)).abs() >
                        3) {
                      changes++;
                    }
                  }
                }
              }
              return {
                'case': 'frost-vs-clear',
                'dpr': dpr,
                'alphaDeltaMax': alpha,
                'changedInteriorChannels': changes,
              };
            }))!,
          );
        } finally {
          clear.dispose();
          frost.dispose();
        }
      }
      await File('$_output/cohesion-comparisons.json').writeAsString(
        const JsonEncoder.withIndent('  ').convert({
          'upstream': manifest['upstream'],
          'method': 'pinned two-shape composite plus actual alpha compared to ordered analytic field for independent four-shape motion, clear/frost/shadow. No upstream four-shape parity claim.',
          'reports': reports,
        }),
      );
      for (final report in reports) {
        debugPrint('COHESION $report');
        final name = report['case'];
        if (name == 'pinned-droplet') {
          expect(report['interiorMae'], lessThanOrEqualTo(3));
          expect(report['interiorP95'], lessThanOrEqualTo(10));
        } else if (name == 'frost-vs-clear') {
          expect(report['alphaDeltaMax'], 0);
          expect(report['changedInteriorChannels'], greaterThan(100));
        } else {
          expect(report['iou'], greaterThanOrEqualTo(.99), reason: '$report');
          expect(report['exteriorRgbMax'], 0);
          if (name == 'shadow-a') {
            expect(report['exteriorShadowPixels'], greaterThan(100));
          } else {
            expect(report['exteriorAlphaMax'], 0);
          }
          if (name == 'clear-a' || name == 'frost-a') {
            expect(report['deepBridgePixels'], greaterThan(10));
            expect(
              report['coveredDeepBridgePixels'],
              report['deepBridgePixels'],
            );
          }
        }
      }
      for (final dpr in [1.0, 2.0]) {
        final start = reports.singleWhere(
          (r) => r['case'] == 'clear-a' && r['dpr'] == dpr,
        );
        final end = reports.singleWhere(
          (r) => r['case'] == 'clear-b' && r['dpr'] == dpr,
        );
        expect(start['actualArea'], isNot(end['actualArea']));
      }
    } finally {
      await tester.pumpWidget(const SizedBox());
      source.dispose();
      reference.dispose();
    }
  });
}
