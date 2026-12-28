import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart'
    show DropletSceneFrame;
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';
import 'package:droplets_ui_example/catalog_variants/card_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/card_widgets_demo.dart';
import 'package:material_ui/material_ui.dart';

const _stageSize = Size(440, 300);
const _body = Rect.fromLTWH(48, 44, 192, 176);
const _pixelBudget = 1200000;
const _radius = 28.0;
final _reference = DropletCard.referenceMaterial(Brightness.dark);
const _radialAsset = 'packages/droplets_ui/shaders/surface_radial_frost.frag';

class _Pixels {
  const _Pixels(this.width, this.height, this.rgba);
  final int width, height;
  final Uint8List rgba;

  static Future<_Pixels> read(ui.Image image) async {
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return _Pixels(
      image.width,
      image.height,
      Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      ),
    );
  }

  int delta(_Pixels other, int x, int y) {
    final i = (y * width + x) * 4;
    return math.max(
      (rgba[i] - other.rgba[i]).abs(),
      math.max(
        (rgba[i + 1] - other.rgba[i + 1]).abs(),
        (rgba[i + 2] - other.rgba[i + 2]).abs(),
      ),
    );
  }

  ({int count, int changed, int max, double mean}) compare(
    _Pixels other,
    bool Function(Offset) includes, {
    int threshold = 6,
  }) {
    expect((width, height), (other.width, other.height));
    var count = 0, changed = 0, maxDelta = 0, sum = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (!includes(Offset(x + .5, y + .5))) continue;
        final d = delta(other, x, y);
        count++;
        if (d > threshold) changed++;
        maxDelta = math.max(maxDelta, d);
        sum += d;
      }
    }
    expect(count, greaterThan(0), reason: 'comparison mask cannot be empty');
    return (count: count, changed: changed, max: maxDelta, mean: sum / count);
  }
}

/// A deliberately high-contrast opaque input. Every stripe and horizontal
/// seam is an actual background pixel, not an overlay drawn in the card.
class _Stripes extends CustomPainter {
  _Stripes(this.phase) : super(repaint: phase);
  final ValueNotifier<double> phase;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFFECECEE), BlendMode.src);
    const colors = [
      Color(0xFF102F77),
      Color(0xFFFFCE38),
      Color(0xFF06755F),
      Color(0xFFF04651),
      Color(0xFF101820),
      Color(0xFFB0E6FF),
    ];
    final paint = Paint();
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var i = -3; i < size.width / 18 + 3; i++) {
      final x = i * 18.0 + phase.value;
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 18, size.height),
        paint..color = colors[i % colors.length],
      );
    }
    for (var y = 8; y < size.height; y += 28) {
      canvas.drawRect(
        Rect.fromLTWH(0, y.toDouble(), size.width, 4),
        paint..color = const Color(0xFFF7F7F7),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Stripes oldDelegate) => phase != oldDelegate.phase;
}

Finder _surfaces() => find.byType(DropletSurface);

Finder _scenePaint(Finder surface) => find.descendant(
  of: surface,
  matching: find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == '_ScenePaint',
  ),
);
Finder _explicitPaint(Finder surface) => find.descendant(
  of: surface,
  matching: find.byWidgetPredicate(
    (w) =>
        w is CustomPaint &&
        w.painter.runtimeType.toString() == '_ExplicitPainter',
  ),
);

DropletSceneFrame? _frame(WidgetTester tester, Finder surface) =>
    DropletSceneFrame.maybeOf(tester.element(surface))?.value;

bool _sceneReady(WidgetTester tester, Finder surface) =>
    surface.evaluate().length == 1 &&
    _scenePaint(surface).evaluate().length == 1 &&
    _frame(tester, surface) != null;

