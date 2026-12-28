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

double _number(Object? value) => (value as num).toDouble();
List<double> _vector(Object? value) =>
    (value as List<dynamic>).map(_number).toList();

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

Future<void> _save(ui.Image image, String name) async {
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File('$_output/$name').writeAsBytes(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
}

final class _Fixture {
  _Fixture(this.entry)
    : values = ((entry['layers'] as List).single as Map)['values'] as Map,
      dpr = _number(entry['dpr']);

  final Map entry, values;
  final double dpr;
  String get id => entry['id'] as String;
  double get unit => _number(values['uUnit']) / dpr;
  int get width => entry['width'] as int;
  int get height => entry['height'] as int;
  List<double> get corners =>
      _vector(values['uCorners']).map((x) => x * unit).toList();

  Rect get bounds {
    final c = _vector(values['uCenter']);
    final h = _vector(values['uHalf']);
    return Rect.fromCenter(
      center: Offset(c[0] * unit, c[1] * unit),
      width: 2 * h[0] * unit,
      height: 2 * h[1] * unit,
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

  DropletMaterial get material {
    final color = _vector(values['uColor']);
    final bezel = _vector(values['uBezel']);
    final radial = _vector(values['uRadial']);
    final mirror = _vector(values['uMirror']);
    final mode = bezel[0] > 0
        ? DropletBendMode.bezel
        : radial.any((v) => v != 0)
        ? DropletBendMode.radial
        : DropletBendMode.edge;
    // The upstream radial pull is 6.5% of viewport dimensions, which the
    // explicit surface obtains from the normalized full-source region.
    final refraction = switch (mode) {
      .bezel => 2 * bezel[1] / bezel[0],
      .radial => radial[0] * unit / (width / dpr * 0.065),
      .edge => _number(values['uRefract']) / 44,
    };
    if (mode == .radial) {
      expect(
        radial[1] * unit,
        closeTo(height / dpr * 0.065 * refraction, 1e-6),
      );
    }
    return DropletMaterial(
      tint: Color.from(
        alpha: _number(values['uFrost']),
        red: color[0],
        green: color[1],
        blue: color[2],
      ),
      blurSigma: _number(values['uFrostBlur']) * unit,
      optics: DropletOptics(
        bendMode: mode,
        refraction: refraction,
        dispersion: mode == .bezel ? bezel[3] / 0.2 : _number(values['uDisp']),
        magnify: _number(values['uMag']),
        thickness: _number(values['uBevel']) * unit,
        saturation: _number(values['uSaturation']),
        light: _number(values['uRim']) / 0.55,
        bendCurve: _number(values['uBendCurve']),
        bendDepth: _number(values['uEdgeBand']) / 0.35,
        frostMix: _number(values['uFrostMix']),
        clearBlur: _number(values['uBlurCenter']),
        clearBlurEdge: _number(values['uBlurEdge']),
        frostEdge: _number(values['uFrostEdge']),
        bezelDepth: bezel[0] * unit,
        bezelZoom: bezel[2],
        bezelShine: _number(values['uBezelShine']),
        reflection: mirror[0],
        reflectionReach: _number(values['uReach']) * unit,
      ),
    );
  }
}

Future<ui.Image> _capture(
  WidgetTester tester,
  _Fixture f,
  ui.Image source,
  DropletQuality quality,
) async {
  final key = GlobalKey();
  final bounds = f.bounds;
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(devicePixelRatio: f.dpr),
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: f.width / f.dpr,
              height: f.height / f.dpr,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RawImage(
                    image: source,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.none,
                  ),
                  Positioned.fromRect(
                    rect: bounds,
                    child: DropletSurface(
                      renderer: .explicit,
                      material: f.material,
                      quality: quality,
                      shape: RoundedRectangleBorder(borderRadius: f.radii),
                      source: DropletImageSource(
                        source,
                        rect: Rect.fromLTRB(
                          bounds.left * f.dpr,
                          bounds.top * f.dpr,
                          bounds.right * f.dpr,
                          bounds.bottom * f.dpr,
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
  await tester.runAsync(
    () => DropletShaderPrograms.load(f.material, explicit: true),
  );
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final result = (await tester.runAsync(
    () => boundary.toImage(pixelRatio: f.dpr),
  ))!;
  await tester.pumpWidget(const SizedBox());
  return result;
}

double _distance(double x, double y, Rect bounds, List<double> radii) {
  final px = x - bounds.center.dx;
  final py = y - bounds.center.dy;
  final r = px < 0
      ? (py < 0 ? radii[0] : radii[3])
      : (py < 0 ? radii[1] : radii[2]);
  final qx = px.abs() - bounds.width / 2 + r;
  final qy = py.abs() - bounds.height / 2 + r;
  final ox = math.max(qx, 0.0);
  final oy = math.max(qy, 0.0);
  return math.sqrt(ox * ox + oy * oy) + math.min(math.max(qx, qy), 0.0) - r;
}

Map<String, Object> _metrics(
  _Fixture f,
  ByteData source,
  ByteData reference,
  ByteData actual,
) {
  final bounds = f.bounds;
  final radii = f.corners;
  final hist = List<int>.filled(256, 0);
  var count = 0,
      total = 0,
      whole = 0,
      outsideMax = 0,
      outsideReferenceMax = 0,
      changed = 0;
  for (var y = 0; y < f.height; y++) {
    for (var x = 0; x < f.width; x++) {
      final d = _distance((x + 0.5) / f.dpr, (y + 0.5) / f.dpr, bounds, radii);
      final index = (y * f.width + x) * 4;
      for (var c = 0; c < 3; c++) {
        final s = source.getUint8(index + c);
        final r = reference.getUint8(index + c);
        final a = actual.getUint8(index + c);
        final error = (r - a).abs();
        whole += error;
        if (d < -2 / f.dpr) {
          count++;
          total += error;
          hist[error]++;
          if ((a - s).abs() > 12) changed++;
        } else if (d > 2 / f.dpr) {
          outsideMax = math.max(outsideMax, (s - a).abs());
          outsideReferenceMax = math.max(outsideReferenceMax, (s - r).abs());
        }
      }
    }
  }
  var accumulated = 0, p95 = 255;
  for (var i = 0; i < hist.length; i++) {
    accumulated += hist[i];
    if (accumulated >= count * 0.95) {
      p95 = i;
      break;
    }
  }
  return {
    'mae': total / count,
    'p95': p95,
    'samples': count,
    'changedChannels': changed,
    'outsideMaxError': outsideMax,
    'upstreamOutsideMaxError': outsideReferenceMax,
    'wholeFrameMae': whole / (f.width * f.height * 3),
  };
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'manifest-derived native optical profiles and frost quality candidates',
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
      final entries = (manifest['captures'] as List).cast<Map>();
      final reports = <Map<String, Object>>[];
      for (final id in [
        'edge-default-1x',
        'edge-default-2x',
        'radial-card',
        'bezel-spectral',
        'environment-reflection',
        'frost-isolated-1x',
      ]) {
        final fixture = _Fixture(entries.singleWhere((e) => e['id'] == id));
        final source = (await tester.runAsync(
          () => _load((fixture.entry['source'] as Map)['file'] as String),
        ))!;
        final expected = (await tester.runAsync(
          () => _load((fixture.entry['composite'] as Map)['file'] as String),
        ))!;
        try {
          expect(
            [source.width, source.height, expected.width, expected.height],
            [fixture.width, fixture.height, fixture.width, fixture.height],
          );
          final qualityLevels = id == 'frost-isolated-1x'
              ? [
                  DropletQuality.efficient,
                  DropletQuality.balanced,
                  DropletQuality.reference,
                ]
              : [DropletQuality.reference];
          for (final quality in qualityLevels) {
            final actual = await _capture(tester, fixture, source, quality);
            try {
              expect(
                [actual.width, actual.height],
                [fixture.width, fixture.height],
              );
              final report = (await tester.runAsync(() async {
                final metrics = _metrics(
                  fixture,
                  await _pixels(source),
                  await _pixels(expected),
                  await _pixels(actual),
                );
                final name = '$id-${quality.name}';
                await _save(actual, '$name-profile.png');
                final recorder = ui.PictureRecorder();
                final canvas = Canvas(recorder);
                final images = [source, expected, actual];
                for (var i = 0; i < images.length; i++) {
                  canvas.drawImage(
                    images[i],
                    Offset((i * fixture.width).toDouble(), 0),
                    Paint(),
                  );
                }
                final picture = recorder.endRecording();
                try {
                  final panel = await picture.toImage(
                    fixture.width * 3,
                    fixture.height,
                  );
                  try {
                    await _save(panel, '$name-profile-comparison.png');
                  } finally {
                    panel.dispose();
                  }
                } finally {
                  picture.dispose();
                }
                return <String, Object>{
                  'fixture': id,
                  'quality': quality.name,
                  'mode': fixture.material.optics.bendMode.name,
                  'upstreamShadow': _number(fixture.values['uShadow']),
                  ...metrics,
                };
              }))!;
              reports.add(report);
              debugPrint('UPSTREAM_PROFILE $report');
              expect(report['changedChannels'], greaterThan(100));
              expect(report['outsideMaxError'], lessThanOrEqualTo(1));
              // Report new modes as measured candidates until their native
              // parity thresholds are established; preserve existing gates.
              if (id == 'frost-isolated-1x' && quality == .reference) {
                expect(report['mae'], lessThanOrEqualTo(3));
                expect(report['p95'], lessThanOrEqualTo(10));
              }
            } finally {
              actual.dispose();
            }
          }
        } finally {
          source.dispose();
          expected.dispose();
        }
      }
      await File('$_output/profile-comparisons.json').writeAsString(
        const JsonEncoder.withIndent('  ').convert({
          'upstream': manifest['upstream'],
          'roi': 'interior by >2 device pixels; complete frame separately includes unimplemented exterior shader shadow',
          'targets': {'mae': 3, 'p95': 10, 'outsideMaxError': 1},
          'panelOrder': ['synthetic source', 'upstream', 'Flutter'],
          'results': reports,
        }),
      );
    },
  );
}
