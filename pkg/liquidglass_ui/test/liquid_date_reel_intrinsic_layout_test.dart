import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

Finder _drum(String field) =>
    find.byKey(ValueKey('liquid-date-reel-drum-$field'));

void main() {
  testWidgets(
    'date and time fit by measured label width and split only when needed',
    (tester) async {
      final changes = <DateTime>[];
      final value = DateTime(2026, 12, 8, 9, 0);
      Widget host(double width, TextDirection direction) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: Directionality(
              textDirection: direction,
              child: SizedBox(
                width: width,
                child: LiquidDateReel(
                  value: value,
                  onChanged: changes.add,
                  minimumDate: DateTime(2020),
                  maximumDate: DateTime(2030, 12, 31, 23, 55),
                  use24HourFormat: false,
                  minuteInterval: 5,
                  dateOrder: LiquidDateOrder.mdy,
                ),
              ),
            ),
          ),
        ),
      );

      // Flutter's test font has wider labels than Geist; this width is still
      // below the former arbitrary 468px threshold.
      await tester.pumpWidget(host(430, TextDirection.ltr));
      await tester.pumpAndSettle();
      final month = tester.getRect(_drum('month'));
      final minute = tester.getRect(_drum('minute'));
      expect(month.top, closeTo(minute.top, .001));
      expect(month.height, closeTo(241.92, .001));
      expect(month.left, lessThan(tester.getRect(_drum('day')).left));

      await tester.pumpWidget(host(240, TextDirection.ltr));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(_drum('minute')).top,
        greaterThan(tester.getRect(_drum('month')).top),
      );

      await tester.pumpWidget(host(430, TextDirection.rtl));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(_drum('month')).top,
        closeTo(tester.getRect(_drum('minute')).top, .001),
      );
      expect(
        tester.getRect(_drum('month')).left,
        greaterThan(tester.getRect(_drum('day')).left),
      );
      expect(changes, isEmpty, reason: 'reflow must not commit a selection');
      expect(tester.takeException(), isNull);
    },
  );
}
