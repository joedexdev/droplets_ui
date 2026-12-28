import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

Widget _host(Widget child) => MediaQuery(
  data: const MediaQueryData(),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: child),
  ),
);

void main() {
  testWidgets(
    'maintainState retains the same element and disables hidden interaction',
    (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      const marker = ValueKey('revealed-content');
      Widget demo(bool visible) => _host(
        DropletAnimatedReveal(
          visible: visible,
          maintainState: true,
          child: Focus(
            focusNode: focus,
            child: const Text('Detail', key: marker),
          ),
        ),
      );
      await tester.pumpWidget(demo(true));
      final original = tester.element(find.byKey(marker));
      await tester.pumpWidget(demo(false));
      await tester.pumpAndSettle();
      expect(
        tester.element(find.byKey(marker, skipOffstage: false)),
        same(original),
      );
      expect(focus.canRequestFocus, isFalse);
      await tester.pumpWidget(demo(true));
      await tester.pumpAndSettle();
      expect(tester.element(find.byKey(marker)), same(original));
      expect(focus.canRequestFocus, isTrue);
    },
  );

  testWidgets('unretained content is disposed after collapse', (tester) async {
    Widget demo(bool visible) => _host(
      DropletAnimatedReveal(visible: visible, child: const Text('Transient')),
    );
    await tester.pumpWidget(demo(true));
    await tester.pumpWidget(demo(false));
    await tester.pumpAndSettle();
    expect(find.text('Transient', skipOffstage: false), findsNothing);
  });

  testWidgets(
    'replacement supports a composited child without retaining outgoing focus',
    (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      Widget demo(bool first) => _host(
        DropletAnimatedSwap(
          child: RepaintBoundary(
            key: ValueKey(first),
            child: first
                ? Focus(focusNode: focus, child: const Text('First'))
                : const Text('Second'),
          ),
        ),
      );
      await tester.pumpWidget(demo(true));
      await tester.pumpWidget(demo(false));
      await tester.pump(const Duration(milliseconds: 100));
      expect(focus.canRequestFocus, isFalse);
      await tester.pumpAndSettle();
      expect(find.text('Second'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
