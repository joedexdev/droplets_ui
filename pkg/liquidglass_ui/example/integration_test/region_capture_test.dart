import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_scene_capture_plan.dart';

// Native experiment only. The capture ratio and MediaQuery ratio are controlled;
// the actual host View DPR is reported separately. No LiquidScene integration.
// From pkg/liquidglass_ui/example:
// flutter test integration_test/region_capture_test.dart -d windows --reporter expanded
//   --dart-define=LIQUID_REGION_CAPTURE_EXPERIMENT=true
// Optional --dart-define=LIQUID_RESULT_DIR=<fresh output directory> retains PNGs.
// This is a correctness gate, not a capture or rendering performance benchmark.
// Opt in so an unqualified production integration suite is unaffected by a
// rejected experimental engine crop.
const _enabled = bool.fromEnvironment('LIQUID_REGION_CAPTURE_EXPERIMENT');
const _size = Size(400, 320);
const _lensSize = Size(84, 56);
const _frost = LiquidMaterial(
  tint: Color(0x2255CCFF),
  blurSigma: 8,
  optics: LiquidOptics(
    refraction: 1.1,
    dispersion: .75,
    magnify: .2,
    clearBlurEdge: 2,
    frostEdge: 1.35,
    frostMix: .65,
  ),
);
const _clear = LiquidMaterial(
  tint: Color(0x22FFFFFF),
  optics: LiquidOptics(refraction: 1.25, dispersion: .8, clearBlurEdge: 3),
);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.only(
    topLeft: Radius.circular(9),
    topRight: Radius.circular(20),
    bottomLeft: Radius.circular(16),
    bottomRight: Radius.circular(7),
  ),
);

class _Background extends CustomPainter {
  const _Background(this.revision);
  final int revision;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          Offset(size.width, size.height),
          revision == 0
              ? const [Color(0x90471D86), Color(0xF9D59443)]
              : const [Color(0xD01BBF68), Color(0x804B24E0)],
        ),
    );
    // Deliberately asymmetric high-frequency opaque/translucent features
    // straddling both the nominal lens and the padded crop edges.
    for (var y = 0; y < size.height; y += 9) {
      for (var x = 0; x < size.width; x += 11) {
        final red = (x * 17 + y * 3 + revision * 71) % 256;
        final green = (x * 5 + y * 19 + revision * 113) % 256;
        final blue = (x * 13 + y * 7 + revision * 41) % 256;
        final alpha = (x + y) % 3 == 0 ? 100 : 255;
        canvas.drawRect(
          Rect.fromLTWH(x + .25, y + .75, 4.5, 3.25),
          Paint()..color = Color.fromARGB(alpha, red, green, blue),
        );
      }
    }
    canvas.drawRect(
      const Rect.fromLTWH(104.75, 42.5, 2.5, 196),
      Paint()..color = const Color(0xFFF4F8F0),
    );
    canvas.drawCircle(
      const Offset(333.375, 239.625),
      42.5,
      Paint()..color = const Color(0xB50038F5),
    );
    // Edge-specific high-contrast bars; a crop may clamp only at the actual
    // full-image edge, not at an interior crop edge.
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 5, 320),
      Paint()..color = const Color(0xFFEF2020),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 315, 400, 5),
      Paint()..color = const Color(0xFF00F1CC),
    );
  }

  @override
  bool shouldRepaint(_Background oldDelegate) =>
      oldDelegate.revision != revision;
}

Size _imageSize(ui.Image image) =>
    Size(image.width.toDouble(), image.height.toDouble());

Rect _fullRegion(Rect rect, double ratio) => Rect.fromLTRB(
  rect.left * ratio,
  rect.top * ratio,
  rect.right * ratio,
  rect.bottom * ratio,
);

