import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui_gpu/liquidglass_ui_gpu.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

const _viewport = Size(320, 224);
const _bounds = Rect.fromLTWH(50, 52, 220, 120);
const _uniform = BorderRadius.all(Radius.circular(28));
const _asymmetric = BorderRadius.only(
  topLeft: Radius.circular(12),
  topRight: Radius.circular(35),
  bottomRight: Radius.circular(21),
  bottomLeft: Radius.circular(48),
);
const _output = String.fromEnvironment('LIQUID_GPU_RESULT_DIR');

Future<ui.Image> _fixture(double dpr, {bool alternate = false}) async {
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
      (_viewport.width * dpr).toInt(),
      (_viewport.height * dpr).toInt(),
    );
  } finally {
    picture.dispose();
  }
}

class _Profile {
  const _Profile(this.name, this.material, this.quality, this.dpr, this.radii);
  final String name;
  final LiquidMaterial material;
  final LiquidQuality quality;
  final double dpr;
  final BorderRadius radii;

  ShapeBorder get shape => RoundedRectangleBorder(borderRadius: radii);
  Rect get region => Rect.fromLTRB(
    _bounds.left * dpr,
    _bounds.top * dpr,
    _bounds.right * dpr,
    _bounds.bottom * dpr,
  );
}

const _frost = LiquidMaterial(
  tint: Color(0x3DC2E5FF),
  blurSigma: 7,
  optics: LiquidOptics(magnify: .12, saturation: 1.5, thickness: 38.4),
);
const _profiles = [
  _Profile('edge', LiquidMaterial.clear, .reference, 1, _uniform),
  _Profile(
    'edge-asymmetric-dpr2',
    LiquidMaterial.clear,
    .reference,
    2,
    _asymmetric,
  ),
  _Profile(
    'radial',
    LiquidMaterial(
      tint: Color(0x25FFFFFF),
      optics: LiquidOptics(bendMode: .radial, magnify: .2, dispersion: .4),
    ),
    .reference,
    1,
    _asymmetric,
  ),
  _Profile(
    'bezel',
    LiquidMaterial(
      tint: Color(0x20FFFFFF),
      optics: LiquidOptics(
        bendMode: .bezel,
        bezelDepth: 18,
        bezelZoom: 1.4,
        bezelShine: .5,
        dispersion: .8,
      ),
    ),
    .reference,
    1,
    _uniform,
  ),
  _Profile(
    'reflection',
    LiquidMaterial(
      tint: Color(0x15FFFFFF),
      optics: LiquidOptics(reflection: .7, reflectionReach: 45),
    ),
    .reference,
    1,
    _uniform,
  ),
  _Profile('frost-efficient', _frost, .efficient, 1, _uniform),
  _Profile('frost-balanced', _frost, .balanced, 1, _uniform),
  _Profile('frost-reference', _frost, .reference, 1, _uniform),
  _Profile(
    'frost-partial',
    LiquidMaterial(
      tint: Color(0x3DC2E5FF),
      blurSigma: 7,
      optics: LiquidOptics(
        magnify: .12,
        saturation: 1.5,
        thickness: 38.4,
        frostMix: .5,
      ),
    ),
    .reference,
    1,
    _uniform,
  ),
  _Profile(
    'frost-zero-mix',
    LiquidMaterial(
      tint: Color(0x3DC2E5FF),
      blurSigma: 7,
      optics: LiquidOptics(
        magnify: .12,
        saturation: 1.5,
        thickness: 38.4,
        frostMix: 0,
      ),
    ),
    .reference,
    1,
    _uniform,
  ),
  _Profile(
    'clear-blur',
    LiquidMaterial(
      tint: Color(0x20FFFFFF),
      optics: LiquidOptics(clearBlur: 1.2, clearBlurEdge: 1, frostEdge: 1.5),
    ),
    .reference,
    1,
    _uniform,
  ),
];

