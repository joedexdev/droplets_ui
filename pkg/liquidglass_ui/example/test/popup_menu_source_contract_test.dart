import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
// Internal render marker lets the regression measure the painted panel and not its menu-row label.
// ignore: implementation_imports
import 'package:liquidglass_ui/src/controls/liquid_popup_route.dart'
    show LiquidPopupPanelMarker;
import 'package:liquidglass_ui_example/catalog_remaining_variants/menu_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/menu_options_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/menu_sides_demo.dart';

Widget host(Widget child) => WidgetsApp(
  color: const Color(0xffeeeeee),
  textStyle: const TextStyle(fontFamily: 'Geist', fontSize: 15),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: Center(child: child),
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Geist',
    )..addFont(rootBundle.load('assets/fonts/Geist.ttf'))).load();
  });
  testWidgets(
    'centered menu and its sidecar stay on the source side at the lower viewport edge',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(680, 520);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(const MenuBasicDemo()));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(LiquidIconButton));
      await tester.pumpAndSettle();
      final mainPanel = tester.getRect(
        find.byType(LiquidPopupPanelMarker).first,
      );
      expect(mainPanel.width, closeTo(176, 1));
      expect(mainPanel.center.dx, closeTo(340, 1));
      await tester.tap(find.text('Move to'));
      await tester.pumpAndSettle();
      expect(find.text('Favourites'), findsOneWidget);
      final sidecar = tester.getRect(find.byType(LiquidPopupPanelMarker).last);
      expect(sidecar.width, closeTo(176, 1));
      expect(sidecar.left - mainPanel.right, closeTo(8, 1));
      expect(520 - sidecar.bottom, closeTo(8, 1));
    },
  );
  testWidgets(
    'all four directional menus retain authored size, center and gap',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(680, 600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(const MenuSidesDemo()));
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        final trigger = find.byType(LiquidIconButton).at(i),
            a = tester.getRect(trigger);
        final arrow = find.descendant(
          of: trigger,
          matching: find.byType(RotatedBox),
        );
        expect(
          tester.getSize(arrow),
          const Size.square(16),
          reason: '48px trigger must leave its 16px arrow visible',
        );
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        final p = tester.getRect(find.byType(LiquidPopupPanelMarker).first);
        expect(p.width, closeTo(176, 1));
        expect(p.height, closeTo(132, 1));
        final (gap, centerError) = switch (i) {
          0 => (a.top - p.bottom, a.center.dx - p.center.dx),
          1 => (a.left - p.right, a.center.dy - p.center.dy),
          2 => (p.left - a.right, a.center.dy - p.center.dy),
          _ => (p.top - a.bottom, a.center.dx - p.center.dx),
        };
        expect(gap, closeTo(8, 1));
        expect(centerError, closeTo(0, 1));
        await tester.tap(find.text('Rename'));
        await tester.pumpAndSettle();
        expect(find.text('Rename'), findsNothing);
      }
    },
  );
  testWidgets(
    'View options exposes the actual checkbox and radio state on their menu rows',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(680, 520);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(const MenuOptionsDemo()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();
      for (final (label, role) in [
        ('Preview', ui.SemanticsRole.menuItemCheckbox),
        ('Date modified', ui.SemanticsRole.menuItemRadio),
      ]) {
        final target = find.text(label);
        final before = tester.getSemantics(target).getSemanticsData();
        expect(before.role, role);
        expect(before.flagsCollection.isChecked, ui.CheckedState.isFalse);
        await tester.tap(target);
        await tester.pumpAndSettle();
        final after = tester.getSemantics(target).getSemanticsData();
        expect(after.role, role);
        expect(after.flagsCollection.isChecked, ui.CheckedState.isTrue);
      }
    },
  );
}
