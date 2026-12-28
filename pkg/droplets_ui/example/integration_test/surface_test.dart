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

const referenceDirectory = String.fromEnvironment('LIQUID_REFERENCE_DIR');
const resultDirectory = String.fromEnvironment('LIQUID_RESULT_DIR');

Future<ui.Image> _load(String path) async {
  final bytes = await File(path).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<ByteData> _rgba(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

Future<void> _writePng(ui.Image image, String filename) async {
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File(filename).writeAsBytes(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
}

double _distance(double x, double y, Rect bounds, double radius) {
  final qx = (x - bounds.center.dx).abs() - bounds.width / 2 + radius;
  final qy = (y - bounds.center.dy).abs() - bounds.height / 2 + radius;
  final ox = math.max(qx, 0);
  final oy = math.max(qy, 0);
  return math.sqrt(ox * ox + oy * oy) + math.min(math.max(qx, qy), 0) - radius;
}

Map<String, Object> _compare(
  ByteData expected,
  ByteData actual,
  ByteData baseline,
  int width,
  int height,
  double dpr,
  Rect bounds,
  double radius,
) {
  final hist = List<int>.filled(256, 0);
  var samples = 0;
  var total = 0;
  var changed = 0;
  var outside = 0;
  var outsideMax = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final d = _distance((x + 0.5) / dpr, (y + 0.5) / dpr, bounds, radius);
      final offset = (y * width + x) * 4;
      if (d < -2 / dpr) {
        for (var c = 0; c < 3; c++) {
          final error =
              (expected.getUint8(offset + c) - actual.getUint8(offset + c))
                  .abs();
          hist[error]++;
          total += error;
          samples++;
          if ((baseline.getUint8(offset + c) - actual.getUint8(offset + c))
                  .abs() >
              12) {
            changed++;
          }
        }
      } else if (d > 2 / dpr) {
        for (var c = 0; c < 4; c++) {
          outside++;
          outsideMax = math.max(
            outsideMax,
            (baseline.getUint8(offset + c) - actual.getUint8(offset + c)).abs(),
          );
        }
      }
    }
  }
  var accumulated = 0;
  var p95 = 255;
  for (var i = 0; i < hist.length; i++) {
    accumulated += hist[i];
    if (accumulated >= samples * 0.95) {
      p95 = i;
      break;
    }
  }
  return {
    'mae': total / samples,
    'p95': p95,
    'samples': samples,
    'changedChannels': changed,
    'outsideSamples': outside,
    'outsideMaxError': outsideMax,
  };
}

Future<ui.Image> _capture(
  WidgetTester tester,
  ui.Image source,
  Rect bounds,
  double radius,
  DropletMaterial material,
  DropletRenderMode mode,
  double dpr, {
  double? logicalWidth,
  double? logicalHeight,
  DropletQuality quality = .reference,
}) async {
  final key = GlobalKey();
  final sceneWidth = logicalWidth ?? source.width / dpr;
  final sceneHeight = logicalHeight ?? source.height / dpr;
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(devicePixelRatio: dpr),
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: sceneWidth,
              height: sceneHeight,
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
                      renderer: mode,
                      material: material,
                      quality: quality,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(radius),
                      ),
                      source: mode == .explicit
                          ? DropletImageSource(
                              source,
                              rect: Rect.fromLTRB(
                                bounds.left * dpr,
                                bounds.top * dpr,
                                bounds.right * dpr,
                                bounds.bottom * dpr,
                              ),
                            )
                          : null,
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
  // Await the packaged shader explicitly, then allow the surface's shared
  // program future to complete. Pixel tests reject fallback output.
  await tester.runAsync(
    () => DropletShaderPrograms.load(material, explicit: mode == .explicit),
  );
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: dpr));
  await tester.pumpWidget(const SizedBox());
  return image!;
}

