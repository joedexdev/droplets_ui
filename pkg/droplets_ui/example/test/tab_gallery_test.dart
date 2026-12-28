import 'package:droplets_ui_example/catalog_variants/tab_bar_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_lens_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_support.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_vertical_demo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Floating navigation selects the labelled destination', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
    );
    await tester.pumpAndSettle();
    final bars = find.byType(DropletFloatingTabBar);
    expect(tester.widget<DropletFloatingTabBar>(bars).selected, 'music');
    await tester.tap(find.bySemanticsLabel('Library'));
    await tester.pumpAndSettle();
    expect(tester.widget<DropletFloatingTabBar>(bars).selected, 'library');
  });

  testWidgets('Two lens styles keep independent selections', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TabBarLensDemo())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Inbox').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<DropletFloatingTabBar>(find.byType(DropletFloatingTabBar))
          .map((bar) => bar.selected),
      ['home', 'inbox'],
    );
  });

  testWidgets('Vertical tabs update the tool description in a narrow column', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SizedBox(width: 295, child: TabsVerticalDemo())),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Move, align and resize layers'), findsOneWidget);
    await tester.tap(find.text('Crop'));
    await tester.pumpAndSettle();
    expect(find.text('Trim frame to 16:9 or 4:5'), findsOneWidget);
  });
}
