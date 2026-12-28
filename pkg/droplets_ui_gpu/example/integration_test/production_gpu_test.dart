import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui_gpu/droplets_ui_gpu.dart';
import 'package:droplets_ui/droplets_ui.dart';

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
const _reference = String.fromEnvironment('LIQUID_REFERENCE_DIR');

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
  final DropletMaterial material;
  final DropletQuality quality;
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

const _frost = DropletMaterial(
  tint: Color(0x3DC2E5FF),
  blurSigma: 7,
  optics: DropletOptics(magnify: .12, saturation: 1.5, thickness: 38.4),
);
const _profiles = [
  _Profile('edge', DropletMaterial.clear, .reference, 1, _uniform),
  _Profile(
    'edge-asymmetric-dpr2',
    DropletMaterial.clear,
    .reference,
    2,
    _asymmetric,
  ),
  _Profile(
    'radial',
    DropletMaterial(
      tint: Color(0x25FFFFFF),
      optics: DropletOptics(bendMode: .radial, magnify: .2, dispersion: .4),
    ),
    .reference,
    1,
    _asymmetric,
  ),
  _Profile(
    'bezel',
    DropletMaterial(
      tint: Color(0x20FFFFFF),
      optics: DropletOptics(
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
    DropletMaterial(
      tint: Color(0x15FFFFFF),
      optics: DropletOptics(reflection: .7, reflectionReach: 45),
    ),
    .reference,
    1,
    _uniform,
  ),
  _Profile(
    'tinted',
    DropletMaterial.tinted(Color(0x507A3290)),
    .reference,
    1,
    _uniform,
  ),
  _Profile(
    'prefilter-radial',
    DropletMaterial(
      tint: Color(0x28FFFFFF),
      blurSigma: 8,
      optics: DropletOptics(bendMode: .radial, dispersion: .4),
    ),
    .reference,
    1,
    _asymmetric,
  ),
  _Profile(
    'prefilter-bezel',
    DropletMaterial(
      tint: Color(0x28FFFFFF),
      blurSigma: 12,
      optics: DropletOptics(bendMode: .bezel, bezelDepth: 18),
    ),
    .balanced,
    2,
    _asymmetric,
  ),
  _Profile(
    'edge-press-frost',
    DropletMaterial(
      tint: Color(0x38FFFFFF),
      blurSigma: 8,
      optics: DropletOptics(pressLight: DropletPressLight(directionalMix: .6)),
    ),
    .reference,
    1,
    _uniform,
  ),
  _Profile(
    'edge-press-reflection',
    DropletMaterial(
      tint: Color(0x35FFFFFF),
      optics: DropletOptics(
        reflection: .7,
        reflectionReach: 42,
        pressLight: DropletPressLight(directionalMix: .7),
      ),
    ),
    .reference,
    2,
    _asymmetric,
  ),
  _Profile('frost-efficient', _frost, .efficient, 1, _uniform),
  _Profile('frost-balanced', _frost, .balanced, 1, _uniform),
  _Profile('frost-reference', _frost, .reference, 1, _uniform),
  _Profile(
    'frost-partial',
    DropletMaterial(
      tint: Color(0x3DC2E5FF),
      blurSigma: 7,
      optics: DropletOptics(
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
    DropletMaterial(
      tint: Color(0x3DC2E5FF),
      blurSigma: 7,
      optics: DropletOptics(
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
    DropletMaterial(
      tint: Color(0x20FFFFFF),
      optics: DropletOptics(clearBlur: 1.2, clearBlurEdge: 1, frostEdge: 1.5),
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
  Widget foreground = const Center(
    child: Text(
      'Glass',
      style: TextStyle(color: Color(0xFFFFFFFF), fontSize: 18),
    ),
  ),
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
                        ? DropletSurface(
                            renderer: .explicit,
                            shape: p.shape,
                            material: p.material,
                            quality: p.quality,
                            source: DropletImageSource(source, rect: p.region),
                            child: foreground,
                          )
                        : DropletGpuFrame(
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

Future<ByteData> _rgba(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

Future<ByteData> _rgbaGpu(ui.Image image) async {
  final resolved = await DropletGpuRenderer.resolveForReadback(image);
  try {
    return await _rgba(resolved);
  } finally {
    resolved.dispose();
  }
}

typedef _BatchLens = ({
  Rect region,
  Size size,
  ShapeBorder shape,
  DropletMaterial material,
  DropletQuality quality,
  TextDirection direction,
  Rect? viewportClamp,
});

Future<ui.Image> _viewportBacking() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final paint = Paint();
  for (var y = 0; y < 400; y += 8) {
    for (var x = 0; x < 320; x += 8) {
      final even = ((x ~/ 8) + (y ~/ 8)).isEven;
      final color = y < 88
          ? (even ? const Color(0xFFFF0000) : const Color(0xFFFFFFFF))
          : y < 312
          ? (even ? const Color(0xFF0A1A3A) : const Color(0xFFFFD400))
          : (even ? const Color(0xFF00FFFF) : const Color(0xFFFF00FF));
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), 8, 8),
        paint..color = color,
      );
    }
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(320, 400);
  } finally {
    picture.dispose();
  }
}

({double mae, int p95, int maxDelta}) _diffMetrics(
  ByteData actual,
  int actualWidth,
  Rect tile,
  ByteData expected,
  int width,
  int height,
) {
  final hist = List<int>.filled(256, 0);
  var count = 0, sum = 0, maxDelta = 0;
  final left = tile.left.toInt(), top = tile.top.toInt();
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width * 4; x++) {
      final a = actual.getUint8(((y + top) * actualWidth + left) * 4 + x);
      final b = expected.getUint8(y * width * 4 + x);
      final d = (a - b).abs();
      hist[d]++;
      count++;
      sum += d;
      if (d > maxDelta) maxDelta = d;
    }
  }
  var cumulative = 0, p95 = 255;
  for (var i = 0; i < hist.length; i++) {
    cumulative += hist[i];
    if (cumulative >= count * .95) {
      p95 = i;
      break;
    }
  }
  return (mae: sum / count, p95: p95, maxDelta: maxDelta);
}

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
  testWidgets('GPU matches pinned explicit WebGL captures', (tester) async {
    final manifest = jsonDecode(
      await File('$_reference/manifest.json').readAsString(),
    );
    expect(
      manifest['upstream']['commit'],
      '54339a38f2c8df4fd52243ece1e813cc4eeeaa86',
    );
    const clear = DropletMaterial(
      tint: Color.from(alpha: .12, red: 1, green: 1, blue: 1),
    );
    const frost = DropletMaterial(
      tint: Color.from(alpha: .24, red: .76, green: .9, blue: 1),
      blurSigma: 7,
      optics: DropletOptics(saturation: 1.5, magnify: .12, thickness: 38.4),
    );
    const pill = BorderRadius.all(Radius.circular(59.5));
    final renderer = (await tester.runAsync(DropletGpuRenderer.load))!;
    Future<ui.Image> load(String name) async {
      final codec = await ui.instantiateImageCodec(
        await File('$_reference/$name.png').readAsBytes(),
      );
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    }

    try {
      for (final p in const [
        _Profile('edge-isolated-1x', clear, .reference, 1, pill),
        _Profile('edge-isolated-2x', clear, .reference, 2, pill),
        _Profile(
          'frost-isolated-1x',
          frost,
          .reference,
          1,
          BorderRadius.all(Radius.circular(32)),
        ),
      ]) {
        final images = <ui.Image>[];
        try {
          final source = (await tester.runAsync(
            () => load('${p.name}-source'),
          ))!;
          images.add(source);
          final expected = (await tester.runAsync(() => load(p.name)))!;
          images.add(expected);
          expect(source.width, (_viewport.width * p.dpr).round());
          expect(source.height, (_viewport.height * p.dpr).round());
          renderer.setSource(source);
          final output = (await tester.runAsync(
            () => renderer.render(
              region: p.region,
              size: _bounds.size,
              dpr: p.dpr,
              shape: p.shape,
              material: p.material,
              quality: p.quality,
            ),
          ))!;
          images.add(output);
          final actual = await _compose(
            tester,
            p,
            source,
            gpuFrame: output,
            foreground: const SizedBox.expand(),
          );
          images.add(actual);
          final report = (await tester.runAsync(
            () async => _measure(
              p,
              actual.width,
              actual.height,
              await _rgba(source),
              await _rgba(expected),
              await _rgba(actual),
            ),
          ))!;
          debugPrint('GPU_PINNED_PIXELS $report');
          expect(report['gpuChangedChannels'], greaterThan(100));
          expect(report['outsideMax'], lessThanOrEqualTo(1));
          expect(report['mae'], lessThanOrEqualTo(3));
          expect(report['p95'], lessThanOrEqualTo(10));
        } finally {
          for (final image in images) {
            image.dispose();
          }
        }
      }
    } finally {
      renderer.close();
    }
  }, skip: _reference.isEmpty);
  testWidgets(
    'atlas tiles match independent draws and retain only identical requests',
    (tester) async {
      await tester.runAsync(() async {
        final renderer = await DropletGpuRenderer.load();
        final source = await _fixture(1, alternate: false);
        final replacement = await _fixture(1, alternate: true);
        final held = <ui.Image>[];
        final lenses = [
          (
            region: const Rect.fromLTWH(18, 35, 127, 99),
            size: const Size(127, 99),
          ),
          (
            region: const Rect.fromLTWH(155, 73, 113, 61),
            size: const Size(113, 61),
          ),
        ];
        // Force multiple rows even on devices supporting larger textures.
        lenses.addAll(List.filled(35, lenses.last));
        lenses.add(lenses.first);
        Future<({ui.Image image, List<Rect> tiles})> draw() async {
          final frame = await renderer.renderAtlas(
            lenses: lenses,
            dpr: 1,
            shape: const StadiumBorder(),
            material: _frost,
            quality: .reference,
            retain: true,
          );
          held.add(frame.image);
          return frame;
        }

        try {
          renderer.setSource(source);
          final pending = draw();
          final original = lenses.first;
          lenses[0] = lenses[1];
          final first = await pending;
          lenses[0] = original;
          final clone = source.clone();
          try {
            renderer.setSource(clone);
          } finally {
            clone.dispose();
          }
          expect((await draw()).image.isCloneOf(first.image), isTrue);
          final atlas = await _rgbaGpu(first.image);
          final lower = first.tiles.indexWhere((tile) => tile.top > 0);
          expect(lower, greaterThanOrEqualTo(0));
          for (final i in {0, 1, lower, lenses.length - 1}) {
            final lens = lenses[i], tile = first.tiles[i];
            final output = await renderer.render(
              region: lens.region,
              size: lens.size,
              dpr: 1,
              shape: const StadiumBorder(),
              material: _frost,
              quality: .reference,
            );
            held.add(output);
            final bytes = await _rgbaGpu(output);
            var maxDelta = 0;
            for (var y = 0; y < output.height; y++) {
              for (var x = 0; x < output.width * 4; x++) {
                final at =
                    ((y + tile.top.toInt()) * first.image.width +
                            tile.left.toInt()) *
                        4 +
                    x;
                final delta =
                    (bytes.getUint8(y * output.width * 4 + x) -
                            atlas.getUint8(at))
                        .abs();
                if (delta > maxDelta) maxDelta = delta;
              }
            }
            expect(maxDelta, lessThanOrEqualTo(1), reason: 'tile $i');
          }
          final beforeMove = await draw();
          lenses[0] = (
            region: original.region.shift(const Offset(11, 7)),
            size: original.size,
          );
          final moved = await draw();
          expect(moved.image.isCloneOf(beforeMove.image), isFalse);
          renderer.setSource(replacement);
          final next = await draw();
          expect(next.image.isCloneOf(moved.image), isFalse);
          expect(
            (await _rgbaGpu(next.image)).buffer.asUint8List(),
            isNot(equals((await _rgbaGpu(moved.image)).buffer.asUint8List())),
          );
          expect(
            (await _rgbaGpu(first.image)).buffer.asUint8List(),
            atlas.buffer.asUint8List(),
          );
        } finally {
          renderer.close();
          for (final image in held) {
            image.dispose();
          }
          source.dispose();
          replacement.dispose();
        }
      });
    },
  );
  testWidgets(
    'full production optical profile transport and immutable source/output lifetime',
    (tester) async {
      final adapter = (await tester.runAsync(DropletGpuRenderer.load))!;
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
              firstPixels ??= await _rgbaGpu(heldOutputs.first);
              final oldPixels = await _rgbaGpu(heldOutputs.first);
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
  testWidgets(
    'renderBatch mixes shapes, materials, press, and qualities in one pass',
    (tester) async {
      await tester.runAsync(() async {
        final renderer = await DropletGpuRenderer.load();
        final source = await _fixture(1);
        final held = <ui.Image>[];
        const asymmetric = RoundedRectangleBorder(
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(8),
            topRight: Radius.circular(20),
            bottomRight: Radius.circular(12),
            bottomLeft: Radius.circular(18),
          ),
        );
        const rounded = RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        );
        const frost12 = DropletMaterial(
          tint: Color(0x3DC2E5FF),
          blurSigma: 12,
          optics: DropletOptics(magnify: .12, saturation: 1.5, thickness: 38.4),
        );
        const edgePressFrost = DropletMaterial(
          tint: Color(0x38FFFFFF),
          blurSigma: 8,
          optics: DropletOptics(
            pressLight: DropletPressLight(directionalMix: .6),
          ),
        );
        const radial = DropletMaterial(
          tint: Color(0x25FFFFFF),
          optics: DropletOptics(bendMode: .radial, magnify: .2, dispersion: .4),
        );
        const bezel = DropletMaterial(
          tint: Color(0x20FFFFFF),
          optics: DropletOptics(
            bendMode: .bezel,
            bezelDepth: 18,
            bezelZoom: 1.4,
            bezelShine: .5,
            dispersion: .8,
          ),
        );
        final lenses = <_BatchLens>[
          (
            region: const Rect.fromLTWH(16, 16, 90, 70),
            size: const Size(90, 70),
            shape: const StadiumBorder(),
            material: DropletMaterial.clear,
            quality: DropletQuality.reference,
            direction: TextDirection.ltr,
            viewportClamp: null,
          ),
          (
            region: const Rect.fromLTWH(120, 16, 80, 50),
            size: const Size(80, 50),
            shape: asymmetric,
            material: _frost,
            quality: DropletQuality.efficient,
            direction: TextDirection.ltr,
            viewportClamp: null,
          ),
          (
            region: const Rect.fromLTWH(216, 16, 88, 60),
            size: const Size(88, 60),
            shape: rounded,
            material: frost12,
            quality: DropletQuality.balanced,
            direction: TextDirection.ltr,
            viewportClamp: null,
          ),
          (
            region: const Rect.fromLTWH(16, 100, 100, 60),
            size: const Size(100, 60),
            shape: rounded,
            material: DropletMaterial.tinted(Color(0x507A3290)),
            quality: DropletQuality.reference,
            direction: TextDirection.ltr,
            viewportClamp: null,
          ),
          (
            region: const Rect.fromLTWH(130, 84, 76, 80),
            size: const Size(76, 80),
            shape: rounded,
            material: edgePressFrost,
            quality: DropletQuality.reference,
            direction: TextDirection.ltr,
            viewportClamp: null,
          ),
          (
            region: const Rect.fromLTWH(220, 96, 84, 56),
            size: const Size(84, 56),
            shape: rounded,
            material: radial,
            quality: DropletQuality.reference,
            direction: TextDirection.ltr,
            viewportClamp: null,
          ),
          (
            region: const Rect.fromLTWH(20, 174, 104, 40),
            size: const Size(104, 40),
            shape: rounded,
            material: bezel,
            quality: DropletQuality.reference,
            direction: TextDirection.ltr,
            viewportClamp: null,
          ),
        ];
        try {
          renderer.setSource(source);
          final batch = await renderer.renderBatch(
            lenses: lenses,
            dpr: 1,
            retain: true,
          );
          held.add(batch.image);
          expect(batch.tiles, hasLength(lenses.length));
          for (var i = 0; i < lenses.length; i++) {
            expect(
              batch.tiles[i].width,
              lenses[i].size.width,
              reason: 'tile $i width',
            );
            expect(
              batch.tiles[i].height,
              lenses[i].size.height,
              reason: 'tile $i height',
            );
          }
          final repeat = await renderer.renderBatch(
            lenses: lenses,
            dpr: 1,
            retain: true,
          );
          held.add(repeat.image);
          expect(repeat.image.isCloneOf(batch.image), isTrue);
          final atlas = await _rgbaGpu(batch.image);
          final batchMetrics =
              <({int lens, double mae, int p95, int maxDelta})>[];
          for (var i = 0; i < lenses.length; i++) {
            final lens = lenses[i];
            final tile = batch.tiles[i];
            final output = await renderer.render(
              region: lens.region,
              size: lens.size,
              dpr: 1,
              shape: lens.shape,
              material: lens.material,
              quality: lens.quality,
              direction: lens.direction,
            );
            held.add(output);
            final bytes = await _rgbaGpu(output);
            final metrics = _diffMetrics(
              atlas,
              batch.image.width,
              tile,
              bytes,
              output.width,
              output.height,
            );
            batchMetrics.add((
              lens: i,
              mae: metrics.mae,
              p95: metrics.p95,
              maxDelta: metrics.maxDelta,
            ));
            debugPrint(
              'GPU_RENDER_BATCH lens=$i mae=${metrics.mae} '
              'p95=${metrics.p95} maxDelta=${metrics.maxDelta}',
            );
          }
          for (final m in batchMetrics) {
            expect(m.mae, lessThanOrEqualTo(0.05), reason: 'lens ${m.lens}');
            expect(m.p95, 0, reason: 'lens ${m.lens}');
            expect(m.maxDelta, lessThanOrEqualTo(2), reason: 'lens ${m.lens}');
          }
        } finally {
          renderer.close();
          for (final image in held) {
            image.dispose();
          }
          source.dispose();
        }
      });
    },
  );
  testWidgets(
    'renderBatch viewportClamp matches cropped viewport on interior and edge-touching lenses',
    (tester) async {
      await tester.runAsync(() async {
        final renderer = await DropletGpuRenderer.load();
        final backing = await _viewportBacking();
        const viewport = Rect.fromLTWH(0, 88, 320, 224);
        final cropped = await DropletImageSource(
          backing,
          rect: viewport,
        ).cropToImage();
        final held = <ui.Image>[];
        const materials = [
          DropletMaterial.clear,
          _frost,
          DropletMaterial(
            tint: Color(0x25FFFFFF),
            optics: DropletOptics(
              bendMode: .radial,
              magnify: .2,
              dispersion: .4,
            ),
          ),
        ];
        const materialLabels = ['clear', 'frost', 'radial'];
        const shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        );
        const croppedRects = [
          Rect.fromLTWH(50, 52, 120, 80),
          Rect.fromLTWH(180, 1, 130, 80),
        ];
        const lensLabels = ['interior', 'edge'];
        try {
          final lenses = <_BatchLens>[
            for (final material in materials)
              for (final rect in croppedRects)
                (
                  region: rect.shift(const Offset(0, 88)),
                  size: rect.size,
                  shape: shape,
                  material: material,
                  quality: DropletQuality.reference,
                  direction: TextDirection.ltr,
                  viewportClamp: viewport,
                ),
          ];
          renderer.setSource(backing);
          final batch = await renderer.renderBatch(
            lenses: lenses,
            dpr: 1,
            retain: true,
          );
          held.add(batch.image);
          expect(batch.tiles, hasLength(lenses.length));
          final batchBytes = await _rgbaGpu(batch.image);
          renderer.setSource(cropped);
          for (var i = 0; i < lenses.length; i++) {
            final lens = lenses[i];
            final tile = batch.tiles[i];
            expect(tile.width, lens.size.width);
            expect(tile.height, lens.size.height);
            final expected = await renderer.render(
              region: lens.region.shift(const Offset(0, -88)),
              size: lens.size,
              dpr: 1,
              shape: lens.shape,
              material: lens.material,
              quality: lens.quality,
              direction: lens.direction,
            );
            held.add(expected);
            final expectedBytes = await _rgbaGpu(expected);
            final metrics = _diffMetrics(
              batchBytes,
              batch.image.width,
              tile,
              expectedBytes,
              expected.width,
              expected.height,
            );
            final label = '${materialLabels[i ~/ 2]}/${lensLabels[i % 2]}';
            debugPrint(
              'GPU_VIEWPORT_CLAMP $label mae=${metrics.mae} '
              'p95=${metrics.p95} maxDelta=${metrics.maxDelta}',
            );
            expect(metrics.mae, lessThanOrEqualTo(1.0), reason: label);
            expect(metrics.p95, lessThanOrEqualTo(1), reason: label);
            expect(metrics.maxDelta, lessThanOrEqualTo(2), reason: label);
          }
        } finally {
          renderer.close();
          for (final image in held) {
            image.dispose();
          }
          cropped.dispose();
          backing.dispose();
        }
      });
    },
  );
  testWidgets(
    'renderBatch full-backing blur reuse matches cropped viewports across scroll and keeps edge clamps strict',
    (tester) async {
      await tester.runAsync(() async {
        final renderer = await DropletGpuRenderer.load();
        final backing = await _viewportBacking();
        final held = <ui.Image>[];
        final cropped = <ui.Image>[];
        const shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        );
        const viewports = [
          Rect.fromLTWH(0, 88, 320, 224),
          Rect.fromLTWH(0, 136, 320, 224),
        ];
        const interior = Rect.fromLTWH(60, 56, 160, 80);
        const edge = Rect.fromLTWH(180, 1, 130, 80);
        try {
          final lenses = <_BatchLens>[
            for (final viewport in viewports)
              (
                region: interior.shift(viewport.topLeft),
                size: interior.size,
                shape: shape,
                material: _frost,
                quality: DropletQuality.reference,
                direction: TextDirection.ltr,
                viewportClamp: viewport,
              ),
            (
              region: edge.shift(viewports.first.topLeft),
              size: edge.size,
              shape: shape,
              material: _frost,
              quality: DropletQuality.reference,
              direction: TextDirection.ltr,
              viewportClamp: viewports.first,
            ),
          ];
          renderer.setSource(backing);
          final batch = await renderer.renderBatch(
            lenses: lenses,
            dpr: 1,
            retain: true,
          );
          held.add(batch.image);
          expect(batch.tiles, hasLength(lenses.length));
          final batchBytes = await _rgbaGpu(batch.image);
          for (var i = 0; i < viewports.length; i++) {
            final viewport = viewports[i];
            final crop = await DropletImageSource(
              backing,
              rect: viewport,
            ).cropToImage();
            cropped.add(crop);
            renderer.setSource(crop);
            final lens = lenses[i];
            final tile = batch.tiles[i];
            expect(tile.width, lens.size.width);
            expect(tile.height, lens.size.height);
            final expected = await renderer.render(
              region: lens.region.shift(-viewport.topLeft),
              size: lens.size,
              dpr: 1,
              shape: lens.shape,
              material: lens.material,
              quality: lens.quality,
              direction: lens.direction,
            );
            held.add(expected);
            final expectedBytes = await _rgbaGpu(expected);
            final metrics = _diffMetrics(
              batchBytes,
              batch.image.width,
              tile,
              expectedBytes,
              expected.width,
              expected.height,
            );
            final label = 'frost/interior-vp${i + 1}';
            debugPrint(
              'GPU_FULL_BACKING_REUSE $label mae=${metrics.mae} '
              'p95=${metrics.p95} maxDelta=${metrics.maxDelta}',
            );
            expect(metrics.mae, lessThanOrEqualTo(1.0), reason: label);
            expect(metrics.p95, lessThanOrEqualTo(1), reason: label);
            expect(metrics.maxDelta, lessThanOrEqualTo(2), reason: label);
          }
          final edgeLens = lenses[2];
          final edgeTile = batch.tiles[2];
          expect(edgeTile.width, edgeLens.size.width);
          expect(edgeTile.height, edgeLens.size.height);
          renderer.setSource(cropped.first);
          final edgeExpected = await renderer.render(
            region: edgeLens.region.shift(-viewports.first.topLeft),
            size: edgeLens.size,
            dpr: 1,
            shape: edgeLens.shape,
            material: edgeLens.material,
            quality: edgeLens.quality,
            direction: edgeLens.direction,
          );
          held.add(edgeExpected);
          final edgeExpectedBytes = await _rgbaGpu(edgeExpected);
          final edgeMetrics = _diffMetrics(
            batchBytes,
            batch.image.width,
            edgeTile,
            edgeExpectedBytes,
            edgeExpected.width,
            edgeExpected.height,
          );
          const edgeLabel = 'frost/edge';
          debugPrint(
            'GPU_FULL_BACKING_REUSE $edgeLabel mae=${edgeMetrics.mae} '
            'p95=${edgeMetrics.p95} maxDelta=${edgeMetrics.maxDelta}',
          );
          expect(edgeMetrics.mae, lessThanOrEqualTo(1.0), reason: edgeLabel);
          expect(edgeMetrics.p95, lessThanOrEqualTo(1), reason: edgeLabel);
          expect(edgeMetrics.maxDelta, lessThanOrEqualTo(2), reason: edgeLabel);
        } finally {
          renderer.close();
          for (final image in held) {
            image.dispose();
          }
          for (final image in cropped) {
            image.dispose();
          }
          backing.dispose();
        }
      });
    },
  );
}
