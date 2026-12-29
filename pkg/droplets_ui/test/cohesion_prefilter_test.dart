import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_cohesion_painter.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _prefilteredFrostAsset =
    'packages/droplets_ui/shaders/cohesion_edge_frost_prefiltered.frag';

Future<ui.Image> _pattern(WidgetTester tester, int w, int h) async {
  final result = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final rect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          const [
            Color(0xFF102A43),
            Color(0xFF8DC6FF),
            Color(0xFFFFC857),
            Color(0xFFC7423F),
          ],
          const [0, 0.35, 0.7, 1],
        ),
    );
    final cell = w / 12;
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 12; x++) {
        final bright = (x + y).isEven;
        canvas.drawRect(
          Rect.fromLTWH(x * cell + 2, y * cell + 3, cell - 4, cell - 6),
          Paint()
            ..color = bright
                ? const Color(0xCCFFFFFF)
                : const Color(0x66101828),
        );
      }
    }
    canvas.drawLine(
      Offset(0, h * 0.28),
      Offset(w.toDouble(), h * 0.72),
      Paint()
        ..color = const Color(0xFF000000)
        ..strokeWidth = 3,
    );
    canvas.drawCircle(
      Offset(w * 0.72, h * 0.35),
      w * 0.055,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(w, h);
    } finally {
      picture.dispose();
    }
  });
  return result!;
}

Widget _host({
  required Widget child,
  double dpr = 1,
  bool highContrast = false,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(devicePixelRatio: dpr, highContrast: highContrast),
    child: Align(alignment: Alignment.topLeft, child: child),
  ),
);

DropletCohesionGeometry _geometry(Size output, {double smoothness = 6}) =>
    DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.roundedRect(
          Offset.zero & output,
          corners: BorderRadius.circular(18),
        ),
      ],
      smoothness: smoothness,
    );

DropletCohesionPainter _painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((paint) => paint.painter)
    .whereType<DropletCohesionPainter>()
    .single;

Future<({List<int> bytes, int width, int height})> _render(
  WidgetTester tester,
  GlobalKey boundaryKey,
) async {
  await tester.pump();
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final result = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return (
        bytes: List<int>.from(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        ),
        width: image.width,
        height: image.height,
      );
    } finally {
      image.dispose();
    }
  });
  return result!;
}

