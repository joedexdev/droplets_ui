import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/advanced.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart' show LiquidSurface;
import 'package:material_ui/material_ui.dart';

const _coverage = Rect.fromLTWH(10, 20, 100, 50);
const _output = Rect.fromLTWH(20, 25, 40, 20);
const _input = Rect.fromLTWH(15, 22, 50, 30);
const _region = Rect.fromLTWH(20, 10, 100, 50);

Future<ui.Image> _image(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(const Color(0xFF315579), BlendMode.src);
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(160, 80);
      } finally {
        picture.dispose();
      }
    }))!;

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets(
    'local image binding maps coverage and owns only a surface clone',
    (tester) async {
      final image = await _image(tester);
      final focus = FocusNode();
      var taps = 0;
      late LiquidBackdropResult observed;
      final descriptor = LiquidBackdropSource.local(
        id: 'local',
        image: LiquidImageSource(image, rect: _region),
        coverage: _coverage,
        contentGeneration: 7,
      );
      Widget tree(LiquidBackdropRequest request) => _host(
        LiquidBackdrop(
          source: descriptor,
          request: request,
          material: LiquidMaterial.clear,
          builder: (context, result, child) {
            observed = result;
            return child;
          },
          child: TextButton(
            focusNode: focus,
            style: const ButtonStyle(
              padding: WidgetStatePropertyAll(EdgeInsets.zero),
              minimumSize: WidgetStatePropertyAll(Size.zero),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => taps++,
            child: const Text('Tap'),
          ),
        ),
      );
      LiquidBackdropRequest request({
        int generation = 7,
        Rect input = _input,
        Object id = 'local',
        int? viewId,
        List<Object> ancestry = const [],
      }) => LiquidBackdropRequest(
        sourceId: id,
        outputBounds: _output,
        inputBounds: input,
        contentGeneration: generation,
        quality: LiquidQuality.reference,
        viewId: viewId,
        compositionAncestry: ancestry,
      );
      try {
        await tester.pumpWidget(tree(request()));
        expect(observed.isAvailable, isTrue);
        expect(observed.kind, LiquidBackdropKind.local);
        expect(observed.coverage, _coverage);
        expect(observed.pixelRegion, const Rect.fromLTWH(30, 15, 40, 20));
        expect(observed.contentGeneration, 7);
        expect(
          observed.actualFreshness,
          LiquidBackdropActualFreshness.declaredCurrentGeneration,
        );
        expect(observed.ownership, LiquidBackdropOwnership.callerImage);
        expect(observed.imageColorSpace, image.colorSpace);
        expect(observed.selectedQuality, LiquidQuality.reference);
        final surface = tester.widget<LiquidSurface>(
          find.byType(LiquidSurface),
        );
        expect(surface.renderer, LiquidRenderMode.explicit);
        expect(surface.source!.image, same(image));
        expect(surface.source!.region, observed.pixelRegion);
        final element = tester.element(find.byType(TextButton));
        focus.requestFocus();
        await tester.pump();
        for (final item in [
          (
            request(generation: 8),
            LiquidBackdropAvailability.freshnessUnavailable,
          ),
          (
            request(input: const Rect.fromLTWH(0, 0, 100, 100)),
            LiquidBackdropAvailability.insufficientCoverage,
          ),
          (request(id: 'different'), LiquidBackdropAvailability.sourceMismatch),
          (
            request(viewId: observed.viewId + 1),
            LiquidBackdropAvailability.viewMismatch,
          ),
          (
            request(ancestry: ['parent']),
            LiquidBackdropAvailability.unsupportedAncestry,
          ),
        ]) {
          await tester.pumpWidget(tree(item.$1));
          expect(observed.availability, item.$2);
          expect(find.byType(LiquidSurface), findsNothing);
          expect(tester.element(find.byType(TextButton)), same(element));
          expect(focus.hasFocus, isTrue);
        }
        await tester.tap(find.byType(TextButton));
        expect(taps, 1);
        await tester.pumpWidget(tree(request()));
        expect(observed.isAvailable, isTrue);
        expect(tester.element(find.byType(TextButton)), same(element));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        final clone = image.clone();
        clone.dispose();
        image.dispose();
        focus.dispose();
      }
    },
  );

  testWidgets(
    'retained source rejects older, future and unspecified strict generations',
    (tester) async {
      final image = await _image(tester);
      final capturedAt = DateTime.utc(2026, 12, 9);
      late LiquidBackdropResult observed;
      Widget tree(int? wanted, LiquidBackdropFreshness policy) => _host(
        LiquidBackdrop(
          source: LiquidBackdropSource.retained(
            id: 1,
            image: LiquidImageSource(image),
            coverage: _coverage,
            contentGeneration: 7,
            capturedAt: capturedAt,
          ),
          request: LiquidBackdropRequest(
            sourceId: 1,
            outputBounds: _output,
            contentGeneration: wanted,
            freshness: policy,
          ),
          builder: (context, result, child) {
            observed = result;
            return child;
          },
          child: const SizedBox.expand(),
        ),
      );
      try {
        await tester.pumpWidget(
          tree(8, LiquidBackdropFreshness.allowPreviousGeneration),
        );
        expect(
          observed.actualFreshness,
          LiquidBackdropActualFreshness.declaredPreviousGeneration,
        );
        expect(observed.contentGeneration, 7);
        expect(observed.capturedAt, capturedAt);
        for (final item in [
          (9, LiquidBackdropFreshness.allowPreviousGeneration),
          (6, LiquidBackdropFreshness.allowPreviousGeneration),
          (8, LiquidBackdropFreshness.current),
          (null, LiquidBackdropFreshness.current),
        ]) {
          await tester.pumpWidget(tree(item.$1, item.$2));
          expect(
            observed.availability,
            LiquidBackdropAvailability.freshnessUnavailable,
          );
          expect(find.byType(LiquidSurface), findsNothing);
        }
        await tester.pumpWidget(
          tree(null, LiquidBackdropFreshness.allowUnverifiedRetained),
        );
        expect(
          observed.actualFreshness,
          LiquidBackdropActualFreshness.unverifiedRetained,
        );
        expect(find.byType(LiquidSurface), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        image.dispose();
      }
    },
  );

  testWidgets(
    'compositor descriptor never produces an image or numbered frame',
    (tester) async {
      late LiquidBackdropResult observed;
      Widget tree({Rect? input, int? generation}) => _host(
        LiquidBackdrop(
          source: const LiquidBackdropSource.compositor(id: 'live'),
          request: LiquidBackdropRequest(
            sourceId: 'live',
            outputBounds: const Rect.fromLTWH(0, 0, 40, 20),
            inputBounds: input,
            contentGeneration: generation,
          ),
          builder: (context, result, child) {
            observed = result;
            return child;
          },
          child: const SizedBox.expand(),
        ),
      );
      await tester.pumpWidget(tree());
      expect(observed.supportsCompositor, LiquidCapabilities.supportsBackdrop);
      expect(observed.pixelRegion, isNull);
      expect(observed.coverage, isNull);
      expect(observed.contentGeneration, isNull);
      expect(observed.imageColorSpace, isNull);
      if (LiquidCapabilities.supportsBackdrop) {
        expect(
          observed.actualFreshness,
          LiquidBackdropActualFreshness.compositorAtPaint,
        );
        expect(observed.ownership, LiquidBackdropOwnership.implicitCompositor);
        final surface = tester.widget<LiquidSurface>(
          find.byType(LiquidSurface),
        );
        expect(surface.renderer, LiquidRenderMode.backdrop);
        expect(surface.source, isNull);
        await tester.pumpWidget(tree(input: const Rect.fromLTWH(0, 0, 50, 30)));
        expect(
          observed.availability,
          LiquidBackdropAvailability.unverifiedCompositorCoverage,
        );
        await tester.pumpWidget(tree(generation: 1));
        expect(
          observed.availability,
          LiquidBackdropAvailability.freshnessUnavailable,
        );
      } else {
        expect(
          observed.availability,
          LiquidBackdropAvailability.unsupportedCompositor,
        );
      }
      expect(find.byType(LiquidSurface), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('nearest retained scene must opt into unknown freshness', (
    tester,
  ) async {
    final controller = LiquidSceneController();
    late LiquidBackdropResult observed;
    Widget backdrop(LiquidBackdropFreshness policy) => LiquidBackdrop(
      source: const LiquidBackdropSource.scene(id: 'scene'),
      request: LiquidBackdropRequest(
        sourceId: 'scene',
        outputBounds: const Rect.fromLTWH(0, 0, 40, 20),
        freshness: policy,
      ),
      builder: (context, result, child) {
        observed = result;
        return child;
      },
      child: const SizedBox.expand(),
    );
    Widget tree(LiquidBackdropFreshness policy) => _host(
      SizedBox(
        width: 100,
        height: 50,
        child: LiquidScene(
          controller: controller,
          pixelRatio: 1,
          background: const ColoredBox(color: Color(0xFF315579)),
          child: Align(alignment: Alignment.topLeft, child: backdrop(policy)),
        ),
      ),
    );
    try {
      await tester.pumpWidget(_host(backdrop(LiquidBackdropFreshness.current)));
      expect(
        observed.availability,
        LiquidBackdropAvailability.freshnessUnavailable,
      );
      await tester.pumpWidget(
        _host(backdrop(LiquidBackdropFreshness.allowUnverifiedRetained)),
      );
      expect(
        observed.availability,
        LiquidBackdropAvailability.unavailableScene,
      );
      await tester.pumpWidget(
        tree(LiquidBackdropFreshness.allowUnverifiedRetained),
      );
      // Actual LiquidScene calls toImage asynchronously; poll with real
      // event-loop turns and normal widget pumps, bounded for test failure.
      for (var i = 0; i < 50 && !observed.isAvailable; i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pump();
      }
      expect(controller.captureCount, greaterThan(0));
      expect(observed.isAvailable, isTrue);
      expect(observed.ownership, LiquidBackdropOwnership.sceneImage);
      expect(
        observed.actualFreshness,
        LiquidBackdropActualFreshness.unverifiedRetained,
      );
      expect(observed.contentGeneration, isNull);
      expect(observed.coverage, const Rect.fromLTWH(0, 0, 100, 50));
      expect(observed.pixelRegion, const Rect.fromLTWH(0, 0, 40, 20));
      final surface = tester.widget<LiquidSurface>(find.byType(LiquidSurface));
      expect(surface.renderer, LiquidRenderMode.explicit);
      expect(surface.source!.isValid, isTrue);
      await tester.pumpWidget(tree(LiquidBackdropFreshness.current));
      expect(
        observed.availability,
        LiquidBackdropAvailability.freshnessUnavailable,
      );
      expect(find.byType(LiquidSurface), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
}
