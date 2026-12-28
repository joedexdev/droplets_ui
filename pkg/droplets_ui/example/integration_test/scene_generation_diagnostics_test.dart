import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/advanced.dart' as advanced;
import 'package:droplets_ui/diagnostics.dart';
import 'package:droplets_ui/droplets_ui.dart';
// The test inspects the real scene provider, never injects a source frame.
// ignore: implementation_imports
import 'package:droplets_ui/src/foundation/droplet_scene.dart'
    show DropletSceneFrame;

const _material = DropletMaterial(tint: Color(0x22FFFFFF), blurSigma: 3);
const _taggedBounds = Rect.fromLTWH(32, 24, 128, 96);
const _taggedMaterial = DropletMaterial(
  tint: Color(0x1fffffff),
  optics: DropletOptics(thickness: 42, dispersion: 0, light: 0),
);

class _TaggedPattern extends CustomPainter {
  const _TaggedPattern(this.marker);
  final Color marker;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xff15375b), BlendMode.src);
    final paint = Paint()..color = const Color(0xffffd542);
    for (var x = 0; x < size.width; x += 16) {
      canvas.drawRect(Rect.fromLTWH(x.toDouble(), 0, 8, size.height), paint);
    }
    canvas.drawRect(const Rect.fromLTWH(44, 36, 12, 12), paint..color = marker);
  }

  @override
  bool shouldRepaint(_TaggedPattern oldDelegate) =>
      oldDelegate.marker != marker;
}

Future<Uint8List> _stagePixels(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        expect((image.width, image.height), (240, 160));
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    }))!;

class _Marker extends CustomPainter {
  _Marker(this.color) : super(repaint: color);
  final ValueNotifier<Color> color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color.value);
  }

  @override
  bool shouldRepaint(_Marker oldDelegate) => oldDelegate.color != color;
}

Future<List<int>> _actualMarker(
  WidgetTester tester,
  DropletSceneFrame frame,
) async {
  return (await tester.runAsync(() async {
    final image = frame.image.clone();
    try {
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final index = (40 * image.width + 48) * 4;
      return [for (var i = 0; i < 4; i++) bytes.getUint8(index + i)];
    } finally {
      image.dispose();
    }
  }))!;
}

