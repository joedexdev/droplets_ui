import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show TextButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

Widget _host(
  Widget child, {
  bool reduced = false,
  bool enabled = true,
  bool themeMotion = true,
  Duration? duration,
  Curve? curve,
  VoidCallback? onEnd,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: DropletTheme(
    data: DropletThemeData(
      motion: themeMotion ? DropletMotion.elastic : DropletMotion.none,
    ),
    child: MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: TickerMode(
        enabled: enabled,
        child: Center(
          child: DropletAnimatedSwap(
            duration: duration,
            curve: curve,
            onEnd: onEnd,
            child: child,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('text swap uses staggered reference timing and idles after', (
    tester,
  ) async {
    var ends = 0;
    await tester.pumpWidget(_host(const Text('Play', key: ValueKey('play'))));
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(
      _host(const Text('Pause', key: ValueKey('pause')), onEnd: () => ends++),
    );
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    expect(find.bySemanticsLabel('Pause'), findsOneWidget);
    expect(find.bySemanticsLabel('Play'), findsNothing);
    expect(find.text('Play'), findsNothing);
    expect(find.text('Pause'), findsOneWidget);

    // 400 ms base + 4 letter delays = 440 ms.
    await tester.pump(const Duration(milliseconds: 380));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    expect(ends, 0);
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Play', skipOffstage: false), findsNothing);
    expect(ends, 1);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('non-text swap rises as one piece and excludes the outgoing', (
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
      _host(
        TextButton(
          key: const ValueKey('new'),
          onPressed: () {},
          child: const Text('Two'),
        ),
        duration: const Duration(milliseconds: 380),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    expect(
      find.descendant(
        of: find.byType(DropletAnimatedSwap),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('One'), findsNothing);
    expect(find.bySemanticsLabel('Two'), findsOneWidget);
    expect(find.text('One'), findsNothing);
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(taps, 0);
    expect(find.text('One', skipOffstage: false), findsNothing);
    expect(find.text('Two'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('explicit duration and curve are honoured', (tester) async {
    var ends = 0;
    await tester.pumpWidget(
      _host(
        const SizedBox(
          key: ValueKey('a'),
          width: 20,
          height: 20,
          child: Text('A'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(
        const SizedBox(
          key: ValueKey('b'),
          width: 20,
          height: 20,
          child: Text('B'),
        ),
        duration: const Duration(milliseconds: 100),
        curve: Curves.linear,
        onEnd: () => ends++,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    expect(ends, 0);
    await tester.pump(const Duration(milliseconds: 60));
    expect(ends, 1);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('rapid replacement restarts and reports only the latest end', (
    tester,
  ) async {
    var ends = 0;
    Widget text(String value) =>
        _host(Text(value, key: ValueKey(value)), onEnd: () => ends++);
    await tester.pumpWidget(text('A'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(text('B'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(ends, 0);
    await tester.pumpWidget(text('C'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(ends, 0);
    expect(find.bySemanticsLabel('C'), findsOneWidget);
    expect(find.bySemanticsLabel('B'), findsNothing);
    expect(find.bySemanticsLabel('A'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('C'), findsOneWidget);
    expect(find.text('A', skipOffstage: false), findsNothing);
    expect(find.text('B', skipOffstage: false), findsNothing);
    expect(ends, 1);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion, theme motion and TickerMode snap immediately', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const Text('One', key: ValueKey('one')), reduced: true),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(const Text('Two', key: ValueKey('two')), reduced: true),
    );
    await tester.pump();
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('One', skipOffstage: false), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(
      _host(const Text('One', key: ValueKey('one')), themeMotion: false),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(const Text('Two', key: ValueKey('two')), themeMotion: false),
    );
    await tester.pump();
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('One', skipOffstage: false), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);

    await tester.pumpWidget(
      _host(const Text('One', key: ValueKey('one')), enabled: false),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(const Text('Two', key: ValueKey('two')), enabled: false),
    );
    await tester.pump();
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('One', skipOffstage: false), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('disabling TickerMode mid-flight snaps and removes outgoing', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const Text('Play', key: ValueKey('play'))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(const Text('Pause', key: ValueKey('pause'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    await tester.pumpWidget(
      _host(const Text('Pause', key: ValueKey('pause')), enabled: false),
    );
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Play', skipOffstage: false), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
