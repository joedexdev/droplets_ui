import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_lens_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_support.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<Map<String, int>> _countRebuilds(Future<void> Function() action) async {
  final counts = <String, int>{};
  final previous = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, _) {
    final name = element.widget.runtimeType.toString();
    counts[name] = (counts[name] ?? 0) + 1;
  };
  try {
    await action();
  } finally {
    debugOnRebuildDirtyWidget = previous;
  }
  return counts;
}

void main() {
  testWidgets('floating bar hold frames do not rebuild tabs or glass', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
    );
    await tester.pumpAndSettle();
    final bar = find.byType(DropletFloatingTabBar);
    final rect = tester.getRect(bar);
    final gesture = await tester.startGesture(
      Offset(rect.left + 50, rect.center.dy),
    );
    // Let press swell finish, then sample the held frames.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final counts = await _countRebuilds(() async {
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    });
    expect(
      counts['DropletFloatingTabBar'] ?? 0,
      0,
      reason: 'held frames update only the transform layer',
    );
    expect(counts['Text'] ?? 0, 0);
    expect(counts['TabBarGlyph'] ?? 0, 0);
    expect(counts['TabBarGlassSurface'] ?? 0, 0);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('floating bar drag frames keep tab subtrees untouched', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TabBarLensDemo())),
    );
    await tester.pumpAndSettle();
    final bar = find.byType(DropletFloatingTabBar).first;
    final rect = tester.getRect(bar);
    final gesture = await tester.startGesture(
      Offset(rect.left + 50, rect.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 16));
    final counts = await _countRebuilds(() async {
      await gesture.moveBy(const Offset(30, 0));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    });
    expect(
      counts['Text'] ?? 0,
      0,
      reason: 'dragging rebuilds the bar control, not its label children',
    );
    expect(counts['TabBarGlyph'] ?? 0, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    'floating bar fast drag renders authoritative lift, flex lengthen+thin '
    'and drift, then settles cleanly',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
      );
      await tester.pumpAndSettle();
      final bar = find.byType(DropletFloatingTabBar);
      final rect = tester.getRect(bar);
      final lensFinder = find.byType(DropletAnimatedLens<String>);
      final dynamic state = tester.state(bar);
      final restLens = tester.widget<DropletAnimatedLens<String>>(lensFinder);
      final restWidth = restLens.target!.width;
      final restHeight = restLens.target!.height;

      Rect renderedLensRect() {
        final surface = find.descendant(
          of: lensFinder,
          matching: find.byType(DropletSurface),
        );
        final positioned = find.ancestor(
          of: surface.first,
          matching: find.byType(Positioned),
        );
        return Rect.fromLTWH(
          tester.widget<Positioned>(positioned.first).left!,
          tester.widget<Positioned>(positioned.first).top!,
          tester.widget<Positioned>(positioned.first).width!,
          tester.widget<Positioned>(positioned.first).height!,
        );
      }

      void expectRectMatchesState() {
        final drawn = renderedLensRect();
        final lensX = state.debugLensX as double;
        final lensW = state.debugLensW as double;
        final lift = state.debugLift as double;
        final fw = state.debugFlexWidth as double;
        final fh = state.debugFlexHeight as double;
        final drift = state.debugFlexDrift as double;
        expect(drawn.center.dx, closeTo(lensX + drift * fw, 1e-6));
        expect(drawn.width, closeTo((lensW + 16 * lift) * fw, 1e-6));
        expect(drawn.height, closeTo((restHeight + 16 * lift) * fh, 1e-6));
      }

      expectRectMatchesState();
      final gesture = await tester.startGesture(
        Offset(rect.left + 44, rect.center.dy),
      );

      var sawPartialLift = false;
      var maxFlexW = 1.0;
      var minFlexH = 1.0;
      var minFlexW = 1.0;
      var minDriftRight = 0.0;
      var sawRenderedLengthen = false;
      var sawRenderedThin = false;
      var sawRenderedDriftBehind = false;

      final dragCounts = await _countRebuilds(() async {
        // Fast rightward sweep (6 × 45 px at 16 ms).
        for (var i = 0; i < 6; i++) {
          await gesture.moveBy(const Offset(45, 0));
          await tester.pump(const Duration(milliseconds: 16));
          expectRectMatchesState();
          final drawn = renderedLensRect();
          final lensX = state.debugLensX as double;
          final lift = state.debugLift as double;
          final fw = state.debugFlexWidth as double;
          final fh = state.debugFlexHeight as double;
          final drift = state.debugFlexDrift as double;
          if (lift > 0.05 && lift < 0.95) sawPartialLift = true;
          if (fw > maxFlexW) maxFlexW = fw;
          if (fw < minFlexW) minFlexW = fw;
          if (fh < minFlexH) minFlexH = fh;
          if (drift < minDriftRight) minDriftRight = drift;
          final unflexedW = (state.debugLensW as double) + 16 * lift;
          final unflexedH = restHeight + 16 * lift;
          if (drawn.width > unflexedW + 0.5) sawRenderedLengthen = true;
          if (drawn.height < unflexedH - 0.5) sawRenderedThin = true;
          if (drawn.center.dx < lensX - 0.1) sawRenderedDriftBehind = true;
          // Target remains undrifted (authoritative logical slot).
          expect(
            tester.widget<DropletAnimatedLens<String>>(lensFinder).externalRect,
            drawn,
          );
        }
      });
      await gesture.up();
      await tester.pump();
      // Immediately after a fast drag, authoritative _lensX still lags >= 8 px
      // from its destination, so _arriving must hold lift until < 8 px.
      var sawArrivingGate = false;
      var sawLoweringAfterArrival = false;
      // Sample the release deceleration / closing tail without rebuilding tabs.
      final settleCounts = await _countRebuilds(() async {
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expectRectMatchesState();
          final drawn = renderedLensRect();
          final lift = state.debugLift as double;
          final fw = state.debugFlexWidth as double;
          final fh = state.debugFlexHeight as double;
          final goalX = tester
              .widget<DropletAnimatedLens<String>>(lensFinder)
              .target!
              .center
              .dx;
          if (state.debugArriving == true) {
            sawArrivingGate = true;
            expect(
              ((state.debugLensX as double) - goalX).abs(),
              greaterThanOrEqualTo(8.0),
            );
          }
          if (state.debugLowering == true) {
            sawLoweringAfterArrival = true;
            expect(((state.debugLensX as double) - goalX).abs(), lessThan(8.0));
          }
          if (fw > maxFlexW) maxFlexW = fw;
          if (fw < minFlexW) minFlexW = fw;
          if (fh < minFlexH) minFlexH = fh;
          final unflexedH = restHeight + 16 * lift;
          if (drawn.height < unflexedH - 0.5) sawRenderedThin = true;
        }
      });

      expect(
        sawArrivingGate,
        isTrue,
        reason: 'release must gate on _lensX < 8 px',
      );
      expect(sawLoweringAfterArrival, isTrue);
      expect(sawPartialLift, isTrue, reason: 'lift spring must interpolate');
      expect(
        maxFlexW,
        greaterThan(1.005),
        reason: 'fast rightward sweep must lengthen flex width',
      );
      expect(
        minFlexH,
        lessThan(0.995),
        reason: 'fast rightward sweep must thin flex height',
      );
      expect(
        minDriftRight,
        lessThan(-0.1),
        reason: 'rightward acceleration must produce negative trailing drift',
      );
      expect(sawRenderedLengthen, isTrue);
      expect(sawRenderedThin, isTrue);
      expect(sawRenderedDriftBehind, isTrue);
      expect(dragCounts['DropletFloatingTabBar'] ?? 0, 0);
      expect(dragCounts['Text'] ?? 0, 0);
      expect(dragCounts['TabBarGlyph'] ?? 0, 0);
      expect(dragCounts['TabBarGlassSurface'] ?? 0, 0);
      expect(settleCounts['DropletFloatingTabBar'] ?? 0, 0);
      expect(settleCounts['Text'] ?? 0, 0);
      expect(settleCounts['TabBarGlyph'] ?? 0, 0);
      expect(settleCounts['TabBarGlassSurface'] ?? 0, 0);

      await tester.pumpAndSettle();
      final settled = renderedLensRect();
      expect(state.debugLift as double, 0);
      expect(state.debugClear as double, 0);
      expect(state.debugFlexWidth as double, 1);
      expect(state.debugFlexHeight as double, 1);
      expect(state.debugFlexDrift as double, 0);
      expect(state.debugArriving, isFalse);
      expect(state.debugLowering, isFalse);
      expect(settled.width, closeTo(restWidth, 1e-6));
      expect(settled.height, closeTo(restHeight, 1e-6));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'simple tap on selected tab delivers terminal snap tick to lens layer',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
      );
      await tester.pumpAndSettle();
      final bar = find.byType(DropletFloatingTabBar);
      final rect = tester.getRect(bar);
      final lensFinder = find.byType(DropletAnimatedLens<String>);
      final restTarget = tester
          .widget<DropletAnimatedLens<String>>(lensFinder)
          .target!;

      // Press and release on the already-selected tab (no drag, no flex).
      final tap = await tester.startGesture(
        Offset(rect.left + 50, rect.center.dy),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tap.up();
      await tester.pumpAndSettle();

      final lens = tester.widget<DropletAnimatedLens<String>>(lensFinder);
      expect(lens.externalOpen, 0);
      expect(lens.externalRect, restTarget);
      expect(lens.pressed, isFalse);
      final tabContext = tester.element(find.text('Music'));
      expect(DropletAnimatedLens.isTravelingOf(tabContext), isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
