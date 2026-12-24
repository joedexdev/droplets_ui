import 'package:liquidglass_ui/liquidglass_ui.dart'
    show LiquidSlider, LiquidDropdownMenu;

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/dropdown_menu_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/dropdown_menu_stretch_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/select_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/slider_colors_demo.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: Center(child: child),
      ),
    ),
  ),
);

void main() {
  testWidgets('color sliders keep separate native names and value actions', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const SliderColorsDemo()));
    await tester.pumpAndSettle();
    final sliders = find.byType(LiquidSlider);
    const names = ['Blue', 'Green', 'Orange', 'Pink'];
    const values = [30, 45, 60, 75];
    expect(sliders, findsNWidgets(4));
    for (var i = 0; i < names.length; i++) {
      final data = tester
          .getSemantics(find.byKey(ValueKey('color-slider-${names[i]}')))
          .getSemanticsData();
      expect(data.label, names[i]);
      expect(data.value, '${names[i]} ${values[i]} percent');
      expect(data.hasAction(ui.SemanticsAction.increase), isTrue);
      expect(data.hasAction(ui.SemanticsAction.decrease), isTrue);
    }
    await tester.tapAt(
      tester.getRect(sliders.at(1)).centerRight - const Offset(20, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<LiquidSlider>(sliders.at(1)).value, greaterThan(45));
    for (final i in [0, 2, 3]) {
      expect(tester.widget<LiquidSlider>(sliders.at(i)).value, values[i]);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('native popup buttons have one accessible name', (tester) async {
    for (final (demo, name, item) in const [
      (DropdownMenuBasicDemo(), 'Options', 'Rename'),
      (DropdownMenuStretchDemo(), 'Actions', 'Duplicate'),
    ]) {
      await tester.pumpWidget(_host(demo));
      await tester.pumpAndSettle();
      final button = find.bySemanticsLabel(name);
      expect(
        button,
        findsOneWidget,
        reason: 'Exactly one live, named launcher',
      );
      final data = tester.getSemantics(button).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
      expect(
        [data.label, data.tooltip].where((s) => s.isNotEmpty).join(' '),
        name,
      );
      final bottom = tester.getBottomLeft(button).dy;
      await tester.tap(button);
      await tester.pumpAndSettle();
      if (demo is DropdownMenuStretchDemo) {
        expect(tester.getTopLeft(find.text('Rename')).dy, greaterThan(bottom));
      }
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Selected: $item'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('select retains native expansion and announces selection', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const SelectBasicDemo()));
    await tester.pumpAndSettle();
    if (kIsWeb) {
      final trigger = find.bySemanticsLabel('Delivery');
      expect(trigger, findsOneWidget);
      final data = tester.getSemantics(trigger).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.value, 'Choose a speed');
      expect(data.hasAction(ui.SemanticsAction.expand), isTrue);
    }
    await tester.tap(find.byType(LiquidDropdownMenu<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Express').last);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Selected: Express'), findsOneWidget);
    if (kIsWeb) {
      final data = tester
          .getSemantics(find.bySemanticsLabel('Delivery'))
          .getSemanticsData();
      expect(data.value, 'Express');
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