Future<ui.Image> _montage(List<ui.Image> images) async {
  final w = images.first.width;
  final h = images.first.height;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (var i = 0; i < images.length; i++) {
    canvas.drawImage(images[i], Offset((i * w).toDouble(), 0), Paint());
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(w * images.length, h);
  } finally {
    picture.dispose();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('production surface: actual upstream edge and frost fixtures', (
    tester,
  ) async {
    if (referenceDirectory.isEmpty || resultDirectory.isEmpty) {
      markTestSkipped(
        'Set LIQUID_REFERENCE_DIR and LIQUID_RESULT_DIR for native artifact comparison',
      );
      return;
    }
    final output = Directory(resultDirectory)..createSync(recursive: true);
    final reports = <Map<String, Object>>[];
    final fixtures = [
      (
        'edge-isolated-1x',
        1.0,
        59.5,
        const DropletMaterial(
          tint: Color.from(alpha: 0.12, red: 1, green: 1, blue: 1),
        ),
      ),
      (
        'edge-isolated-2x',
        2.0,
        59.5,
        const DropletMaterial(
          tint: Color.from(alpha: 0.12, red: 1, green: 1, blue: 1),
        ),
      ),
      (
        'frost-isolated-1x',
        1.0,
        32.0,
        const DropletMaterial(
          tint: Color.from(alpha: 0.24, red: 0.76, green: 0.9, blue: 1),
          blurSigma: 7,
          optics: DropletOptics(
            saturation: 1.5,
            magnify: 0.12,
            thickness: 38.4,
          ),
        ),
      ),
    ];
    for (final (name, dpr, radius, material) in fixtures) {
      final source = (await tester.runAsync(
        () => _load('$referenceDirectory/$name-source.png'),
      ))!;
      final expected = (await tester.runAsync(
        () => _load('$referenceDirectory/$name.png'),
      ))!;
      final bounds = const Rect.fromLTWH(50, 52, 220, 120);
      final actual = await _capture(
        tester,
        source,
        bounds,
        radius,
        material,
        .explicit,
        dpr,
      );
      try {
        final report = await tester.runAsync(() async {
          final baseline = await _rgba(source);
          final ref = await _rgba(expected);
          final pixels = await _rgba(actual);
          final metrics = _compare(
            ref,
            pixels,
            baseline,
            actual.width,
            actual.height,
            dpr,
            bounds,
            radius,
          );
          final panel = await _montage([source, expected, actual]);
          try {
            await _writePng(actual, '${output.path}/$name-flutter.png');
            await _writePng(panel, '${output.path}/$name-comparison.png');
          } finally {
            panel.dispose();
          }
          return {
            'fixture': name,
            'dpr': dpr,
            'renderer': 'production explicit',
            ...metrics,
          };
        });
        reports.add(report!);
        debugPrint('UPSTREAM_SURFACE $report');
        // A comparison report is diagnostic until the full parity gate
        // passes. Keep the requested thresholds in the report.
        expect(report['changedChannels'], greaterThan(100));
        expect(report['outsideMaxError'], lessThanOrEqualTo(1));
        if (name.startsWith('edge-isolated') ||
            name.startsWith('frost-isolated')) {
          expect(report['mae'], lessThanOrEqualTo(3));
          expect(report['p95'], lessThanOrEqualTo(10));
        }
        if (name.startsWith('frost-isolated')) {
          final efficient = await _capture(
            tester,
            source,
            bounds,
            radius,
            material,
            .explicit,
            dpr,
            quality: .efficient,
          );
          try {
            final qualityReport = await tester.runAsync(() async {
              final metrics = _compare(
                await _rgba(expected),
                await _rgba(efficient),
                await _rgba(source),
                efficient.width,
                efficient.height,
                dpr,
                bounds,
                radius,
              );
              await _writePng(efficient, '${output.path}/$name-efficient.png');
              return {
                'fixture': name,
                'renderer': 'production explicit efficient',
                ...metrics,
              };
            });
            reports.add(qualityReport!);
            debugPrint('QUALITY_COMPARISON $qualityReport');
          } finally {
            efficient.dispose();
          }
        }
      } finally {
        actual.dispose();
        expected.dispose();
        source.dispose();
      }
    }
    await File('${output.path}/surface-comparisons.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'roi': 'inside SDF by >2 physical pixels; outside >2 physical pixels',
        'targets': {'mae': 3, 'p95': 10, 'outsideMaxError': 1},
        'results': reports,
      }),
    );
    // Preserve the complete report before enforcing the new efficient gate.
    final efficient = reports.singleWhere(
      (r) => r['renderer'] == 'production explicit efficient',
    );
    expect(efficient['mae'], lessThanOrEqualTo(3));
    expect(efficient['p95'], lessThanOrEqualTo(10));
    expect(efficient['outsideMaxError'], lessThanOrEqualTo(1));
    expect(efficient['changedChannels'], greaterThan(100));
  });

  testWidgets('edge frost keeps zero mix and linear partial mix', (
    tester,
  ) async {
    if (referenceDirectory.isEmpty || resultDirectory.isEmpty) {
      markTestSkipped('Set native fixture and result directories');
      return;
    }
    final output = Directory(resultDirectory)..createSync(recursive: true);
    final reports = <Map<String, Object>>[];
    const bounds = Rect.fromLTWH(50, 52, 220, 120);
    const radius = 32.0;
    // Opaque source, identity saturation and no lighting/tint/reflection:
    // mixing the two source samples must be linear in this fixture.
    const optics = DropletOptics(light: 0, dispersion: .6, thickness: 38.4);
    for (final dpr in [1.0, 2.0]) {
      final source = (await tester.runAsync(
        () => _load(
          '$referenceDirectory/edge-isolated-${dpr.toInt()}x-source.png',
        ),
      ))!;
      try {
        for (final quality in [
          DropletQuality.reference,
          DropletQuality.efficient,
        ]) {
          final images = <ui.Image>[];
          try {
            for (final (sigma, mix) in [
              (0.0, 0.0),
              (7.0, 0.0),
              (7.0, .5),
              (7.0, 1.0),
            ]) {
              images.add(
                await _capture(
                  tester,
                  source,
                  bounds,
                  radius,
                  DropletMaterial(
                    tint: const Color(0x00000000),
                    blurSigma: sigma,
                    optics: optics.copyWith(frostMix: mix),
                  ),
                  .explicit,
                  dpr,
                  quality: quality,
                ),
              );
            }
            final report = (await tester.runAsync(() async {
              final bytes = await Future.wait(images.map(_rgba));
              final base = await _rgba(source);
              var zeroError = 0, partialError = 0, outsideError = 0;
              var changed = 0, channels = 0;
              for (var y = 0; y < source.height; y++) {
                for (var x = 0; x < source.width; x++) {
                  final distance = _distance(
                    (x + .5) / dpr,
                    (y + .5) / dpr,
                    bounds,
                    radius,
                  );
                  final i = (y * source.width + x) * 4;
                  for (var c = 0; c < 4; c++) {
                    final clear = bytes[0].getUint8(i + c);
                    final zero = bytes[1].getUint8(i + c);
                    zeroError = math.max(zeroError, (clear - zero).abs());
                    if (distance < -2 / dpr && c < 3) {
                      final full = bytes[3].getUint8(i + c);
                      final partial = bytes[2].getUint8(i + c);
                      partialError = math.max(
                        partialError,
                        (partial - ((zero + full) / 2).round()).abs(),
                      );
                      if ((full - zero).abs() > 12) changed++;
                      channels++;
                    } else if (distance > 2 / dpr) {
                      for (final image in bytes) {
                        outsideError = math.max(
                          outsideError,
                          (image.getUint8(i + c) - base.getUint8(i + c)).abs(),
                        );
                      }
                    }
                  }
                }
              }
              final prefix =
                  '${output.path}/frost-mix-${quality.name}-${dpr.toInt()}x';
              for (var i = 0; i < images.length; i++) {
                await _writePng(images[i], '$prefix-$i.png');
              }
              return <String, Object>{
                'dpr': dpr,
                'quality': quality.name,
                'zeroMixMaxError': zeroError,
                'partialMixMaxError': partialError,
                'outsideMaxError': outsideError,
                'changedChannels': changed,
                'interiorChannels': channels,
              };
            }))!;
            reports.add(report);
            debugPrint('FROST_MIX $report');
          } finally {
            for (final image in images) {
              image.dispose();
            }
          }
        }
      } finally {
        source.dispose();
      }
    }
    await File('${output.path}/frost-mix.json')
        .writeAsString(const JsonEncoder.withIndent('  ').convert(reports));
    for (final report in reports) {
      expect(report['zeroMixMaxError'], lessThanOrEqualTo(1));
      expect(report['partialMixMaxError'], lessThanOrEqualTo(1));
      expect(report['outsideMaxError'], lessThanOrEqualTo(1));
      expect(report['changedChannels'], greaterThan(100));
    }
  });

  testWidgets('live surface translates and resizes without altering outside', (
    tester,
  ) async {
    if (!DropletCapabilities.supportsBackdrop) {
      markTestSkipped('Engine shader filter unsupported');
      return;
    }
    final source = (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xFF283C65), BlendMode.src);
      for (var x = 0; x < 320; x += 8) {
        canvas.drawRect(
          Rect.fromLTWH(x.toDouble(), 0, 4, 224),
          Paint()..color = const Color(0xFFF5BF61),
        );
      }
      // Vertical asymmetry catches a backdrop input flip that vertical
      // stripes alone cannot detect.
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 320, 54),
        Paint()..color = const Color(0xFFE03050),
      );
      canvas.drawRect(
        const Rect.fromLTWH(0, 170, 320, 54),
        Paint()..color = const Color(0xFF30B0D0),
      );
      canvas.drawRect(
        const Rect.fromLTWH(70, 90, 60, 22),
        Paint()..color = const Color(0xFF00FF60),
      );
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(320, 224);
      } finally {
        picture.dispose();
      }
    }))!;
    try {
      for (final bounds in [
        const Rect.fromLTWH(50, 52, 220, 120),
        const Rect.fromLTWH(24, 84, 180, 72),
      ]) {
        final live = await _capture(
          tester,
          source,
          bounds,
          24,
          DropletMaterial.clear,
          .backdrop,
          1,
        );
        final explicit = await _capture(
          tester,
          source,
          bounds,
          24,
          DropletMaterial.clear,
          .explicit,
          1,
        );
        try {
          final report = await tester.runAsync(
            () async => _compare(
              await _rgba(explicit),
              await _rgba(live),
              await _rgba(source),
              320,
              224,
              1,
              bounds,
              24,
            ),
          );
          debugPrint('LIVE_SURFACE bounds=$bounds $report');
          expect(report!['changedChannels'], greaterThan(100));
          expect(report['outsideMaxError'], lessThanOrEqualTo(1));
        } finally {
          live.dispose();
          explicit.dispose();
        }
      }
    } finally {
      source.dispose();
    }
  });
}
