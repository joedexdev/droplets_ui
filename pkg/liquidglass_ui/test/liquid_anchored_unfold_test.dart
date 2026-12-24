import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_anchored_unfold_geometry.dart';
import 'package:material_ui/material_ui.dart';

const _anchor = Rect.fromLTWH(80, 90, 120, 48);
const _panel = Rect.fromLTWH(350, 90, 220, 180);

LiquidAnchoredUnfoldGeometry _at(
  double lead,
  double cross,
  double calm,
  double drop, {
  Rect panel = _panel,
}) => LiquidAnchoredUnfoldGeometry(
  anchor: _anchor,
  panel: panel,
  lead: lead,
  cross: cross,
  calm: calm,
  drop: drop,
  opening: true,
);

void main() {
  test('same-body endpoints match measured anchor and native panel', () {
    final start = _at(0, 0, 0, 0);
    final end = _at(1, 1, 1, 1);
    expect(start.geometry().shapes.single.bounds, _anchor);
    expect(start.radius, 24);
    expect(start.contentOpacity, 0);
    expect(end.geometry().shapes.single.bounds, _panel);
    expect(end.radius, 26);
    expect(end.contentOpacity, 1);
    expect(
      end.geometry(origin: _panel.topLeft).shapes.single.bounds,
      Offset.zero & _panel.size,
    );
  });

  test('midflight cohesion is connected, adds a real smooth union, and stays bounded', () {
    final middle = _at(.45, .45, .4, .2);
    final g = middle.geometry();
    expect(g.shapes, hasLength(2));
    expect(g.smoothness, greaterThan(0));
    final a = g.shapes.first, b = g.shapes.last;
    for (var i = 0; i <= 100; i++) {
      expect(
        g.contains(Offset.lerp(a.bounds.center, b.bounds.center, i / 100)!),
        isTrue,
      );
    }
    var outsideRawUnion = false;
    for (var y = g.bounds.top; y < g.bounds.bottom; y += 1) {
      for (var x = g.bounds.left; x < g.bounds.right; x += 1) {
        final point = Offset(x, y);
        if (a.distanceTo(point) > .1 &&
            b.distanceTo(point) > .1 &&
            g.distanceTo(point) < -.1) {
          outsideRawUnion = true;
          break;
        }
      }
      if (outsideRawUnion) break;
    }
    expect(
      outsideRawUnion,
      isTrue,
      reason: 'Smooth SDF must add pixels outside both raw shapes',
    );

    for (final panel in [
      _panel,
      const Rect.fromLTWH(10, 0, 230, 72),
      const Rect.fromLTWH(0, 200, 80, 240),
    ]) {
      final bound = LiquidAnchoredUnfoldGeometry.envelope(_anchor, panel);
      for (final phase in [0.0, .01, .2, .5, .8, 1.0, 1.12]) {
        final shape = _at(
          phase,
          phase * 1.03,
          phase,
          phase / 2,
          panel: panel,
        ).geometry();
        expect(shape.bounds.left, greaterThanOrEqualTo(bound.left));
        expect(shape.bounds.right, lessThanOrEqualTo(bound.right));
        expect(shape.bounds.top, greaterThanOrEqualTo(bound.top));
        expect(shape.bounds.bottom, lessThanOrEqualTo(bound.bottom));
      }
    }
  });

  testWidgets(
    'no-source/reduced motion retains native focus, choice and immediate dismissal',
    (tester) async {
      final controller = MenuController();
      final focus = FocusNode();
      var opens = 0, closes = 0, choices = 0;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: MediaQuery(
                  data: const MediaQueryData(disableAnimations: true),
                  child: LiquidPopover(
                    controller: controller,
                    childFocusNode: focus,
                    material: const LiquidMaterial.solid(Colors.blueGrey),
                    onOpen: () => opens++,
                    onClose: () => closes++,
                    builder: (context, menu, child) => TextButton(
                      focusNode: focus,
                      onPressed: menu.open,
                      child: const Text('Open'),
                    ),
                    content: LiquidMenuItemButton(
                      onPressed: () => choices++,
                      child: const Text('Choose'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(controller.isOpen, isTrue);
        expect(find.byType(LiquidSurface), findsOneWidget);
        expect(find.byType(LiquidCohesionSurface), findsNothing);
        await tester.tap(find.text('Choose'));
        await tester.pumpAndSettle();
        expect(choices, 1);
        expect(controller.isOpen, isFalse);
        expect(closes, 1);
        expect(find.text('Choose'), findsNothing);

        focus.requestFocus();
        controller.open();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(controller.isOpen, isFalse);
        expect(opens, 2);
        expect(closes, 2);
        expect(focus.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
      }
    },
  );
}
