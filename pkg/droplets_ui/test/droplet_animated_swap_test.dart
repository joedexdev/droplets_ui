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
