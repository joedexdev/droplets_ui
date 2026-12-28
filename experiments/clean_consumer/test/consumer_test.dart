import 'package:cupertino_ui/cupertino_ui.dart' as cupertino;
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_clean_consumer/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('clean Material consumer uses native controlled contracts', (
    tester,
  ) async {
    await tester.pumpWidget(const ConsumerApp());
    await tester.pumpAndSettle();
    expect(find.text('Ordinary content'), findsOneWidget);
    expect(find.text('Qualified content'), findsOneWidget);
    final appBar = tester.widget<Scaffold>(find.byType(Scaffold)).appBar!;
    expect(appBar, isA<PreferredSizeWidget>());
    expect(
      appBar.preferredSize.height,
      64 +
          tester
              .widget<DropletTabBar>(find.byType(DropletTabBar))
              .preferredSize
              .height,
    );
    await tester.tap(find.byKey(const Key('save')));
    await tester.pumpAndSettle();
    expect(find.text('Saved: 1'), findsOneWidget);
    expect(
      tester.widget<DropletButton>(find.byWidget(disabledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byWidget(disabledButton));
    await tester.pumpAndSettle();
    expect(find.text('Saved: 1'), findsOneWidget);
    final toggle = find.byKey(const Key('switch'));
    expect(tester.widget<DropletSwitch>(toggle).value, isFalse);
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<DropletSwitch>(toggle).value, isTrue);
    final slider = find.byType(DropletSlider);
    await tester.ensureVisible(slider);
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getRect(slider).center);
    await tester.pumpAndSettle();
    expect(
      tester.widget<DropletSlider>(find.byType(DropletSlider)).value,
      greaterThan(.2),
    );
    final radio = find.bySemanticsLabel('Pro');
    final semantics = tester.ensureSemantics();
    try {
      final nativeRadio = find.byType(RawRadio<String>).last;
      await tester.ensureVisible(nativeRadio);
      await tester.pumpAndSettle();
      expect(radio, findsOneWidget);
      await tester.tap(nativeRadio);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
            .groupValue,
        'pro',
      );
    } finally {
      semantics.dispose();
    }
    await tester.ensureVisible(find.text('Week'));
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropletSegmentedButton<String>>(
            find.byType(DropletSegmentedButton<String>),
          )
          .selected,
      {'week'},
    );
    await tester.ensureVisible(find.text('Validate'));
    await tester.tap(find.text('Validate'));
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'Ada');
    await tester.ensureVisible(find.text('Validate'));
    await tester.tap(find.text('Validate'));
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsNothing);
    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    expect(find.text('Second native tab'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CupertinoApp owns navigation and ordinary Liquid composition', (
    tester,
  ) async {
    await tester.pumpWidget(const CupertinoConsumerApp());
    await tester.pumpAndSettle();
    expect(find.byType(cupertino.CupertinoApp), findsOneWidget);
    expect(find.text('Selected: one'), findsOneWidget);
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(find.text('Selected: two'), findsOneWidget);
    await tester.tap(find.text('Cupertino action: 0'));
    await tester.pumpAndSettle();
    expect(find.text('Cupertino action: 1'), findsOneWidget);
    await tester.tap(find.text('Open route'));
    await tester.pumpAndSettle();
    expect(find.text('Cupertino route'), findsOneWidget);
    Navigator.of(tester.element(find.text('Cupertino route'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Cupertino action: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
