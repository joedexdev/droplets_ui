import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/rendering.dart' show RenderBox;
import 'package:flutter/scheduler.dart';

import 'droplet_motion.dart';

/// Local pointer pull based on the pinned engine.ts PULL and rubberBand
/// (MIT, 54339a38f2c8df4fd52243ece1e813cc4eeeaa86). The caller supplies
/// coordinates in the untransformed host, so the visual stretch never
/// feeds back into gesture coordinates.
final class DropletPullState {
  final x = DropletSpringState(0);
  final y = DropletSpringState(0);
  Size size = Size.zero;
  Offset? _down, _now;
  Offset _drift = Offset.zero;

  bool get held => _down != null;
  Offset get offset => Offset(x.x, y.x);
  bool get small => size.longestSide <= 72;

  void begin(Size bounds, Offset position) {
    if (bounds.isEmpty || !bounds.isFinite || !position.isFinite) return;
    size = bounds;
    _down = _now = position;
  }

  void move(Offset position) {
    if (held && position.isFinite) _now = position;
  }

  void release() => _down = _now = null;

  void reset() {
    release();
    x.snap(0);
    y.snap(0);
    _drift = Offset.zero;
  }

  static double rubberBand(double offset, double limit) => limit <= 0
      ? 0
      : offset.sign * limit * (1 - 1 / (offset.abs() * .55 / limit + 1));

  Offset get target {
    if (!held) return Offset.zero;
    final point = _now!;
    final delta = small
        ? point - _down!
        : Offset(
            point.dx - point.dx.clamp(0.0, size.width),
            point.dy - point.dy.clamp(0.0, size.height),
          );
    final limit = small
        ? 4 + .15 * size.longestSide
        : math.min(10.0, 3 + .04 * size.longestSide);
    return Offset(rubberBand(delta.dx, limit), rubberBand(delta.dy, limit));
  }

  // engine.ts PULL.driftIn. Input remains in the untransformed hit box.
  bool observeLayout(Offset delta, double dt) {
    if (!held || dt <= 0 || !dt.isFinite || !delta.isFinite) return false;
    _drift += (delta / dt - _drift) * math.min(1.0, dt * 12);
    if (delta == Offset.zero && _drift.distanceSquared < .0001) {
      _drift = Offset.zero;
    }
    return delta != Offset.zero || _drift != Offset.zero;
  }

  bool step(double dt) {
    if (!held) {
      double fade(double v) => v.abs() < 1 ? 0 : v * math.exp(-dt * 10);
      _drift = Offset(fade(_drift.dx), fade(_drift.dy));
    }
    final goal = target;
    final spring = held
        ? DropletSpringSpec(
            omega: 2 * math.pi / (.18 + .0005 * size.longestSide),
            zeta: 1,
          )
        : const DropletSpringSpec(omega: 2 * math.pi / .5, zeta: .58);
    final a = x.step(goal.dx, spring, dt);
    final b = y.step(goal.dy, spring, dt);
    return a || b || _drift != Offset.zero;
  }

  Offset get stretch {
    if (size.isEmpty) return const Offset(1, 1);
    final most = small ? .2 : .12;
    double along(DropletSpringState p, double length, double drift) => math.min(
      most,
      .5 * p.x.abs() / length +
          .00007 * p.velocity.abs() +
          .00005 * drift.abs(),
    );
    final kx = along(x, size.width, _drift.dx),
        ky = along(y, size.height, _drift.dy);
    return Offset((1 + kx) / math.sqrt(1 + ky), (1 + ky) / math.sqrt(1 + kx));
  }
}

/// Watches layout only on frames the application already schedules. A resting
/// hold requests no extra frames. Movement wakes the control's existing ticker.
class DropletPullTracking {
  DropletPullTracking(this.state, {required this.box, required this.wake});
  final DropletPullState state;
  final RenderBox? Function() box;
  final void Function() wake;
  Offset? _pointer, _origin;
  Duration? _last;
  bool _pending = false, _disposed = false;

  void begin(Offset global) {
    final target = box();
    if (_disposed || target == null || !target.attached || !target.hasSize) {
      return;
    }
    _pointer = global;
    _origin = target.localToGlobal(Offset.zero);
    _last = null;
    state.begin(target.size, target.globalToLocal(global));
    _watch();
  }

  void move(Offset global) {
    _pointer = global;
    final target = box();
    if (target != null && target.attached && target.hasSize) {
      state.move(target.globalToLocal(global));
    }
  }

  void release() {
    _pointer = null;
    state.release();
  }

  void dispose() {
    _disposed = true;
    release();
  }

  void _watch() {
    if (_pending || _disposed || !state.held) return;
    _pending = true;
    SchedulerBinding.instance.addPostFrameCallback((time) {
      _pending = false;
      if (_disposed || !state.held || _pointer == null) return;
      final target = box();
      if (target == null || !target.attached || !target.hasSize) {
        release();
        wake();
        return;
      }
      final origin = target.localToGlobal(Offset.zero);
      final dt = _last == null
          ? 0.0
          : ((time - _last!).inMicroseconds / 1000000).clamp(0.0, .05);
      final before = state.target;
      state.move(target.globalToLocal(_pointer!));
      final moving = state.observeLayout(origin - _origin!, dt);
      _origin = origin;
      _last = time;
      if (moving || before != state.target) wake();
      _watch();
    });
  }
}
