import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

const productionGpuViewport = Size(320, 224);
const productionGpuBounds = Rect.fromLTWH(50, 52, 220, 120);
const productionGpuUniform = BorderRadius.all(Radius.circular(28));
const productionGpuAsymmetric = BorderRadius.only(
  topLeft: Radius.circular(12),
  topRight: Radius.circular(35),
  bottomRight: Radius.circular(21),
  bottomLeft: Radius.circular(48),
);
const productionGpuResultDir = String.fromEnvironment('LIQUID_GPU_RESULT_DIR');
const productionGpuForeground = Center(
  child: Text(
    'Glass',
    style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 18),
  ),
);

class ProductionGpuProfile {
  const ProductionGpuProfile(
    this.name,
    this.material,
    this.quality,
    this.dpr,
    this.radii,
  );
  final String name;
  final DropletMaterial material;
  final DropletQuality quality;
  final double dpr;
  final BorderRadius radii;

  ShapeBorder get shape => RoundedRectangleBorder(borderRadius: radii);
  Rect get region => Rect.fromLTRB(
    productionGpuBounds.left * dpr,
    productionGpuBounds.top * dpr,
    productionGpuBounds.right * dpr,
    productionGpuBounds.bottom * dpr,
  );
}

typedef ProductionGpuRender = Future<ui.Image> Function({
  required Rect region,
  required Size size,
  required double dpr,
  required ShapeBorder shape,
  required DropletMaterial material,
  required DropletQuality quality,
});

typedef ProductionGpuAdapter = ({
  void Function(ui.Image source) setSource,
  ProductionGpuRender render,
  void Function() close,
});

typedef ProductionGpuFrameBuilder = Widget Function(
  ui.Image image,
  ShapeBorder shape,
  Widget child,
);

Future<ui.Image> productionGpuFixture(
  double dpr, {
  bool alternate = false,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(dpr);
  const palette = [
    Color(0xFF173145),
    Color(0xFFE3A53A),
    Color(0xFF208B87),
    Color(0xFFA1345D),
    Color(0xFF5943AE),
  ];
  final paint = Paint();
  for (var y = 0; y < 224; y += 16) {
    for (var x = 0; x < 320; x += 20) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), 20, 16),
        paint
          ..color =
              palette[(x ~/ 20 + 2 * (y ~/ 16) + (alternate ? 1 : 0)) %
                  palette.length],
      );
      canvas.drawRect(
        Rect.fromLTWH(x + 1.0, y + 2.0, 2, 10),
        paint..color = const Color(0xFFF8E8DA),
      );
    }
  }
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 320, 8),
    paint..color = const Color(0xFFEA4020),
  );
  canvas.drawRect(
    const Rect.fromLTWH(0, 215, 320, 9),
    paint..color = const Color(0xFF1BECA0),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      (productionGpuViewport.width * dpr).toInt(),
      (productionGpuViewport.height * dpr).toInt(),
    );
  } finally {
    picture.dispose();
  }
}

