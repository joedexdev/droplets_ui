import 'dart:ui' show PointerDeviceKind;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_demos/press_demo.dart';
import 'package:droplets_ui_example/catalog_demos/reference_button_icon.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final button = find.byType(DropletButton);
  Future<void> mount(WidgetTester t, {bool reduced = false}) async {
    await t.pumpWidget(
      WidgetsApp(
        color: const Color(0xffffffff),
        builder: (context, _) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: const Center(child: PressDemo()),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'hover and hold respond; toggle reveals immediately without a one-frame geometry jump',
    (t) async {
      await mount(t);
      final width = t.getSize(button).width;
      final optic = find.byType(DropletSurface).last;
      final center = t.getCenter(button);
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: center - const Offset(150, 0));
      await t.pump();
      await mouse.moveTo(center - const Offset(18, 2));
      for (var i = 0; i < 36; i++) {
        await t.pump(const Duration(microseconds: 16667));
      }
      expect(t.getSize(optic).width, greaterThan(width));
      await mouse.down(center - const Offset(18, 2));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(microseconds: 16667));
      }
      final heldWidth = t.getSize(optic).width;
      final iconBefore = t.getCenter(find.byType(ReferenceButtonIcon));
      await mouse.up();
      await t.pump();
      expect(find.text('Pause'), findsOneWidget);
      expect(find.text('Play'), findsNothing);
      expect(t.getSize(button).width, closeTo(width, .01));
      expect(t.getSize(optic).width, closeTo(heldWidth, .01));
      expect(
        (t.getCenter(find.byType(ReferenceButtonIcon)) - iconBefore).distance,
        lessThan(.1),
      );
      await t.pump(const Duration(milliseconds: 70));
      final mid = t.getSize(button).width;
      expect(mid, greaterThan(width));
      await t.pumpAndSettle();
      expect(t.getSize(button).width, greaterThan(mid));
      await mouse.down(center);
      await mouse.up();
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      final halfBack = t.getSize(button).width;
      await mouse.down(center);
      await mouse.up();
      await t.pump();
      expect(t.getSize(button).width, closeTo(halfBack, .01));
      expect(find.text('Pause'), findsOneWidget);
      await mouse.removePointer();
      await t.pumpAndSettle();
    },
  );

  testWidgets('reduced motion uses the new intrinsic width immediately', (
    t,
  ) async {
    await mount(t, reduced: true);
    final play = t.getSize(button).width;
    await t.tap(button);
    await t.pump();
    expect(find.text('Pause'), findsOneWidget);
    final pause = t.getSize(button).width;
    expect(pause, greaterThan(play));
    await t.pumpAndSettle();
    expect(t.getSize(button).width, pause);
  });
}
