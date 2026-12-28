import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_animated_swap.dart';

Widget _host(
  Widget child, {
  bool reduced = false,
  Duration duration = const Duration(milliseconds: 400),
  VoidCallback? onEnd,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Center(
      child: DropletAnimatedSwap(
        duration: duration,
        onEnd: onEnd,
        child: child,
      ),
    ),
  ),
);

void main() {
  testWidgets('a child change cross-fades and settles on the new child', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const Text('One', key: ValueKey('One'))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(const Text('Two', key: ValueKey('Two'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    expect(find.text('Two'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('One'), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('only the current child is interactive and announced', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(
        TextButton(
          key: const ValueKey('old'),
          onPressed: () => taps++,
          child: const Text('One'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(TextButton(onPressed: () {}, child: const Text('Two'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // The outgoing child is excluded from semantics and hit testing.
    expect(
      find.descendant(
        of: find.byType(DropletAnimatedSwap),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('One'), findsNothing);
    expect(find.bySemanticsLabel('Two'), findsOneWidget);
    // Tapping the current child works even mid-transition.
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(taps, 0); // 'Two' has its own no-op handler.
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyed arbitrary children animate', (tester) async {
    await tester.pumpWidget(
      _host(
        Container(
          key: const ValueKey('a'),
          width: 40,
          height: 40,
          color: Colors.blue,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(
        Container(
          key: const ValueKey('b'),
          width: 60,
          height: 60,
          color: Colors.red,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpAndSettle();
    expect(tester.widget<Container>(find.byType(Container)).color, Colors.red);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a same-typed rebuild does not animate', (tester) async {
    await tester.pumpWidget(_host(const Text('Same', key: ValueKey('Same'))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(const Text('Same', key: ValueKey('Same'))));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('rapid replacement retargets and settles without stale content', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const Text('A', key: ValueKey('A'))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(const Text('B', key: ValueKey('B'))));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpWidget(_host(const Text('C', key: ValueKey('C'))));
    await tester.pumpAndSettle();
    expect(find.text('C'), findsOneWidget);
    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion snaps to the new child', (tester) async {
    await tester.pumpWidget(
      _host(const Text('One', key: ValueKey('One')), reduced: true),
    );
    await tester.pumpWidget(
      _host(const Text('Two', key: ValueKey('Two')), reduced: true),
    );
    await tester.pump();
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('One'), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('onEnd fires once per completed swap', (tester) async {
    var ends = 0;
    await tester.pumpWidget(
      _host(const Text('One', key: ValueKey('One')), onEnd: () => ends++),
    );
    await tester.pumpAndSettle();
    expect(ends, 0);
    await tester.pumpWidget(
      _host(const Text('Two', key: ValueKey('Two')), onEnd: () => ends++),
    );
    await tester.pumpAndSettle();
    expect(ends, 1);
    await tester.pumpWidget(
      _host(const Text('Three', key: ValueKey('Three')), onEnd: () => ends++),
    );
    await tester.pumpAndSettle();
    expect(ends, 2);
  });
}
