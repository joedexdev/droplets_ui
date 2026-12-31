import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_variants/checkbox_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/checkbox_colors_demo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget demo, {double scale = 1}) => MaterialApp(
  theme: ThemeData.light(),
  home: Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(scale),
        ),
        child: Center(child: demo),
      ),
    ),
  ),
);

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(680, 520);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('checkbox demo rows use source 22px box pitch and keep targets', (
    tester,
  ) async {
    _viewport(tester);
    await tester.pumpWidget(_host(const CheckboxBasicDemo()));
    await tester.pumpAndSettle();
    final basic = find.byType(DropletCheckbox);
    expect(basic, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      expect(tester.getSize(basic.at(i)), const Size.square(48));
    }
    final basicFirst = tester.getCenter(basic.at(0));
    final basicSecond = tester.getCenter(basic.at(1));
    // Source layout height 22*2 + gap16 = 60 centered in 520 -> centers 241/279.
    expect(basicFirst.dy, closeTo(241, 1e-9));
    expect(basicSecond.dy, closeTo(279, 1e-9));
    expect(basicSecond.dy - basicFirst.dy, closeTo(38, 1e-9));
    expect(basicSecond.dx, closeTo(basicFirst.dx, 1e-9));
    expect(
      tester.getCenter(find.text('Remember this device')).dy,
      closeTo(basicFirst.dy - 2, 0.5),
    );
    expect(tester.widget<DropletCheckbox>(basic.at(0)).value, isTrue);
    // The 48px target still reaches outside the visible 22px box after the row shift.
    await tester.tapAt(basicFirst + const Offset(0, -18));
    await tester.pumpAndSettle();
    expect(tester.widget<DropletCheckbox>(basic.at(0)).value, isFalse);

    // The neighbouring row must not steal the bottom edge.
    await tester.tapAt(basicFirst + const Offset(0, 18));
    await tester.pumpAndSettle();
    expect(tester.widget<DropletCheckbox>(basic.first).value, isTrue);
    expect(tester.widget<DropletCheckbox>(basic.last).value, isFalse);
    await tester.tap(find.text('Circle'));
    await tester.pumpAndSettle();
    expect(tester.widget<DropletCheckbox>(basic.last).value, isTrue);

    await tester.pumpWidget(_host(const CheckboxColorsDemo()));
    await tester.pumpAndSettle();
    final colors = find.byType(DropletCheckbox);
    expect(colors, findsNWidgets(4));
    // Source layout height 22*4 + 20*3 = 148 centered in 520 -> 197..323.
    const expectedCenters = [197.0, 239.0, 281.0, 323.0];
    for (var i = 0; i < 4; i++) {
      expect(tester.getSize(colors.at(i)), const Size.square(48));
      final center = tester.getCenter(colors.at(i));
      expect(center.dy, closeTo(expectedCenters[i], 1e-9));
      expect(center.dx, closeTo(tester.getCenter(colors.first).dx, 1e-9));
    }
    for (var i = 1; i < 4; i++) {
      expect(
        tester.getCenter(colors.at(i)).dy -
            tester.getCenter(colors.at(i - 1)).dy,
        closeTo(42, 1e-9),
      );
    }
    for (var i = 0; i < 3; i++) {
      final midpoint = tester.getCenter(colors.at(i)) + const Offset(0, 21);
      for (final side in [-1, 1]) {
        final hit = side < 0 ? i : i + 1;
        final point = midpoint + Offset(0, side.toDouble());
        await tester.tapAt(point);
        await tester.pumpAndSettle();
        for (var j = 0; j < 4; j++) {
          expect(tester.widget<DropletCheckbox>(colors.at(j)).value, j != hit);
        }
        await tester.tapAt(point);
        await tester.pumpAndSettle();
      }
    }
    await tester.tap(find.text('Orange'));
    await tester.pumpAndSettle();
    expect(tester.widget<DropletCheckbox>(colors.at(2)).value, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large labels retain natural spacing and label actions', (
    tester,
  ) async {
    _viewport(tester);
    await tester.pumpWidget(_host(const CheckboxBasicDemo(), scale: 2));
    await tester.pumpAndSettle();
    final boxes = find.byType(DropletCheckbox);
    expect(
      tester.getCenter(boxes.last).dy - tester.getCenter(boxes.first).dy,
      greaterThanOrEqualTo(55),
    );
    await tester.tap(find.text('Remember this device'));
    await tester.pumpAndSettle();
    expect(tester.widget<DropletCheckbox>(boxes.first).value, isFalse);
    expect(tester.takeException(), isNull);
  });
}
