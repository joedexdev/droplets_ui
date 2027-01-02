import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_actions.dart';
import 'package:droplets_ui_example/catalog_demos/animated_counter_demo.dart';
import 'package:droplets_ui_example/catalog_demos/optical_page_demo.dart';
import 'package:droplets_ui_example/catalog_demos/reference_button_icon.dart';
import 'package:droplets_ui_example/catalog_icons.dart';
import 'package:droplets_ui_example/catalog_reference_content.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/date_reel_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/menu_options_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/sweep_options_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_props_demo.dart';
import 'package:droplets_ui_example/component_catalog.dart';
import 'package:material_ui/material_ui.dart';

Widget _opticalHost({
  required bool reduced,
  required bool sweep,
  Duration work = const Duration(milliseconds: 50),
}) => MaterialApp(
  home: Material(
    child: MediaQuery(
      data: MediaQueryData(
        size: const Size(420, 420),
        disableAnimations: reduced,
      ),
      child: DropletTheme(
        data: const DropletThemeData(),
        child: Align(
          alignment: Alignment.topLeft,
          child: OpticalPageDemo(
            gather: true,
            sweep: sweep,
            compact: true,
            width: 320,
            height: 180,
            work: work,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  test(
    'date reel in-an-hour preset rolls over midnight on five-minute steps',
    () {
      final lateEvening = DateTime(2026, 12, 31, 23, 45);
      final next = dateReelInAnHourPreset(lateEvening);
      expect(next, DateTime(2027, 1, 1, 0, 45));
      expect(next.isAfter(lateEvening), isTrue);
      expect(next.minute % 5, 0);

      expect(
        dateReelInAnHourPreset(DateTime(2026, 12, 31, 23, 58)),
        DateTime(2027, 1, 1, 1),
      );
      final afternoon = DateTime(2026, 6, 15, 14, 47);
      final rounded = dateReelInAnHourPreset(afternoon);
      expect(rounded, DateTime(2026, 6, 15, 15, 50));
      expect(rounded.isAfter(afternoon), isTrue);
      expect(rounded.minute % 5, 0);
    },
  );

  testWidgets('sweep hex dialog rejects malformed text and clears its error', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(680, 560);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: Center(child: SweepOptionsDemo())),
    );
    await tester.pumpAndSettle();
    final firstColor = find.byWidgetPredicate(
      (widget) =>
          widget is DropletTooltip && widget.label == 'Colour 1: #18c8ff',
    );
    expect(firstColor, findsOneWidget);
    await tester.tap(firstColor);
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsOneWidget);

    for (final invalid in ['+12345', '12#3456', '#12345']) {
      await tester.enterText(find.byType(EditableText), invalid);
      await tester.pump();
      await tester.tap(find.text('Apply'));
      await tester.pump();
      expect(
        find.text('Enter six hexadecimal digits.'),
        findsOneWidget,
        reason: invalid,
      );
      expect(find.byType(EditableText), findsOneWidget, reason: invalid);
    }

    await tester.enterText(find.byType(EditableText), '#abc123');
    await tester.pump();
    expect(find.text('Enter six hexadecimal digits.'), findsNothing);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is DropletTooltip && widget.label == 'Colour 1: #abc123',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('gather-only reduced motion reports effect skipped with work', (
    tester,
  ) async {
    await tester.pumpWidget(
      _opticalHost(
        reduced: true,
        sweep: false,
        work: const Duration(milliseconds: 50),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gather & release'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text('Motion reduced · effect skipped'), findsOneWidget);
    expect(find.text('Motion reduced · page changed directly'), findsNothing);
    expect(find.text('Gather & release'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('gather-only reduced motion flip mid-preparation skips effect', (
    tester,
  ) async {
    await tester.pumpWidget(
      _opticalHost(
        reduced: false,
        sweep: false,
        work: const Duration(seconds: 5),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gather & release'));
    await tester.pump();
    expect(find.text('Preparing local snapshots'), findsOneWidget);

    await tester.pumpWidget(
      _opticalHost(
        reduced: true,
        sweep: false,
        work: const Duration(seconds: 5),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Motion reduced · effect skipped'), findsOneWidget);
    expect(find.text('Motion reduced · page changed directly'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('documentation sheet guide links replace the sheet route', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: ComponentCatalog()));
    await tester.pumpAndSettle();
    expect(find.text('33 live demonstrations'), findsOneWidget);

    await tester.tap(find.byTooltip('Documentation index'));
    await tester.pumpAndSettle();
    expect(find.text('Explore the library'), findsOneWidget);
    const guideTitle = 'Introduction';
    await tester.tap(find.widgetWithText(CatalogIndexLink, guideTitle));
    await tester.pumpAndSettle();
    expect(
      find.text(catalogReferenceGuides[guideTitle]!.description),
      findsOneWidget,
    );
    expect(find.text('Explore the library'), findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Explore the library'), findsNothing);
    expect(find.text('33 live demonstrations'), findsOneWidget);

    Navigator.of(tester.element(find.byType(ComponentCatalog)))
        .push<void>(catalogGuideRouteFor(guideTitle));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Documentation index'));
    await tester.pumpAndSettle();
    expect(find.text('Explore the library'), findsOneWidget);
    const nextGuide = 'Installation';
    await tester.tap(find.widgetWithText(CatalogIndexLink, nextGuide));
    await tester.pumpAndSettle();
    expect(
      find.text(catalogReferenceGuides[nextGuide]!.description),
      findsOneWidget,
    );
    expect(find.text('Explore the library'), findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(
      find.text(catalogReferenceGuides[guideTitle]!.description),
      findsOneWidget,
    );
    expect(find.text('Explore the library'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('menu options uses the two canonical popup dividers', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(680, 520);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: Center(child: MenuOptionsDemo())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('View'));
    await tester.pumpAndSettle();
    expect(find.byType(DropletPopupMenuDivider), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('animated counter compact chips keep their toggle semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(248, 420),
              disableAnimations: true,
            ),
            child: const Center(
              child: SizedBox(
                width: 200,
                height: 292,
                child: AnimatedCounterDemo(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Slow roll'), findsOneWidget);
      expect(find.bySemanticsLabel('Reduce motion'), findsOneWidget);
      final slow = find.ancestor(
        of: find.text('Slow'),
        matching: find.byType(DropletActionTarget),
      );
      expect(tester.widget<DropletActionTarget>(slow).selected, isFalse);
      await tester.tap(find.text('Slow'));
      await tester.pumpAndSettle();
      expect(tester.widget<DropletActionTarget>(slow).selected, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('button props Next specimen keeps the arrow_forward outline', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(662, 900);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: SingleChildScrollView(child: ButtonPropsDemo())),
    );
    await tester.pumpAndSettle();
    final icons = tester
        .widgetList<ReferenceIcon>(find.byType(ReferenceIcon))
        .map((widget) => widget.icon)
        .toList();
    expect(icons, contains(CatalogIcons.arrow_forward));
    expect(icons, isNot(contains(CatalogIcons.chevron_right)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
