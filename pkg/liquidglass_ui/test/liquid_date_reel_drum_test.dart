import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

Finder _drum(String field) =>
    find.byKey(ValueKey('liquid-date-reel-drum-$field'));

Finder _column(String label) => find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.label == label,
);

Widget _host(
  DateTime value,
  ValueChanged<DateTime>? onChanged, {
  double width = 340,
  bool reduced = false,
  LiquidDateReelMode mode = LiquidDateReelMode.time,
  DateTime? minimumDate,
  DateTime? maximumDate,
  int minuteInterval = 5,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: LiquidDateReel(
            value: value,
            onChanged: onChanged,
            mode: mode,
            minimumDate: minimumDate,
            maximumDate: maximumDate,
            minuteInterval: minuteInterval,
            use24HourFormat: true,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('drum height and projected neighboring row hit testing', (
    tester,
  ) async {
    final changes = <DateTime>[];
    final value = DateTime.utc(2026, 12, 8, 12, 20);
    await tester.pumpWidget(_host(value, changes.add, reduced: true));
    final wheel = _drum('minute');
    const radius = 3.36 * 36;
    expect(tester.getSize(wheel).height, closeTo(radius * 2, .001));
    final center = tester.getCenter(wheel);
    // The row above/below the band is at R*sin(20°), not a flat row height.
    final adjacentY = radius * math.sin(math.pi / 9);
    await tester.tapAt(center + Offset(0, adjacentY));
    await tester.pumpAndSettle();
    expect(changes, [DateTime.utc(2026, 12, 8, 12, 25)]);
    // Caller rejected the change. A second identical tap must request 25,
    // rather than advance from the rejected local preview to 30.
    await tester.tapAt(center + Offset(0, adjacentY));
    await tester.pumpAndSettle();
    expect(changes, [
      DateTime.utc(2026, 12, 8, 12, 25),
      DateTime.utc(2026, 12, 8, 12, 25),
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('direct manipulation wraps unrestricted minutes without carry', (
    tester,
  ) async {
    var value = DateTime.utc(2026, 12, 8, 12, 55);
    final changes = <DateTime>[];
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) => _host(value, (next) {
          changes.add(next);
          setState(() => value = next);
        }, reduced: true),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(_drum('minute')),
    );
    await gesture.moveBy(const Offset(0, -42));
    await tester.pump();
    expect(changes, isEmpty);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(changes, [DateTime.utc(2026, 12, 8, 12)]);
    expect(value.hour, 12);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'bounded year stretches and settles without out-of-range result',
    (tester) async {
      final changes = <DateTime>[];
      final value = DateTime.utc(2024, 6, 15);
      await tester.pumpWidget(
        _host(
          value,
          changes.add,
          mode: .date,
          minimumDate: DateTime.utc(2024),
          maximumDate: DateTime.utc(2026, 12, 31),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(_drum('year')),
      );
      await gesture.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(changes, isEmpty);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wheel gestures settle once and hardware digits select real value',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final changes = <DateTime>[];
      var value = DateTime.utc(2026, 12, 8, 12, 20);
      try {
        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) => _host(value, (next) {
              changes.add(next);
              setState(() => value = next);
            }, reduced: true),
          ),
        );
        final center = tester.getCenter(_drum('minute'));
        tester.binding.handlePointerEvent(
          PointerScrollEvent(
            position: center,
            kind: ui.PointerDeviceKind.mouse,
            scrollDelta: const Offset(0, 60),
          ),
        );
        await tester.pump();
        expect(changes, isEmpty);
        await tester.pumpAndSettle();
        expect(value.minute, 25);
        await tester.tapAt(center);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit3, character: '3');
        await tester.sendKeyEvent(LogicalKeyboardKey.digit5, character: '5');
        await tester.pumpAndSettle();
        expect(value.minute, 35);
        expect(changes.map((v) => v.minute), [25, 35]);
        final node = tester.getSemantics(_column('Minute'));
        expect(node.getSemanticsData().value, '35');
        expect(
          node.getSemanticsData().hasAction(ui.SemanticsAction.increase),
          isTrue,
        );
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets('entrance and external presets never emit unsolicited changes', (
    tester,
  ) async {
    var value = DateTime.utc(2026, 12, 8, 12, 20);
    final changes = <DateTime>[];
    late StateSetter update;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          update = setState;
          return _host(value, changes.add, width: 520, mode: .dateAndTime);
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(
      tester.getCenter(_drum('year')).dy,
      tester.getCenter(_drum('minute')).dy,
    );
    update(() => value = DateTime.utc(2026, 12, 14, 9, 45));
    await tester.pumpAndSettle();
    expect(changes, isEmpty);
    expect(tester.widget<Semantics>(_column('Minute')).properties.value, '45');
    expect(tester.takeException(), isNull);
  });
}
