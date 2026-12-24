import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

Finder _column(String label) => find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.label == label,
);

Finder _wheel(String label) =>
    find.byKey(ValueKey('liquid-date-reel-drum-${label.toLowerCase()}'));

Future<void> _step(
  WidgetTester tester,
  String label, {
  bool increase = true,
}) async {
  final node = tester.getSemantics(_column(label));
  final action = increase
      ? ui.SemanticsAction.increase
      : ui.SemanticsAction.decrease;
  expect(node.getSemanticsData().hasAction(action), isTrue);
  node.owner!.performAction(node.id, action);
  await tester.pumpAndSettle();
}

Widget _host(
  DateTime value,
  ValueChanged<DateTime>? onChanged, {
  LiquidDateReelMode mode = LiquidDateReelMode.date,
  DateTime? min,
  DateTime? max,
  bool twentyFour = true,
  int step = 1,
  bool reduced = false,
}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(
      devicePixelRatio: 1,
      disableAnimations: reduced,
      textScaler: TextScaler.linear(1.3),
    ),
    child: Center(
      child: SizedBox(
        width: 340,
        child: LiquidDateReel(
          value: value,
          onChanged: onChanged,
          mode: mode,
          minimumDate: min,
          maximumDate: max,
          use24HourFormat: twentyFour,
          minuteInterval: step,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'calendar wheels clamp leap day, honor bounds, and sync external changes',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final changes = <DateTime>[];
      var value = DateTime.utc(2024, 1, 31);
      final min = DateTime.utc(2024, 1, 15);
      final max = DateTime.utc(2025, 3, 10);
      late StateSetter update;
      try {
        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return _host(
                value,
                (next) {
                  changes.add(next);
                  setState(() => value = next);
                },
                min: min,
                max: max,
              );
            },
          ),
        );
        await _step(tester, 'Month');
        expect(value, DateTime.utc(2024, 2, 29));
        await _step(tester, 'Year');
        expect(value, DateTime.utc(2025, 2, 28));
        await _step(tester, 'Month');
        expect(value, max);
        final month = tester.getSemantics(_column('Month')).getSemanticsData();
        final day = tester.getSemantics(_column('Day')).getSemanticsData();
        expect(month.hasAction(ui.SemanticsAction.increase), isFalse);
        expect(day.hasAction(ui.SemanticsAction.increase), isFalse);
        update(() => value = min);
        await tester.pumpAndSettle();
        expect(changes, [
          DateTime.utc(2024, 2, 29),
          DateTime.utc(2025, 2, 28),
          max,
        ]);
        expect(
          tester.getSemantics(_column('Day')).getSemanticsData().value,
          '15',
        );
        expect(
          tester.getSemantics(_column('Month')).getSemanticsData().value,
          startsWith('Jan'),
        );
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'time reel keyboard, minute interval and twelve-hour period are controlled',
    (tester) async {
      final semantics = tester.ensureSemantics();
      var value = DateTime.utc(2026, 12, 8, 9, 30);
      final changes = <DateTime>[];
      try {
        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) => _host(
              value,
              (next) {
                changes.add(next);
                setState(() => value = next);
              },
              mode: .time,
              twentyFour: false,
              step: 15,
              reduced: true,
            ),
          ),
        );
        await _step(tester, 'AM or PM');
        expect(value, DateTime.utc(2026, 12, 8, 21, 30));
        // Center-row tap acquires native keyboard focus without changing value.
        await tester.tapAt(tester.getCenter(_wheel('Minute')));
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(value, DateTime.utc(2026, 12, 8, 21, 45));
        final data = tester.getSemantics(_column('Minute')).getSemanticsData();
        expect(data.value, '45');
        expect(data.hasAction(ui.SemanticsAction.increase), isFalse);
        expect(changes.length, 2);
        expect(tester.takeException(), isNull);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'native drag settles once and rejected controlled selection restores wheel',
    (tester) async {
      final changes = <DateTime>[];
      final value = DateTime.utc(2026, 12, 8, 12, 20);
      await tester.pumpWidget(_host(value, changes.add, mode: .time, step: 5));
      final wheel = _wheel('Minute');
      await tester.pumpAndSettle();
      const extent = 42.0;
      final gesture = await tester.startGesture(tester.getCenter(wheel));
      // Cross touch slop first, then move by a full item after recognition.
      await gesture.moveBy(Offset(0, -extent));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveBy(Offset(0, -extent * 1.2));
      await tester.pump(const Duration(milliseconds: 100));
      expect(changes, isEmpty);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(changes.length, 1);
      expect(changes.single, isNot(value));
      final first = changes.single;
      // A rejected controlled gesture must start from the same value again.
      await tester.tapAt(tester.getCenter(wheel) + const Offset(0, 35));
      await tester.pumpAndSettle();
      expect(changes.length, 2);
      expect(changes.last.minute, 25);
      expect(first, isNot(value));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('disabled reel exposes value without adjustment actions', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _host(DateTime.utc(2026, 12, 8, 12, 20), null, mode: .time),
      );
      final data = tester.getSemantics(_column('Minute')).getSemanticsData();
      expect(data.value, '20');
      expect(data.hasAction(ui.SemanticsAction.increase), isFalse);
      expect(data.hasAction(ui.SemanticsAction.decrease), isFalse);
      await tester.drag(_wheel('Minute'), const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(_column('Minute')).getSemanticsData().value,
        '20',
      );
    } finally {
      semantics.dispose();
    }
  });
}
