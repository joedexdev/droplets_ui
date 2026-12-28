import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_popup_menu_button.dart';

void main() {
  testWidgets(
    'centered popup follows actual trigger and content size, not a fixed offset',
    (tester) async {
      for (final placement in DropletPopupMenuPosition.values) {
        const trigger = ValueKey('trigger');
        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xff222222),
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, _) => builder(context),
            ),
            home: Center(
              child: DropletPopupMenuButton<int>(
                position: placement,
                alignment: Alignment.center,
                offset: Offset(
                  0,
                  placement == DropletPopupMenuPosition.under ? 12 : 0,
                ),
                menuPadding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 176),
                itemBuilder: (_) => const [
                  DropletPopupMenuItem(
                    value: 1,
                    height: 82,
                    child: Text('Unusual height'),
                  ),
                ],
                child: const SizedBox(
                  key: trigger,
                  width: 117,
                  height: 52,
                  child: Center(child: Text('Open menu')),
                ),
              ),
            ),
          ),
        );
        final anchor = tester.getRect(find.byKey(trigger));
        await tester.tap(find.byKey(trigger));
        await tester.pumpAndSettle();
        final panel = tester.getRect(find.byType(DropletPopupMenuItem<int>));
        expect(panel.center.dx, closeTo(anchor.center.dx, .01));
        if (placement == DropletPopupMenuPosition.over) {
          expect(panel.center.dy, closeTo(anchor.center.dy, .01));
        } else {
          expect(panel.top, closeTo(anchor.bottom + 12, .01));
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    },
  );
  testWidgets(
    'WidgetsApp opens a local RTL popup, skips disabled items, and restores its launcher',
    (tester) async {
      final picked = <int>[];
      var cancelled = 0;
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xff000000),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Align(
              alignment: Alignment.topRight,
              child: DropletPopupMenuButton<int>(
                tooltip: 'Actions',
                onSelected: picked.add,
                onCanceled: () => cancelled++,
                itemBuilder: (_) => const [
                  DropletPopupMenuItem(value: 1, child: Text('One')),
                  DropletPopupMenuItem(
                    value: 2,
                    enabled: false,
                    child: Text('Two'),
                  ),
                  DropletPopupMenuItem(value: 3, child: Text('Three')),
                ],
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        Directionality.of(tester.element(find.text('Three'))),
        TextDirection.rtl,
      );
      await tester.tap(find.text('Two'));
      await tester.pump();
      expect(picked, isEmpty);
      // A pointer opening the list does not select or paint its first action.
      final firstAction = Focus.of(tester.element(find.text('One')));
      expect(firstAction.hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(firstAction.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(picked, [3]);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(cancelled, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        find.text('One'),
        findsOneWidget,
        reason: 'Focus returns to the launcher after closing',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Three'), findsNothing);
    },
  );
}
