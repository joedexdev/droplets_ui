import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

Widget _host(
  num value, {
  String Function(num)? formatter,
  bool reduced = false,
  bool accessibleNavigation = false,
  bool enabled = true,
  bool themeMotion = true,
  Duration? duration,
  bool follow = false,
  VoidCallback? onEnd,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: DropletTheme(
    data: DropletThemeData(
      motion: themeMotion ? DropletMotion.elastic : DropletMotion.none,
    ),
    child: MediaQuery(
      data: MediaQueryData(
        disableAnimations: reduced,
        accessibleNavigation: accessibleNavigation,
      ),
      child: TickerMode(
        enabled: enabled,
        child: Center(
          child: DropletAnimatedCounter(
            value: value,
            formatter: formatter,
            duration: duration ?? const Duration(milliseconds: 970),
            follow: follow,
            onEnd: onEnd,
            style: const TextStyle(fontSize: 60, height: 1),
          ),
        ),
      ),
    ),
  ),
);

double _firstRoll(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byType(DropletAnimatedCounter),
      matching: find.byType(CustomPaint),
    ),
  );
  final cells = (paint.painter as dynamic).cells as Map;
  return ((cells.values.first as dynamic).roll as num).toDouble();
}

void main() {
  testWidgets('reference timing is the default and idle has no ticker', (
    tester,
  ) async {
    const widget = DropletAnimatedCounter(value: 12);
    expect(widget.duration, const Duration(milliseconds: 970));
    expect(widget.curve, const Cubic(0.35, -0.02, 0.43, 1));
    expect(widget.follow, isFalse);

    await tester.pumpWidget(_host(12));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('12'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);

    var ends = 0;
    await tester.pumpWidget(_host(13, onEnd: () => ends++));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('13'), findsOneWidget);
    expect(ends, 1);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('follow reverses the drum while the default rolls onward', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(5, duration: const Duration(milliseconds: 970), follow: true),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(4, duration: const Duration(milliseconds: 970), follow: true),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final down = _firstRoll(tester);
    expect(down, lessThan(5));
    expect(down, greaterThanOrEqualTo(4));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('4'), findsOneWidget);

    await tester.pumpWidget(
      _host(5, duration: const Duration(milliseconds: 970)),
    );
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      _host(4, duration: const Duration(milliseconds: 970)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final onward = _firstRoll(tester);
    expect(onward, greaterThan(5));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('4'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('rapid updates carry the drum and complete once', (tester) async {
    var ends = 0;
    await tester.pumpWidget(
      _host(
        0,
        duration: const Duration(milliseconds: 970),
        onEnd: () => ends++,
      ),
    );
    await tester.pumpAndSettle();
    expect(ends, 0);

    await tester.pumpWidget(
      _host(
        9,
        duration: const Duration(milliseconds: 970),
        onEnd: () => ends++,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    final during = _firstRoll(tester);
    expect(during, greaterThan(0));
    expect(during, lessThan(9));
    expect(ends, 0);

    await tester.pumpWidget(
      _host(
        8,
        duration: const Duration(milliseconds: 970),
        onEnd: () => ends++,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final carried = _firstRoll(tester);
    expect(carried, greaterThan(during - 1.5));
    expect(carried, lessThan(during + 3));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('8'), findsOneWidget);
    expect(ends, 1);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('growth adds a leading drum and settles on the new width', (
    tester,
  ) async {
    await tester.pumpWidget(_host(99));
    await tester.pumpAndSettle();
    final before = tester.getSize(find.byType(DropletAnimatedCounter)).width;
    await tester.pumpWidget(_host(100));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('100'), findsOneWidget);
    final after = tester.getSize(find.byType(DropletAnimatedCounter)).width;
    expect(after, greaterThan(before));
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disabling TickerMode mid-roll snaps and stops ticking', (
    tester,
  ) async {
    await tester.pumpWidget(_host(12));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(25));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    await tester.pumpWidget(_host(25, enabled: false));
    await tester.pump();
    expect(find.bySemanticsLabel('25'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.pumpWidget(_host(30, enabled: false));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.bySemanticsLabel('30'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'system reduced motion, accessible navigation, theme and zero duration snap',
    (tester) async {
      await tester.pumpWidget(_host(4, reduced: true));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_host(7, reduced: true));
      await tester.pump();
      expect(find.bySemanticsLabel('7'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(_host(4, accessibleNavigation: true));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_host(7, accessibleNavigation: true));
      await tester.pump();
      expect(find.bySemanticsLabel('7'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(_host(4, themeMotion: false));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_host(7, themeMotion: false));
      await tester.pump();
      expect(find.bySemanticsLabel('7'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);

      await tester.pumpWidget(_host(4, duration: Duration.zero));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_host(7, duration: Duration.zero));
      await tester.pump();
      expect(find.bySemanticsLabel('7'), findsOneWidget);
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
