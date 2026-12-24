import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/catalog_variants/badge_inline_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/badge_product_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/badge_tint_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/button_corners_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/button_pull_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/button_scrim_demo.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> mount(
    WidgetTester tester,
    Widget demo, {
    double width = 662,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: width),
                    child: demo,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('button scenes own the pinned composition sizes', (tester) async {
    // testWidgets enables semantics by default; no extra handle is needed.
    await mount(tester, const ButtonScrimDemo());
    expect(tester.getSize(find.byType(LiquidScene)), const Size(662, 384));
    await tester.tap(find.widgetWithText(LiquidButton, 'Plan the trip'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Trip preview selected'), findsOneWidget);
    expect(tester.getSize(find.byType(LiquidScene)).height, 384);

    await mount(tester, const ButtonCornersDemo());
    expect(tester.getSize(find.byType(LiquidScene)), const Size(662, 288));
    await mount(tester, const ButtonPullDemo());
    expect(tester.getSize(find.byType(LiquidScene)), const Size(576, 288));

    // Narrow previews retain their content rather than clipping text into
    // a smaller fixed stage. Font metrics vary in widget tests.
    await mount(tester, const ButtonScrimDemo(), width: 277);
    expect(tester.getSize(find.byType(LiquidScene)).width, 277);
    expect(
      tester.getSize(find.byType(LiquidScene)).height,
      greaterThanOrEqualTo(384),
    );
    expect(find.text('Watch the film').hitTestable(), findsOneWidget);
  });

  testWidgets('badge cover overhang does not reserve layout space', (
    tester,
  ) async {
    await mount(tester, const BadgeProductDemo());
    final cover = find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).color == const Color(0xFFFFD60A),
    );
    final coverRect = tester.getRect(cover);
    final badgeRect = tester.getRect(find.byType(LiquidBadge));
    expect(coverRect.size, const Size(320, 240));
    expect(badgeRect.top, closeTo(coverRect.top - 10, .01));
    expect(badgeRect.right, closeTo(coverRect.right + 10, .01));
    expect(tester.getRect(find.byType(BadgeProductDemo)).top, coverRect.top);
  });

  testWidgets('badge variants contain the pinned passive compositions', (
    tester,
  ) async {
    await mount(tester, const BadgeTintDemo());
    expect(find.byType(Slider), findsNothing);
    expect(tester.getSize(find.byType(BadgeTintDemo)).width, 384);
    expect(tester.getSize(find.byType(LiquidBadge)), const Size(96, 22));

    await mount(tester, const BadgeInlineDemo());
    final desktop = tester.getSize(find.byType(BadgeInlineDemo));
    expect(desktop.width, 448);
    expect(find.byType(LiquidBadge), findsOneWidget);
    expect(find.byType(InkWell), findsNothing);
    await mount(tester, const BadgeInlineDemo(), width: 277);
    final mobile = tester.getSize(find.byType(BadgeInlineDemo));
    expect(mobile.width, 277);
    expect(mobile.height, greaterThan(desktop.height));
  });
}