Future<ui.Image> productionGpuCompose(
  WidgetTester tester,
  ProductionGpuProfile p,
  ui.Image source, {
  ui.Image? gpuFrame,
  bool baseline = false,
  Widget foreground = productionGpuForeground,
  required ProductionGpuFrameBuilder frameBuilder,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(devicePixelRatio: p.dpr),
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: productionGpuViewport.width,
              height: productionGpuViewport.height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RawImage(
                    image: source,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.none,
                  ),
                  Positioned.fromRect(
                    rect: productionGpuBounds,
                    child: baseline
                        ? foreground
                        : gpuFrame == null
                        ? DropletSurface(
                            renderer: .explicit,
                            shape: p.shape,
                            material: p.material,
                            quality: p.quality,
                            source: DropletImageSource(source, rect: p.region),
                            child: foreground,
                          )
                        : frameBuilder(gpuFrame, p.shape, foreground),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  if (!baseline && gpuFrame == null) {
    await tester.runAsync(
      () => DropletSurface.precache(p.material, explicitSource: true),
    );
  }
  await tester.pumpAndSettle();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = (await tester.runAsync(
    () => boundary.toImage(pixelRatio: p.dpr),
  ))!;
  await tester.pumpWidget(const SizedBox());
  return image;
}

Future<ByteData> productionGpuRgba(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

double _sdf(Offset at, ProductionGpuProfile p) {
  final local = at - productionGpuBounds.center;
  final r = local.dx < 0
      ? (local.dy < 0 ? p.radii.topLeft.x : p.radii.bottomLeft.x)
      : (local.dy < 0 ? p.radii.topRight.x : p.radii.bottomRight.x);
  final qx = local.dx.abs() - productionGpuBounds.width / 2 + r;
  final qy = local.dy.abs() - productionGpuBounds.height / 2 + r;
  final ox = math.max(qx, 0.0), oy = math.max(qy, 0.0);
  return math.sqrt(ox * ox + oy * oy) + math.min(math.max(qx, qy), 0) - r;
}

Map<String, Object> productionGpuMeasure(
  ProductionGpuProfile p,
  int width,
  int height,
  ByteData base,
  ByteData expected,
  ByteData actual,
) {
  final hist = List<int>.filled(256, 0);
  var n = 0,
      sum = 0,
      outside = 0,
      outsideRuntime = 0,
      changed = 0,
      changedRuntime = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final d = _sdf(Offset((x + .5) / p.dpr, (y + .5) / p.dpr), p);
      final i = (y * width + x) * 4;
      for (var c = 0; c < 3; c++) {
        final a = actual.getUint8(i + c);
        final b = expected.getUint8(i + c);
        final s = base.getUint8(i + c);
        if (d < -2 / p.dpr) {
          final e = (a - b).abs();
          hist[e]++;
          n++;
          sum += e;
          if ((a - s).abs() > 12) changed++;
          if ((b - s).abs() > 12) changedRuntime++;
        } else if (d > 2 / p.dpr) {
          outside = math.max(outside, (a - s).abs());
          outsideRuntime = math.max(outsideRuntime, (b - s).abs());
        }
      }
    }
  }
  if (n == 0) throw StateError('No interior samples');
  var cumulative = 0, p95 = 255;
  for (var i = 0; i < hist.length; i++) {
    cumulative += hist[i];
    if (cumulative >= n * .95) {
      p95 = i;
      break;
    }
  }
  return {
    'profile': p.name,
    'dpr': p.dpr,
    'quality': p.quality.name,
    'mae': sum / n,
    'p95': p95,
    'samples': n,
    'outsideMax': outside,
    'runtimeOutsideMax': outsideRuntime,
    'gpuChangedChannels': changed,
    'runtimeChangedChannels': changedRuntime,
  };
}

Future<void> _save(ui.Image image, String path) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File(path).writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Future<void> runProductionGpuProfileSuite(
  WidgetTester tester, {
  required List<ProductionGpuProfile> profiles,
  required Future<ProductionGpuAdapter> Function() loadAdapter,
  required ProductionGpuFrameBuilder frameBuilder,
  required Future<ByteData> Function(ui.Image image) readGpuPixels,
  required String resultDir,
}) async {
  final adapter = (await tester.runAsync(loadAdapter))!;
  final reports = <Map<String, Object>>[];
  final sources = <(double, bool), ui.Image>{};
  final heldOutputs = <ui.Image>[];
  ByteData? firstPixels;
  try {
    for (final p in profiles) {
      final alternate = p.name == 'radial' || p.name == 'reflection';
      final source = sources[(p.dpr, alternate)] ??= (await tester.runAsync(
        () => productionGpuFixture(p.dpr, alternate: alternate),
      ))!;
      adapter.setSource(source);
      final output = (await tester.runAsync(
        () => adapter.render(
          region: p.region,
          size: productionGpuBounds.size,
          dpr: p.dpr,
          shape: p.shape,
          material: p.material,
          quality: p.quality,
        ),
      ))!;
      heldOutputs.add(output);
      ui.Image? baseline, runtime, composed;
      try {
        baseline = await productionGpuCompose(
          tester,
          p,
          source,
          baseline: true,
          frameBuilder: frameBuilder,
        );
        runtime = await productionGpuCompose(
          tester,
          p,
          source,
          frameBuilder: frameBuilder,
        );
        composed = await productionGpuCompose(
          tester,
          p,
          source,
          gpuFrame: output,
          frameBuilder: frameBuilder,
        );
        final report = (await tester.runAsync(() async {
          firstPixels ??= await readGpuPixels(heldOutputs.first);
          final oldPixels = await readGpuPixels(heldOutputs.first);
          expect(
            oldPixels.buffer.asUint8List(
              oldPixels.offsetInBytes,
              oldPixels.lengthInBytes,
            ),
            firstPixels!.buffer.asUint8List(
              firstPixels!.offsetInBytes,
              firstPixels!.lengthInBytes,
            ),
          );
          final runtimeImage = runtime!;
          final composedImage = composed!;
          final result = productionGpuMeasure(
            p,
            composedImage.width,
            composedImage.height,
            await productionGpuRgba(baseline!),
            await productionGpuRgba(runtimeImage),
            await productionGpuRgba(composedImage),
          );
          if (resultDir.isNotEmpty) {
            await Directory(resultDir).create(recursive: true);
            await _save(runtimeImage, '$resultDir/${p.name}-runtime.png');
            await _save(composedImage, '$resultDir/${p.name}-gpu.png');
          }
          return result;
        }))!;
        reports.add(report);
        debugPrint('PRODUCTION_GPU_PARITY $report');
      } finally {
        baseline?.dispose();
        runtime?.dispose();
        composed?.dispose();
      }
    }
    if (resultDir.isNotEmpty) {
      await File('$resultDir/parity.json')
          .writeAsString(const JsonEncoder.withIndent('  ').convert(reports));
    }
    // Keep all diagnostic outputs even if one profile fails the gate.
    for (final report in reports) {
      expect(
        report['runtimeChangedChannels'],
        greaterThan(100),
        reason: report.toString(),
      );
      expect(
        report['gpuChangedChannels'],
        greaterThan(100),
        reason: report.toString(),
      );
      expect(
        report['outsideMax'],
        lessThanOrEqualTo(1),
        reason: report.toString(),
      );
      expect(
        report['runtimeOutsideMax'],
        lessThanOrEqualTo(1),
        reason: report.toString(),
      );
      expect(report['mae'], lessThanOrEqualTo(3), reason: report.toString());
      expect(report['p95'], lessThanOrEqualTo(10), reason: report.toString());
    }
  } finally {
    await tester.pumpWidget(const SizedBox());
    for (final output in heldOutputs) {
      output.dispose();
    }
    for (final source in sources.values) {
      source.dispose();
    }
    adapter.close();
  }
}
