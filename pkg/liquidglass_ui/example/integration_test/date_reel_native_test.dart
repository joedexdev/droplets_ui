import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

final _minute = find.byKey(const ValueKey('liquid-date-reel-drum-minute'));

// Read the actual CustomPaint input, not a second simulated reel.
double _position(WidgetTester tester) {
  final dynamic painter = tester.widget<CustomPaint>(_minute).painter;
  return painter.position as double;
}

Future<Uint8List> _pixels(WidgetTester tester) async {
  final render = tester.renderObject<RenderCustomPaint>(_minute);
  final boundary = render.parent! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final rgba = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return Uint8List.fromList(
        rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  }))!;
}

int _changed(Uint8List a, Uint8List b) {
  expect(a.length, b.length);
  var count = 0;
  for (var i = 0; i < a.length; i += 4) {
    if ((a[i] - b[i]).abs() > 8 ||
        (a[i + 1] - b[i + 1]).abs() > 8 ||
        (a[i + 2] - b[i + 2]).abs() > 8 ||
        (a[i + 3] - b[i + 3]).abs() > 8) {
      count++;
    }
  }
  return count;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native reel catches its turning drum and paints real drag phases',
    (tester) async {
      var value = DateTime.utc(2026, 12, 9, 12, 20);
      final changes = <DateTime>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 340,
                child: StatefulBuilder(
                  builder: (context, update) => LiquidDateReel(
                    value: value,
                    onChanged: (next) {
                      changes.add(next);
                      update(() => value = next);
                    },
                    mode: LiquidDateReelMode.time,
                    minuteInterval: 5,
                    use24HourFormat: true,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // Catch during the real entrance, not after it settled. The reference
      // intro starts six-plus-order rows from the selected entry (index 4).
      await tester.pump(const Duration(milliseconds: 16));
      expect((_position(tester) - 4).abs(), greaterThan(.25));
      final center = tester.getCenter(_minute);
      final caught = await tester.startGesture(center);
      await tester.pump();
      final held = _position(tester);
      final heldPixels = await _pixels(tester);
      await tester.pump(const Duration(milliseconds: 240));
      expect(_position(tester), held);
      expect(_changed(heldPixels, await _pixels(tester)), 0);
      expect(changes, isEmpty);
      await caught.cancel();
      await tester.pumpAndSettle();
      expect(_position(tester), 4);
      expect(changes, isEmpty);

      final resting = await _pixels(tester);
      final element = tester.element(_minute);
      final drag = await tester.startGesture(center);
      // Pinned drag pitch is 42 px per entry; first frame is half an entry.
      await drag.moveBy(const Offset(0, -21));
      await tester.pump();
      expect(_position(tester), closeTo(4.5, .000001));
      final half = await _pixels(tester);
      await drag.moveBy(const Offset(0, -21));
      await tester.pump();
      expect(_position(tester), closeTo(5, .000001));
      final full = await _pixels(tester);
      final firstDifference = _changed(resting, half);
      final secondDifference = _changed(half, full);
      expect(firstDifference, greaterThan(30));
      expect(secondDifference, greaterThan(30));
      expect(changes, isEmpty);
      expect(tester.element(_minute), same(element));
      // Cancel must restore the controlled value without a stale callback.
      await drag.cancel();
      await tester.pumpAndSettle();
      expect(_position(tester), 4);
      expect(_changed(resting, await _pixels(tester)), 0);
      expect(changes, isEmpty);

      await tester.tapAt(center);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3, character: '3');
      await tester.sendKeyEvent(LogicalKeyboardKey.digit5, character: '5');
      await tester.pumpAndSettle();
      expect(value.minute, 35);
      expect(changes.map((v) => v.minute), [35]);
      expect(_position(tester), 7);
      expect(tester.element(_minute), same(element));
      debugPrint(
        'DATE_REEL_NATIVE halfChanged=$firstDifference fullChanged=$secondDifference held=$held',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
