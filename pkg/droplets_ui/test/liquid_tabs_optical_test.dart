import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_tabs_optical_lens.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('reference pill geometry retains accessible radio hit regions', (
    tester,
  ) async {
    final calls = <String?>[];
    Widget host(String? value, {bool rtl = false}) => MaterialApp(
      home: Center(
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Directionality(
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            child: DropletSlidingSegmentedControl<String>(
              children: const {
                'a': Text('Day'),
                'b': Text('Week'),
                'c': Text('Month'),
              },
              groupValue: value,
              disabledChildren: const {'c'},
              onValueChanged: calls.add,
              semanticLabel: 'Range',
            ),
          ),
        ),
      ),
    );
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(host('a'));
      await tester.pumpAndSettle();
      final radio = find.byType(RawRadio<String>);
      final surface = find.byType(DropletSurface);
      expect(radio, findsNWidgets(3));
      expect(find.bySemanticsLabel('Day'), findsOneWidget);
      expect(tester.getSize(radio.first).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(surface).height, 32);
      expect(tester.widget<DropletSurface>(surface).material!.isSolid, isTrue);
      expect(tester.widget<DropletSurface>(surface).source, isNull);
      final first = tester.widget<RawRadio<String>>(radio.first);
      final firstElement = tester.element(find.text('Day'));
      first.focusNode.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(calls, ['b']);
      // Rejected controlled selection leaves the pill on the old value.
      expect(
        tester.getCenter(surface).dx,
        closeTo(tester.getCenter(find.text('Day')).dx, 1),
      );
      await tester.pumpWidget(host('b', rtl: true));
      await tester.pumpAndSettle();
      expect(tester.element(find.text('Day')), same(firstElement));
      expect(
        tester.getCenter(find.text('Day')).dx,
        greaterThan(tester.getCenter(find.text('Week')).dx),
      );
      expect(
        tester.getCenter(surface).dx,
        closeTo(tester.getCenter(find.text('Week')).dx, 1),
      );
      final lens = tester.widget<DropletTabsOpticalLens>(
        find.byType(DropletTabsOpticalLens),
      );
      expect(lens.target, lens.selectedTarget);
      await tester.tap(find.text('Month'));
      expect(calls, ['b']);
      await tester.pumpWidget(host(null, rtl: true));
      await tester.pumpAndSettle();
      expect(surface, findsNothing);
      expect(radio, findsNWidgets(3));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
    }
  });

  testWidgets('solid material drag previews without duplicate label widgets', (
    tester,
  ) async {
    final calls = <int?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: DropletSlidingSegmentedControl<int>(
            children: const {
              0: Text('First'),
              1: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.star),
                  SizedBox(width: 6),
                  Text('Second'),
                ],
              ),
            },
            groupValue: 0,
            onValueChanged: calls.add,
            material: const DropletMaterial.solid(Colors.white),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final a = tester.getCenter(find.text('First'));
    final b = tester.getCenter(find.text('Second'));
    final gesture = await tester.startGesture(a);
    await gesture.moveBy(const Offset(24, 0));
    await gesture.moveTo(b);
    await tester.pump();
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    expect(find.byIcon(Icons.star), findsOneWidget);
    expect(calls, isEmpty);
    expect(
      tester.widget<DropletSurface>(find.byType(DropletSurface)).source,
      isNull,
    );
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(tester.getCenter(find.byType(DropletSurface)).dx, closeTo(a.dx, 1));
    expect(tester.takeException(), isNull);
  });
}