Future<Uint8List> _rgba(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Future<void> _save(ui.Image image, String name) async {
  const dir = String.fromEnvironment('LIQUID_RESULT_DIR');
  if (dir.isEmpty) return;
  await Directory(dir).create(recursive: true);
  final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File('$dir/region-$name.png').writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

class _Difference {
  final _histogram = List<int>.filled(256, 0);
  int count = 0;
  int total = 0;
  int max = 0;
  int changed = 0;

  void add(int a, int b) {
    final delta = (a - b).abs();
    _histogram[delta]++;
    count++;
    total += delta;
    if (delta > max) max = delta;
    if (delta != 0) changed++;
  }

  double get mae => count == 0 ? 0 : total / count;
  int get p95 {
    var running = 0;
    final target = (count * .95).ceil();
    for (var i = 0; i < _histogram.length; i++) {
      running += _histogram[i];
      if (running >= target) return i;
    }
    throw StateError('Invalid difference histogram');
  }

  @override
  String toString() =>
      'count=$count changed=$changed mae=$mae p95=$p95 max=$max';
}

_Difference _cropDifference(
  Uint8List full,
  Uint8List cropped,
  int fullWidth,
  Rect pixelCrop,
) {
  final result = _Difference();
  final left = pixelCrop.left.toInt();
  final top = pixelCrop.top.toInt();
  final width = pixelCrop.width.toInt();
  final height = pixelCrop.height.toInt();
  for (var y = 0; y < height; y++) {
    final fullRow = ((top + y) * fullWidth + left) * 4;
    final cropRow = y * width * 4;
    for (var x = 0; x < width * 4; x++) {
      result.add(full[fullRow + x], cropped[cropRow + x]);
    }
  }
  return result;
}

({_Difference all, _Difference inside, _Difference outside}) _compare(
  Uint8List a,
  Uint8List b,
  int width,
  int height,
  Rect lens,
  double ratio,
) {
  expect(a.length, width * height * 4);
  expect(b.length, a.length);
  final all = _Difference();
  final inside = _Difference();
  final outside = _Difference();
  // Include a two-output-pixel fringe around the nominal body to tolerate
  // the shape's antialias support. All other scene pixels must be identical.
  final bounds = _fullRegion(lens, ratio).inflate(2);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final covered = bounds.contains(Offset(x + .5, y + .5));
      final start = (y * width + x) * 4;
      for (var c = 0; c < 4; c++) {
        final av = a[start + c], bv = b[start + c];
        all.add(av, bv);
        (covered ? inside : outside).add(av, bv);
      }
    }
  }
  return (all: all, inside: inside, outside: outside);
}

class _CapturePair {
  const _CapturePair(this.full, this.crop, this.ticket);
  final ui.Image full;
  final ui.Image crop;
  final SceneRegionalCaptureTicket ticket;
}

class _Harness {
  _Harness(this.tester, this.grid);

  final WidgetTester tester;
  final SceneCaptureGrid grid;
  final backgroundKey = GlobalKey();
  final outputKey = GlobalKey();
  final _owned = <ui.Image>[];
  int revision = 0;
  int capturePairs = 0;

  double get ratio => grid.ratio;

  SceneCaptureDemand demand(Offset offset, LiquidMaterial material) =>
      SceneCaptureDemand(
        localSize: _lensSize,
        sceneRect: offset & _lensSize,
        material: material,
        devicePixelRatio: ratio,
      );

