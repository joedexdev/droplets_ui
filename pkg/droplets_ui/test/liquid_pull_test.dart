import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/physics/droplet_pull.dart';

void main() {
  test('small body uses press origin, bounded symmetric rubber band', () {
    final pull = DropletPullState()
      ..begin(const Size(64, 48), const Offset(30, 20));
    expect(pull.small, isTrue);
    expect(pull.target, Offset.zero);
    pull.move(const Offset(50, 10));
    expect(
      pull.target.dx,
      closeTo(13.6 * (1 - 1 / (20 * .55 / 13.6 + 1)), 1e-12),
    );
    expect(
      pull.target.dy,
      closeTo(-DropletPullState.rubberBand(10, 13.6), 1e-12),
    );
    pull.move(const Offset(1000000, -1000000));
    expect(pull.target.dx, inExclusiveRange(0, 13.6));
    expect(pull.target.dy, inExclusiveRange(-13.6, 0));
    pull.move(const Offset(30, 20));
    expect(pull.target, Offset.zero);
  });

  test('page drift uses the pinned smoothing and transverse stretch', () {
    final pull = DropletPullState()
      ..begin(const Size(48, 48), const Offset(24, 24));
    pull.observeLayout(const Offset(8, 0), 1 / 60);
    // 480 px/s of layout motion, smoothed by min(1, dt * 12).
    final along = 1 + .00005 * 96;
    expect(pull.stretch.dx, closeTo(along, 1e-12));
    expect(pull.stretch.dy, closeTo(1 / math.sqrt(along), 1e-12));
    pull.release();
    pull.step(1 / 60);
    expect(
      pull.stretch.dx,
      closeTo(1 + .00005 * 96 * math.exp(-10 / 60), 1e-12),
    );
    pull.reset();
    expect(pull.stretch, const Offset(1, 1));
  });

  test('large body only pulls outside its stable host bounds', () {
    final pull = DropletPullState()
      ..begin(const Size(200, 48), const Offset(20, 20));
    expect(pull.small, isFalse);
    pull.move(const Offset(199, 47));
    expect(pull.target, Offset.zero);
    pull.move(const Offset(220, -10));
    expect(pull.target.dx, closeTo(DropletPullState.rubberBand(20, 10), 1e-12));
    expect(
      pull.target.dy,
      closeTo(-DropletPullState.rubberBand(10, 10), 1e-12),
    );
  });

  test(
    'critical follow matches analytic trajectory, release returns to rest',
    () {
      final pull = DropletPullState()
        ..begin(const Size(64, 48), const Offset(30, 20));
      pull.move(const Offset(50, 20));
      final target = pull.target.dx;
      final omega = 2 * math.pi / (.18 + .0005 * 64);
      for (var frame = 1; frame <= 12; frame++) {
        pull.step(1 / 120);
        final t = frame / 120;
        expect(
          pull.offset.dx,
          closeTo(target * (1 - (1 + omega * t) * math.exp(-omega * t)), 1e-6),
        );
        expect(pull.offset.dy, 0);
        expect(pull.stretch.dx, inInclusiveRange(1, 1.2));
        expect(pull.stretch.dy, inInclusiveRange(1 / math.sqrt(1.2), 1));
      }
      pull.release();
      expect(pull.target, Offset.zero);
      for (var i = 0; i < 240; i++) {
        pull.step(1 / 120);
      }
      expect(pull.offset.dx, closeTo(0, .01));
      pull.reset();
      expect(pull.offset, Offset.zero);
      expect(pull.stretch, const Offset(1, 1));
      expect(pull.held, isFalse);
    },
  );
}
