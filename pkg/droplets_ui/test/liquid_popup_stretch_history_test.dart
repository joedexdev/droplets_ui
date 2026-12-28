import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_popup_stretch_history.dart';
import 'package:droplets_ui/src/foundation/droplet_anchored_unfold_geometry.dart';
import 'package:material_ui/material_ui.dart';

DropletPopupStretchFrame _frame(
  double t,
  double p,
  double bridge,
  double recoil,
  double reveal, {
  bool snapped = false,
}) => DropletPopupStretchFrame(
  time: t,
  open: p,
  bridge: bridge,
  recoil: recoil,
  reveal: reveal,
  snapped: snapped,
);

void _same(DropletPopupStretchFrame actual, DropletPopupStretchFrame expected) {
  expect(actual.time, closeTo(expected.time, 1e-10));
  expect(actual.open, closeTo(expected.open, 1e-10));
  expect(actual.bridge, closeTo(expected.bridge, 1e-10));
  expect(actual.recoil, closeTo(expected.recoil, 1e-10));
  expect(actual.reveal, closeTo(expected.reveal, 1e-10));
  expect(actual.snapped, expected.snapped);
}

DropletAnchoredUnfoldGeometry _geometry(DropletPopupStretchFrame frame) =>
    DropletAnchoredUnfoldGeometry(
      anchor: const Rect.fromLTWH(100, 100, 160, 48),
      panel: const Rect.fromLTWH(90, 160, 180, 160),
      lead: frame.open,
      cross: 0,
      calm: 0,
      drop: 0,
      opening: true,
      kind: DropletAnchoredUnfoldKind.stretch,
      stretchBridge: frame.bridge,
      stretchRecoil: frame.recoil,
    );

