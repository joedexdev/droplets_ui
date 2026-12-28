import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_checkbox_cap.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child, {bool reduced = false}) => MaterialApp(
  theme: ThemeData.light(),
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child,
        ),
      ),
    ),
  ),
);

ReferenceCheckboxCap _cap(WidgetTester tester) =>
    tester.widget<ReferenceCheckboxCap>(find.byType(ReferenceCheckboxCap));

void main() {
  testWidgets('motion changes restore only a current cursor reflection', (
    tester,
  ) async {
    Future<void> mount(DropletMotion motion) async {
      await tester.pumpWidget(
        _host(DropletCheckbox(value: true, motion: motion, onChanged: (_) {})),
      );
      await tester.pumpAndSettle();
    }

    double aim() =>
        _cap(tester).material.optics.pressLight?.directionalMix ?? 0;
    await mount(DropletMotion.elastic);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    const far = Offset(10, 10);
    await mouse.addPointer(location: far);
    final center = tester.getCenter(find.byType(DropletCheckbox));
    await mouse.moveTo(center + const Offset(6, 0));
    await tester.pumpAndSettle();
    expect(aim(), 1);
    await mount(DropletMotion.none);
    expect(aim(), 0);
    await mouse.moveTo(far);
    await mount(DropletMotion.elastic);
    expect(aim(), 0);
    await mount(DropletMotion.none);
    await mouse.moveTo(center + const Offset(90, 0));
    await mount(DropletMotion.elastic);
    expect(aim(), 1);
    await mouse.removePointer();
    await tester.pumpAndSettle();
    expect(aim(), 0);
  });

  testWidgets('32 resting caps share one cursor route and start no ticks', (
    tester,
  ) async {
    final router = GestureBinding.instance.pointerRouter;
    final before = router.debugGlobalRouteCount;
    await tester.pumpWidget(
      _host(
        Wrap(
          children: [
            for (var i = 0; i < 32; i++)
              DropletCheckbox(value: i.isEven, onChanged: (_) {}),
          ],
        ),
      ),
    );
    expect(router.debugGlobalRouteCount - before, 1);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(router.debugGlobalRouteCount, before);
  });

  testWidgets('reference resting cap geometry, colors and mark', (
    tester,
  ) async {
    for (final size in [18.0, 22.0, 28.0]) {
      for (final circle in [false, true]) {
        await tester.pumpWidget(
          _host(
            DropletCheckbox(
              value: true,
              onChanged: (_) {},
              boxSize: size,
              shape: circle
                  ? const CircleBorder()
                  : referenceCheckboxDefaultShape,
              motion: DropletMotion.none,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final cap = _cap(tester);
        expect(cap.frame.box, size);
        expect(cap.capSize, closeTo(size * 1.2, 1e-9));
        final shape = cap.capShape as RoundedRectangleBorder;
        final radius = shape.borderRadius.resolve(TextDirection.ltr).topLeft.x;
        expect(radius, closeTo(cap.capSize * (circle ? .5 : .3), 1e-9));
        expect(cap.frame.fill, 1);
        expect(cap.frame.mixed, 0);
        expect(cap.frame.accent, const Color(0xFF3291FF));
        expect(cap.material.optics.refraction, greaterThan(0));
        expect(
          tester.getSize(find.byType(DropletCheckbox)),
          const Size.square(48),
        );
      }
    }
  });

  testWidgets(
    'fill reveals only on controlled value change; mixed is animated',
    (tester) async {
      final calls = <bool?>[];
      Widget control(bool? value) => _host(
        DropletCheckbox(value: value, tristate: true, onChanged: calls.add),
      );
      await tester.pumpWidget(control(false));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropletCheckbox));
      await tester.pumpAndSettle();
      expect(calls, [true]);
      expect(_cap(tester).frame.fill, 0, reason: 'Parent refused update');
      await tester.pumpWidget(control(true));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(_cap(tester).frame.fill, greaterThan(.02));
      expect(_cap(tester).frame.fill, lessThan(1));
      expect(_cap(tester).frame.mixed, 0);
      await tester.pumpAndSettle();
      expect(_cap(tester).frame.fill, 1);
      await tester.pumpWidget(control(null));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(_cap(tester).frame.mixed, greaterThan(0));
      expect(_cap(tester).frame.mixed, lessThan(1));
      await tester.pumpAndSettle();
      expect(_cap(tester).frame.mixed, 1);
      expect(_cap(tester).frame.fill, 1);
      await tester.tap(find.byType(DropletCheckbox));
      expect(calls, [true, false]);
      await tester.pumpWidget(control(false));
      await tester.pumpAndSettle();
      expect(_cap(tester).frame.fill, 0);
    },
  );

  testWidgets('press cap swells, cancellation and disable return to rest', (
    tester,
  ) async {
    final calls = <bool?>[];
    Widget control(bool enabled) => _host(
      DropletCheckbox(value: true, onChanged: enabled ? calls.add : null),
    );
    await tester.pumpWidget(control(true));
    await tester.pumpAndSettle();
    final rest = _cap(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(DropletCheckbox)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    expect(_cap(tester).capSize, greaterThan(rest.capSize));
    expect(
      _cap(tester).material.optics.refraction,
      greaterThan(rest.material.optics.refraction),
    );
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(_cap(tester).capSize, rest.capSize);
    expect(calls, isEmpty);
    final second = await tester.startGesture(
      tester.getCenter(find.byType(DropletCheckbox)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    await tester.pumpWidget(control(false));
    await second.up();
    await tester.pumpAndSettle();
    expect(_cap(tester).capSize, rest.capSize);
    expect(_cap(tester).enabled, isFalse);
    expect(calls, isEmpty);
  });

  testWidgets('reduced motion snaps and state-dependent colors are honored', (
    tester,
  ) async {
    final fill = WidgetStateProperty.resolveWith<Color?>((states) {
      if (states.contains(WidgetState.disabled)) return Colors.grey;
      return states.contains(WidgetState.selected)
          ? Colors.green
          : Colors.orange;
    });
    Widget control(bool? value, bool enabled) => _host(
      DropletCheckbox(
        value: value,
        tristate: true,
        onChanged: enabled ? (_) {} : null,
        fillColor: fill,
        checkColor: Colors.yellow,
      ),
      reduced: true,
    );
    await tester.pumpWidget(control(null, true));
    await tester.pumpAndSettle();
    expect(_cap(tester).frame.mixed, 1);
    expect(_cap(tester).frame.well, Colors.orange);
    expect(_cap(tester).frame.accent, Colors.green);
    expect(_cap(tester).frame.mark, Colors.yellow);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(DropletCheckbox)),
    );
    await tester.pumpAndSettle();
    expect(_cap(tester).press, 1);
    expect(_cap(tester).capSize, closeTo(22 * 1.2 * 1.18, 1e-9));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(_cap(tester).press, 0);
    await tester.pumpWidget(control(true, false));
    await tester.pumpAndSettle();
    expect(_cap(tester).frame.mixed, 0);
    expect(_cap(tester).frame.accent, Colors.grey);
  });
}
