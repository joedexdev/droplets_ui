import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/src/controls/liquid_control_action.dart';

void main() {
  testWidgets('a visible plain hover tooltip cannot intercept its action', (
    tester,
  ) async {
    int taps = 0;
    const key = ValueKey('back action');
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xffffffff),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (ctx, _, _) => builder(ctx),
        ),
        home: Align(
          alignment: Alignment.topLeft,
          child: LiquidTooltip(
            label: 'Back',
            child: SizedBox(
              key: key,
              width: 56,
              height: 64,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
              ),
            ),
          ),
        ),
      ),
    );
    final action = tester.getRect(find.byKey(key));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(300, 250));
    await mouse.moveTo(action.center);
    await tester.pump(const Duration(milliseconds: 501));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Back'), findsOneWidget);
    expect(
      tester.getRect(find.text('Back')).top,
      greaterThanOrEqualTo(action.bottom),
    );
    // The actual Chromium pointer was (28,32). Hover alone must not
    // deactivate the underlying action or require a second click.
    await mouse.down(action.center);
    await mouse.up();
    await tester.pump();
    expect(taps, 1);
    await mouse.removePointer();
    await tester.pumpAndSettle();
  });
}