Map<String, Object?> _counts() => Map<String, Object?>.from(
  DropletRenderDiagnostics.snapshot()['counts']! as Map,
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('actual retained source generation and draw epoch witness', (
    tester,
  ) async {
    final controller = DropletSceneController();
    final color = ValueNotifier(const Color(0xffff0000));
    ValueListenable<DropletSceneFrame?>? frames;
    Future<void> waitFor(bool Function() ready) async {
      for (var i = 0; i < 80 && !ready(); i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      expect(ready(), isTrue);
    }

    try {
      await tester.runAsync(
        () => DropletSurface.precache(_material, explicitSource: true),
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 240,
              height: 160,
              child: DropletScene(
                controller: controller,
                pixelRatio: 1,
                background: CustomPaint(painter: _Marker(color)),
                child: Builder(
                  builder: (context) {
                    frames = DropletSceneFrame.maybeOf(context);
                    return const Stack(
                      children: [
                        Positioned(
                          left: 32,
                          top: 24,
                          width: 128,
                          height: 96,
                          child: DropletSurface(
                            renderer: .explicit,
                            quality: .reference,
                            material: _material,
                            child: SizedBox.expand(),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
      bool ready() {
        final frame = frames?.value;
        if (frame == null) return false;
        if (!DropletRenderDiagnostics.enabled) return true;
        final witness = frame.diagnosticSourceWitness!;
        return witness['captureGeneration'] != null &&
            witness['lastDrawCaptureGeneration'] ==
                witness['captureGeneration'];
      }

      await waitFor(ready);
      final first = frames!.value!;
      expect(await _actualMarker(tester, first), [255, 0, 0, 255]);
      if (!DropletRenderDiagnostics.enabled) {
        expect(first.diagnosticSourceWitness, isNull);
        expect(DropletRenderDiagnostics.snapshot(), {'enabled': false});
        return;
      }
      final initial = first.diagnosticSourceWitness!;
      final generation = initial['captureGeneration']! as int;
      final epoch = initial['capturedBoundaryPaintEpoch']! as int;
      expect(initial['lastDrawCapturedBoundaryPaintEpoch'], epoch);
      expect(initial['lastDrawSourceRegionPixels'], [32.0, 24.0, 128.0, 96.0]);
      expect(initial['sourceAgeFrames'], isNull);
      final initialPlan = initial['capturePlan']! as Map;
      expect(initialPlan['kind'], 'full-source');
      expect(initialPlan['plannedPixelSize'], [240.0, 160.0]);
      expect(initialPlan['estimatedRgbaBytes'], 240 * 160 * 4);
      expect(initialPlan['regionalCaptureEnabled'], isFalse);
      expect(initial['capturePlanReused'], isFalse);
      expect(initial['publishedWithNewerDeclaredRevision'], isFalse);
      final contentRevision =
          initial['declaredContentRevisionAtCapture']! as int;

      // Real source paint changes without a new capture request. A geometry
      // invalidation explicitly draws the still-retained old source.
      DropletRenderDiagnostics.reset();
      final captures = controller.captureCount;
      color.value = const Color(0xff0000ff);
      await tester.pump();
      controller.invalidateGeometry();
      await tester.pump();
      final stale = first.diagnosticSourceWitness!;
      expect(controller.captureCount, captures);
      expect(stale['lastDrawCaptureGeneration'], generation);
      expect(stale['lastDrawCapturedBoundaryPaintEpoch'], epoch);
      expect(stale['lastDrawObservedBoundaryPaintEpoch'], greaterThan(epoch));
      expect(_counts()['sceneDrawCaptureEpochBehind'], greaterThan(0));
      expect(await _actualMarker(tester, first), [255, 0, 0, 255]);

      controller.invalidate();
      await waitFor(() => controller.captureCount > captures && ready());
      final next = frames!.value!;
      final updated = next.diagnosticSourceWitness!;
      expect(updated['captureGeneration'], greaterThan(generation));
      expect(updated['capturedBoundaryPaintEpoch'], greaterThan(epoch));
      expect(updated['capturePlanReused'], isTrue);
      expect(updated['capturePlan'], initialPlan);
      expect(updated['declaredContentRevisionAtCapture'], contentRevision + 1);
      expect(
        updated['declaredContentRevisionAtPublication'],
        contentRevision + 1,
      );
      expect(updated['publishedWithNewerDeclaredRevision'], isFalse);
      expect(
        updated['lastDrawCaptureGeneration'],
        updated['captureGeneration'],
      );
      expect(await _actualMarker(tester, next), [0, 0, 255, 255]);
      final counts = _counts();
      expect(
        (counts['sceneDrawCaptureEpochEqual']! as int) +
            (counts['sceneDrawCaptureEpochBehind']! as int) +
            (counts['sceneDrawCaptureEpochUnknown']! as int),
        counts['sceneOpticalDraw'],
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      color.dispose();
      DropletRenderDiagnostics.reset();
    }
  });

  testWidgets('owner-tagged scene binds real source and refracts its pixels', (
    tester,
  ) async {
    final controller = DropletSceneController();
    final stageKey = GlobalKey();
    final probeKey = GlobalKey();
    const firstBackground = CustomPaint(
      painter: _TaggedPattern(Color(0xffff0000)),
    );
    const nextBackground = CustomPaint(
      painter: _TaggedPattern(Color(0xff0000ff)),
    );
    late advanced.DropletBackdropResult result;
    Widget host(int generation, DropletMaterial material) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: stageKey,
          child: SizedBox(
            width: 240,
            height: 160,
            child: DropletScene(
              sourceId: 'tagged-pattern',
              contentGeneration: generation,
              controller: controller,
              pixelRatio: 1,
              background: generation == 1 ? firstBackground : nextBackground,
              child: Builder(
                key: probeKey,
                builder: (context) => Stack(
                  children: [
                    Positioned.fromRect(
                      rect: _taggedBounds,
                      child: advanced.DropletBackdrop(
                        source: const advanced.DropletBackdropSource.scene(
                          id: 'tagged-pattern',
                        ),
                        request: advanced.DropletBackdropRequest(
                          sourceId: 'tagged-pattern',
                          outputBounds: _taggedBounds,
                          contentGeneration: generation,
                          quality: DropletQuality.reference,
                        ),
                        material: material,
                        builder: (context, observed, child) {
                          result = observed;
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
        ),
      ),
    );
    DropletSceneFrame frame() =>
        DropletSceneFrame.maybeOf(probeKey.currentContext!)!.value!;
    Future<void> waitFor(bool Function() ready) async {
      for (var i = 0; i < 100 && !ready(); i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      expect(ready(), isTrue);
      await tester.pumpAndSettle();
    }

    void expectBinding(int generation) {
      expect(result.contentGeneration, generation);
      expect(
        result.actualFreshness,
        advanced.DropletBackdropActualFreshness.declaredCurrentGeneration,
      );
      expect(result.sceneCaptureGeneration, frame().captureGeneration);
      expect(result.sceneCaptureRequestedAt, frame().captureRequestedAt);
      expect(result.scenePublishedAt, frame().publishedAt);
      expect(result.pixelRegion, _taggedBounds);
      final surface = tester.widget<DropletSurface>(
        find.byType(DropletSurface),
      );
      expect(surface.renderer, DropletRenderMode.explicit);
      expect(surface.source!.image, same(frame().image));
      expect(surface.source!.region, _taggedBounds);
    }

    try {
      await tester.runAsync(
        () => DropletSurface.precache(_taggedMaterial, explicitSource: true),
      );
      DropletRenderDiagnostics.reset();
      await tester.pumpWidget(host(1, _taggedMaterial));
      await waitFor(() => result.isAvailable);
      expectBinding(1);
      final first = frame();
      expect(await _actualMarker(tester, first), [255, 0, 0, 255]);
      final captures = controller.captureCount;
      final optical = await _stagePixels(tester, stageKey);
      if (DropletRenderDiagnostics.enabled) {
        expect(_counts()['explicitPaint'], greaterThan(0));
        expect(_counts()['explicitBind'], greaterThan(0));
      }
      // Change only the bend multiplier; this is a real native raster
      // counterfactual, with identical source, geometry, tint and light.
      await tester.pumpWidget(
        host(
          1,
          _taggedMaterial.copyWith(
            optics: _taggedMaterial.optics.copyWith(refraction: 0),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expectBinding(1);
      expect(frame(), same(first));
      expect(controller.captureCount, captures);
      final flat = await _stagePixels(tester, stageKey);
      final inner = RRect.fromRectAndRadius(
        _taggedBounds.deflate(3),
        const Radius.circular(45),
      );
      var changed = 0;
      for (var y = 0; y < 160; y++) {
        for (var x = 0; x < 240; x++) {
          if (!inner.contains(Offset(x + .5, y + .5))) continue;
          final i = (y * 240 + x) * 4;
          if ([0, 1, 2].any((c) => (optical[i + c] - flat[i + c]).abs() > 6)) {
            changed++;
          }
        }
      }
      debugPrint('TAGGED_SCENE_REFRACTION interior changed pixels=$changed');
      expect(changed, greaterThan(100));

      await tester.pumpWidget(host(2, _taggedMaterial));
      await waitFor(() => result.isAvailable && result.contentGeneration == 2);
      expectBinding(2);
      expect(frame().captureGeneration, greaterThan(first.captureGeneration!));
      expect(await _actualMarker(tester, frame()), [0, 0, 255, 255]);
      final refreshed = controller.captureCount;
      controller.invalidateGeometry();
      await tester.pump();
      expectBinding(2);
      expect(controller.captureCount, refreshed);

      controller.invalidate();
      await tester.pump();
      expect(
        result.availability,
        advanced.DropletBackdropAvailability.freshnessUnavailable,
      );
      expect(find.byType(DropletSurface), findsNothing);
      await waitFor(() => controller.captureCount > refreshed);
      expect(result.isAvailable, isFalse);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      DropletRenderDiagnostics.reset();
    }
  });
}
