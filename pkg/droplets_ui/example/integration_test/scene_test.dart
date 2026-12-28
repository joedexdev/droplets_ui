import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/src/foundation/droplet_backdrop.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';
import 'package:droplets_ui/src/foundation/droplet_source.dart';
import 'package:droplets_ui/src/foundation/droplet_surface.dart';

const _size = Size(320, 224);

Future<ui.Image> _source(double ratio, {bool alternate = false}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(ratio);
  canvas.drawColor(
    alternate ? const Color(0xFF67334A) : const Color(0xFF233A66),
    BlendMode.src,
  );
  for (var x = 0; x < 320; x += 12) {
    canvas.drawRect(
      Rect.fromLTWH(x.toDouble(), 0, 6, 224),
      Paint()..color = const Color(0xFFEDBB69),
    );
  }
  canvas.drawRect(
    const Rect.fromLTWH(30, 18, 160, 45),
    Paint()..color = const Color(0xFFE33358),
  );
  canvas.drawCircle(
    const Offset(230, 160),
    54,
    Paint()..color = const Color(0xFF40CB9B),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      (_size.width * ratio).round(),
      (_size.height * ratio).round(),
    );
  } finally {
    picture.dispose();
  }
}

Future<void> _waitForCapture(
  WidgetTester tester,
  DropletSceneController controller,
  int count,
) async {
  for (var i = 0; i < 60 && controller.captureCount < count; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  await tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5),
  );
  expect(controller.captureCount, count);
}

Future<ui.Image> _capture(
  WidgetTester tester,
  GlobalKey key,
  double ratio,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() => boundary.toImage(pixelRatio: ratio)))!;
}

