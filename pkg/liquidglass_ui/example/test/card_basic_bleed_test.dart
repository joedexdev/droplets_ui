import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/catalog_variants/card_basic_demo.dart';
import 'package:liquidglass_ui_example/component_catalog.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Geist')
      ..addFont(rootBundle.load('assets/fonts/Geist.ttf'));
    await loader.load();
  });
  for (final size in [const Size(1200, 900), const Size(393, 852)]) {
    testWidgets('CardBasic spans tile and article stage at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Keep live marquee sources mounted but stationary for layout assertions.
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Geist', useMaterial3: true),
          // Apply reduced motion above the Navigator, so pushed article
          // routes also stop their continuously repeating marquee.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const ComponentCatalog(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('catalog-search')),
        'card',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final open = find.byKey(const ValueKey('catalog-open-card_demo'));
      final catalogScroll = find
          .descendant(
            of: find.byKey(const ValueKey('catalog-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      // The mobile SliverList may not have constructed the matching tile
      // yet. Scroll the real viewport until the actual tile is built.
      await tester.scrollUntilVisible(open, 160, scrollable: catalogScroll);
      await tester.pumpAndSettle();
      expect(open.hitTestable(), findsOneWidget);

      final tileDemo = find.byType(CardBasicDemo);
      expect(tileDemo, findsOneWidget);
      final tileScene = find.descendant(
        of: tileDemo,
        matching: find.byType(LiquidScene),
      );
      final tileBounds = tester.getRect(
        find.ancestor(
          of: tileDemo,
          matching: find.byWidgetPredicate(
            (widget) => widget.runtimeType.toString() == '_Stage',
          ),
        ),
      );
      final tileSource = tester.getRect(tileScene);
      expect(tileSource.left, closeTo(tileBounds.left, .01));
      expect(tileSource.right, closeTo(tileBounds.right, .01));
      expect(tileSource.height, closeTo(288, .01));

      await tester.tap(open);
      await tester.pumpAndSettle();
      final stage = find.byKey(const ValueKey('catalog-live-stage-card_demo'));
      final detailScroll = find
          .descendant(
            of: find.byKey(const ValueKey('catalog-detail-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(stage, 160, scrollable: detailScroll);
      await tester.pumpAndSettle();
      final source = find.descendant(
        of: stage,
        matching: find.byType(LiquidScene),
      );
      final cards = find.descendant(
        of: stage,
        matching: find.byType(LiquidCard),
      );
      final bounds = tester.getRect(stage);
      final sourceBounds = tester.getRect(source);
      expect(sourceBounds.left, closeTo(bounds.left, .01));
      expect(sourceBounds.right, closeTo(bounds.right, .01));
      expect(sourceBounds.height, closeTo(288, .01));
      expect(bounds.height, closeTo(size.width >= 640 ? 384 : 340, .01));
      expect(cards, findsNWidgets(size.width >= 640 ? 2 : 1));
      expect(tester.getSize(cards.first), const Size(176, 176));
      if (size.width >= 640) {
        expect(tester.getSize(cards.last), const Size(256, 176));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
