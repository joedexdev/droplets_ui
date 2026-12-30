import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/component_catalog.dart';
import 'package:material_ui/material_ui.dart';

// The real bundled source is delivered in the fake-async test zone.
class _DemoBundle extends CachingAssetBundle {
  _DemoBundle(this.sources);
  final Map<String, String> sources;

  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      sources.containsKey(key)
      ? SynchronousFuture(sources[key]!)
      : rootBundle.loadString(key, cache: cache);
}

void main() {
  for (final size in [const Size(1200, 900), const Size(393, 852)]) {
    testWidgets('catalog previews and exact demo source at $size', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final expected = await tester.runAsync(
          () => rootBundle.loadString('lib/catalog_demos/range_demo.dart'),
        );

        expect(expected, isNotNull);
        await tester.pumpWidget(
          DefaultAssetBundle(
            bundle: _DemoBundle({
              'lib/catalog_demos/range_demo.dart': expected!,
            }),
            child: const MaterialApp(home: ComponentCatalog()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('33 live demonstrations'), findsOneWidget);
        for (final (section, count) in const [
          ('Primitives', 4),
          ('Controls', 13),
          ('Navigation', 7),
          ('Motion', 5),
          ('Blocks', 4),
          ('All', 33),
        ]) {
          final filter = find.byKey(ValueKey('catalog-filter-$section'));
          await tester.ensureVisible(filter);
          await tester.pump();
          await tester.tap(filter);
          // Primitives includes the looping Card background, so settle for a
          // fixed frame budget instead of waiting for every preview to idle.
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.text('$count live demonstrations'), findsOneWidget);
        }
        final clear = find.widgetWithText(DropletButton, 'Play');
        await tester.ensureVisible(clear);
        await tester.pump();
        await tester.tap(clear);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 900));
        expect(find.text('Pause'), findsOneWidget);

        final search = find.byKey(const ValueKey('catalog-search'));
        final catalogScrollable = find
            .descendant(
              of: find.byKey(const ValueKey('catalog-scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        tester.state<ScrollableState>(catalogScrollable).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.ensureVisible(search);
        await tester.pump();
        await tester.enterText(search, 'range');
        await tester.pumpAndSettle();
        expect(find.text('1 live demonstration'), findsOneWidget);
        expect(find.byType(DropletRangeSlider), findsOneWidget);
        final detail = find.byKey(const ValueKey('catalog-open-range_demo'));
        await tester.ensureVisible(detail);
        await tester.pump();
        await tester.tap(detail);
        await tester.pumpAndSettle();
        final detailScroll = find
            .descendant(
              of: find.byKey(const ValueKey('catalog-detail-scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Current limitations'),
          180,
          scrollable: detailScroll,
        );
        expect(find.text('Current limitations'), findsOneWidget);

        tester.state<ScrollableState>(detailScroll).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('catalog-show-code')));
        await tester.pumpAndSettle();
        final source = find.byKey(const ValueKey('catalog-demo-source'));
        await tester.scrollUntilVisible(
          source,
          200,
          scrollable: find
              .descendant(
                of: find.byKey(const ValueKey('catalog-detail-scroll')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(tester.widget<Text>(source).textSpan?.toPlainText(), expected);
        expect(tester.getSemantics(source).label, expected);
        expect(expected, contains('DropletRangeSlider('));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('Menu shared group placement opens its own demo at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const asset = 'lib/catalog_variants/button_group_basic_demo.dart';
      final expected = await tester.runAsync(
        () => rootBundle.loadString(asset),
      );
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: _DemoBundle({asset: expected!}),
          child: const MaterialApp(home: ComponentCatalog()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('catalog-search')),
        'menu',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final menu = find.byKey(const ValueKey('catalog-open-menu_demo'));
      await tester.scrollUntilVisible(
        menu,
        180,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('catalog-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(menu);
      await tester.pump();
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();
      final group = find.byKey(
        const ValueKey('catalog-variant-button_group_basic_demo'),
      );
      Finder detailScroll() => find
          .descendant(
            of: find.byKey(const ValueKey('catalog-detail-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(group, 180, scrollable: detailScroll());
      await tester.ensureVisible(group);
      await tester.pump();
      await tester.pumpAndSettle();
      await tester.tap(group);
      await tester.pumpAndSettle();
      expect(find.text('Menu · Button group'), findsOneWidget);
      final more = find.byWidgetPredicate(
        (widget) =>
            widget is DropletButtonGroupItem &&
            widget.semanticLabel == 'More message actions',
      );
      expect(more, findsOneWidget);
      await tester.scrollUntilVisible(more, -120, scrollable: detailScroll());
      await Scrollable.ensureVisible(
        tester.element(more),
        alignment: .5,
        duration: Duration.zero,
      );
      await tester.pump();
      expect(more.hitTestable(), findsOneWidget);
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark as read'));
      await tester.pumpAndSettle();
      expect(find.text('Marked read'), findsOneWidget);
      final code = find.byKey(const ValueKey('catalog-show-code'));
      await tester.ensureVisible(code);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(code.hitTestable(), findsOneWidget);
      await tester.tap(code);
      await tester.pumpAndSettle();
      final source = find.byKey(const ValueKey('catalog-demo-source'));
      await tester.scrollUntilVisible(source, 200, scrollable: detailScroll());
      expect(tester.widget<Text>(source).textSpan?.toPlainText(), expected);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'variant search, independent detail and exact source at $size',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          const heroPath = 'lib/catalog_demos/press_demo.dart';
          const variantPath = 'lib/catalog_variants/button_scrim_demo.dart';
          // Read the actual packaged files, not placeholder source strings.
          final sources = await tester.runAsync(
            () async => {
              heroPath: await rootBundle.loadString(heroPath),
              variantPath: await rootBundle.loadString(variantPath),
            },
          );
          expect(sources, isNotNull);
          final loaded = sources!;
          final expected = loaded[variantPath]!;
          expect(expected, contains('class ButtonScrimDemo'));
          await tester.pumpWidget(
            DefaultAssetBundle(
              bundle: _DemoBundle(loaded),
              child: const MaterialApp(home: ComponentCatalog()),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('33 live demonstrations'), findsOneWidget);

          // Only a nested variant mentions scrim. Searching finds its parent
          // without inflating the component count or duplicating the hero.
          final search = find.byKey(const ValueKey('catalog-search'));
          await tester.enterText(search, 'scrim');
          FocusManager.instance.primaryFocus?.unfocus();
          await tester.pumpAndSettle();
          expect(find.text('1 live demonstration'), findsOneWidget);
          final hero = find.byKey(const ValueKey('catalog-open-press_demo'));
          await tester.ensureVisible(hero);
          await tester.pump();
          await tester.pumpAndSettle();
          await tester.tap(hero);
          await tester.pumpAndSettle();
          final variant = find.byKey(
            const ValueKey('catalog-variant-button_scrim_demo'),
          );
          Finder detailScroll() => find
              .descendant(
                of: find.byKey(const ValueKey('catalog-detail-scroll')),
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            variant,
            180,
            scrollable: detailScroll(),
          );
          // A cached sliver child can exist before its center is hittable.
          await tester.ensureVisible(variant);
          await tester.pump();
          await tester.pumpAndSettle();
          await tester.tap(variant);
          await tester.pumpAndSettle();
          expect(find.text('Button · Scrim'), findsOneWidget);
          final trip = find.widgetWithText(DropletButton, 'Plan the trip');
          await tester.ensureVisible(trip);
          await tester.pump();
          await tester.tap(trip);
          await tester.pumpAndSettle();
          expect(
            find.bySemanticsLabel('Trip preview selected'),
            findsOneWidget,
          );

          final code = find.byKey(const ValueKey('catalog-show-code'));
          await tester.ensureVisible(code);
          await tester.pump();
          await tester.pumpAndSettle();
          expect(code.hitTestable(), findsOneWidget);
          await tester.tap(code);
          await tester.pumpAndSettle();
          final source = find.byKey(const ValueKey('catalog-demo-source'));
          await tester.scrollUntilVisible(
            source,
            200,
            scrollable: detailScroll(),
          );
          expect(tester.widget<Text>(source).textSpan?.toPlainText(), expected);
          expect(tester.getSemantics(source).label, expected);

          // Each detail is its own route; returning restores the parent list
          // and then the original catalog query.
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(variant, findsOneWidget);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tester.ensureVisible(search);
          await tester.pump();
          expect(find.text('1 live demonstration'), findsOneWidget);
          expect(
            tester.widget<DropletTextField>(search).controller!.text,
            'scrim',
          );
          await tester.tap(find.bySemanticsLabel('Clear search'));
          await tester.pumpAndSettle();
          expect(find.text('33 live demonstrations'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        } finally {
          semantics.dispose();
        }
      },
    );
  }
}