List<int> _argbBytes(({List<int> bytes, int width, int height}) img) {
  final out = List<int>.filled(img.bytes.length, 0);
  for (var i = 0; i < img.bytes.length; i += 4) {
    out[i] = (img.bytes[i] * img.bytes[i + 3] / 255).round();
    out[i + 1] = (img.bytes[i + 1] * img.bytes[i + 3] / 255).round();
    out[i + 2] = (img.bytes[i + 2] * img.bytes[i + 3] / 255).round();
    out[i + 3] = img.bytes[i + 3];
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cached frost prefilter stays within measured pixel bounds', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final material = DropletMaterial.frosted;
    await tester.runAsync(() => DropletCohesionSurface.precache(material));
    const output = Size(120, 80);
    final key = GlobalKey();
    for (final (srcW, srcH) in [(240, 160), (330, 220)]) {
      final source = await _pattern(tester, srcW, srcH);
      Widget surface({required bool prefilter}) => _host(
        child: RepaintBoundary(
          key: key,
          child: SizedBox.fromSize(
            size: output,
            child: DropletCohesionSurface(
              outputSize: output,
              geometry: _geometry(output),
              source: DropletImageSource(source),
              material: material,
              prefilterFrost: prefilter,
              quality: DropletQuality.reference,
            ),
          ),
        ),
      );

      await tester.pumpWidget(surface(prefilter: false));
      await tester.pumpAndSettle();
      final legacy = await _render(tester, key);
      await tester.pumpWidget(surface(prefilter: true));
      await tester.pumpAndSettle();
      expect(_painter(tester).blurredImage, isNotNull);
      final fast = await _render(tester, key);
      expect(legacy.width, fast.width);
      expect(legacy.height, fast.height);

      // Premultiplied source is opaque inside the rounded field; compare
      // straight channel bytes after un-premultiplying the captured output.
      final legacyA = _argbBytes(legacy);
      final fastA = _argbBytes(fast);
      final diffs = List<int>.generate(legacyA.length ~/ 4, (i) {
        var max = 0;
        for (var c = 0; c < 4; c++) {
          max = math.max(max, (legacyA[i * 4 + c] - fastA[i * 4 + c]).abs());
        }
        return max;
      })..sort();
      final mean = diffs.reduce((x, y) => x + y) / diffs.length;
      final p95 = diffs[(diffs.length * 0.95).floor()];
      final p99 = diffs[(diffs.length * 0.99).floor()];
      // ignore: avoid_print
      print(
        'COHESION_PREFILTER_FIXTURE scale=${srcW / output.width} '
        'mean=$mean p95=$p95 p99=$p99 max=${diffs.last} '
        'over8=${diffs.where((d) => d > 8).length}/${diffs.length} '
        'over16=${diffs.where((d) => d > 16).length}',
      );
      expect(mean, lessThan(4.0));
      expect(p95, lessThan(12.0));
      expect(p99, lessThan(24.0));
      // Interior alpha and colour remain in the same optical field.
      final center = ((fast.height ~/ 2) * fast.width + fast.width ~/ 2) * 4;
      expect((legacyA[center + 3] - fastA[center + 3]).abs(), lessThan(3));
      await tester.pumpWidget(const SizedBox.shrink());
      source.dispose();
    }
  });

  testWidgets('cached prefilter matches legacy hard-edge blur bounds', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final split = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 120, 120),
        Paint()..color = const Color(0xFF000000),
      );
      canvas.drawRect(
        const Rect.fromLTWH(120, 0, 120, 120),
        Paint()..color = const Color(0xFFFFFFFF),
      );
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(240, 120);
      } finally {
        picture.dispose();
      }
    });
    final material = DropletMaterial.frosted;
    await tester.runAsync(() => DropletCohesionSurface.precache(material));
    const output = Size(160, 80);
    final key = GlobalKey();
    Widget surface({required bool prefilter}) => _host(
      child: RepaintBoundary(
        key: key,
        child: SizedBox.fromSize(
          size: output,
          child: DropletCohesionSurface(
            outputSize: output,
            geometry: DropletCohesionGeometry(
              shapes: [
                DropletCohesionShape.roundedRect(
                  const Rect.fromLTWH(-200, -200, 560, 480),
                  corners: BorderRadius.circular(48),
                ),
              ],
              smoothness: 6,
              opticalFrame: Offset.zero & output,
            ),
            source: DropletImageSource(split!),
            material: material,
            prefilterFrost: prefilter,
            quality: DropletQuality.reference,
          ),
        ),
      ),
    );

    Future<List<double>> profile({required bool prefilter}) async {
      await tester.pumpWidget(surface(prefilter: prefilter));
      await tester.pumpAndSettle();
      final image = await _render(tester, key);
      final row = image.height ~/ 2;
      return [
        for (var x = 0; x < image.width; x++)
          image.bytes[(row * image.width + x) * 4].toDouble(),
      ];
    }

    double thresholdCrossing(List<double> row, double level) {
      for (var x = 1; x < row.length; x++) {
        if (row[x] >= level && row[x - 1] < level) {
          final t = (level - row[x - 1]) / math.max(row[x] - row[x - 1], 1e-9);
          return x - 1 + t;
        }
      }
      return double.nan;
    }

    final legacy = await profile(prefilter: false);
    final fast = await profile(prefilter: true);
    double low(List<double> row) => row[4];
    double high(List<double> row) => row[row.length - 5];
    double span(List<double> row) =>
        thresholdCrossing(row, low(row) + .75 * (high(row) - low(row))) -
        thresholdCrossing(row, low(row) + .25 * (high(row) - low(row)));
    final legacy25 = thresholdCrossing(
      legacy,
      low(legacy) + .25 * (high(legacy) - low(legacy)),
    );
    final legacy75 = thresholdCrossing(
      legacy,
      low(legacy) + .75 * (high(legacy) - low(legacy)),
    );
    final fast25 = thresholdCrossing(
      fast,
      low(fast) + .25 * (high(fast) - low(fast)),
    );
    final fast75 = thresholdCrossing(
      fast,
      low(fast) + .75 * (high(fast) - low(fast)),
    );
    // ignore: avoid_print
    print(
      'COHESION_PREFILTER_BOUNDS legacy25=$legacy25 legacy75=$legacy75 '
      'fast25=$fast25 fast75=$fast75 spans=${span(legacy)}/${span(fast)}',
    );
    expect(legacy25, closeTo(fast25, 2.0));
    expect(legacy75, closeTo(fast75, 2.0));
    // Gaussian 25-75% width is ~1.35 sigma = ~13.5 logical px for sigma 10;
    // allow finite-tap/downsample differences while rejecting unblurred taps.
    expect(span(legacy), inInclusiveRange(8.0, 22.0));
    expect(span(fast), inInclusiveRange(8.0, 22.0));
    expect((span(legacy) - span(fast)).abs() / span(legacy), lessThan(0.3));
    await tester.pumpWidget(const SizedBox.shrink());
    split!.dispose();
  });

  testWidgets('shared cached blur is stable idle, shared and invalidated', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final source = await _pattern(tester, 200, 120);
    final otherSource = await _pattern(tester, 200, 120);
    final material = DropletMaterial.frosted;
    await tester.runAsync(() => DropletCohesionSurface.precache(material));
    const output = Size(100, 70);
    const region = Rect.fromLTWH(0, 0, 200, 120);
    const keyA = ValueKey('a');
    const keyB = ValueKey('b');
    Widget surface(
      Key key, {
      ui.Image? image,
      Rect rect = region,
      Size size = output,
      DropletMaterial? mat,
      DropletCohesionGeometry? geometry,
      double dpr = 1,
      bool enabled = true,
    }) => _host(
      dpr: dpr,
      child: SizedBox.fromSize(
        size: size,
        child: DropletCohesionSurface(
          key: key,
          outputSize: size,
          geometry: geometry ?? _geometry(size),
          source: DropletImageSource(image ?? source, rect: rect),
          material: mat ?? material,
          prefilterFrost: enabled,
        ),
      ),
    );

    Widget two() => _host(
      dpr: 1,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [surface(keyA), surface(keyB)],
      ),
    );

    await tester.pumpWidget(two());
    await tester.pumpAndSettle();
    final painters = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<DropletCohesionPainter>()
        .toList();
    expect(painters, hasLength(2));
    final first = painters[0].blurredImage!;
    final second = painters[1].blurredImage!;
    expect(first, same(second));
    expect(first.debugDisposed, isFalse);

    // Idle: no frame is scheduled and the retained blur handle is unchanged.
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(two());
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(
      tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((p) => p.painter)
          .whereType<DropletCohesionPainter>()
          .first
          .blurredImage,
      same(first),
    );
    expect(first.debugDisposed, isFalse);

    // Removing one sibling keeps the shared lease alive for the other.
    await tester.pumpWidget(_host(dpr: 1, child: surface(keyB)));
    await tester.pump();
    expect(first.debugDisposed, isFalse);
    expect(_painter(tester).blurredImage, same(first));

    // Geometry-only changes reuse the exact same blur image.
    await tester.pumpWidget(
      _host(
        dpr: 1,
        child: surface(keyB, geometry: _geometry(output, smoothness: 2)),
      ),
    );
    await tester.pump();
    expect(_painter(tester).blurredImage, same(first));
    expect(first.debugDisposed, isFalse);

    // DPR invalidation re-enters acquire; identical source/sigma still shares
    // one cached image instead of allocating a duplicate.
    await tester.pumpWidget(_host(dpr: 2, child: surface(keyB)));
    await tester.pump();
    expect(_painter(tester).blurredImage, same(first));
    await tester.pumpWidget(_host(dpr: 1, child: surface(keyB)));
    await tester.pump();

    // Region size invalidation replaces and disposes the old lease.
    await tester.pumpWidget(
      _host(
        dpr: 1,
        child: surface(keyB, rect: const Rect.fromLTWH(0, 0, 100, 60)),
      ),
    );
    await tester.pump();
    final resizedRegion = _painter(tester).blurredImage!;
    expect(resizedRegion, isNot(same(first)));
    expect(first.debugDisposed, isTrue);

    // Output size invalidation changes source-texels-per-logical-px sigma.
    await tester.pumpWidget(
      _host(
        dpr: 1,
        child: surface(
          keyB,
          rect: const Rect.fromLTWH(0, 0, 100, 60),
          size: const Size(80, 50),
        ),
      ),
    );
    await tester.pump();
    final resizedOutput = _painter(tester).blurredImage!;
    expect(resizedOutput, isNot(same(resizedRegion)));
    expect(resizedRegion.debugDisposed, isTrue);

    // Material sigma invalidation.
    await tester.pumpWidget(
      _host(
        dpr: 1,
        child: surface(
          keyB,
          rect: const Rect.fromLTWH(0, 0, 100, 60),
          size: const Size(80, 50),
          mat: material.copyWith(blurSigma: 7),
        ),
      ),
    );
    await tester.pump();
    final smallerSigma = _painter(tester).blurredImage!;
    expect(smallerSigma, isNot(same(resizedOutput)));
    expect(resizedOutput.debugDisposed, isTrue);

    // Image invalidation.
    await tester.pumpWidget(
      _host(
        dpr: 1,
        child: surface(
          keyB,
          image: otherSource,
          rect: const Rect.fromLTWH(0, 0, 100, 60),
          size: const Size(80, 50),
          mat: material.copyWith(blurSigma: 7),
        ),
      ),
    );
    await tester.pump();
    final otherImage = _painter(tester).blurredImage!;
    expect(otherImage, isNot(same(smallerSigma)));
    expect(smallerSigma.debugDisposed, isTrue);

    // Unsupported frostEdge falls back to the exact legacy frost shader.
    await tester.pumpWidget(
      _host(
        dpr: 1,
        child: surface(
          keyB,
          image: otherSource,
          rect: const Rect.fromLTWH(0, 0, 100, 60),
          size: const Size(80, 50),
          mat: material.copyWith(
            blurSigma: 7,
            optics: material.optics.copyWith(frostEdge: 1.5),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(_painter(tester).blurredImage, isNull);
    expect(otherImage.debugDisposed, isTrue);

    // Failed/invalid sigma lease falls back without painting a broken image.
    // A 1x1 source region mapped to a 400x400 output gives sigma 0.0025,
    // below SharedExplicitBlur's minimum, so acquire fails closed.
    await tester.pumpWidget(
      _host(
        dpr: 1,
        child: surface(
          keyB,
          image: otherSource,
          rect: const Rect.fromLTWH(0, 0, 1, 1),
          size: const Size(400, 400),
          mat: material.copyWith(blurSigma: 1),
        ),
      ),
    );
    await tester.pump();
    expect(_painter(tester).blurredImage, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    source.dispose();
    otherSource.dispose();
  });

  testWidgets(
    'prefiltered shader loads and fallback shader remains available',
    (tester) async {
      await tester.runAsync(() async {
        final program = await DropletShaderPrograms.loadAsset(
          _prefilteredFrostAsset,
        );
        expect(program, isNotNull);
      });
      expect(
        DropletShaderPrograms.cachedAsset(_prefilteredFrostAsset),
        isNotNull,
      );
    },
  );
}
