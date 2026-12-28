import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_reference_track.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: Directionality(textDirection: direction, child: child),
        ),
      ),
    );

ReferenceControlGlass _glass(WidgetTester tester) =>
    tester.widget<ReferenceControlGlass>(find.byType(ReferenceControlGlass));

void main() {
  testWidgets('resting sliders ignore callback-only rebuilds', (tester) async {
    final calls = <int>[];
    Widget group(int iteration) => _host(
      Column(
        children: [
          for (var i = 1; i <= 4; i++)
            DropletSlider(value: i / 5, onChanged: (_) => calls.add(iteration)),
        ],
      ),
    );

    await tester.pumpWidget(group(0));
    await tester.pumpAndSettle();
    await tester.pumpWidget(group(1));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.tap(find.byType(DropletSlider).first);
    await tester.pumpAndSettle();
    expect(calls, contains(1));
  });

  testWidgets('switch reference geometry and controlled RTL mirror', (
    tester,
  ) async {
    final calls = <bool>[];
    for (final height in [22.0, 28.0, 36.0]) {
      for (final direction in TextDirection.values) {
        await tester.pumpWidget(
          _host(
            DropletSwitch(
              value: false,
              onChanged: calls.add,
              trackHeight: height,
              motion: DropletMotion.none,
            ),
            direction: direction,
          ),
        );
        await tester.pumpAndSettle();
        final glass = _glass(tester);
        final unit = height / 60;
        expect(glass.track.rect.width, closeTo(137 * unit, 1e-9));
        expect(glass.track.rect.height, height);
        expect(glass.lens.width, closeTo(81 * unit, 1e-9));
        expect(glass.lens.height, closeTo(51 * unit, 1e-9));
        expect(glass.track.active, const Color(0xFF3291FF));
        expect(glass.track.inactive, const Color(0xFFC6C5C9));
        final center = (4.5 + 81 / 2) * unit;
        expect(
          glass.lens.center.dx,
          closeTo(
            direction == TextDirection.rtl ? 137 * unit - center : center,
            1e-9,
          ),
        );
        await tester.tap(find.byType(DropletSwitch));
        await tester.pumpAndSettle();
        expect(_glass(tester).track.progress, 0);
        expect(calls.last, true);
      }
    }
    expect(calls.length, 6);
  });

  testWidgets('switch controlled travel springs and returns to resting pill', (
    tester,
  ) async {
    Widget control(bool value) =>
        _host(DropletSwitch(value: value, onChanged: (_) {}));
    await tester.pumpWidget(control(false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(control(true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final moving = _glass(tester);
    expect(moving.track.progress, greaterThan(0));
    expect(moving.track.progress, lessThan(1));
    expect(moving.lens.height, greaterThan(51 * 28 / 60));
    await tester.pumpAndSettle();
    expect(_glass(tester).track.progress, 1);
    expect(_glass(tester).lens.height, closeTo(51 * 28 / 60, 1e-9));
  });

  testWidgets('slider retains native controlled input and reference sizes', (
    tester,
  ) async {
    final calls = <double>[];
    final starts = <double>[], ends = <double>[];
    for (final trackHeight in [8.0, 12.0, 18.0, 26.0]) {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 240,
            child: DropletSlider(
              value: .4,
              onChanged: calls.add,
              onChangeStart: starts.add,
              onChangeEnd: ends.add,
              motion: DropletMotion.none,
              trackHeight: trackHeight,
              activeColor: Colors.green,
              thumbColor: Colors.white,
            ),
          ),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      final glass = _glass(tester);
      final unit = trackHeight / 32;
      expect(glass.track.rect.height, trackHeight);
      expect(glass.track.rect.width, 240);
      expect(glass.track.active, Colors.green);
      expect(glass.track.progress, closeTo(.4, 1e-9));
      expect(glass.lens.width, closeTo(132 * unit, 1e-9));
      expect(glass.lens.height, closeTo(68 * unit, 1e-9));
      expect(glass.lens.center.dx, closeTo(.6 * 240, 1e-9));
      final native = find.byType(DropletSlider);
      expect(tester.widget<DropletSlider>(native).value, .4);
      await tester.tapAt(
        tester.getRect(native).centerLeft + const Offset(20, 0),
      );
      await tester.pumpAndSettle();
      expect(calls.last, greaterThan(.4));
      expect(starts, isNotEmpty);
      expect(ends, isNotEmpty);
      expect(_glass(tester).track.progress, closeTo(.4, 1e-9));
    }
  });

  testWidgets('slider press expands and release springs to rest', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 240,
          child: DropletSlider(value: .5, onChanged: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(DropletSlider)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    final held = _glass(tester);
    expect(held.lens.width, greaterThan(132 * 12 / 32));
    expect(held.lens.center.dx, lessThan(120));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(_glass(tester).lens.width, closeTo(132 * 12 / 32, 1e-9));
    expect(_glass(tester).track.progress, .5);
  });
}
