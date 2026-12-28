import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/advanced.dart';
import 'package:material_ui/material_ui.dart';

const _sourceId = 'consumer-background';
const _coverage = Rect.fromLTWH(0, 0, 160, 96);
const _output = Rect.fromLTWH(0, 0, 80, 48);

void main() {
  testWidgets(
    'public tagged scene exposes real capture and owner freshness results',
    (tester) async {
      final scene = DropletSceneController();
      final focus = FocusNode();
      var taps = 0;
      late DropletBackdropResult observed;

      Widget tree({
        int? sceneGeneration = 7,
        int? wanted = 7,
        DropletBackdropFreshness policy = DropletBackdropFreshness.current,
        Object requestedId = _sourceId,
      }) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(highContrast: true),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: SizedBox.fromSize(
              size: _coverage.size,
              child: DropletScene(
                controller: scene,
                pixelRatio: 1,
                sourceId: sceneGeneration == null ? null : _sourceId,
                contentGeneration: sceneGeneration,
                background: const ColoredBox(color: Color(0xFF315579)),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: DropletBackdrop(
                    source: DropletBackdropSource.scene(id: requestedId),
                    request: DropletBackdropRequest(
                      sourceId: requestedId,
                      outputBounds: _output,
                      contentGeneration: wanted,
                      freshness: policy,
                      quality: DropletQuality.reference,
                    ),
                    builder: (context, result, child) {
                      observed = result;
                      return child;
                    },
                    child: TextButton(
                      focusNode: focus,
                      onPressed: () => taps++,
                      child: const Text('Activate'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // The actual scene publishes asynchronously after its background
      // paints. Wait on the public result, never a fabricated image or
      // presumed timing/renderer result.
      Future<void> waitFor(bool Function() ready) async {
        for (var i = 0; i < 80 && !ready(); i++) {
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 20));
          });
          await tester.pump();
        }
        expect(
          ready(),
          isTrue,
          reason: 'actual retained capture not published',
        );
      }

      void expectCapture(
        DropletBackdropActualFreshness freshness,
        int? contentGeneration,
      ) {
        expect(observed.isAvailable, isTrue);
        expect(observed.availability, DropletBackdropAvailability.available);
        expect(observed.kind, DropletBackdropKind.scene);
        expect(observed.sourceId, _sourceId);
        expect(observed.ownership, DropletBackdropOwnership.sceneImage);
        expect(observed.actualFreshness, freshness);
        expect(observed.contentGeneration, contentGeneration);
        expect(observed.coverage, _coverage);
        expect(observed.pixelRegion, _output);
        expect(observed.requestedQuality, DropletQuality.reference);
        expect(observed.selectedQuality, DropletQuality.reference);
        expect(observed.imageColorSpace, isNotNull);
        expect(observed.sceneCaptureGeneration, greaterThan(0));
        expect(observed.sceneCaptureRequestedAt, isNotNull);
        expect(observed.scenePublishedAt, isNotNull);
        expect(observed.sceneCaptureRequestedAt!.isUtc, isTrue);
        expect(observed.scenePublishedAt!.isUtc, isTrue);
        expect(
          observed.scenePublishedAt!.isBefore(
            observed.sceneCaptureRequestedAt!,
          ),
          isFalse,
        );
        expect(scene.capturePixelSize, _coverage.size);
        expect(scene.captureCount, greaterThan(0));
      }

      void expectUnavailable(DropletBackdropAvailability reason) {
        expect(observed.availability, reason);
        expect(observed.isAvailable, isFalse);
        expect(observed.actualFreshness, isNull);
        expect(observed.selectedQuality, isNull);
        expect(observed.pixelRegion, isNull);
      }

      try {
        await tester.pumpWidget(tree());
        await waitFor(() => observed.isAvailable);
        expectCapture(
          DropletBackdropActualFreshness.declaredCurrentGeneration,
          7,
        );
        final firstCapture = observed.sceneCaptureGeneration!;
        final captureCount = scene.captureCount;
        final native = find.byType(TextButton);
        final element = tester.element(native);
        focus.requestFocus();
        await tester.pump();
        expect(focus.hasFocus, isTrue);

        // An opt-in unverified request is never upgraded to current merely
        // because the retained image happens to carry an owner generation.
        await tester.pumpWidget(
          tree(
            wanted: null,
            policy: DropletBackdropFreshness.allowUnverifiedRetained,
          ),
        );
        expectCapture(DropletBackdropActualFreshness.unverifiedRetained, 7);
        expect(observed.sceneCaptureGeneration, firstCapture);
        expect(scene.captureCount, captureCount);

        await tester.pumpWidget(tree(wanted: 6));
        expectUnavailable(DropletBackdropAvailability.freshnessUnavailable);
        await tester.pumpWidget(tree(requestedId: 'other-background'));
        expectUnavailable(DropletBackdropAvailability.sourceMismatch);
        expect(tester.element(native), same(element));
        expect(focus.hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(taps, 1);

        await tester.pumpWidget(tree());
        expectCapture(
          DropletBackdropActualFreshness.declaredCurrentGeneration,
          7,
        );
        // A controller-only invalidation revokes numbered freshness.
        scene.invalidate();
        await tester.pump();
        expectUnavailable(DropletBackdropAvailability.freshnessUnavailable);
        expect(tester.element(native), same(element));
        expect(focus.hasFocus, isTrue);
        await tester.tap(native);
        expect(taps, 2);

        await tester.pumpWidget(
          tree(
            wanted: null,
            policy: DropletBackdropFreshness.allowUnverifiedRetained,
          ),
        );
        await waitFor(
          () =>
              observed.isAvailable &&
              (observed.sceneCaptureGeneration ?? 0) > firstCapture &&
              observed.contentGeneration == null,
        );
        expectCapture(DropletBackdropActualFreshness.unverifiedRetained, null);
        final revokedCapture = observed.sceneCaptureGeneration!;

        // Only a distinct owner declaration restores numbered freshness.
        await tester.pumpWidget(tree(sceneGeneration: 8, wanted: 8));
        await waitFor(
          () => observed.isAvailable && observed.contentGeneration == 8,
        );
        expectCapture(
          DropletBackdropActualFreshness.declaredCurrentGeneration,
          8,
        );
        expect(observed.sceneCaptureGeneration, greaterThan(revokedCapture));
        expect(tester.element(native), same(element));
        expect(focus.hasFocus, isTrue);

        // An untagged actual scene also requires explicit unverified policy.
        await tester.pumpWidget(tree(sceneGeneration: null));
        expectUnavailable(DropletBackdropAvailability.freshnessUnavailable);
        await tester.pumpWidget(
          tree(
            sceneGeneration: null,
            wanted: null,
            policy: DropletBackdropFreshness.allowUnverifiedRetained,
          ),
        );
        await waitFor(() => observed.isAvailable);
        expectCapture(DropletBackdropActualFreshness.unverifiedRetained, null);
        expect(tester.element(native), same(element));
        await tester.tap(native);
        expect(taps, 3);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
        scene.dispose();
      }
    },
  );
}
