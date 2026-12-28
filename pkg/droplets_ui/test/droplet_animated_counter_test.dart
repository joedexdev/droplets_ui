import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_animated_counter.dart';

String _money(num v) {
  final fixed = v.toStringAsFixed(2);
  final parts = fixed.split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    final remaining = intPart.length - i;
    buf.write(intPart[i]);
    if (remaining > 1 && (remaining - 1) % 3 == 0) buf.write(',');
  }
  return '\$$buf.${parts[1]}';
}

String _arabic(num v) {
  const latin = '0123456789';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final s = v.toString();
  return s.split('').map((c) {
    final i = latin.indexOf(c);
    return i < 0 ? c : arabic[i];
  }).join();
}

Widget _host(
  num value, {
  String Function(num)? formatter,
  TextStyle? style,
  bool reduced = false,
  Duration duration = const Duration(milliseconds: 400),
  VoidCallback? onEnd,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Center(
      child: DropletAnimatedCounter(
        value: value,
        formatter: formatter,
        style: style ?? const TextStyle(fontSize: 60, height: 1),
        duration: duration,
        onEnd: onEnd,
      ),
    ),
  ),
);

void main() {
  testWidgets('digit columns roll and settle on the formatted value', (
    tester,
  ) async {
    await tester.pumpWidget(_host(12));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('12'), findsOneWidget);

    await tester.pumpWidget(_host(25));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    // Mid-roll: at least one digit column is between values.
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byType(DropletAnimatedCounter),
        matching: find.byType(CustomPaint),
      ),
    );
    final cells = (paint.painter as dynamic).cells as Map;
    expect(cells.values.any((c) => c.roll != c.roll.floorToDouble()), isTrue);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('25'), findsOneWidget);
    expect(find.bySemanticsLabel('12'), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('9 → 10 rolls the units and fades a new tens column in', (
    tester,
  ) async {
    await tester.pumpWidget(_host(9));
    await tester.pumpAndSettle();
    final initialWidth = tester.getSize(find.byType(DropletAnimatedCounter));
    await tester.pumpWidget(_host(10));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('10'), findsOneWidget);
    expect(
      tester.getSize(find.byType(DropletAnimatedCounter)).width,
      greaterThan(initialWidth.width),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps sign, currency and separators aligned across a roll', (
    tester,
  ) async {
    await tester.pumpWidget(_host(1299, formatter: _money));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(r'$1,299.00'), findsOneWidget);
    final initialWidth = tester.getSize(find.byType(DropletAnimatedCounter));
    await tester.pumpWidget(_host(1300, formatter: _money));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(r'$1,300.00'), findsOneWidget);
    // Same column count: the width does not jump when only digits roll.
    expect(
      tester.getSize(find.byType(DropletAnimatedCounter)).width,
      initialWidth.width,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('negative values keep the sign while digits roll', (
    tester,
  ) async {
    await tester.pumpWidget(_host(-5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(-6));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('-6'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('decimals roll the fractional column', (tester) async {
    await tester.pumpWidget(_host(1.5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(1.6));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('1.6'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('locale digits render and are announced', (tester) async {
    await tester.pumpWidget(_host(8, formatter: _arabic));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(9, formatter: _arabic));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('٩'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid reversals retarget without leaving stale content', (
    tester,
  ) async {
    await tester.pumpWidget(_host(5));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_host(9));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(_host(3));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('3'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion snaps to the final value', (tester) async {
    await tester.pumpWidget(_host(4, reduced: true));
    await tester.pumpWidget(_host(7, reduced: true));
    await tester.pump();
    expect(find.bySemanticsLabel('7'), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('onEnd fires once per completed roll', (tester) async {
    var ends = 0;
    await tester.pumpWidget(_host(0, onEnd: () => ends++));
    await tester.pumpAndSettle();
    expect(ends, 0);
    await tester.pumpWidget(_host(1, onEnd: () => ends++));
    await tester.pumpAndSettle();
    expect(ends, 1);
    await tester.pumpWidget(_host(2, onEnd: () => ends++));
    await tester.pumpAndSettle();
    expect(ends, 2);
  });
}
