import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/controls/liquid_popup_primitives.dart';
import 'package:liquidglass_ui/src/controls/liquid_reference_track.dart';
import 'package:liquidglass_ui/src/foundation/liquid_anchored_unfold_geometry.dart';
import 'package:liquidglass_ui/src/foundation/liquid_sweep_origin.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('morph ink follows the glass with bounded glyph stretch', () {
    const anchor = Rect.fromLTWH(120, 220, 120, 48);
    const panel = Rect.fromLTWH(90, 150, 180, 188);
    LiquidAnchoredUnfoldGeometry at(double t, bool above) =>
        LiquidAnchoredUnfoldGeometry(
          anchor: anchor,
          panel: panel,
          lead: t,
          cross: t * t,
          calm: t,
          drop: t * t,
          opening: true,
          fromTop: above,
        );
    expect(at(.5, true).body.center.dy, lessThan(at(.5, false).body.center.dy));
    for (final t in [0.0, .05, .25, .5, .8, 1.0]) {
      final scale = at(t, true).contentScale;
      expect(scale.dx / scale.dy, inInclusiveRange(1 / 1.124, 1.124));
    }
    expect(at(1, true).contentScale, const Offset(1, 1));
    expect(at(.25, true).contentScale.dx, lessThan(1));
  });

  test('a late drop still fits ink into the rounded menu before rest', () {
    // At the original 176×181 pointer-menu layout, the browser still
    // scales the list near 0.992 at 960 ms, even though calm is > .999.
    LiquidAnchoredUnfoldGeometry frame(
      double drop,
    ) => LiquidAnchoredUnfoldGeometry(
      anchor: Rect.fromCenter(center: Offset(340, 260), width: 120, height: 48),
      panel: Rect.fromCenter(center: Offset(340, 260), width: 176, height: 181),
      lead: 1,
      cross: 1,
      calm: .9999,
      drop: drop,
      opening: true,
      fromTop: true,
      panelRadius: 24,
    );
    expect(frame(.992).contentScale.dx, closeTo(.992, .003));
    expect(frame(1).contentScale, const Offset(1, 1));
  });

  testWidgets('Snooze label fades inside its growing body and reverses', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: LiquidButtonGroup(
              children: [
                LiquidButtonGroupItem(
                  reveal: 'Snooze',
                  onPressed: () {},
                  child: const Icon(Icons.schedule),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byType(LiquidActionTarget);
    final rest = tester.getSize(button).width;
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    double opacity() => tester
        .widget<Opacity>(
          find
              .ancestor(of: find.text('Snooze'), matching: find.byType(Opacity))
              .first,
        )
        .opacity;
    final mid = tester.getSize(button).width;
    expect(mid, greaterThan(rest));
    expect(opacity(), closeTo(.5, .03));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    expect(tester.getSize(button).width, greaterThan(mid));
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(opacity(), closeTo(.5, .03));
    await tester.pumpAndSettle();
    expect(tester.getSize(button).width, rest);
    await mouse.removePointer();
  });

  testWidgets('glass and menu ink enter together and retain focus at handoff', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    Widget panel(bool unfolding) => MaterialApp(
      home: Center(
        child: LiquidAnimatedGlassPanel(
          unfolding: unfolding,
          shape: const RoundedRectangleBorder(),
          material: LiquidMaterial.frosted,
          child: TextButton(
            focusNode: focus,
            onPressed: () {},
            child: const Text('Rename'),
          ),
        ),
      ),
    );
    await tester.pumpWidget(panel(false));
    focus.requestFocus();
    await tester.pump(const Duration(milliseconds: 64));
    final ink = find.ancestor(
      of: find.text('Rename'),
      matching: find.byType(Opacity),
    );
    final glass = find.ancestor(
      of: find.byType(LiquidSurface),
      matching: find.byType(Opacity),
    );
    expect(tester.element(ink.first), same(tester.element(glass.first)));
    expect(tester.widget<Opacity>(ink.first).opacity, closeTo(.5, .02));
    await tester.pumpWidget(panel(true));
    expect(tester.widget<Opacity>(ink.first).opacity, 1);
    expect(focus.hasFocus, isTrue);
  });

  testWidgets('keyboard ring paints beneath the slider track and lens', (
    tester,
  ) async {
    final manager = FocusManager.instance;
    final strategy = manager.highlightStrategy;
    addTearDown(() => manager.highlightStrategy = strategy);
    manager.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: LiquidSlider(value: .5, onChanged: (_) {}, autofocus: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final control = find.byType(ReferenceControlGlass);
    expect(tester.widget<ReferenceControlGlass>(control).focused, isTrue);
    final stack = tester.widget<Stack>(
      find.descendant(of: control, matching: find.byType(Stack)).first,
    );
    final ring = (stack.children.first as Positioned).child as DecoratedBox;
    expect((ring.decoration as BoxDecoration).border, isNotNull);
    expect((stack.children[1] as Positioned).child, isA<CustomPaint>());
  });

  testWidgets(
    'both sweep captures exclude the action without hiding the live layer',
    (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: const ColoredBox(
              color: Color(0xff112233),
              child: Padding(
                padding: EdgeInsets.all(4),
                child: LiquidSweepOrigin(
                  child: ColoredBox(
                    color: Color(0xffee1111),
                    child: SizedBox(width: 24, height: 16),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final page =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final action = tester.renderObject<RenderSweepOrigin>(
        find.byType(LiquidSweepOrigin),
      );
      // The pulse crosses the pending edge, but the surrounding grid must
      // still warp while the payment is pending.
      final edge = Offset(page.size.width / 2, .5);
      bool warps(bool inWave) => SweepOriginClipper(
        action,
        page,
        inWave: inWave,
      ).getClip(page.size).contains(edge);
      expect(warps(false), isTrue);
      expect(warps(true), isFalse);
      await tester.runAsync(() async {
        Future<int> pixel(Future<ui.Image> shot) async {
          final image = await shot;
          try {
            final data = await image.toByteData();
            return data!.getUint8(4 * (10 * image.width + 10));
          } finally {
            image.dispose();
          }
        }

        expect(await pixel(page.toImage()), 0xee);
        for (var i = 0; i < 2; i++) {
          final texture = action.capturePage(page, 1);
          final live = page.toImage();
          expect(await pixel(texture), 0x11);
          expect(await pixel(live), 0xee);
        }
      });
      expect(tester.takeException(), isNull);
    },
  );
}
