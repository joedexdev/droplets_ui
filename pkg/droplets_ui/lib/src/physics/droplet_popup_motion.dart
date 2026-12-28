import 'dart:math' as math;

import 'droplet_motion.dart';

/// Pinned glass-popup.tsx advance(). Native placement and optical rendering
/// share these coordinates. Reversing direction preserves spring velocities.
final class DropletPopupMotion {
  final lead = DropletSpringState(0);
  final cross = DropletSpringState(0);
  final calm = DropletSpringState(0);
  final drop = DropletSpringState(0);
  final recoil = DropletSpringState(0);
  bool _pushed = false;
  double _waited = 0;

  void snap({required bool open}) {
    for (final s in [lead, cross, calm, drop]) {
      s.snap(open ? 1 : 0);
    }
    recoil.snap(0);
    _pushed = open;
    _waited = open ? .2 : 0;
  }

  // engine.ts MENU and MORPH. The throw uses a weight of 8.
  static const _grow = DropletSpringSpec(omega: 2 * math.pi / .94, zeta: .82);
  static const _shrink = DropletSpringSpec(omega: 2 * math.pi / .56, zeta: .9);
  static const _back = DropletSpringSpec(omega: 14, zeta: 1);
  static const _lead = DropletSpringSpec(omega: 30, zeta: 1);
  static const _cross = DropletSpringSpec(omega: 16, zeta: .58);
  static const _calm = DropletSpringSpec(omega: 12, zeta: 1);
  static const _drop = DropletSpringSpec(omega: 9, zeta: 1);
  static final _swing = DropletSpringSpec(omega: 17.5 / math.sqrt(8), zeta: .6);

  bool step(double dt, {required bool opening, required bool morph}) {
    final goal = opening ? 1.0 : 0.0;
    if (!morph) {
      final moving = lead.step(goal, opening ? _grow : _shrink, dt);
      return moving && (opening || lead.x > .012 || lead.velocity.abs() > .15);
    }

    if (opening && !_pushed) {
      if (lead.x > .02) {
        _waited = .2;
      } else {
        _waited = 0;
        recoil.velocity += 1;
      }
    }
    _pushed = opening;
    final held = opening && _waited < .1;
    if (opening) _waited += dt;
    final first = held || lead.step(goal, opening ? _lead : _back, dt);
    final second = held || cross.step(goal, opening ? _cross : _back, dt);
    final corners = held || calm.step(goal, opening ? _calm : _back, dt);
    final falling =
        (opening && _waited < .2) ||
        drop.step(goal, opening ? _drop : _back, dt);
    recoil.step(0, opening ? _swing : _back, dt);
    if (recoil.x.abs() < .006 && recoil.velocity.abs() < .02) recoil.snap(0);
    if (!opening && math.max(lead.x, math.max(cross.x, calm.x)) < .004) {
      return false;
    }
    return first || second || corners || falling || recoil.x != 0;
  }
}
