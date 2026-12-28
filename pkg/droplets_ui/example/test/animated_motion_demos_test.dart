import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_demos/animated_counter_demo.dart';
import 'package:droplets_ui_example/catalog_demos/animated_reveal_demo.dart';
import 'package:droplets_ui_example/catalog_demos/animated_swap_demo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _mount(
  WidgetTester tester,
  Widget demo, {
  double width = 272,
  bool enabled = true,
  bool reduced = false,
  bool dark = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width + 48, 420),
          disableAnimations: reduced,
        ),
        child: TickerMode(
          enabled: enabled,
          child: Center(
            child: SizedBox(
              width: width,
              height: 292,
              child: Center(child: demo),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('counter demo rolls the distance reference across ranges', (
    tester,
  ) async {
    await _mount(tester, const AnimatedCounterDemo());
    expect(find.text('Distance this week'), findsOneWidget);
    expect(find.text('km'), findsOneWidget);
    expect(find.bySemanticsLabel('52.1'), findsOneWidget);
    expect(find.text('Day'), findsOneWidget);
    expect(find.text('Year'), findsOneWidget);

    await tester.tap(find.text('Year'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Distance this year'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2,480'), findsOneWidget);

    // Retarget in flight: Day → Month before the year lands.
    await tester.tap(find.text('Day'));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('214'), findsOneWidget);
    expect(find.text('Distance this month'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'counter demo fallback tabs fit narrow width and reduced motion',
    (tester) async {
      await _mount(tester, const AnimatedCounterDemo(), width: 200);
      expect(tester.takeException(), isNull);
      expect(find.text('Day'), findsOneWidget);
      expect(find.text('Year'), findsOneWidget);
      await tester.tap(find.text('Year'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('2,480'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _mount(tester, const AnimatedCounterDemo(), reduced: true);
      await tester.tap(find.text('Day'));
      await tester.pump();
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(DropletAnimatedCounter),
          matching: find.byType(CustomPaint),
        ),
      );
      final cells = (paint.painter as dynamic).cells as Map;
      final rolls = cells.values
          .map((cell) => (cell as dynamic).roll as num)
          .toList();
      expect(rolls, containsAll(<num>[8, 4]));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('8.4'), findsOneWidget);

      // Demo-local Reduce toggle also snaps the counter.
      await tester.tap(find.text('Reduce'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Year'));
      await tester.pump();
      final snappedPaint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(DropletAnimatedCounter),
          matching: find.byType(CustomPaint),
        ),
      );
      final snappedCells = (snappedPaint.painter as dynamic).cells as Map;
      final snappedRolls = snappedCells.values
          .map((cell) => (cell as dynamic).roll as num)
          .toList();
      expect(snappedRolls, containsAll(<num>[2, 4, 8, 0]));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('counter demo schedules no work while hidden or idle', (
    tester,
  ) async {
    await _mount(tester, const AnimatedCounterDemo(), enabled: false);
    expect(tester.takeException(), isNull);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(find.text('Year'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.bySemanticsLabel('2,480'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _mount(tester, const AnimatedCounterDemo());
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('swap demo shows letter labels and one-piece icons', (
    tester,
  ) async {
    await _mount(tester, const AnimatedSwapDemo());
    expect(find.text('Play'), findsOneWidget);
    expect(find.text('Deploy to production'), findsOneWidget);
    expect(find.byKey(const ValueKey('swap-icon-play')), findsOneWidget);

    await tester.tap(find.text('Play'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Play'), findsNothing);
    expect(find.byKey(const ValueKey('swap-icon-pause')), findsOneWidget);
    expect(find.bySemanticsLabel('Pause'), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.byKey(const ValueKey('swap-icon-play')), findsNothing);

    // Rapid retarget: Pause → Play before the first swap settles.
    await tester.tap(find.text('Pause'));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Play', skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('swap-icon-pause')), findsOneWidget);

    await tester.tap(find.text('Deploy to production'));
    await tester.pumpAndSettle();
    expect(find.text('Deploying'), findsOneWidget);
    await tester.tap(find.text('Deploying'));
    await tester.pumpAndSettle();
    expect(find.text('Deployed'), findsOneWidget);
    await tester.tap(find.text('Deployed'));
    await tester.pumpAndSettle();
    expect(find.text('Deploy to production'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swap demo snaps while TickerMode is disabled and fits narrow', (
    tester,
  ) async {
    await _mount(tester, const AnimatedSwapDemo(), enabled: false, width: 220);
    await tester.tap(find.text('Play'));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Play', skipOffstage: false), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reveal demo opens the word beside the icon and keeps details state',
    (tester) async {
      await _mount(tester, const AnimatedRevealDemo());
      expect(find.text('Press to open the word'), findsOneWidget);
      expect(find.text('Add to library'), findsNothing);
      expect(find.textContaining('Ships in 2–3 days'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Add to library'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(find.text('Add to library'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Word opened beside the icon'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove from library'), findsOneWidget);
      expect(find.bySemanticsLabel('Add to library'), findsNothing);

      await tester.tap(find.bySemanticsLabel('Remove from library'));
      await tester.pumpAndSettle();
      expect(find.text('Add to library', skipOffstage: false), findsNothing);
      expect(find.text('Press to open the word'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Show shipping details'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(find.textContaining('Ships in 2–3 days'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(DropletSwitch), findsOneWidget);
      await tester.tap(find.byType(DropletSwitch));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DropletSwitch>(find.byType(DropletSwitch)).value,
        isTrue,
      );

      await tester.tap(find.bySemanticsLabel('Hide shipping details'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ships in 2–3 days'), findsNothing);
      expect(
        find.textContaining('Ships in 2–3 days', skipOffstage: false),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Show shipping details'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Show shipping details'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DropletSwitch>(find.byType(DropletSwitch)).value,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('demos render in dark compact stages without hidden work', (
    tester,
  ) async {
    for (final demo in const [
      AnimatedCounterDemo(),
      AnimatedSwapDemo(),
      AnimatedRevealDemo(),
    ]) {
      await _mount(tester, demo, width: 220, dark: true);
      expect(tester.takeException(), isNull);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
    }
  });
}
