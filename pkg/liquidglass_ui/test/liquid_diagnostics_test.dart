import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/diagnostics.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_diagnostics.dart';

Map<String, Object?> _counts(Map<String, Object> snapshot) =>
    Map<String, Object?>.from(snapshot['counts'] as Map);

Map<String, Object?> _timer(
  Map<String, Object> snapshot,
  LiquidDiagnosticTimer timer,
) => Map<String, Object?>.from(
  (snapshot['wallTimers'] as Map)[timer.name] as Map,
);

void main() {
  setUp(LiquidDiagnostics.reset);
  tearDown(LiquidDiagnostics.reset);

  test('compile-time disabled diagnostics do not record events', () {
    if (LiquidDiagnostics.enabled) return;
    LiquidDiagnostics.count(LiquidDiagnosticCounter.liveResolve);
    final span = LiquidDiagnostics.start();
    expect(span, isNull);
    LiquidDiagnostics.finish(LiquidDiagnosticTimer.liveResolveWall, span);
    LiquidDiagnostics.reset();
    expect(LiquidDiagnostics.snapshot(), {'enabled': false});
  });

  test(
    'enabled diagnostics keep fixed-size independent aggregate snapshots',
    () {
      if (!LiquidDiagnostics.enabled) return;
      final initial = LiquidDiagnostics.snapshot();
      expect(initial['enabled'], isTrue);
      expect(initial['clockTicksPerSecond'], greaterThan(0));
      expect(_counts(initial).length, LiquidDiagnosticCounter.values.length);
      expect(
        (initial['wallTimers'] as Map).length,
        LiquidDiagnosticTimer.values.length,
      );
      for (var i = 0; i < 10; i++) {
        LiquidDiagnostics.count(LiquidDiagnosticCounter.liveResolve);
        final span = LiquidDiagnostics.start();
        LiquidDiagnostics.finish(LiquidDiagnosticTimer.liveResolveWall, span);
      }
      LiquidDiagnostics.count(
        LiquidDiagnosticCounter.capturePublishedPixels,
        320 * 224,
      );
      final snapshot = LiquidDiagnostics.snapshot();
      expect(_counts(initial)['liveResolve'], 0);
      expect(_counts(snapshot)['liveResolve'], 10);
      expect(_counts(snapshot)['capturePublishedPixels'], 320 * 224);
      final timer = _timer(snapshot, LiquidDiagnosticTimer.liveResolveWall);
      expect(timer['samples'], 10);
      expect(timer['totalTicks'], greaterThanOrEqualTo(0));
      expect(timer['maxTicks'], lessThanOrEqualTo(timer['totalTicks'] as int));
      expect(timer['crossWindowCompletions'], 0);
      LiquidDiagnostics.reset();
      expect(_counts(snapshot)['liveResolve'], 10);
      final cleared = LiquidDiagnostics.snapshot();
      expect(_counts(cleared).values, everyElement(0));
      expect(
        _timer(cleared, LiquidDiagnosticTimer.liveResolveWall)['samples'],
        0,
      );
    },
  );

  test('asynchronous elapsed spans crossing reset are excluded explicitly', () {
    if (!LiquidDiagnostics.enabled) return;
    final before = LiquidDiagnostics.start();
    LiquidDiagnostics.count(LiquidDiagnosticCounter.captureStarted);
    LiquidDiagnostics.reset();
    LiquidDiagnostics.count(LiquidDiagnosticCounter.capturePublished);
    LiquidDiagnostics.finish(LiquidDiagnosticTimer.captureToImageWall, before);
    final current = LiquidDiagnostics.start();
    LiquidDiagnostics.finish(LiquidDiagnosticTimer.captureToImageWall, current);
    final snapshot = LiquidDiagnostics.snapshot();
    expect(_counts(snapshot)['captureStarted'], 0);
    expect(_counts(snapshot)['capturePublished'], 1);
    final timer = _timer(snapshot, LiquidDiagnosticTimer.captureToImageWall);
    expect(timer['crossWindowCompletions'], 1);
    expect(timer['samples'], 1);
  });

  test(
    'elapsed ticks agree with independent enclosing Stopwatch bounds',
    () async {
      expect(LiquidRenderDiagnostics.enabled, LiquidDiagnostics.enabled);
      if (!LiquidRenderDiagnostics.enabled) {
        expect(LiquidRenderDiagnostics.snapshot(), {'enabled': false});
        return;
      }
      LiquidRenderDiagnostics.reset();
      final outer = Stopwatch()..start();
      final span = LiquidDiagnostics.start();
      final inner = Stopwatch()..start();
      await Future<void>.delayed(const Duration(milliseconds: 12));
      inner.stop();
      LiquidDiagnostics.finish(
        LiquidDiagnosticTimer.captureLifecycleWall,
        span,
      );
      outer.stop();
      final snapshot = LiquidRenderDiagnostics.snapshot();
      final timer = _timer(
        snapshot,
        LiquidDiagnosticTimer.captureLifecycleWall,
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
    final controller = LiquidSceneController();
    try {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox.shrink(
              child: LiquidScene(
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
      LiquidDiagnostics.reset();
      controller.invalidate();
      controller.invalidate();
      controller.invalidateGeometry();
      await tester.pump();
      expect(controller.captureCount, 0);
      final snapshot = LiquidDiagnostics.snapshot();
      if (LiquidDiagnostics.enabled) {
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