  Future<void> mount({
    SceneCaptureDemand? demand,
    LiquidQuality quality = LiquidQuality.reference,
    ui.Image? source,
    Rect? sourceRect,
  }) async {
    assert((demand == null) == (source == null));
    final rect = demand?.sceneRect;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(devicePixelRatio: ratio),
          child: Center(
            child: RepaintBoundary(
              key: outputKey,
              child: SizedBox.fromSize(
                size: _size,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RepaintBoundary(
                      key: backgroundKey,
                      child: CustomPaint(painter: _Background(revision)),
                    ),
                    if (rect != null)
                      Positioned.fromRect(
                        rect: rect,
                        child: LiquidSurface(
                          key: const ValueKey('region-capture-lens'),
                          material: demand!.material,
                          shape: _shape,
                          quality: quality,
                          renderer: LiquidRenderMode.explicit,
                          source: LiquidImageSource(source!, rect: sourceRect),
                          child: const Align(
                            alignment: Alignment(0.3, -.4),
                            child: SizedBox(
                              width: 7,
                              height: 5,
                              child: ColoredBox(color: Color(0xFF19BFFF)),
                            ),
                          ),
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
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    expect(_boundary(backgroundKey).size, _size);
    if (demand != null) {
      // Guard against silently measuring the tint/frost fallback after a
      // shader load failure. This test intentionally targets debug native
      // builds and the actual explicit paint implementation.
      expect(
        find.descendant(
          of: find.byType(LiquidSurface),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter.runtimeType.toString() == '_ExplicitPainter',
          ),
        ),
        findsOneWidget,
        reason: 'The real explicit optical painter must be mounted.',
      );
    }
  }

  RenderRepaintBoundary _boundary(GlobalKey key) =>
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;

  OffsetLayer _backgroundLayer() {
    final boundary = _boundary(backgroundKey);
    // This test intentionally accesses the same layer used by
    // RenderRepaintBoundary.toImage, with a nonzero local capture rectangle.
    // ignore: invalid_use_of_protected_member
    final layer = boundary.layer;
    expect(layer, isA<OffsetLayer>());
    return layer! as OffsetLayer;
  }

  Future<_CapturePair> capture(
    SceneRegionalCapturePlan plan,
    SceneCaptureDemand current,
    String label,
  ) async {
    final boundary = _boundary(backgroundKey);
    final layer = _backgroundLayer();
    final ticket = SceneRegionalCaptureTicket(
      plan: plan,
      contentRevision: revision,
      configurationRevision: 0,
    );
    // No pump, background mutation or new paint between the two snapshots.
    // Use boundary.toImage for the existing path and OffsetLayer.toImage
    // directly for the proposed crop. Both read the SAME painted layer.
    final pair = (await tester.runAsync(() async {
      final full = await boundary.toImage(pixelRatio: ratio);
      _owned.add(full);
      final crop = await layer.toImage(plan.logicalCrop, pixelRatio: ratio);
      _owned.add(crop);
      await _save(full, '$label-source-full');
      await _save(crop, '$label-source-crop');
      return (full, crop);
    }))!;
    capturePairs++;
    debugPrint(
      'REGION_CAPTURE $label ratio=$ratio revision=$revision '
      'planned=${plan.pixelCrop} logical=${plan.logicalCrop} '
      'actual=${_imageSize(pair.$2)} full=${_imageSize(pair.$1)} '
      'capturePixels=${plan.pixelCount}/${pair.$1.width * pair.$1.height}',
    );
    expect(_imageSize(pair.$1), grid.pixelSize);
    expect(
      ticket.canPublish(
        currentGrid: grid,
        currentDemands: [current],
        currentContentRevision: revision,
        currentConfigurationRevision: 0,
        actualImageSize: _imageSize(pair.$2),
      ),
      isTrue,
      reason: 'Native crop dimensions and current demand must match plan.',
    );
    final difference = (await tester.runAsync(() async {
      return _cropDifference(
        await _rgba(pair.$1),
        await _rgba(pair.$2),
        pair.$1.width,
        plan.pixelCrop,
      );
    }))!;
    debugPrint('REGION_SOURCE_COMPARE $label $difference');
    expect(difference.count, plan.pixelCount * 4);
    expect(
      difference.max,
      0,
      reason: 'Direct native crop must be a byte-exact full-frame subimage.',
    );
    return _CapturePair(pair.$1, pair.$2, ticket);
  }

  Future<Uint8List> render(
    SceneCaptureDemand demand,
    LiquidQuality quality,
    ui.Image image,
    Rect region,
    String label,
  ) async {
    final source = LiquidImageSource(image, rect: region);
    expect(source.isValid, isTrue);
    await mount(
      demand: demand,
      quality: quality,
      source: image,
      sourceRect: region,
    );
    return (await tester.runAsync(() async {
      final result = await _boundary(outputKey).toImage(pixelRatio: ratio);
      try {
        expect(_imageSize(result), grid.pixelSize);
        await _save(result, label);
        return await _rgba(result);
      } finally {
        result.dispose();
      }
    }))!;
  }

  Future<Uint8List> compare(
    _CapturePair pair,
    SceneCaptureDemand current,
    LiquidQuality quality,
    String label,
  ) async {
    final plan = pair.ticket.plan;
    expect(
      pair.ticket.canPublish(
        currentGrid: grid,
        currentDemands: [current],
        currentContentRevision: revision,
        currentConfigurationRevision: 0,
        actualImageSize: _imageSize(pair.crop),
      ),
      isTrue,
    );
    final a = await render(
      current,
      quality,
      pair.full,
      _fullRegion(current.sceneRect, ratio),
      '$label-full',
    );
    final b = await render(
      current,
      quality,
      pair.crop,
      plan.regionFor(current)!,
      '$label-crop',
    );
    final diff = _compare(
      a,
      b,
      grid.pixelSize.width.toInt(),
      grid.pixelSize.height.toInt(),
      current.sceneRect,
      ratio,
    );
    debugPrint(
      'REGION_OPTICAL_COMPARE $label quality=${quality.name} '
      'all=(${diff.all}) inside=(${diff.inside}) outside=(${diff.outside})',
    );
    // Raw normalized UV arithmetic can differ by an ULP across dimensions.
    // A small explicit gate allows that, while the source-crop gate is exact.
    // Gate inside the lens separately so a large unchanged scene cannot
    // dilute a shifted mapping or inadequate bleed.
    expect(diff.inside.count, greaterThan(0));
    expect(diff.outside.count, greaterThan(0));
    expect(diff.inside.mae, lessThanOrEqualTo(.1));
    expect(diff.inside.p95, lessThanOrEqualTo(1));
    expect(diff.inside.max, lessThanOrEqualTo(2));
    expect(diff.outside.max, 0);
    return a;
  }

  Future<void> underPaddedControl(
    _CapturePair pair,
    SceneCaptureDemand current,
    Uint8List expected,
    String label,
  ) async {
    final rect = _fullRegion(current.sceneRect, ratio);
    final tight = Rect.fromLTRB(
      rect.left.floorToDouble(),
      rect.top.floorToDouble(),
      rect.right.ceilToDouble(),
      rect.bottom.ceilToDouble(),
    );
    final logical = Rect.fromLTRB(
      tight.left / ratio,
      tight.top / ratio,
      tight.right / ratio,
      tight.bottom / ratio,
    );
    final layer = _backgroundLayer();
    final crop = (await tester.runAsync(
      () => layer.toImage(logical, pixelRatio: ratio),
    ))!;
    _owned.add(crop);
    expect(_imageSize(crop), tight.size);
    final actual = await render(
      current,
      LiquidQuality.reference,
      crop,
      rect.shift(-tight.topLeft),
      '$label-no-bleed',
    );
    final diff = _compare(
      expected,
      actual,
      pair.full.width,
      pair.full.height,
      current.sceneRect,
      ratio,
    );
    debugPrint(
      'REGION_NEGATIVE_CONTROL $label inside=(${diff.inside}) '
      'outside=(${diff.outside})',
    );
    // Demonstrates real optical reads beyond the body: a test that only
    // samples the body or accidentally renders a uniform fallback must fail.
    expect(diff.inside.max, greaterThan(8));
    expect(diff.inside.mae, greaterThan(.1));
    expect(diff.outside.max, 0);
  }

  Future<void> dispose() async {
    await tester.pumpWidget(const SizedBox());
    for (final image in _owned.reversed) {
      image.dispose();
    }
    _owned.clear();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final ratio in [1.0, 1.25, 2.0]) {
    testWidgets(
      'native region capture, retention and freshness at DPR $ratio',
      (tester) async {
        final grid = SceneCaptureGrid.tryCreate(
          _size,
          ratio,
          maxPixels: 4000000,
        )!;
        final h = _Harness(tester, grid);
        final prefix = 'dpr-${ratio.toString().replaceAll('.', '_')}';
        debugPrint(
          'REGION_START $prefix hostDpr=${tester.view.devicePixelRatio} '
          'hostPhysicalSize=${tester.view.physicalSize}',
        );
        try {
          await tester.runAsync(() async {
            await LiquidSurface.precache(_frost, explicitSource: true);
            await LiquidSurface.precache(_clear, explicitSource: true);
          });
          await h.mount();
          final initial = h.demand(const Offset(110.25, 84.75), _frost);
          final moved = h.demand(const Offset(115.625, 81.625), _frost);
          final escaped = h.demand(const Offset(304, 256), _frost);
          final plan = SceneRegionalCapturePlan.tryCreate(grid, [
            initial,
          ], travelPixels: 20)!;
          expect(plan.covers([moved]), isTrue);
          expect(plan.covers([escaped]), isFalse);
          final original = await h.capture(plan, initial, '$prefix-original');
          await h.compare(
            original,
            initial,
            LiquidQuality.efficient,
            '$prefix-initial',
          );

          // The held-out fractional location was not included in planning.
          // All qualities reuse precisely the same full and cropped images.
          Uint8List? before;
          for (final quality in [
            LiquidQuality.efficient,
            LiquidQuality.balanced,
            LiquidQuality.reference,
          ]) {
            before = await h.compare(
              original,
              moved,
              quality,
              '$prefix-retained-${quality.name}',
            );
          }
          expect(h.capturePairs, 1);
          if (ratio == 1.0) {
            await h.underPaddedControl(
              original,
              moved,
              before!,
              '$prefix-retained-reference',
            );
          }

          // Simulate declared background invalidation: retain the geometry
          // plan, but reject the old content ticket and capture fresh pixels.
          h.revision++;
          expect(
            original.ticket.canPublish(
              currentGrid: grid,
              currentDemands: [moved],
              currentContentRevision: h.revision,
              currentConfigurationRevision: 0,
              actualImageSize: _imageSize(original.crop),
            ),
            isFalse,
          );
          await h.mount();
          final fresh = await h.capture(plan, moved, '$prefix-fresh');
          final after = await h.compare(
            fresh,
            moved,
            LiquidQuality.reference,
            '$prefix-fresh-reference',
          );
          final changed = _compare(
            before!,
            after,
            fresh.full.width,
            fresh.full.height,
            moved.sceneRect,
            ratio,
          );
          debugPrint('REGION_FRESHNESS $prefix inside=(${changed.inside})');
          expect(changed.inside.mae, greaterThan(1));
          expect(h.capturePairs, 2);
          // Deliberate stale-pixel negative control: bypass publication only
          // here, with the NEW background still mounted. A changed foreground
          // comparison cannot be explained by a changed background alone.
          final stale = await h.render(
            moved,
            LiquidQuality.reference,
            original.crop,
            plan.regionFor(moved)!,
            '$prefix-stale-control',
          );
          final staleDiff = _compare(
            after,
            stale,
            fresh.full.width,
            fresh.full.height,
            moved.sceneRect,
            ratio,
          );
          debugPrint(
            'REGION_STALE_CONTROL $prefix inside=(${staleDiff.inside}) '
            'outside=(${staleDiff.outside})',
          );
          expect(staleDiff.inside.mae, greaterThan(1));
          expect(staleDiff.outside.max, 0);

          // New layouts at true outer boundaries: exercise clamp behavior
          // when some sample taps necessarily leave the full texture.
          for (final (name, demand, quality) in [
            (
              'top-left-clear',
              h.demand(Offset.zero, _clear),
              LiquidQuality.reference,
            ),
            (
              'bottom-right-frost',
              h.demand(
                Offset(
                  _size.width - _lensSize.width,
                  _size.height - _lensSize.height,
                ),
                _frost,
              ),
              LiquidQuality.balanced,
            ),
          ]) {
            final next = SceneRegionalCapturePlan.tryCreate(grid, [demand])!;
            if (name == 'top-left-clear') {
              expect(next.pixelCrop.topLeft, Offset.zero);
            } else {
              expect(next.pixelCrop.bottomRight, grid.pixels.bottomRight);
            }
            final edge = await h.capture(next, demand, '$prefix-$name');
            await h.compare(edge, demand, quality, '$prefix-$name');
          }
          expect(h.capturePairs, 4);
        } finally {
          await h.dispose();
        }
      },
      skip: !_enabled,
    );
  }
}
