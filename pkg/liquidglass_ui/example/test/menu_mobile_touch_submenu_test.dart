import 'package:liquidglass_ui/liquidglass_ui.dart' show LiquidSubmenuButton;

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/menu_basic_demo.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('MenuBasicDemo keeps submenu open after focus + touch tap race', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393 * 2, 852 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(
          size: Size(393, 852),
          devicePixelRatio: 2.0,
          disableAnimations: true,
        ),
        child: MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: MenuBasicDemo()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open parent menu via touch.
    final moreCenter = tester.getCenter(find.byIcon(Icons.more_horiz));
    final g1 = await tester.startGesture(
      moreCenter,
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(const Duration(milliseconds: 32));
    await g1.up();
    await tester.pumpAndSettle();

    expect(find.text('Move to'), findsOneWidget);

    // Simulate web touch semantics sequence: focus arrives right before click,
    // arming hoverOpenDelay, then tap opens the submenu before the delay fires.
    final submenu = tester.widget<LiquidSubmenuButton>(
      find.byType(LiquidSubmenuButton),
    );
    final moveNode = Focus.of(tester.element(find.text('Move to')));
    moveNode.requestFocus();
    await tester.pump();

    final moveRect = tester.getRect(find.text('Move to'));
    final g2 = await tester.startGesture(
      moveRect.center,
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(const Duration(milliseconds: 32));
    await g2.up();
    await tester.pump();
    expect(find.text('Favourites'), findsOneWidget);

    // Wait past hoverOpenDelay (180ms): submenu must remain open and visible.
    await tester.pump(
      submenu.hoverOpenDelay + const Duration(milliseconds: 100),
    );
    await tester.pumpAndSettle();
    expect(find.text('Favourites'), findsOneWidget);
    expect(find.text('Archive'), findsOneWidget);
  });
}
