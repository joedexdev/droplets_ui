import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/advanced.dart';
import 'package:droplets_ui/droplets_ui.dart' show DropletSurface;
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
      late DropletBackdropResult observed;
      final descriptor = DropletBackdropSource.local(
        id: 'local',
        image: DropletImageSource(image, rect: _region),
        coverage: _coverage,
        contentGeneration: 7,
      );
      Widget tree(DropletBackdropRequest request) => _host(
        DropletBackdrop(
          source: descriptor,
          request: request,
          material: DropletMaterial.clear,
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
      DropletBackdropRequest request({
        int generation = 7,
        Rect input = _input,
        Object id = 'local',
        int? viewId,
        List<Object> ancestry = const [],
      }) => DropletBackdropRequest(
        sourceId: id,
        outputBounds: _output,
        inputBounds: input,
        contentGeneration: generation,
        quality: DropletQuality.reference,
        viewId: viewId,
        compositionAncestry: ancestry,
      );
      try {
        await tester.pumpWidget(tree(request()));
        expect(observed.isAvailable, isTrue);
        expect(observed.kind, DropletBackdropKind.local);
        expect(observed.coverage, _coverage);
        expect(observed.pixelRegion, const Rect.fromLTWH(30, 15, 40, 20));
        expect(observed.contentGeneration, 7);
        expect(
          observed.actualFreshness,
          DropletBackdropActualFreshness.declaredCurrentGeneration,
        );
        expect(observed.ownership, DropletBackdropOwnership.callerImage);
        expect(observed.imageColorSpace, image.colorSpace);
        expect(observed.selectedQuality, DropletQuality.reference);
        final surface = tester.widget<DropletSurface>(
          find.byType(DropletSurface),
        );
        expect(surface.renderer, DropletRenderMode.explicit);
        expect(surface.source!.image, same(image));
        expect(surface.source!.region, observed.pixelRegion);
        final element = tester.element(find.byType(TextButton));
        focus.requestFocus();
        await tester.pump();
        for (final item in [
          (
            request(generation: 8),
            DropletBackdropAvailability.freshnessUnavailable,
          ),
          (
            request(input: const Rect.fromLTWH(0, 0, 100, 100)),
            DropletBackdropAvailability.insufficientCoverage,
          ),
          (
            request(id: 'different'),
            DropletBackdropAvailability.sourceMismatch,
          ),
          (
            request(viewId: observed.viewId + 1),
            DropletBackdropAvailability.viewMismatch,
          ),
          (
            request(ancestry: ['parent']),
            DropletBackdropAvailability.unsupportedAncestry,
          ),
        ]) {
          await tester.pumpWidget(tree(item.$1));
          expect(observed.availability, item.$2);
          expect(find.byType(DropletSurface), findsNothing);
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
      late DropletBackdropResult observed;
      Widget tree(int? wanted, DropletBackdropFreshness policy) => _host(
        DropletBackdrop(
          source: DropletBackdropSource.retained(
            id: 1,
            image: DropletImageSource(image),
            coverage: _coverage,
            contentGeneration: 7,
            capturedAt: capturedAt,
          ),
          request: DropletBackdropRequest(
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
          tree(8, DropletBackdropFreshness.allowPreviousGeneration),
        );
        expect(
          observed.actualFreshness,
          DropletBackdropActualFreshness.declaredPreviousGeneration,
        );
        expect(observed.contentGeneration, 7);
        expect(observed.capturedAt, capturedAt);
        for (final item in [
          (9, DropletBackdropFreshness.allowPreviousGeneration),
          (6, DropletBackdropFreshness.allowPreviousGeneration),
          (8, DropletBackdropFreshness.current),
          (null, DropletBackdropFreshness.current),
        ]) {
          await tester.pumpWidget(tree(item.$1, item.$2));
          expect(
            observed.availability,
            DropletBackdropAvailability.freshnessUnavailable,
          );
          expect(find.byType(DropletSurface), findsNothing);
        }
        await tester.pumpWidget(
          tree(null, DropletBackdropFreshness.allowUnverifiedRetained),
        );
        expect(
          observed.actualFreshness,
          DropletBackdropActualFreshness.unverifiedRetained,
        );
        expect(find.byType(DropletSurface), findsOneWidget);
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
      late DropletBackdropResult observed;
      Widget tree({Rect? input, int? generation}) => _host(
        DropletBackdrop(
          source: const DropletBackdropSource.compositor(id: 'live'),
          request: DropletBackdropRequest(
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
      expect(observed.supportsCompositor, DropletCapabilities.supportsBackdrop);
      expect(observed.pixelRegion, isNull);
      expect(observed.coverage, isNull);
      expect(observed.contentGeneration, isNull);
      expect(observed.imageColorSpace, isNull);
      if (DropletCapabilities.supportsBackdrop) {
        expect(
          observed.actualFreshness,
          DropletBackdropActualFreshness.compositorAtPaint,
        );
        expect(observed.ownership, DropletBackdropOwnership.implicitCompositor);
        final surface = tester.widget<DropletSurface>(
          find.byType(DropletSurface),
        );
        expect(surface.renderer, DropletRenderMode.backdrop);
        expect(surface.source, isNull);
        await tester.pumpWidget(tree(input: const Rect.fromLTWH(0, 0, 50, 30)));
        expect(
          observed.availability,
          DropletBackdropAvailability.unverifiedCompositorCoverage,
        );
        await tester.pumpWidget(tree(generation: 1));
        expect(
          observed.availability,
          DropletBackdropAvailability.freshnessUnavailable,
        );
      } else {
        expect(
          observed.availability,
          DropletBackdropAvailability.unsupportedCompositor,
        );
      }
      expect(find.byType(DropletSurface), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('nearest retained scene must opt into unknown freshness', (
    tester,
  ) async {
    final controller = DropletSceneController();
    late DropletBackdropResult observed;
    Widget backdrop(DropletBackdropFreshness policy) => DropletBackdrop(
      source: const DropletBackdropSource.scene(id: 'scene'),
      request: DropletBackdropRequest(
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
    Widget tree(DropletBackdropFreshness policy) => _host(
      SizedBox(
        width: 100,
        height: 50,
        child: DropletScene(
          controller: controller,
          pixelRatio: 1,
          background: const ColoredBox(color: Color(0xFF315579)),
          child: Align(alignment: Alignment.topLeft, child: backdrop(policy)),
        ),
      ),
    );
    try {
      await tester.pumpWidget(
        _host(backdrop(DropletBackdropFreshness.current)),
      );
      expect(
        observed.availability,
        DropletBackdropAvailability.freshnessUnavailable,
      );
      await tester.pumpWidget(
        _host(backdrop(DropletBackdropFreshness.allowUnverifiedRetained)),
      );
      expect(
        observed.availability,
        DropletBackdropAvailability.unavailableScene,
      );
      await tester.pumpWidget(
        tree(DropletBackdropFreshness.allowUnverifiedRetained),
      );
      // Actual DropletScene calls toImage asynchronously; poll with real
      // event-loop turns and normal widget pumps, bounded for test failure.
      for (var i = 0; i < 50 && !observed.isAvailable; i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        });
        await tester.pump();
      }
      expect(controller.captureCount, greaterThan(0));
      expect(observed.isAvailable, isTrue);
      expect(observed.ownership, DropletBackdropOwnership.sceneImage);
      expect(
        observed.actualFreshness,
        DropletBackdropActualFreshness.unverifiedRetained,
      );
      expect(observed.contentGeneration, isNull);
      expect(observed.coverage, const Rect.fromLTWH(0, 0, 100, 50));
      expect(observed.pixelRegion, const Rect.fromLTWH(0, 0, 40, 20));
      final surface = tester.widget<DropletSurface>(
        find.byType(DropletSurface),
      );
      expect(surface.renderer, DropletRenderMode.explicit);
      expect(surface.source!.isValid, isTrue);
      await tester.pumpWidget(tree(DropletBackdropFreshness.current));
      expect(
        observed.availability,
        DropletBackdropAvailability.freshnessUnavailable,
      );
      expect(find.byType(DropletSurface), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
}
