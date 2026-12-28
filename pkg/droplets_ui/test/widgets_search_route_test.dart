import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/widgets.dart';

Widget host(Widget child) => WidgetsApp(
  color: const Color(0xff111111),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Align(
      alignment: Alignment.topRight,
      child: SizedBox(width: 240, child: child),
    ),
  ),
);

void main() {
  testWidgets(
    'delayed routes ignore stale results, selection changes and late disposal',
    (tester) async {
      final controller = DropletSearchController();
      final requests = <String, Completer<Iterable<Widget>>>{};
      var calls = 0;
      var closes = 0;
      await tester.pumpWidget(
        host(
          DropletSearchAnchor.bar(
            isFullScreen: false,
            searchController: controller,
            viewOnClose: () => closes++,
            suggestionsBuilder: (_, query) {
              calls++;
              return (requests[query.text] = Completer<Iterable<Widget>>())
                  .future;
            },
          ),
        ),
      );
      controller.openView();
      controller.openView();
      await tester.pumpAndSettle();
      final editor = find.byType(EditableText).last;
      await tester.enterText(editor, 'red');
      await tester.pump();
      await tester.enterText(editor, 'red sea');
      await tester.pump();
      requests['red sea']!.complete([const Text('Nuweiba')]);
      await tester.pumpAndSettle();
      expect(find.text('Nuweiba'), findsOneWidget);
      requests['red']!.complete([const Text('Old')]);
      controller.selection = const TextSelection.collapsed(offset: 1);
      await tester.pumpAndSettle();
      expect(find.text('Old'), findsNothing);
      expect(find.text('Nuweiba'), findsOneWidget);
      expect(calls, 3);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.isOpen, isFalse);
      expect(closes, 1);
      await tester.pumpWidget(const SizedBox());
      requests['']!.complete([const Text('Too late')]);
      await tester.pump();
      expect(controller.isAttached, isFalse);
      controller.text = 'Still mine';
      controller.dispose();
    },
  );

  testWidgets('controller replacement removes only its own route', (
    tester,
  ) async {
    final first = DropletSearchController(), second = DropletSearchController();
    Widget app(DropletSearchController controller) => host(
      DropletSearchAnchor(
        searchController: controller,
        builder: (_, _) => const Text('Find'),
        suggestionsBuilder: (_, _) => [const Text('Available')],
      ),
    );
    await tester.pumpWidget(app(first));
    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();
    expect(first.isOpen, isTrue);
    await tester.pumpWidget(app(second));
    await tester.pumpAndSettle();
    expect(find.text('Available'), findsNothing);
    expect(first.isAttached, isFalse);
    second.openView();
    await tester.pumpAndSettle();
    expect(find.text('Available'), findsOneWidget);
    await tester.tapAt(const Offset(5, 580));
    await tester.pumpAndSettle();
    expect(second.isOpen, isFalse);
    await tester.pumpWidget(const SizedBox());
    first.dispose();
    second.dispose();
  });
}
