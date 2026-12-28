import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui_example/catalog_demos/range_demo.dart';
import 'package:droplets_ui_example/component_catalog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('catalog Code tab pauses the retained live preview tickers', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: ComponentCatalog()));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('catalog-search')),
      'range',
    );
    await tester.pumpAndSettle();
    final open = find.byKey(const ValueKey('catalog-open-range_demo'));
    await tester.ensureVisible(open);
    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();

    Finder preview() => find.descendant(
      of: find.byKey(
        const ValueKey('catalog-live-stage-range_demo'),
        skipOffstage: false,
      ),
      matching: find.byType(RangeDemo, skipOffstage: false),
    );
    bool enabled() => TickerMode.valuesOf(tester.element(preview())).enabled;

    expect(preview(), findsOneWidget);
    expect(enabled(), isTrue);

    await tester.tap(find.byKey(const ValueKey('catalog-show-code')));
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);

    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
