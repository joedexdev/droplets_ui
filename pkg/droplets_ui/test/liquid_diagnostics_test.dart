import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/diagnostics.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_diagnostics.dart';

Map<String, Object?> _counts(Map<String, Object> snapshot) =>
    Map<String, Object?>.from(snapshot['counts'] as Map);

Map<String, Object?> _timer(
  Map<String, Object> snapshot,
  DropletDiagnosticTimer timer,
) => Map<String, Object?>.from(
  (snapshot['wallTimers'] as Map)[timer.name] as Map,
);

void main() {
  setUp(DropletDiagnostics.reset);
  tearDown(DropletDiagnostics.reset);

  test('compile-time disabled diagnostics do not record events', () {
    if (DropletDiagnostics.enabled) return;
    DropletDiagnostics.count(DropletDiagnosticCounter.liveResolve);
    final span = DropletDiagnostics.start();
    expect(span, isNull);
    DropletDiagnostics.finish(DropletDiagnosticTimer.liveResolveWall, span);
    DropletDiagnostics.reset();
    expect(DropletDiagnostics.snapshot(), {'enabled': false});
  });

  test(
    'enabled diagnostics keep fixed-size independent aggregate snapshots',
    () {
      if (!DropletDiagnostics.enabled) return;
      final initial = DropletDiagnostics.snapshot();
      expect(initial['enabled'], isTrue);
      expect(initial['clockTicksPerSecond'], greaterThan(0));
      expect(_counts(initial).length, DropletDiagnosticCounter.values.length);
      expect(
        (initial['wallTimers'] as Map).length,
        DropletDiagnosticTimer.values.length,
      );
      for (var i = 0; i < 10; i++) {
        DropletDiagnostics.count(DropletDiagnosticCounter.liveResolve);
        final span = DropletDiagnostics.start();
        DropletDiagnostics.finish(DropletDiagnosticTimer.liveResolveWall, span);
      }
      DropletDiagnostics.count(
        DropletDiagnosticCounter.capturePublishedPixels,
        320 * 224,
      );
      final snapshot = DropletDiagnostics.snapshot();
      expect(_counts(initial)['liveResolve'], 0);
      expect(_counts(snapshot)['liveResolve'], 10);
      expect(_counts(snapshot)['capturePublishedPixels'], 320 * 224);
      final timer = _timer(snapshot, DropletDiagnosticTimer.liveResolveWall);
      expect(timer['samples'], 10);
      expect(timer['totalTicks'], greaterThanOrEqualTo(0));
      expect(timer['maxTicks'], lessThanOrEqualTo(timer['totalTicks'] as int));
      expect(timer['crossWindowCompletions'], 0);
      DropletDiagnostics.reset();
      expect(_counts(snapshot)['liveResolve'], 10);
      final cleared = DropletDiagnostics.snapshot();
      expect(_counts(cleared).values, everyElement(0));
      expect(
        _timer(cleared, DropletDiagnosticTimer.liveResolveWall)['samples'],
        0,
      );
    },
  );

  test('asynchronous elapsed spans crossing reset are excluded explicitly', () {
    if (!DropletDiagnostics.enabled) return;
    final before = DropletDiagnostics.start();
    DropletDiagnostics.count(DropletDiagnosticCounter.captureStarted);
    DropletDiagnostics.reset();
    DropletDiagnostics.count(DropletDiagnosticCounter.capturePublished);
    DropletDiagnostics.finish(
      DropletDiagnosticTimer.captureToImageWall,
      before,
    );
    final current = DropletDiagnostics.start();
    DropletDiagnostics.finish(
      DropletDiagnosticTimer.captureToImageWall,
      current,
    );
    final snapshot = DropletDiagnostics.snapshot();
    expect(_counts(snapshot)['captureStarted'], 0);
    expect(_counts(snapshot)['capturePublished'], 1);
    final timer = _timer(snapshot, DropletDiagnosticTimer.captureToImageWall);
    expect(timer['crossWindowCompletions'], 1);
    expect(timer['samples'], 1);
  });

  test(
    'elapsed ticks agree with independent enclosing Stopwatch bounds',
    () async {
      expect(DropletRenderDiagnostics.enabled, DropletDiagnostics.enabled);
      if (!DropletRenderDiagnostics.enabled) {
        expect(DropletRenderDiagnostics.snapshot(), {'enabled': false});
        return;
      }
      DropletRenderDiagnostics.reset();
      final outer = Stopwatch()..start();
      final span = DropletDiagnostics.start();
      final inner = Stopwatch()..start();
      await Future<void>.delayed(const Duration(milliseconds: 12));
      inner.stop();
      DropletDiagnostics.finish(
        DropletDiagnosticTimer.captureLifecycleWall,
        span,
      );
      outer.stop();
      final snapshot = DropletRenderDiagnostics.snapshot();
      final timer = _timer(
        snapshot,
        DropletDiagnosticTimer.captureLifecycleWall,
      );
      final frequency = snapshot['clockTicksPerSecond'] as int;
      final ticks = timer['totalTicks'] as int;
      expect(frequency, outer.frequency);
      expect(timer['samples'], 1);
      expect(ticks, inInclusiveRange(inner.elapsedTicks, outer.elapsedTicks));
      expect(timer['maxTicks'], ticks);
    },
  );

  testWidgets('actual scene invalidation and ineligible capture are observed', (
    tester,
  ) async {
    final controller = DropletSceneController();
    try {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox.shrink(
              child: DropletScene(
                controller: controller,
                background: const SizedBox.shrink(),
                child: const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
      // Zero extent exercises real scheduling without invoking a GPU capture.
      await tester.pump();
      DropletDiagnostics.reset();
      controller.invalidate();
      controller.invalidate();
      controller.invalidateGeometry();
      await tester.pump();
      expect(controller.captureCount, 0);
      final snapshot = DropletDiagnostics.snapshot();
      if (DropletDiagnostics.enabled) {
        final counts = _counts(snapshot);
        expect(counts['captureInvalidation'], 2);
        expect(counts['captureCoalesced'], 1);
        expect(counts['captureScheduled'], 1);
        expect(counts['captureAttempt'], 1);
        expect(counts['captureIneligible'], 1);
        expect(counts['captureStarted'], 0);
        expect(counts['capturePublished'], 0);
        expect(counts['sceneGeometryInvalidation'], 1);
      } else {
        expect(snapshot, {'enabled': false});
      }
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
}