Future<double> _error(ui.Image a, ui.Image b) async {
  expect(a.width, b.width);
  expect(a.height, b.height);
  final aa = (await a.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final bb = (await b.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  var sum = 0;
  for (var i = 0; i < aa.lengthInBytes; i++) {
    sum += (aa.getUint8(i) - bb.getUint8(i)).abs();
  }
  return sum / aa.lengthInBytes;
}

Future<void> _save(ui.Image image, String name) async {
  const dir = String.fromEnvironment('LIQUID_RESULT_DIR');
  if (dir.isEmpty) return;
  await Directory(dir).create(recursive: true);
  final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File('$dir/$name.png').writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('full source allocation follows a one-texel budget', (
    tester,
  ) async {
    final controller = DropletSceneController();
    const background = ColoredBox(color: Color(0xff112233));
    try {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 4,
              height: 1,
              child: DropletScene(
                controller: controller,
                background: background,
                pixelRatio: 3,
                maxPixels: 1,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await _waitForCapture(tester, controller, 1);
      expect(controller.capturePixelSize, const Size(1, 1));
      controller.invalidateGeometry();
      await tester.pumpAndSettle();
      expect(controller.captureCount, 1);
      controller.invalidate();
      controller.invalidate();
      await _waitForCapture(tester, controller, 2);
      expect(controller.capturePixelSize, const Size(1, 1));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
  testWidgets('scoped backdrop uses the actual rounded capture grid', (
    tester,
  ) async {
    final controller = DropletSceneController();
    late DropletBackdropResult observed;
    const output = Rect.fromLTRB(15, 10, 75, 45);
    const background = Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: Color(0xff112233)),
        Positioned(
          left: 75,
          right: 0,
          top: 0,
          bottom: 0,
          child: ColoredBox(color: Color(0xffeeddcc)),
        ),
      ],
    );
    Widget tree({
      int budget = 7000,
      Rect input = const Rect.fromLTRB(10, 5, 90, 55),
      int? viewId,
    }) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 100,
          height: 60,
          child: DropletScene(
            sourceId: 'rounded',
            contentGeneration: 7,
            controller: controller,
            pixelRatio: 1.25,
            maxPixels: budget,
            background: background,
            child: Stack(
              children: [
                Positioned(
                  left: output.left,
                  top: output.top,
                  child: DropletBackdrop(
                    source: const DropletBackdropSource.scene(id: 'rounded'),
                    request: DropletBackdropRequest(
                      sourceId: 'rounded',
                      contentGeneration: 7,
                      viewId: viewId,
                      outputBounds: output,
                      inputBounds: input,
                    ),
                    material: DropletMaterial.clear,
                    builder: (context, result, child) {
                      observed = result;
                      return child;
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    void expectMapping(double ratio, Size allocation) {
      expect(controller.capturePixelSize, allocation);
      expect(observed.isAvailable, isTrue);
      expect(
        observed.actualFreshness,
        DropletBackdropActualFreshness.declaredCurrentGeneration,
      );
      expect(observed.contentGeneration, 7);
      expect(observed.coverage, const Rect.fromLTWH(0, 0, 100, 60));
      final region = observed.pixelRegion!;
      expect(region.left, closeTo(output.left * ratio, 1e-10));
      expect(region.top, closeTo(output.top * ratio, 1e-10));
      expect(region.right, closeTo(output.right * ratio, 1e-10));
      expect(region.bottom, closeTo(output.bottom * ratio, 1e-10));
      final surface = tester.widget<DropletSurface>(
        find.byType(DropletSurface),
      );
      expect(surface.renderer, DropletRenderMode.explicit);
      expect(surface.source!.region, region);
    }

    try {
      await tester.pumpWidget(tree());
      await _waitForCapture(tester, controller, 1);
      expectMapping(64 / 60, const Size(107, 64));
      expect(observed.pixelRegion!.right, isNot(closeTo(75 * 107 / 100, .1)));
      final first = observed.sceneCaptureGeneration!;
      final actualView = observed.viewId;

      // Verify a marker from the real published image. Its logical x=75
      // edge lands at x=80 in the uniformly scaled capture, not x=80.25.
      final captured = tester
          .widget<DropletSurface>(find.byType(DropletSurface))
          .source!
          .image
          .clone();
      try {
        final bytes = (await tester.runAsync(
          () => captured.toByteData(format: ui.ImageByteFormat.rawRgba),
        ))!;
        int red(int x) => bytes.getUint8((32 * captured.width + x) * 4);
        expect(red(79), 0x11);
        expect(red(80), 0xee);
      } finally {
        captured.dispose();
      }

      await tester.pumpWidget(
        tree(input: const Rect.fromLTRB(10, 5, 100.1, 55)),
      );
      expect(
        observed.availability,
        DropletBackdropAvailability.insufficientCoverage,
      );
      expect(find.byType(DropletSurface), findsNothing);
      await tester.pumpWidget(tree(viewId: actualView + 1));
      expect(observed.availability, DropletBackdropAvailability.viewMismatch);
      expect(controller.captureCount, 1);
      await tester.pumpWidget(tree(viewId: actualView));
      expectMapping(64 / 60, const Size(107, 64));
      expect(observed.sceneCaptureGeneration, first);
      controller.invalidateGeometry();
      await tester.pumpAndSettle();
      expect(controller.captureCount, 1);

      // Budget changes invalidate the old coordinate mapping even with the
      // same owner declaration. Only the newly published capture is eligible.
      await tester.pumpWidget(tree(budget: 4000, viewId: actualView));
      expect(observed.isAvailable, isFalse);
      await _waitForCapture(tester, controller, 2);
      expectMapping(.8, const Size(80, 48));
      expect(observed.sceneCaptureGeneration, greaterThan(first));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
  testWidgets('cached scene waits for actual paint before capture', (
    tester,
  ) async {
    final scroll = ScrollController();
    final scene = DropletSceneController();
    const key = ValueKey('cached-scene');
    try {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 200,
              height: 100,
              child: ListView(
                controller: scroll,
                scrollCacheExtent: const ScrollCacheExtent.pixels(1000),
                children: [
                  const SizedBox(height: 300),
                  SizedBox(
                    key: key,
                    height: 100,
                    child: DropletScene(
                      controller: scene,
                      pixelRatio: 1,
                      background: const ColoredBox(color: Color(0xFFCC6633)),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  const SizedBox(height: 300),
                ],
              ),
            ),
          ),
        ),
      );
      // The sliver's debug traversal excludes cached offscreen children by
      // default. Require the child to be mounted, not hittable yet.
      expect(find.byKey(key, skipOffstage: false), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      expect(scene.captureCount, 0);
      scroll.jumpTo(300);
      await tester.pump();
      await _waitForCapture(tester, scene, 1);
      expect(scene.capturePixelSize, const Size(200, 100));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      scroll.dispose();
      scene.dispose();
    }
  });
  testWidgets(
    'same-configuration recapture updates pixels without scope rebuild',
    (tester) async {
      final controller = DropletSceneController();
      final first = (await tester.runAsync(() => _source(1)))!;
      final second = (await tester.runAsync(
        () => _source(1, alternate: true),
      ))!;
      final pixels = ValueNotifier(first);
      final key = GlobalKey();
      const rect = Rect.fromLTWH(36, 42, 220, 120);
      const material = DropletMaterial(tint: Color(0x22FFFFFF), blurSigma: 4);
      var builds = 0;
      final foreground = Builder(
        builder: (context) {
          DropletSceneFrame.maybeOf(context);
          builds++;
          return Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: const DropletSurface(
                  material: material,
                  quality: .reference,
                  renderer: .explicit,
                  child: SizedBox.expand(),
                ),
              ),
            ],
          );
        },
      );
      final background = ValueListenableBuilder<ui.Image>(
        valueListenable: pixels,
        builder: (context, image, child) => RawImage(
          image: image,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.none,
        ),
      );
      Widget tree(Widget child) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox.fromSize(size: _size, child: child),
            ),
          ),
        ),
      );
      ui.Image? before, after, expected;
      try {
        await tester.runAsync(
          () => DropletSurface.precache(material, explicitSource: true),
        );
        await tester.pumpWidget(
          tree(
            DropletScene(
              controller: controller,
              pixelRatio: 1,
              background: background,
              child: foreground,
            ),
          ),
        );
        await _waitForCapture(tester, controller, 1);
        before = await _capture(tester, key, 1);
        final initialBuilds = builds;
        pixels.value = second;
        controller.invalidate();
        await _waitForCapture(tester, controller, 2);
        after = await _capture(tester, key, 1);
        expect(
          builds,
          initialBuilds,
          reason: 'capture publication must not rebuild inherited consumers',
        );
        await tester.pumpWidget(
          tree(
            Stack(
              fit: StackFit.expand,
              children: [
                RawImage(
                  image: second,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.none,
                ),
                Positioned.fromRect(
                  rect: rect,
                  child: DropletSurface(
                    material: material,
                    quality: .reference,
                    renderer: .explicit,
                    source: DropletImageSource(second, rect: rect),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expected = await _capture(tester, key, 1);
        final previous = before;
        final current = after;
        final explicit = expected;
        final comparison = (await tester.runAsync(() async {
          await _save(previous, 'scene-notify-before');
          await _save(current, 'scene-notify-after');
          await _save(explicit, 'scene-notify-explicit');
          return (
            freshness: await _error(previous, current),
            equivalent: await _error(current, explicit),
          );
        }))!;
        debugPrint('SCENE_NOTIFY builds=$initialBuilds->$builds $comparison');
        expect(comparison.freshness, greaterThan(1));
        expect(comparison.equivalent, lessThanOrEqualTo(0.1));
      } finally {
        await tester.pumpWidget(const SizedBox());
        before?.dispose();
        after?.dispose();
        expected?.dispose();
        pixels.dispose();
        controller.dispose();
        first.dispose();
        second.dispose();
      }
    },
  );
  testWidgets(
    'capture configuration and controller replacement remain bounded',
    (tester) async {
      final first = DropletSceneController();
      final second = DropletSceneController();
      final background = const ColoredBox(color: Color(0xFF457A9D));
      Widget tree(
        DropletSceneController controller,
        Size size,
        double ratio,
        int budget,
      ) => Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox.fromSize(
            size: size,
            child: DropletScene(
              controller: controller,
              background: background,
              pixelRatio: ratio,
              maxPixels: budget,
              child: const Center(
                child: DropletSurface(
                  renderer: .explicit,
                  child: SizedBox(width: 80, height: 48),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> waitUntil(bool Function() condition) async {
        for (var i = 0; i < 80 && !condition(); i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        expect(condition(), isTrue);
        await tester.pumpAndSettle();
      }

      try {
        await tester.pumpWidget(tree(first, const Size(200, 100), 1, 20000));
        await waitUntil(() => first.capturePixelSize == const Size(200, 100));
        first.invalidate();
        await tester.pump();
        await tester.pumpWidget(tree(second, const Size(240, 120), 2, 7200));
        await waitUntil(() => second.capturePixelSize != null);
        final pixels = second.capturePixelSize!;
        expect(pixels.width * pixels.height, lessThanOrEqualTo(7200));
        expect(pixels.width / pixels.height, closeTo(2, .05));
        final captures = second.captureCount;
        first.invalidate();
        second.invalidateGeometry();
        await tester.pumpAndSettle();
        expect(second.captureCount, captures);
        second.invalidate();
        await tester.pump();
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        debugPrint('SCENE_LIFECYCLE pixels=$pixels captures=$captures');
      } finally {
        await tester.pumpWidget(const SizedBox());
        first.dispose();
        second.dispose();
      }
    },
  );
  testWidgets('shared scene matches explicit sampling and reuses capture', (
    tester,
  ) async {
    debugPrint('SCENE_START');
    await tester.pumpWidget(const SizedBox());
    for (final ratio in [1.0, 2.0]) {
      debugPrint('SCENE_SOURCE_START dpr=$ratio');
      final controller = DropletSceneController();
      final image = (await tester.runAsync(() => _source(ratio)))!;
      debugPrint('SCENE_SOURCE_READY dpr=$ratio');
      final background = RawImage(
        image: image,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
      );
      final key = GlobalKey();
      Widget lenses(double shift, bool shared) => Stack(
        children: [
          for (final rect in [
            Rect.fromLTWH(30 + shift, 40, 170, 102),
            const Rect.fromLTWH(132, 97, 150, 95),
          ])
            Positioned.fromRect(
              rect: rect,
              child: DropletSurface(
                material: const DropletMaterial(
                  tint: Color(0x22FFFFFF),
                  blurSigma: 4,
                ),
                quality: .reference,
                renderer: .explicit,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(21),
                    topRight: Radius.circular(32),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(28),
                  ),
                ),
                source: shared
                    ? null
                    : DropletImageSource(
                        image,
                        rect: Rect.fromLTRB(
                          rect.left * ratio,
                          rect.top * ratio,
                          rect.right * ratio,
                          rect.bottom * ratio,
                        ),
                      ),
                child: const SizedBox.expand(),
              ),
            ),
        ],
      );
      Widget scene(double shift, bool shared) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(devicePixelRatio: ratio),
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox.fromSize(
                size: _size,
                child: shared
                    ? DropletScene(
                        controller: controller,
                        pixelRatio: ratio,
                        background: background,
                        child: lenses(shift, true),
                      )
                    : Stack(
                        fit: StackFit.expand,
                        children: [background, lenses(shift, false)],
                      ),
              ),
            ),
          ),
        ),
      );
      try {
        await tester.pumpWidget(scene(0, true));
        debugPrint('SCENE_MOUNTED dpr=$ratio');
        await _waitForCapture(tester, controller, 1);
        debugPrint('SCENE_CAPTURE_READY dpr=$ratio');
        await tester.runAsync(
          () => DropletShaderPrograms.load(
            const DropletMaterial(tint: Color(0x22FFFFFF), blurSigma: 4),
            explicit: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(controller.capturePixelSize, Size(320 * ratio, 224 * ratio));
        // Foreground movement does not recapture unchanged background.
        await tester.pumpWidget(scene(24, true));
        await tester.pumpAndSettle();
        controller.invalidateGeometry();
        await tester.pumpAndSettle();
        expect(controller.captureCount, 1);
        controller.invalidate();
        controller.invalidate();
        controller.invalidate();
        await _waitForCapture(tester, controller, 2);
        debugPrint('SCENE_RECAPTURE_READY dpr=$ratio');
        final shared = await _capture(tester, key, ratio);
        debugPrint('SCENE_SHARED_READY dpr=$ratio');
        await tester.pumpWidget(scene(24, false));
        await tester.pumpAndSettle();
        final explicit = await _capture(tester, key, ratio);
        debugPrint('SCENE_EXPLICIT_READY dpr=$ratio');
        try {
          final error = await tester.runAsync(() async {
            await _save(shared, 'scene-shared-${ratio.toInt()}x');
            await _save(explicit, 'scene-explicit-${ratio.toInt()}x');
            return _error(shared, explicit);
          });
          debugPrint(
            'SCENE_COMPARE dpr=$ratio MAE=$error captures=${controller.captureCount} lastCaptureUs=${controller.lastCaptureDuration.inMicroseconds}',
          );
          expect(error!, lessThanOrEqualTo(3));
        } finally {
          explicit.dispose();
          shared.dispose();
        }
      } finally {
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        image.dispose();
      }
    }
  });
}