void _expectSceneRadial(
  WidgetTester tester,
  Finder surface, {
  Brightness brightness = Brightness.dark,
}) {
  final w = tester.widget<DropletSurface>(surface);
  expect(w.material, DropletCard.referenceMaterial(brightness));
  expect(
    w.source,
    isNull,
    reason: 'must use actual inherited scene, not a fake local input',
  );
  expect(
    DropletShaderPrograms.assetFor(w.material!, explicit: true),
    _radialAsset,
  );
  final scene = _scenePaint(surface);
  expect(scene, findsOneWidget);
  expect(
    tester.renderObject(scene).runtimeType.toString(),
    '_RenderScenePaint',
  );
  expect(_explicitPaint(surface), findsNothing);
  expect(
    find.descendant(of: surface, matching: find.byType(BackdropFilter)),
    findsNothing,
  );
  final frame = _frame(tester, surface)!;
  expect(
    frame.image.width * frame.image.height,
    lessThanOrEqualTo(_pixelBudget),
  );
  expect(frame.boundary.attached, isTrue);
  expect(frame.boundary.size, frame.logicalSize);
  final render = tester.renderObject<RenderBox>(scene);
  final mapped = MatrixUtils.transformRect(
    render.getTransformTo(frame.boundary),
    Offset.zero & render.size,
  );
  expect(mapped.isFinite, isTrue);
  expect(mapped.left, greaterThanOrEqualTo(-.01));
  expect(mapped.top, greaterThanOrEqualTo(-.01));
  expect(mapped.right, lessThanOrEqualTo(frame.logicalSize.width + .01));
  expect(mapped.bottom, lessThanOrEqualTo(frame.logicalSize.height + .01));
}

Future<void> _until(
  WidgetTester tester,
  bool Function() predicate,
  String reason,
) async {
  final watch = Stopwatch()..start();
  for (var i = 0; i < 600; i++) {
    expect(tester.takeException(), isNull);
    if (predicate()) return;
    if (watch.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail(reason);
}

Future<_Pixels> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync<_Pixels>(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        return await _Pixels.read(image);
      } finally {
        image.dispose();
      }
    }))!;

Future<_Pixels> _readFrame(WidgetTester tester, DropletSceneFrame frame) async {
  // The live demo may publish another image while this readback is pending.
  final lease = frame.image.clone();
  try {
    return (await tester.runAsync(() => _Pixels.read(lease)))!;
  } finally {
    lease.dispose();
  }
}

Future<void> _prepare(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(760, 720);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.runAsync<void>(
    () => DropletSurface.precache(_reference, explicitSource: true),
  );
}

