import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/advanced.dart';
import 'package:material_ui/material_ui.dart';

const _current = DropletBackdropFreshness.current;
const _previous = DropletBackdropFreshness.allowPreviousGeneration;
const _unverified = DropletBackdropFreshness.allowUnverifiedRetained;
const _unavailable = DropletBackdropAvailability.freshnessUnavailable;
const _declaredCurrent =
    DropletBackdropActualFreshness.declaredCurrentGeneration;
const _declaredPrevious =
    DropletBackdropActualFreshness.declaredPreviousGeneration;

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 50 && !ready(); i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
  }
  expect(ready(), isTrue, reason: 'Expected an actual scene publication');
}

void main() {
  testWidgets('tagged scene enforces identity, revision and previous policy', (
    tester,
  ) async {
    final controller = DropletSceneController();
    final results = <String, DropletBackdropResult>{};
    Widget tree({
      required int generation,
      required int wanted,
      Object sourceId = 'wallpaper',
      Object requestId = 'wallpaper',
      double width = 100,
    }) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            height: 80,
            child: DropletScene(
              sourceId: sourceId,
              contentGeneration: generation,
              controller: controller,
              pixelRatio: 1,
              background: const ColoredBox(color: Color(0xFF315579)),
              child: Column(
                children: [
                  for (final (label, policy, requested) in [
                    ('current', _current, wanted),
                    ('previous', _previous, wanted),
                    ('old', _current, wanted - 1),
                    ('unverified', _unverified, null),
                  ])
                    DropletBackdrop(
                      source: DropletBackdropSource.scene(id: requestId),
                      request: DropletBackdropRequest(
                        sourceId: requestId,
                        outputBounds: const Rect.fromLTWH(0, 0, 40, 20),
                        freshness: policy,
                        contentGeneration: requested,
                      ),
                      builder: (context, result, child) {
                        results[label] = result;
                        return child;
                      },
                      child: const SizedBox.expand(),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    DropletBackdropResult current() => results['current']!;
    DropletBackdropResult previous() => results['previous']!;
    try {
      await tester.pumpWidget(tree(generation: 7, wanted: 7));
      await _until(tester, () => current().isAvailable);
      final first = current();
      expect(first.actualFreshness, _declaredCurrent);
      expect(first.contentGeneration, 7);
      expect(first.sceneCaptureGeneration, isNotNull);
      expect(first.sceneCaptureRequestedAt?.isUtc, isTrue);
      expect(first.scenePublishedAt?.isUtc, isTrue);
      expect(
        first.scenePublishedAt!.isBefore(first.sceneCaptureRequestedAt!),
        isFalse,
      );
      expect(results['old']!.availability, _unavailable);
      expect(
        results['unverified']!.actualFreshness,
        DropletBackdropActualFreshness.unverifiedRetained,
      );
      final count = controller.captureCount;
      controller.invalidateGeometry();
      await tester.pump();
      expect(controller.captureCount, count);
      expect(current().sceneCaptureGeneration, first.sceneCaptureGeneration);
      expect(current().sceneCaptureRequestedAt, first.sceneCaptureRequestedAt);

      // On the update frame the actual retained image is generation 7.
      await tester.pumpWidget(tree(generation: 8, wanted: 8));
      expect(current().availability, _unavailable);
      expect(previous().actualFreshness, _declaredPrevious);
      expect(previous().contentGeneration, 7);
      expect(previous().sceneCaptureGeneration, first.sceneCaptureGeneration);
      // A request for the old generation cannot claim it is current.
      expect(results['old']!.availability, _unavailable);
      await _until(tester, () => current().isAvailable);
      expect(current().actualFreshness, _declaredCurrent);
      expect(current().contentGeneration, 8);
      expect(
        current().sceneCaptureGeneration,
        greaterThan(first.sceneCaptureGeneration!),
      );

      await tester.pumpWidget(tree(generation: 10, wanted: 10));
      expect(current().availability, _unavailable);
      expect(previous().availability, _unavailable);
      await _until(tester, () => current().isAvailable);

      // No owner revision accompanied this invalidation. Numbered requests
      // must stay rejected even after a new image has actually arrived.
      final beforeUnknown = controller.captureCount;
      controller.invalidate();
      await tester.pump();
      expect(current().availability, _unavailable);
      expect(previous().availability, _unavailable);
      await _until(
        tester,
        () =>
            controller.captureCount > beforeUnknown &&
            results['unverified']!.contentGeneration == null,
      );
      expect(current().availability, _unavailable);
      await tester.pumpWidget(tree(generation: 10, wanted: 10));
      expect(current().availability, _unavailable);

      // Even if a caller requests a lower generation, reusing the same
      // identity cannot make that declaration valid.
      await tester.pumpWidget(tree(generation: 9, wanted: 9));
      expect(current().availability, _unavailable);
      await tester.pumpWidget(tree(generation: 11, wanted: 11));
      await _until(tester, () => current().isAvailable);
      expect(current().contentGeneration, 11);

      await tester.pumpWidget(
        tree(generation: 11, wanted: 11, requestId: 'other'),
      );
      expect(
        current().availability,
        DropletBackdropAvailability.sourceMismatch,
      );
      await tester.pumpWidget(
        tree(generation: 1, wanted: 1, sourceId: 'other', requestId: 'other'),
      );
      expect(previous().isAvailable, isFalse);
      await _until(tester, () => current().isAvailable);
      expect(current().contentGeneration, 1);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });

  testWidgets('invalidated tagged capture cannot publish obsolete content', (
    tester,
  ) async {
    final controller = DropletSceneController();
    late DropletBackdropResult observed;
    final history = <DropletBackdropResult>[];
    var revoked = false;
    Widget tree(int generation, double width) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            height: 60,
            child: DropletScene(
              sourceId: 'scope',
              contentGeneration: generation,
              controller: controller,
              pixelRatio: 1,
              background: switch (generation) {
                1 => const ColoredBox(color: Color(0xFF123456)),
                2 => const ColoredBox(color: Color(0xFF654321)),
                3 => const ColoredBox(color: Color(0xFF00FF00)),
                _ => const ColoredBox(color: Color(0xFFFF0000)),
              },
              child: Align(
                alignment: Alignment.topLeft,
                child: DropletBackdrop(
                  source: const DropletBackdropSource.scene(id: 'scope'),
                  request: DropletBackdropRequest(
                    sourceId: 'scope',
                    outputBounds: const Rect.fromLTWH(0, 0, 40, 20),
                    contentGeneration: generation,
                  ),
                  builder: (context, result, child) {
                    observed = result;
                    history.add(result);
                    if (generation == 2 && !revoked) {
                      // The scene's ancestor has already queued its capture
                      // callback. This callback runs after toImage is requested
                      // and before the asynchronous continuation can publish.
                      revoked = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        controller.invalidate();
                      });
                    }
                    return child;
                  },
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    try {
      await tester.pumpWidget(tree(1, 100));
      await _until(tester, () => observed.isAvailable);
      final firstCount = controller.captureCount;
      // This starts the actual async capture in the post-frame callback.
      await tester.pumpWidget(tree(2, 100));
      expect(observed.isAvailable, isFalse);
      expect(revoked, isTrue);
      await tester.pump();
      expect(observed.availability, _unavailable);
      await _until(tester, () => controller.captureCount > firstCount);
      expect(controller.captureCount, firstCount + 1);
      expect(observed.availability, _unavailable);
      expect(
        history.where((r) => r.isAvailable && r.contentGeneration == 2),
        isEmpty,
      );

      // Changing layout during acquisition cannot reuse the old mapping.
      await tester.pumpWidget(tree(3, 100));
      await tester.pumpWidget(tree(4, 120));
      expect(observed.isAvailable, isFalse);
      await _until(tester, () => observed.isAvailable);
      expect(observed.contentGeneration, 4);
      expect(observed.coverage, const Rect.fromLTWH(0, 0, 120, 60));
      expect(controller.capturePixelSize, const Size(120, 60));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
}
