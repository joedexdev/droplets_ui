import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_reference_track.dart';

class _Harness {
  _Harness({this.initial = .5, this.min = 0, this.max = 1, this.divisions});

  static const width = 200.0;
  final double initial, min, max;
  final int? divisions;
  late double value;
  final changes = <double>[];
  final starts = <double>[];
  final ends = <double>[];
  late StateSetter _setState;

  Future<void> mount(
    WidgetTester tester, {
    TextDirection direction = TextDirection.ltr,
    bool enabled = true,
    bool scroll = false,
    FocusNode? focusNode,
  }) async {
    value = initial;
    changes.clear();
    starts.clear();
    ends.clear();
    Widget buildSlider() => SizedBox(
      width: width,
      child: DropletSlider(
        value: value,
        min: min,
        max: max,
        divisions: divisions,
        motion: DropletMotion.none,
        focusNode: focusNode,
        onChanged: enabled
            ? (next) {
                changes.add(next);
                _setState(() => value = next);
              }
            : null,
        onChangeStart: starts.add,
        onChangeEnd: ends.add,
      ),
    );
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xff111111),
        builder: (_, _) => Directionality(
          textDirection: direction,
          child: Center(
            child: StatefulBuilder(
              builder: (context, setState) {
                _setState = setState;
                final slider = buildSlider();
                if (!scroll) return slider;
                return SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    children: [
                      const SizedBox(height: 300),
                      slider,
                      const SizedBox(height: 1200),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

double _lensCenterX(WidgetTester tester) => tester
    .widget<ReferenceControlGlass>(find.byType(ReferenceControlGlass))
    .lens
    .center
    .dx;

void main() {
  testWidgets('LTR and RTL drags mirror movement and thumb position', (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      final h = _Harness();
      await h.mount(tester, direction: direction);
      final rect = tester.getRect(find.byType(DropletSlider));
      final gesture = await tester.startGesture(rect.center);
      await tester.pump();
      expect(h.starts, [.5]);
      expect(h.changes, isEmpty);
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump();
      final forward = direction == TextDirection.ltr ? .7 : .3;
      expect(
        h.changes[0],
        closeTo(direction == TextDirection.ltr ? .6 : .4, 1e-9),
      );
      expect(h.changes[1], closeTo(forward, 1e-9));
      expect(h.value, closeTo(forward, 1e-9));
      expect(h.ends, isEmpty);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(h.ends, [closeTo(forward, 1e-9)]);
      // Dragging 40 px right moves the physical thumb to 140 px in both
      // directions instead of moving opposite to the finger in RTL.
      expect(_lensCenterX(tester), closeTo(140, 1e-9));
      expect(h.changes, hasLength(2));
      expect(h.starts, hasLength(1));
    }
  });

  testWidgets('RTL far press jumps to the pointer and tracks physical drag', (
    tester,
  ) async {
    final h = _Harness();
    await h.mount(tester, direction: TextDirection.rtl);
    final rect = tester.getRect(find.byType(DropletSlider));
    final gesture = await tester.startGesture(
      Offset(rect.left + 40, rect.center.dy),
    );
    await tester.pump();
    expect(h.starts, [.5]);
    expect(h.changes, [closeTo(.8, 1e-9)]);
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(h.changes.last, closeTo(.7, 1e-9));
    expect(h.value, closeTo(.7, 1e-9));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(h.ends, [closeTo(.7, 1e-9)]);
    expect(h.changes, hasLength(2));
  });

  testWidgets('press inside thumb drags relative in small increments', (
    tester,
  ) async {
    final h = _Harness();
    await h.mount(tester);
    final rect = tester.getRect(find.byType(DropletSlider));
    final gesture = await tester.startGesture(
      Offset(rect.left + 110, rect.center.dy),
    );
    await tester.pump();
    expect(h.starts, [.5]);
    expect(h.changes, isEmpty, reason: 'Press inside the lens does not jump');
    for (final (delta, expected) in [(2.0, .51), (2.0, .52), (16.0, .60)]) {
      await gesture.moveBy(Offset(delta, 0));
      await tester.pump();
      expect(h.changes.last, closeTo(expected, 1e-9));
      expect(h.value, closeTo(expected, 1e-9));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(h.ends, [closeTo(.6, 1e-9)]);
    expect(h.changes, hasLength(3));
  });

  testWidgets('far press jumps on down and tap commits without a drag', (
    tester,
  ) async {
    final h = _Harness();
    await h.mount(tester);
    final rect = tester.getRect(find.byType(DropletSlider));
    final tap = await tester.startGesture(
      Offset(rect.left + 160, rect.center.dy),
    );
    await tester.pump();
    expect(h.starts, [.5]);
    expect(h.changes, [closeTo(.8, 1e-9)]);
    await tap.up();
    await tester.pumpAndSettle();
    expect(h.ends, [closeTo(.8, 1e-9)]);
    expect(h.value, closeTo(.8, 1e-9));

    final near = _Harness();
    await near.mount(tester);
    final nearRect = tester.getRect(find.byType(DropletSlider));
    final inside = await tester.startGesture(nearRect.center);
    await tester.pump();
    expect(near.starts, [.5]);
    expect(near.changes, isEmpty);
    await inside.up();
    await tester.pumpAndSettle();
    expect(near.ends, [.5]);
    expect(near.changes, isEmpty);

    final drag = _Harness();
    await drag.mount(tester);
    final dragRect = tester.getRect(find.byType(DropletSlider));
    final far = await tester.startGesture(
      Offset(dragRect.left + 150, dragRect.center.dy),
    );
    await tester.pump();
    expect(drag.changes, [closeTo(.75, 1e-9)]);
    await far.moveBy(const Offset(10, 0));
    await tester.pump();
    expect(drag.changes, [closeTo(.75, 1e-9), closeTo(.8, 1e-9)]);
    await far.up();
    await tester.pumpAndSettle();
    expect(drag.ends, [closeTo(.8, 1e-9)]);
  });

  testWidgets('second contact cannot move, start or cancel the primary drag', (
    tester,
  ) async {
    final h = _Harness();
    await h.mount(tester);
    final rect = tester.getRect(find.byType(DropletSlider));
    final fixed = await tester.startGesture(rect.center, pointer: 1);
    await tester.pump();
    expect(h.starts, [.5]);
    final other = await tester.startGesture(
      rect.center + const Offset(10, 0),
      pointer: 2,
    );
    await tester.pump();
    expect(h.changes, isEmpty);
    for (final delta in [22.0, 20.0, 20.0]) {
      await other.moveBy(Offset(delta, 0));
      await tester.pump();
      expect(h.changes, isEmpty);
    }
    await other.up();
    await tester.pump();
    expect(h.ends, isEmpty);
    await fixed.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(h.changes, [closeTo(.6, 1e-9)]);
    await fixed.up();
    await tester.pumpAndSettle();
    expect(h.ends, [closeTo(.6, 1e-9)]);
    expect(h.starts, hasLength(1));

    final far = _Harness();
    await far.mount(tester);
    final farRect = tester.getRect(find.byType(DropletSlider));
    final owner = await tester.startGesture(farRect.center, pointer: 3);
    await tester.pump();
    final intruder = await tester.startGesture(
      Offset(farRect.left + 180, farRect.center.dy),
      pointer: 4,
    );
    await tester.pump();
    expect(far.changes, isEmpty);
    await intruder.moveBy(const Offset(-30, 0));
    await tester.pump();
    expect(far.changes, isEmpty);
    await intruder.up();
    await owner.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(far.changes, [closeTo(.6, 1e-9)]);
    await owner.up();
    await tester.pumpAndSettle();
    expect(far.ends, [closeTo(.6, 1e-9)]);
  });

  testWidgets('horizontal drag emits each value once inside a scrollable', (
    tester,
  ) async {
    final h = _Harness();
    await h.mount(tester, scroll: true);
    final rect = tester.getRect(find.byType(DropletSlider));
    final gesture = await tester.startGesture(
      Offset(rect.left + 150, rect.center.dy),
    );
    await tester.pump();
    expect(h.changes, [closeTo(.75, 1e-9)]);
    await gesture.moveBy(const Offset(30, -5));
    await tester.pump();
    expect(h.changes, [closeTo(.75, 1e-9), closeTo(.9, 1e-9)]);
    expect(h.value, closeTo(.9, 1e-9));
    expect(
      tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels,
      0,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(h.ends, [closeTo(.9, 1e-9)]);
    expect(h.changes, hasLength(2));
  });

  testWidgets(
    'vertical scrolling cancels an unmoved press and restores value',
    (tester) async {
      for (final pumpAfterDown in [true, false]) {
        final h = _Harness();
        await h.mount(tester, scroll: true);
        final rect = tester.getRect(find.byType(DropletSlider));
        final gesture = await tester.startGesture(
          Offset(rect.left + 150, rect.center.dy),
        );
        if (pumpAfterDown) await tester.pump();
        expect(h.changes, [closeTo(.75, 1e-9)]);
        await gesture.moveBy(const Offset(0, -30));
        await tester.pumpAndSettle();
        expect(h.changes, [closeTo(.75, 1e-9), closeTo(.5, 1e-9)]);
        expect(h.ends, [closeTo(.5, 1e-9)]);
        expect(h.value, closeTo(.5, 1e-9));
        final count = h.changes.length;
        await gesture.moveBy(const Offset(0, -20));
        await tester.pump();
        expect(
          tester
              .state<ScrollableState>(find.byType(Scrollable))
              .position
              .pixels,
          greaterThan(0),
        );
        await gesture.moveBy(const Offset(25, 0));
        await tester.pump();
        expect(h.changes, hasLength(count));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(h.changes, hasLength(count));
        expect(h.ends, hasLength(1));
      }
    },
  );

  testWidgets(
    'pointer cancel restores before movement and keeps dragged value',
    (tester) async {
      final h = _Harness();
      await h.mount(tester);
      final rect = tester.getRect(find.byType(DropletSlider));
      final unmoved = await tester.startGesture(
        Offset(rect.left + 150, rect.center.dy),
      );
      await tester.pump();
      await unmoved.cancel();
      await tester.pumpAndSettle();
      expect(h.changes, [closeTo(.75, 1e-9), closeTo(.5, 1e-9)]);
      expect(h.ends, [closeTo(.5, 1e-9)]);
      expect(h.value, closeTo(.5, 1e-9));

      final dragged = _Harness();
      await dragged.mount(tester);
      final dragRect = tester.getRect(find.byType(DropletSlider));
      final moved = await tester.startGesture(dragRect.center);
      await tester.pump();
      await moved.moveBy(const Offset(20, 0));
      await tester.pump();
      expect(dragged.changes, [closeTo(.6, 1e-9)]);
      await moved.cancel();
      await tester.pumpAndSettle();
      expect(dragged.changes, [closeTo(.6, 1e-9)]);
      expect(dragged.ends, [closeTo(.6, 1e-9)]);
      expect(dragged.value, closeTo(.6, 1e-9));
    },
  );

  testWidgets('keyboard steps mirror in RTL and report start and end', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final h = _Harness(divisions: 10);
    await h.mount(tester, focusNode: focus);
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(h.changes, [
      closeTo(.6, 1e-9),
      closeTo(.5, 1e-9),
      closeTo(0, 1e-9),
      closeTo(1, 1e-9),
      closeTo(.9, 1e-9),
    ]);
    expect(h.starts, [
      closeTo(.5, 1e-9),
      closeTo(.6, 1e-9),
      closeTo(.5, 1e-9),
      closeTo(0, 1e-9),
      closeTo(1, 1e-9),
    ]);
    expect(h.ends, [
      closeTo(.6, 1e-9),
      closeTo(.5, 1e-9),
      closeTo(0, 1e-9),
      closeTo(1, 1e-9),
      closeTo(.9, 1e-9),
    ]);

    final rtlFocus = FocusNode();
    addTearDown(rtlFocus.dispose);
    final rtl = _Harness(divisions: 10);
    await rtl.mount(tester, direction: TextDirection.rtl, focusNode: rtlFocus);
    rtlFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(rtl.changes, [closeTo(.6, 1e-9), closeTo(.5, 1e-9)]);
    expect(rtl.ends, [closeTo(.6, 1e-9), closeTo(.5, 1e-9)]);
  });

  testWidgets('disabled sliders ignore drag, tap and keyboard input', (
    tester,
  ) async {
    for (final disabled in ['callback', 'range']) {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final h = disabled == 'callback'
          ? _Harness()
          : _Harness(initial: 5, min: 5, max: 5);
      await h.mount(
        tester,
        enabled: disabled == 'callback' ? false : true,
        focusNode: focus,
      );
      final rect = tester.getRect(find.byType(DropletSlider));
      await tester.tapAt(rect.center);
      await tester.pump();
      final gesture = await tester.startGesture(rect.center);
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(h.changes, isEmpty, reason: disabled);
      expect(h.starts, isEmpty, reason: disabled);
      expect(h.ends, isEmpty, reason: disabled);
    }
  });
}
