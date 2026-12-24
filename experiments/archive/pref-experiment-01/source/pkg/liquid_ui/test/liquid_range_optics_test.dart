import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_ui/liquid_ui.dart';
import 'package:liquid_ui/src/controls/liquid_reference_track.dart';
import 'package:material_ui/material_ui.dart';

const _values = RangeValues(2, 8);
Finder get _range => find.byType(RangeSlider);
ReferenceRangeGlass _glass(WidgetTester tester) =>
    tester.widget<ReferenceRangeGlass>(find.byType(ReferenceRangeGlass));
Offset _global(WidgetTester tester, Offset local) =>
    tester.getTopLeft(find.byType(ReferenceRangeGlass)) + local;

Widget _host({
  RangeValues values = _values,
  ValueChanged<RangeValues>? changed,
  ValueChanged<RangeValues>? started,
  ValueChanged<RangeValues>? ended,
  TextDirection direction = TextDirection.ltr,
  LiquidMotion motion = LiquidMotion.none,
  SliderThemeData? sliderTheme,
  bool accessibleNavigation = false,
}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(accessibleNavigation: accessibleNavigation),
    child: child!,
  ),
  home: Scaffold(
    body: Center(
      child: Directionality(
        textDirection: direction,
        child: SliderTheme(
          data: sliderTheme ?? const SliderThemeData(),
          child: SizedBox(
            width: 320,
            child: LiquidRangeSlider(
              values: values,
              min: 0,
              max: 10,
              divisions: 10,
              labels: RangeLabels('${values.start}', '${values.end}'),
              semanticFormatterCallback: (v) => '${v.round()} units',
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              activeColor: Colors.green,
              inactiveColor: Colors.grey,
              motion: motion,
              onChanged: changed,
              onChangeStart: started,
              onChangeEnd: ended,
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'accessible navigation snaps range lenses while preserving proposals',
    (tester) async {
      final changes = <RangeValues>[];
      await tester.pumpWidget(
        _host(
          changed: changes.add,
          motion: LiquidMotion.elastic,
          accessibleNavigation: true,
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        _global(tester, _glass(tester).track.start),
      );
      try {
        await gesture.moveBy(const Offset(25, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        expect(changes, isNotEmpty);
        expect(tester.widget<RangeSlider>(_range).values, _values);
        expect(_glass(tester).start.press, 1);
        expect(_glass(tester).end.press, 0);
      } finally {
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_glass(tester).start.press, 0);
    },
  );

  testWidgets('optical press frames retain the native range configuration', (
    tester,
  ) async {
    final changes = <RangeValues>[];
    await tester.pumpWidget(
      _host(changed: changes.add, motion: LiquidMotion.elastic),
    );
    await tester.pumpAndSettle();
    final initial = _glass(tester);
    final gesture = await tester.startGesture(
      _global(tester, initial.track.start),
    );
    try {
      await gesture.moveBy(const Offset(25, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      var native = tester.widget<RangeSlider>(_range);
      var replacements = 0;
      var visualUpdates = 0;
      var previousPress = _glass(tester).start.press;
      final watch = Stopwatch()..start();
      for (var frame = 0; frame < 24; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        final next = tester.widget<RangeSlider>(_range);
        if (!identical(native, next)) replacements++;
        native = next;
        final press = _glass(tester).start.press;
        if (press != previousPress) visualUpdates++;
        previousPress = press;
      }
      watch.stop();
      // Operation-count and controlled-clock wall-time witness, not GPU timing.
      // ignore: avoid_print
      print(
        'RANGE_PRESS_FRAMES nativeReplacements=$replacements '
        'visualUpdates=$visualUpdates elapsedUs=${watch.elapsedMicroseconds}',
      );
      expect(visualUpdates, greaterThan(10));
      expect(changes, isNotEmpty);
      expect(_glass(tester).track, initial.track);
      expect(
        replacements,
        0,
        reason: 'Decorative spring frames must not rebuild native input.',
      );
    } finally {
      await gesture.cancel();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  for (final direction in TextDirection.values) {
    testWidgets(
      'native interval geometry, thumb selection and controlled rejection ($direction)',
      (tester) async {
        final requests = <RangeValues>[],
            starts = <RangeValues>[],
            ends = <RangeValues>[];
        final semantics = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            _host(
              direction: direction,
              changed: requests.add,
              started: starts.add,
              ended: ends.add,
            ),
          );
          await tester.pumpAndSettle();
          final initial = _glass(tester);
          expect(initial.track.rect.height, 12);
          expect(initial.track.rect.left, greaterThanOrEqualTo(12));
          expect(initial.track.rect.right, lessThanOrEqualTo(308));
          expect(initial.start.rect.width, 132 * 12 / 32);
          expect(initial.end.rect.height, 68 * 12 / 32);
          expect(initial.start.rect.center, initial.track.start);
          expect(initial.end.rect.center, initial.track.end);
          expect(initial.track.active, Colors.green);
          expect(initial.track.inactive, Colors.grey);
          expect(
            initial.track.interval.left,
            closeTo(
              direction == TextDirection.ltr
                  ? initial.track.start.dx
                  : initial.track.end.dx,
              1e-6,
            ),
          );
          expect(
            initial.track.interval.right,
            closeTo(
              direction == TextDirection.ltr
                  ? initial.track.end.dx
                  : initial.track.start.dx,
              1e-6,
            ),
          );
          expect(
            tester.widget<RangeSlider>(_range).labels,
            const RangeLabels('2.0', '8.0'),
          );
          expect(
            tester.widget<RangeSlider>(_range).semanticFormatterCallback!(2),
            '2 units',
          );
          final sign = direction == TextDirection.ltr ? 1.0 : -1.0;
          final first = _global(tester, initial.track.start);
          final g = await tester.startGesture(first);
          await g.moveBy(Offset(sign * 25, 0));
          await tester.pumpAndSettle();
          final held = _glass(tester);
          expect(held.start.press, 1);
          expect(held.end.press, 0);
          expect(held.startOnTop, isTrue);
          expect(held.start.rect.width, 245 * 12 / 32);
          expect(
            held.track,
            initial.track,
            reason: 'Unaccepted requests cannot move the optical interval',
          );
          expect(requests, isNotEmpty);
          expect(requests.last.end, 8);
          expect(requests.last.start, greaterThan(2));
          await g.up();
          await tester.pumpAndSettle();
          expect(_glass(tester).start.press, 0);
          expect(starts, isNotEmpty);
          expect(ends, isNotEmpty);

          final endCenter = _global(tester, initial.track.end);
          final endGesture = await tester.startGesture(endCenter);
          await endGesture.moveBy(Offset(-sign * 25, 0));
          await tester.pumpAndSettle();
          expect(_glass(tester).start.press, 0);
          expect(_glass(tester).end.press, 1);
          expect(_glass(tester).startOnTop, isFalse);
          expect(requests.last.start, 2);
          expect(requests.last.end, lessThan(8));
          await endGesture.up();
          await tester.pumpAndSettle();

          // The native thumb focus/keyboard contract survives the custom paint.
          final beforeKeys = requests.length;
          await tester.sendKeyEvent(
            direction == TextDirection.ltr
                ? LogicalKeyboardKey.arrowRight
                : LogicalKeyboardKey.arrowLeft,
          );
          expect(requests.length, greaterThan(beforeKeys));
          expect(tester.widget<RangeSlider>(_range).values, _values);
          await tester.pumpWidget(
            _host(
              values: const RangeValues(3, 7),
              direction: direction,
              changed: requests.add,
            ),
          );
          await tester.pumpAndSettle();
          final accepted = _glass(tester);
          expect(
            accepted.track.interval.width,
            lessThan(initial.track.interval.width),
          );
          // Rect.fromCenter can round the two endpoints by one double ULP.
          expect(
            (accepted.start.rect.center - accepted.track.start).distance,
            lessThan(1e-9),
          );
          expect(
            (accepted.end.rect.center - accepted.track.end).distance,
            lessThan(1e-9),
          );
          final count = requests.length;
          await tester.pumpWidget(_host(direction: direction));
          await tester.pumpAndSettle();
          expect(_glass(tester).enabled, isFalse);
          expect(tester.widget<RangeSlider>(_range).onChanged, isNull);
          await tester.tap(_range);
          expect(requests.length, count);
          expect(tester.takeException(), isNull);
        } finally {
          semantics.dispose();
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
  }

  testWidgets('native custom arbitration determines the expanding thumb', (
    tester,
  ) async {
    final calls = <RangeValues>[];
    await tester.pumpWidget(
      _host(
        changed: calls.add,
        sliderTheme: SliderThemeData(
          thumbSelector: (
            direction,
            values,
            tapValue,
            thumbSize,
            trackSize,
            dx,
          ) => Thumb.end,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final initial = _glass(tester);
    // Touch nearest start, but the native theme explicitly selects end.
    final gesture = await tester.startGesture(
      _global(tester, initial.track.start),
    );
    await gesture.moveBy(const Offset(30, 0));
    await tester.pumpAndSettle();
    expect(_glass(tester).end.press, 1);
    expect(_glass(tester).start.press, 0);
    expect(_glass(tester).startOnTop, isFalse);
    expect(calls, isNotEmpty);
    expect(calls.last.start, 2);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(_glass(tester).end.press, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('coincident thumbs have no invented selected interval', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(values: const RangeValues(5, 5), changed: (_) {}),
    );
    await tester.pumpAndSettle();
    final glass = _glass(tester);
    expect(glass.track.interval.width, 0);
    expect(glass.start.rect.center, glass.end.rect.center);
    expect(find.byKey(const ValueKey('range-lens-start')), findsOneWidget);
    expect(find.byKey(const ValueKey('range-lens-end')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