Widget _app(
  Widget child, {
  bool reduced = false,
  Brightness brightness = Brightness.dark,
}) => MaterialApp(
  theme: ThemeData(brightness: brightness),
  home: Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          textScaler: TextScaler.noScaling,
        ),
        child: Center(child: child),
      ),
    ),
  ),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'default radial Card warps captured source; geometry reuses capture and real background refreshes it',
    (tester) async {
      await _prepare(tester);
      // The stock material must not regress to generic button edge optics.
      final light = DropletCard.referenceMaterial(Brightness.light);
      for (final material in [_reference, light]) {
        expect(material.optics.bendMode, DropletBendMode.radial);
        expect(material.optics.refraction, 1);
        expect(material.optics.bendCurve, 12);
        expect(material.optics.bendDepth, .7);
        expect(material.optics.saturation, 1.5);
        expect(material.optics.dispersion, 0);
        expect(material.optics.magnify, 0);
        expect(material.optics.light, 0);
        expect(material.blurSigma, 3);
      }
      expect(light.tint.a, closeTo(.85, 1e-6));
      expect(_reference.tint.a, closeTo(.62, 1e-6));
      expect(_reference.tint.r, closeTo(40 / 255, 1e-6));

      final controller = DropletSceneController();
      final phase = ValueNotifier<double>(0);
      final background = CustomPaint(
        painter: _Stripes(phase),
        child: const SizedBox.expand(),
      );
      final stage = GlobalKey();
      const cardKey = ValueKey('radial-card');
      final retainedOffset = ValueNotifier<Offset>(Offset.zero);
      ui.Image? witness;
      Widget host({DropletMaterial? material, DropletImageSource? source}) =>
          _app(
            RepaintBoundary(
              key: stage,
              child: SizedBox.fromSize(
                size: _stageSize,
                child: DropletScene(
                  controller: controller,
                  pixelRatio: 1,
                  maxPixels: _pixelBudget,
                  background: background,
                  child: Stack(
                    children: [
                      Positioned.fromRect(
                        rect: _body,
                        child: ValueListenableBuilder<Offset>(
                          valueListenable: retainedOffset,
                          child: RepaintBoundary(
                            child: DropletCard(
                              key: cardKey,
                              material: material,
                              source: source,
                              renderer: DropletRenderMode.explicit,
                              quality: DropletQuality.reference,
                              shadows: false,
                              child: const SizedBox.expand(),
                            ),
                          ),
                          builder: (context, offset, child) =>
                              Transform.translate(offset: offset, child: child),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

      final surface = find.descendant(
        of: find.byKey(cardKey),
        matching: _surfaces(),
      );
      final inside = RRect.fromRectAndRadius(
        _body.deflate(2),
        const Radius.circular(_radius - 2),
      );
      final deep = RRect.fromRectAndRadius(
        _body.deflate(14),
        const Radius.circular(_radius - 14),
      );
      final outside = RRect.fromRectAndRadius(
        _body.inflate(2),
        const Radius.circular(_radius + 2),
      );
      bool rim(Offset p) => inside.contains(p) && !deep.contains(p);
      bool center(Offset p) => Rect.fromCenter(
        center: _body.center,
        width: 54,
        height: 54,
      ).contains(p);

      try {
        await tester.pumpWidget(host());
        await _until(
          tester,
          () => _sceneReady(tester, surface),
          'actual radial scene renderer must load',
        );
        _expectSceneRadial(tester, surface);
        expect(controller.captureCount, 1);
        final first = _frame(tester, surface)!;
        final retained = first.image.clone();
        witness = retained;
        final handles = retained.debugGetOpenHandleStackTraces()?.length;
        if (handles != null) expect(handles, greaterThanOrEqualTo(3));
        expect((retained.width, retained.height), (440, 300));
        final sourcePixels = await _readFrame(tester, first);
        final bent = await _capture(tester, stage);

        // Same background, geometry, tint, saturation, frost and dark rim.
        // ONLY refraction is disabled. A flat tint or ordinary blur cannot
        // pass the near-rim pixel displacement gate.
        final zero = _reference.copyWith(
          optics: _reference.optics.copyWith(refraction: 0),
        );
        await tester.pumpWidget(host(material: zero));
        await _until(
          tester,
          () =>
              _sceneReady(tester, surface) &&
              tester.widget<DropletSurface>(surface).material == zero,
          'zero-refraction scene shader',
        );
        final flat = await _capture(tester, stage);
        final warped = bent.compare(flat, rim);
        final calm = bent.compare(flat, center, threshold: 1);
        final exterior = bent.compare(
          sourcePixels,
          (p) => !outside.contains(p),
          threshold: 1,
        );
        debugPrint('CARD_RADIAL rim=$warped center=$calm exterior=$exterior');
        expect(
          warped.changed,
          greaterThan(80),
          reason: 'radial refraction changes actual captured rim pixels',
        );
        expect(warped.max, greaterThan(12));
        expect(
          calm.max,
          lessThanOrEqualTo(1),
          reason: 'radial bend decays before the center',
        );
        expect(
          exterior.max,
          lessThanOrEqualTo(1),
          reason: 'optical field must not paint exterior source',
        );
        expect(controller.captureCount, 1);
        expect(_frame(tester, surface), same(first));

        // Independent explicit-source mapping from the actual retained capture.
        // It must reproduce the scene route, not merely select a radial flag.
        await tester.pumpWidget(
          host(source: DropletImageSource(retained, rect: _body)),
        );
        await _until(
          tester,
          () => _explicitPaint(surface).evaluate().length == 1,
          'explicit radial painter required, not image fallback',
        );
        expect(_scenePaint(surface), findsNothing);
        final explicit = await _capture(tester, stage);
        final equivalence = bent.compare(
          explicit,
          inside.contains,
          threshold: 2,
        );
        debugPrint('CARD_RADIAL explicit equivalence=$equivalence');
        expect(equivalence.mean, lessThanOrEqualTo(1));
        expect(
          equivalence.changed,
          lessThanOrEqualTo((equivalence.count * .01).ceil()),
        );
        expect(controller.captureCount, 1);

        await tester.pumpWidget(host());
        await _until(
          tester,
          () => _sceneReady(tester, surface),
          'scene renderer restored',
        );
        _expectSceneRadial(tester, surface);
        final identity = tester.renderObject(_scenePaint(surface));
        // Move the retained card's ancestor without repainting its source.
        retainedOffset.value = const Offset(31, 9);
        controller.invalidateGeometry();
        await tester.pumpAndSettle();
        final moved = await _capture(tester, stage);
        expect(tester.renderObject(_scenePaint(surface)), same(identity));
        expect(_frame(tester, surface), same(first));
        expect(controller.captureCount, 1);
        final movedRect = _body.shift(retainedOffset.value);
        // A deep point inside BOTH positions need not change: the card
        // samples the same world-space background there. Use the actual
        // vacated interior instead, then validate the translated sampler
        // independently below.
        expect(
          moved
              .compare(
                bent,
                (p) => inside.contains(p) && !movedRect.inflate(2).contains(p),
              )
              .changed,
          greaterThan(100),
        );

        // Compare the new translated scene mapping against the same retained
        // pixels at their new physical source rect.
        await tester.pumpWidget(
          host(source: DropletImageSource(retained, rect: movedRect)),
        );
        await _until(
          tester,
          () => _explicitPaint(surface).evaluate().length == 1,
          'translated explicit radial control',
        );
        final movedExplicit = await _capture(tester, stage);
        final movedInner = RRect.fromRectAndRadius(
          movedRect.deflate(2),
          const Radius.circular(26),
        );
        final mapped = moved.compare(
          movedExplicit,
          movedInner.contains,
          threshold: 2,
        );
        debugPrint('CARD_RADIAL translated equivalence=$mapped');
        expect(mapped.mean, lessThanOrEqualTo(1));
        expect(mapped.changed, lessThanOrEqualTo((mapped.count * .01).ceil()));
        expect(controller.captureCount, 1);

        await tester.pumpWidget(host());
        await _until(
          tester,
          () => _sceneReady(tester, surface),
          'translated scene restored',
        );
        // A real moving background gets exactly one new capture for this
        // explicit invalidation, unlike card-only geometry/foreground motion.
        phase.value = 13;
        controller.invalidate();
        await _until(
          tester,
          () => controller.captureCount >= 2,
          'actual wallpaper/stripe repaint must publish',
        );
        await tester.pumpAndSettle();
        expect(controller.captureCount, 2);
        final second = _frame(tester, surface)!;
        expect(second.image.isCloneOf(retained), isFalse);
        final secondSource = await _readFrame(tester, second);
        expect(
          secondSource.compare(sourcePixels, (_) => true).changed,
          greaterThan(1000),
        );
        final updated = await _capture(tester, stage);
        expect(
          updated.compare(moved, movedInner.contains).changed,
          greaterThan(100),
        );
        if (handles != null) {
          expect(retained.debugGetOpenHandleStackTraces()?.length, 1);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        witness?.dispose();
        retainedOffset.dispose();
        phase.dispose();
        controller.dispose();
      }
    },
  );

  testWidgets(
    'actual wallpaper cards share a retained radial scene across themes',
    (tester) async {
      await _prepare(tester);
      final stage = GlobalKey();
      ui.Image? witness;
      try {
        Widget host(Brightness brightness) => _app(
          RepaintBoundary(
            key: stage,
            child: const SizedBox(width: 576, child: CardWidgetsDemo()),
          ),
          reduced: true,
          brightness: brightness,
        );
        await tester.pumpWidget(host(Brightness.dark));
        await _until(
          tester,
          () =>
              _surfaces().evaluate().length == 3 &&
              List.generate(
                3,
                (i) => _sceneReady(tester, _surfaces().at(i)),
              ).every((v) => v),
          'all three actual wallpaper cards must attach scene shader',
        );
        final first = _frame(tester, _surfaces().first)!;
        witness = first.image.clone();
        final handles = witness.debugGetOpenHandleStackTraces()?.length;
        for (var i = 0; i < 3; i++) {
          final surface = _surfaces().at(i);
          _expectSceneRadial(tester, surface);
          expect(_frame(tester, surface), same(first));
        }
        if (handles != null) expect(handles, greaterThanOrEqualTo(5));
        final source = await _readFrame(tester, first);
        final colors = <int>{};
        for (var y = 8; y < source.height; y += 16) {
          for (var x = 8; x < source.width; x += 16) {
            final i = (y * source.width + x) * 4;
            colors.add(
              (source.rgba[i] << 16) |
                  (source.rgba[i + 1] << 8) |
                  source.rgba[i + 2],
            );
          }
        }
        expect(
          colors.length,
          greaterThanOrEqualTo(5),
          reason: 'actual multicolor wallpaper capture',
        );
        final before = await _capture(tester, stage);
        expect(find.byType(Slider), findsNothing);
        await tester.pumpWidget(host(Brightness.light));
        await tester.pumpAndSettle();
        for (var i = 0; i < 3; i++) {
          _expectSceneRadial(
            tester,
            _surfaces().at(i),
            brightness: Brightness.light,
          );
          expect(
            _frame(tester, _surfaces().at(i)),
            same(first),
            reason: 'changing card appearance must reuse the static wallpaper',
          );
        }
        final after = await _capture(tester, stage);
        expect(after.compare(before, (_) => true).changed, greaterThan(15));
        if (handles != null) {
          expect(witness.debugGetOpenHandleStackTraces()?.length, handles);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        if (handles != null) {
          expect(witness.debugGetOpenHandleStackTraces()?.length, 1);
        }
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        witness?.dispose();
      }
    },
  );

  testWidgets(
    'actual moving Card demo publishes shared backgrounds and freezes under reduced motion',
    (tester) async {
      await _prepare(tester);
      final stage = GlobalKey();
      Widget host(bool reduced) => _app(
        RepaintBoundary(
          key: stage,
          child: const SizedBox(width: 576, child: CardBasicDemo()),
        ),
        reduced: reduced,
      );
      bool ready() =>
          _surfaces().evaluate().length == 2 &&
          _sceneReady(tester, _surfaces().first) &&
          _sceneReady(tester, _surfaces().last);
      try {
        // First freeze the pinned rows for a stable reference.
        await tester.pumpWidget(host(true));
        await _until(
          tester,
          ready,
          'both real live-card preview surfaces must load scene shaders',
        );
        final scene = tester.widget<DropletScene>(find.byType(DropletScene));
        final controller = scene.controller!;
        final first = _frame(tester, _surfaces().first)!;
        for (final surface in [_surfaces().first, _surfaces().last]) {
          _expectSceneRadial(tester, surface);
          expect(_frame(tester, surface), same(first));
        }
        final count = controller.captureCount;
        final before = await _capture(tester, stage);
        final source = await _readFrame(tester, first);
        final elements = [
          tester.element(_surfaces().first),
          tester.element(_surfaces().last),
        ];
        // Motion uses real wall time, not an assumption that a native
        // pump(Duration) advances exactly that amount of animation time.
        await tester.pumpWidget(host(false));
        await _until(
          tester,
          () => controller.captureCount >= count + 2,
          'moving bands must publish fresh shared captures',
        );
        // Let the actual row travel exceed several logical pixels.
        await tester.pump(const Duration(milliseconds: 300));
        await _until(
          tester,
          () => controller.captureCount >= count + 3,
          'live wallpaper must continue refreshing',
        );
        // Stop motion and drain any already in-flight capture.
        await tester.pumpWidget(host(true));
        await tester.pumpAndSettle();
        // Capture completion may be asynchronous; do not treat
        // pumpAndSettle as a fence for toImage.
        for (var i = 0; i < 12; i++) {
          await tester.runAsync<void>(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump();
        }
        final frozen = _frame(tester, _surfaces().first)!;
        expect(frozen, isNot(same(first)));
        final newSource = await _readFrame(tester, frozen);
        expect(
          newSource.compare(source, (_) => true).changed,
          greaterThan(100),
        );
        final after = await _capture(tester, stage);
        final root = tester.getTopLeft(find.byKey(stage));
        for (var i = 0; i < 2; i++) {
          final surface = _surfaces().at(i);
          _expectSceneRadial(tester, surface);
          expect(tester.element(surface), same(elements[i]));
          expect(_frame(tester, surface), same(frozen));
          final card = tester.getRect(surface).shift(-root).deflate(8);
          expect(
            after.compare(before, card.contains).changed,
            greaterThan(10),
            reason: 'motion changes real pixels inside each card, not only exterior rows',
          );
        }
        final stableCount = controller.captureCount;
        await tester.runAsync<void>(
          () => Future<void>.delayed(const Duration(milliseconds: 150)),
        );
        await tester.pump();
        expect(controller.captureCount, stableCount);
        expect(_frame(tester, _surfaces().first), same(frozen));
        final still = await _capture(tester, stage);
        expect(
          still.compare(after, (_) => true, threshold: 1).max,
          lessThanOrEqualTo(1),
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );
}
