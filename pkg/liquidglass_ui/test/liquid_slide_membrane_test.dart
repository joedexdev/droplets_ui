import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/controls/liquid_slide_membrane.dart';
import 'package:material_ui/material_ui.dart';

const _thumb = ValueKey('slide-confirm-thumb');
const _size = Size(320, 56);

SlideMembraneMotion _motion({
  bool rtl = false,
  bool reduced = false,
  double head = .7,
  double tail = .2,
  double swell = 1,
  double velocity = 0,
  double press = 1,
  double collapse = 0,
  double thumb = 48,
}) => SlideMembraneMotion(
  progress: head,
  tail: tail,
  press: press,
  membrane: swell,
  collapse: collapse,
  velocity: velocity,
  thumb: thumb,
  inset: 4,
  rtl: rtl,
  locked: collapse > 0,
  reduced: reduced,
);

Widget _host(
  Future<void> Function()? confirm, {
  bool reduced = false,
  TextDirection direction = TextDirection.ltr,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Directionality(
        textDirection: direction,
        child: SizedBox(
          width: 320,
          child: LiquidSlideToConfirm(
            onConfirm: confirm,
            motion: reduced ? LiquidMotion.none : LiquidMotion.elastic,
            material: const LiquidMaterial.solid(Colors.white),
            child: const Text('Confirm payment'),
          ),
        ),
      ),
    ),
  ),
);

SlideMembraneVisual _visual(WidgetTester tester) =>
    tester.widget<SlideMembraneVisual>(find.byType(SlideMembraneVisual));

void main() {
  test('continuous narrowing bridge and independent track bell', () {
    final g = SlideMembraneGeometry(_size, _motion());
    final flat = SlideMembraneGeometry(_size, _motion(swell: 0));
    final start = 28 + .2 * 264;
    final head = 28 + .7 * 264;
    final mid = (start + head) / 2;
    expect(g.tail, closeTo(.2 * 264, 1e-9));
    expect(g.head, closeTo(.7 * 264, 1e-9));
    expect(g.fillPath.contains(Offset(mid, 28)), isTrue);
    expect(
      g.fillPath.contains(Offset(mid, 6)),
      isFalse,
      reason: 'The bridge narrows between the tail and head.',
    );
    expect(g.fillPath.contains(Offset(start, 6)), isTrue);
    expect(g.fillPath.contains(Offset(head, 6)), isTrue);
    expect(g.trackPath.contains(Offset(head, -1)), isTrue);
    expect(flat.trackPath.contains(Offset(head, -1)), isFalse);
    expect(g.amplitude, closeTo(.043 * 56, 1e-9));
    expect(g.lens.width, closeTo(48 * 1.12, 1e-9));
    final fast = SlideMembraneGeometry(_size, _motion(velocity: 8));
    expect(fast.lens.width, greaterThan(g.lens.width));
    expect(fast.lens.height, lessThan(g.lens.height));
  });

  test('RTL geometry mirrors paths without reversing instruction', () {
    final ltr = SlideMembraneGeometry(_size, _motion());
    final rtl = SlideMembraneGeometry(_size, _motion(rtl: true));
    expect(rtl.lens.center.dx, closeTo(320 - ltr.lens.center.dx, 1e-9));
    for (var y = -4; y <= 60; y += 3) {
      for (var x = 3; x <= 317; x += 7) {
        final p = Offset(x.toDouble(), y.toDouble());
        final q = Offset(320 - p.dx, p.dy);
        expect(rtl.fillPath.contains(q), ltr.fillPath.contains(p));
        expect(rtl.trackPath.contains(q), ltr.trackPath.contains(p));
      }
    }
    expect(rtl.motion.labelShift.dx, -ltr.motion.labelShift.dx);
  });

  test('reduced motion retains a static shape and collapse is visual only', () {
    final g = SlideMembraneGeometry(
      _size,
      _motion(reduced: true, head: 1, tail: 1, collapse: 1),
    );
    expect(g.amplitude, 0);
    expect(g.lens.size, const Size.square(48));
    expect(g.trackPath.getBounds().width, closeTo(56, 1e-8));
  });

  test('fractional compact collapse preserves a circular fill outline', () {
    // Source12 desktop browser failure: the two independently rounded
    // edge endpoints were 56.372801491387044 and 56.37280149138704.
    const size = Size(256, 96);
    const collapse = .052330009321169026;
    for (final rtl in [false, true]) {
      final g = SlideMembraneGeometry(
        size,
        _motion(
          rtl: rtl,
          head: 0,
          tail: 0,
          swell: 0,
          collapse: collapse,
          thumb: 88,
        ),
      );
      final center = 4 + g.off + 44;
      final physicalCenter = rtl ? size.width - center : center;
      final path = g.fillPath;
      expect(path.contains(Offset(physicalCenter, 48)), isTrue);
      expect(path.getBounds().width, closeTo(88, .001));
      expect(path.getBounds().height, closeTo(88, .001));
      expect(path.getBounds().center.dx, closeTo(physicalCenter, .001));
      expect(path.contains(Offset(physicalCenter, 2)), isFalse);
    }
  });

  for (final direction in TextDirection.values) {
    testWidgets('trail springs without changing release safety ($direction)', (
      tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(
        _host(() async {
          calls++;
        }, direction: direction),
      );
      await tester.pumpAndSettle();
      final start = tester.getCenter(find.byKey(_thumb));
      final sign = direction == TextDirection.rtl ? -1.0 : 1.0;
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(Offset(sign * 25, 0));
      await gesture.moveTo(start + Offset(sign * 264 * .7, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final moving = _visual(tester).motion;
      expect(moving.progress, greaterThan(0));
      expect(moving.tail, lessThan(moving.progress));
      expect(moving.membrane, greaterThan(0));
      expect(moving.press, greaterThan(0));
      expect(calls, 0);
      // A second pointer on passive paint must still cancel the gesture.
      final second = await tester.startGesture(
        tester.getTopRight(find.byType(LiquidSlideToConfirm)) +
            const Offset(-3, 3),
        pointer: 71,
      );
      await second.up();
      await gesture.moveTo(start + Offset(sign * 264, 0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(_visual(tester).motion.progress, 0);
      expect(_visual(tester).motion.tail, 0);
      expect(_visual(tester).motion.press, 0);
      expect(tester.getCenter(find.byKey(_thumb)), start);
    });
  }

  testWidgets(
    'reduced motion snaps geometry and never changes gesture threshold',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        _host(() async {
          calls++;
        }, reduced: true),
      );
      final start = tester.getCenter(find.byKey(_thumb));
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(const Offset(25, 0));
      await gesture.moveTo(start + const Offset(132, 0));
      await tester.pump();
      final motion = _visual(tester).motion;
      expect(motion.progress, closeTo(.5, 1e-9));
      expect(motion.tail, motion.progress);
      expect(motion.membrane, 0);
      expect(calls, 0);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(_visual(tester).motion.progress, 0);
    },
  );
}