void main() {
  test(
    'irregular recorded frames rewind at 26/11, skipping only settled tail',
    () {
      final h = DropletPopupStretchHistory();
      final a = _frame(.08, .2, .8, .04, 0);
      final b = _frame(.23, .65, .3, .12, .04, snapped: true);
      final c = _frame(.63, .999, .01, .08, .46, snapped: true);
      final d = _frame(.97, 1, 0, 0, .46, snapped: true);
      for (final f in [a, b, c, d]) {
        h.record(f);
      }
      expect(h.begin(4), isTrue);
      expect(h.cursor, .63);
      final t = .155;
      final result = h.rewind((.63 - t) * 11 / 26);
      _same(result, _frame(t, .425, .55, .08, .02));
      expect(h.rewinding, isTrue);
      final turningPoint = h.resume();
      _same(turningPoint, result);
      expect(h.length, 3);
      _same(h.last, result);
      final next = _frame(.18, .44, .56, .07, .02);
      h.record(next);
      expect(h.begin(4), isTrue);
      expect(h.cursor, .18);
      _same(h.rewind((.18 - .155) * 11 / 26), turningPoint);
      _same(h.rewind(1), DropletPopupStretchFrame.closed);
    },
  );

  test('history keeps zero and latest endpoints at bounded capacity', () {
    final h = DropletPopupStretchHistory();
    expect(h.begin(1), isFalse);
    for (var i = 1; i <= 4500; i++) {
      final t = i / 1000;
      h.record(_frame(t, .5, .25, .1, .04));
      expect(h.length, lessThanOrEqualTo(DropletPopupStretchHistory.capacity));
    }
    expect(h.last.time, 4.5);
    _same(h.sample(0), DropletPopupStretchFrame.closed);
    expect(h.begin(1), isTrue);
    expect(h.cursor, 4.5);
    expect(h.rewind(.5).time, closeTo(4.5 - .5 * 26 / 11, 1e-12));
    h.reset();
    expect(h.length, 1);
    expect(h.rewinding, isFalse);
  });

  test(
    'independent bridge, recoil, snap and reveal are recorded and restored',
    () {
      final motion = DropletPopupStretchMotion();
      final forward = <DropletPopupStretchFrame>[motion.frame];
      var sawJoined = false, sawSnap = false, sawStagger = false;
      for (var i = 0; i < 1000; i++) {
        final dt = i.isEven ? .009 : .013;
        final moving = motion.step(
          opening: true,
          dt: dt,
          joined: _geometry(motion.frame).stretchJoined,
          itemCount: 4,
        );
        forward.add(motion.frame);
        final g = _geometry(motion.frame);
        sawJoined |= g.stretchJoined;
        sawSnap |= motion.frame.snapped;
        sawStagger |= motion.rowOpacity(0) > .1 && motion.rowOpacity(3) == 0;
        if (!moving) break;
      }
      expect(motion.isSettled, isTrue);
      expect(sawJoined, isTrue);
      expect(sawSnap, isTrue);
      expect(sawStagger, isTrue);
      expect(forward.any((f) => f.bridge > .3 && f.open < .2), isTrue);
      expect(forward.any((f) => f.recoil.abs() > .03), isTrue);
      expect(motion.rowOpacity(3), 1);
      expect(_geometry(motion.frame).geometry().smoothness, 0);
      var end = forward.length - 1;
      while (end > 0 && forward[end].rested(4)) {
        end--;
      }
      end++;
      final at = forward[end].time;
      var elapsed = 0.0;
      for (var i = 0; i < 40; i++) {
        final dt = i.isEven ? .006 : .01;
        elapsed += dt;
        final t = at - elapsed * 26 / 11;
        if (t <= .15) break;
        expect(
          motion.step(
            opening: false,
            dt: dt,
            joined: _geometry(motion.frame).stretchJoined,
            itemCount: 4,
          ),
          isTrue,
        );
        final j = forward.indexWhere((f) => f.time >= t);
        final expected = DropletPopupStretchFrame.interpolate(
          forward[j - 1],
          forward[j],
          t,
        );
        _same(motion.frame, expected);
        final actualGeometry = _geometry(motion.frame).geometry();
        final expectedGeometry = _geometry(expected).geometry();
        expect(
          actualGeometry.smoothness,
          closeTo(expectedGeometry.smoothness, 1e-8),
        );
        expect(
          actualGeometry.rawBounds.top,
          closeTo(expectedGeometry.rawBounds.top, 1e-8),
        );
        expect(
          actualGeometry.rawBounds.bottom,
          closeTo(expectedGeometry.rawBounds.bottom, 1e-8),
        );
      }
      final returning = motion.frame;
      expect(returning.open, lessThan(1));
      motion.step(
        opening: true,
        dt: 0,
        joined: _geometry(returning).stretchJoined,
        itemCount: 4,
      );
      _same(motion.frame, returning);
      expect(motion.history.rewinding, isFalse);
      expect(motion.history.last.time, closeTo(returning.time, 1e-10));
      motion.step(
        opening: true,
        dt: .016,
        joined: _geometry(returning).stretchJoined,
        itemCount: 4,
      );
      expect(motion.frame.open, greaterThan(returning.open));
      expect(motion.frame.time, closeTo(returning.time + .016, 1e-10));
      // The next return uses the new path, not discarded future samples.
      motion.step(
        opening: false,
        dt: .001,
        joined: _geometry(motion.frame).stretchJoined,
        itemCount: 4,
      );
      expect(
        motion.frame.time,
        closeTo(returning.time + .016 - .001 * 26 / 11, 1e-10),
      );
      expect(
        motion.step(opening: false, dt: 8, joined: false, itemCount: 4),
        isFalse,
      );
      _same(motion.frame, DropletPopupStretchFrame.closed);
      expect(motion.history.length, 1);
    },
  );

  test(
    'explicit bridge and recoil change the real SDF at the same progress',
    () {
      final loose = _geometry(_frame(.2, .4, 0, 0, 0));
      final held = _geometry(_frame(.2, .4, .8, .2, 0));
      expect(loose.body.top, greaterThan(held.body.top));
      expect(
        held.stretchTrigger.center.dy,
        greaterThan(loose.stretchTrigger.center.dy),
      );
      expect(
        held.geometry().smoothness,
        greaterThan(loose.geometry().smoothness),
      );
      expect(held.geometry().shapes.first.bounds, held.stretchTrigger);
      expect(held.geometry().shapes.last.bounds, held.body);
      expect(held.body.width, lessThan(loose.body.width));
    },
  );
}
