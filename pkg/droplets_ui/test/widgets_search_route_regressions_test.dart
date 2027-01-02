import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/widgets.dart';

void main() {
  testWidgets(
    'search overlay follows the trigger’s local RTL direction and edge',
    (tester) async {
      final controller = DropletSearchController();
      const panelColor = Color(0xff135790);
      const trigger = ValueKey('rtl-trigger');
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xff111111),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
          home: Stack(
            children: [
              Positioned(
                top: 60,
                right: 32,
                width: 200,
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: DropletSearchAnchor(
                    searchController: controller,
                    isFullScreen: false,
                    viewConstraints: const BoxConstraints.tightFor(
                      width: 360,
                      height: 200,
                    ),
                    viewBackgroundColor: panelColor,
                    builder: (_, _) => const SizedBox(
                      key: trigger,
                      height: 48,
                      child: Text('Find'),
                    ),
                    suggestionsBuilder: (_, _) => [const Text('Result')],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      final triggerEdge = tester.getTopRight(find.byKey(trigger)).dx;
      await tester.tap(find.byKey(trigger));
      await tester.pumpAndSettle();
      final result = find.text('Result');
      expect(result, findsOneWidget);
      expect(Directionality.of(tester.element(result)), TextDirection.rtl);
      final panel = find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == panelColor,
      );
      expect(tester.getTopRight(panel).dx, closeTo(triggerEdge, 1));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  testWidgets('closing the suggestion route uses the latest viewOnClose', (
    tester,
  ) async {
    final controller = DropletSearchController();
    var oldCalls = 0;
    var newCalls = 0;
    Widget app(VoidCallback onClose) => WidgetsApp(
      color: const Color(0xff111111),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      home: Center(
        child: DropletSearchAnchor(
          searchController: controller,
          isFullScreen: false,
          viewConstraints: const BoxConstraints.tightFor(
            width: 360,
            height: 200,
          ),
          viewOnClose: onClose,
          builder: (_, _) =>
              const SizedBox(height: 48, child: Text('Open search')),
          suggestionsBuilder: (_, _) => [const Text('Suggestion')],
        ),
      ),
    );
    try {
      await tester.pumpWidget(app(() => oldCalls++));
      await tester.tap(find.text('Open search'));
      await tester.pumpAndSettle();
      expect(find.text('Suggestion'), findsOneWidget);

      await tester.pumpWidget(app(() => newCalls++));
      await tester.pump();
      expect(controller.isOpen, isTrue);
      controller.closeView();
      await tester.pumpAndSettle();
      expect(newCalls, 1);
      expect(oldCalls, 0);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      controller.dispose();
    }
  });

  testWidgets(
    'owned controller outlives a closing overlay when anchor is removed',
    (tester) async {
      late DropletSearchController owned;
      Widget app(bool show) => WidgetsApp(
        color: const Color(0xff111111),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
        home: show
            ? DropletSearchAnchor(
                builder: (_, controller) {
                  owned = controller;
                  return const Text('Open');
                },
                suggestionsBuilder: (_, _) => [const Text('Closing overlay')],
              )
            : const SizedBox(),
      );
      await tester.pumpWidget(app(true));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      owned.closeView();
      await tester.pump();
      await tester.pumpWidget(app(false));
      expect(find.text('Closing overlay'), findsOneWidget);
      void listener() {}
      expect(() => owned.addListener(listener), returnsNormally);
      owned.removeListener(listener);
      await tester.pumpAndSettle();
      expect(find.text('Closing overlay'), findsNothing);
      expect(() => owned.addListener(listener), throwsFlutterError);
    },
  );
}