Future<ui.Image> _compose(
  WidgetTester tester,
  _Profile p,
  ui.Image source, {
  ui.Image? gpuFrame,
  bool baseline = false,
}) async {
  final key = GlobalKey();
  const foreground = Center(
    child: Text(
      'Glass',
      style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 18),
    ),
  );
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(devicePixelRatio: p.dpr),
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: _viewport.width,
              height: _viewport.height,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RawImage(
                    image: source,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.none,
                  ),
                  Positioned.fromRect(
                    rect: _bounds,
                    child: baseline
                        ? foreground
                        : gpuFrame == null
                        ? LiquidSurface(
                            renderer: .explicit,
                            shape: p.shape,
                            material: p.material,
                            quality: p.quality,
                            source: LiquidImageSource(source, rect: p.region),
                            child: foreground,
                          )
                        : LiquidGpuFrame(
                            image: gpuFrame,
                            shape: p.shape,
                            child: foreground,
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
  if (!baseline && gpuFrame == null) {
    await tester.runAsync(
      () => LiquidSurface.precache(p.material, explicitSource: true),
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

Future<ByteData> _rgba(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

double _sdf(Offset at, _Profile p) {
  final local = at - _bounds.center;
  final r = local.dx < 0
      ? (local.dy < 0 ? p.radii.topLeft.x : p.radii.bottomLeft.x)
      : (local.dy < 0 ? p.radii.topRight.x : p.radii.bottomRight.x);
  final qx = local.dx.abs() - _bounds.width / 2 + r;
  final qy = local.dy.abs() - _bounds.height / 2 + r;
  final ox = math.max(qx, 0.0), oy = math.max(qy, 0.0);
  return math.sqrt(ox * ox + oy * oy) + math.min(math.max(qx, qy), 0) - r;
}

Map<String, Object> _measure(
  _Profile p,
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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'full production optical profile transport and immutable source/output lifetime',
    (tester) async {
      final adapter = (await tester.runAsync(LiquidGpuRenderer.load))!;
      final reports = <Map<String, Object>>[];
      final sources = <(double, bool), ui.Image>{};
      final heldOutputs = <ui.Image>[];
      ByteData? firstPixels;
      try {
        for (final p in _profiles) {
          final alternate = p.name == 'radial' || p.name == 'reflection';
          final source = sources[(p.dpr, alternate)] ??= (await tester.runAsync(
            () => _fixture(p.dpr, alternate: alternate),
          ))!;
          adapter.setSource(source);
          final output = (await tester.runAsync(
            () => adapter.render(
              region: p.region,
              size: _bounds.size,
              dpr: p.dpr,
              shape: p.shape,
              material: p.material,
              quality: p.quality,
            ),
          ))!;
          heldOutputs.add(output);
          ui.Image? baseline, runtime, composed;
          try {
            baseline = await _compose(tester, p, source, baseline: true);
            runtime = await _compose(tester, p, source);
            composed = await _compose(tester, p, source, gpuFrame: output);
            final report = (await tester.runAsync(() async {
              firstPixels ??= await _rgba(heldOutputs.first);
              final oldPixels = await _rgba(heldOutputs.first);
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
              final result = _measure(
                p,
                composedImage.width,
                composedImage.height,
                await _rgba(baseline!),
                await _rgba(runtimeImage),
                await _rgba(composedImage),
              );
              if (_output.isNotEmpty) {
                await Directory(_output).create(recursive: true);
                await _save(runtimeImage, '$_output/${p.name}-runtime.png');
                await _save(composedImage, '$_output/${p.name}-gpu.png');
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
        if (_output.isNotEmpty) {
          await File(
            '$_output/parity.json',
          ).writeAsString(const JsonEncoder.withIndent('  ').convert(reports));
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
          expect(
            report['mae'],
            lessThanOrEqualTo(3),
            reason: report.toString(),
          );
          expect(
            report['p95'],
            lessThanOrEqualTo(10),
            reason: report.toString(),
          );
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
    },
  );
}
