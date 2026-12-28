import 'dart:math' as math;

import '../physics/droplet_motion.dart';

/// Pinned glass-popup.tsx:179–182. A row rises 6 logical pixels into
/// place using its own reveal, while the list fades together on return.
/// Disabled colors remain the native control's responsibility.
final class DropletPopupEntryVisual {
  const DropletPopupEntryVisual._(this.opacity, this.dy);

  static const settled = DropletPopupEntryVisual._(1, 0);

  factory DropletPopupEntryVisual.stretch({
    required double listOpacity,
    required double reveal,
    required int index,
  }) {
    final progress = ((reveal - index * .06) / .22).clamp(0.0, 1.0);
    return DropletPopupEntryVisual._(
      listOpacity.clamp(0.0, 1.0) * progress,
      (1 - progress) * 6,
    );
  }

  final double opacity, dy;
}

/// The optical coordinates actually drawn during a stretch. Time is in
/// seconds of opening motion, not wall time or the lifetime of a route.
final class DropletPopupStretchFrame {
  const DropletPopupStretchFrame({
    required this.time,
    required this.open,
    required this.bridge,
    required this.recoil,
    required this.reveal,
    required this.snapped,
  });

  static const closed = DropletPopupStretchFrame(
    time: 0,
    open: 0,
    bridge: 0,
    recoil: 0,
    reveal: 0,
    snapped: false,
  );

  final double time, open, bridge, recoil, reveal;
  final bool snapped;

  bool rested(int count) =>
      open >= .995 && bridge <= .02 && reveal >= count * .06 + .22;

  static DropletPopupStretchFrame interpolate(
    DropletPopupStretchFrame a,
    DropletPopupStretchFrame b,
    double time,
  ) {
    if (time <= a.time) return a;
    if (time >= b.time) return b;
    final u = (time - a.time) / (b.time - a.time);
    double mix(double x, double y) => x + (y - x) * u;
    return DropletPopupStretchFrame(
      time: time,
      open: mix(a.open, b.open),
      bridge: mix(a.bridge, b.bridge),
      recoil: mix(a.recoil, b.recoil),
      reveal: mix(a.reveal, b.reveal),
      snapped: a.snapped,
    );
  }
}

/// Bounded numeric history, with no image handles, route state or timers.
/// Pinned glass-popup.tsx:1094–1145; GOOEY.closeSpeed/openSpeed = 26/11.
/// Preserve both endpoints even if a very high refresh rate exhausts the
/// budget: compact interior samples in place rather than lose the start.
final class DropletPopupStretchHistory {
  static const capacity = 1500;
  static const closePace = 26 / 11;
  final _frames = <DropletPopupStretchFrame>[DropletPopupStretchFrame.closed];
  double? _cursor;

  int get length => _frames.length;
  bool get rewinding => _cursor != null;
  double? get cursor => _cursor;
  DropletPopupStretchFrame get last => _frames.last;

  void reset() {
    _frames
      ..clear()
      ..add(DropletPopupStretchFrame.closed);
    _cursor = null;
  }

  void record(DropletPopupStretchFrame frame) {
    assert(!rewinding);
    if (frame.time <= last.time) {
      if (frame.time == last.time) _frames[_frames.length - 1] = frame;
      return;
    }
    if (_frames.length >= capacity) {
      for (var i = _frames.length - 2; i > 0; i -= 2) {
        _frames.removeAt(i);
      }
    }
    _frames.add(frame);
  }

  DropletPopupStretchFrame sample(double time) {
    if (time <= _frames.first.time) return _frames.first;
    if (time >= last.time) return last;
    var lo = 0, hi = _frames.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) ~/ 2;
      if (_frames[mid].time <= time) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return DropletPopupStretchFrame.interpolate(_frames[lo], _frames[hi], time);
  }

  bool begin(int itemCount) {
    if (rewinding) return true;
    if (_frames.length < 2 || last.open <= .004) return false;
    var i = _frames.length - 1;
    while (i > 0 && _frames[i].rested(itemCount)) {
      i--;
    }
    _cursor = _frames[math.min(i + 1, _frames.length - 1)].time;
    return true;
  }

  /// Caller releases the passive body when the cursor reaches zero.
  DropletPopupStretchFrame rewind(double dt) {
    final at = math.max(0.0, _cursor! - dt * closePace);
    _cursor = at;
    return sample(at);
  }

  /// Insert the interpolated turning point before recording new motion.
  /// Future frames from the interrupted opening are no longer authoritative.
  DropletPopupStretchFrame resume() {
    final at = _cursor!;
    final frame = sample(at);
    _frames.removeWhere((f) => f.time > at);
    _cursor = null;
    record(frame);
    return frame;
  }
}

/// The bounded stretch engine uses independent upstream springs, then
/// records their actual displayed states. Native layout supplies the
/// previous frame's joined state (not a guessed progress threshold).
final class DropletPopupStretchMotion {
  final history = DropletPopupStretchHistory();
  final _open = DropletSpringState(0);
  final _bridge = DropletSpringState(0);
  final _recoil = DropletSpringState(0);
  double _time = 0, _reveal = 0, _out = 0;
  bool _snapped = false, _pushed = false, _wasJoined = false;
  bool _settled = false;
  DropletPopupStretchFrame frame = DropletPopupStretchFrame.closed;

  static const _openSpec = DropletSpringSpec(omega: 11, zeta: 1);
  static const _attach = DropletSpringSpec(omega: 28, zeta: 1);
  static const _detach = DropletSpringSpec(omega: 5.6, zeta: 1);
  static const _letGo = DropletSpringSpec(omega: 16, zeta: 1);
  static final _recoilSpec = DropletSpringSpec(
    omega: 4 / math.sqrt(6),
    zeta: .999,
  );

  double get listOpacity => _out;
  bool get isSettled => _settled;
  bool needsOpening(int itemCount) =>
      !_settled || history.rewinding || _reveal < itemCount * .06 + .22;
  double rowOpacity(int index) => DropletPopupEntryVisual.stretch(
    listOpacity: _out,
    reveal: _reveal,
    index: index,
  ).opacity;

  void reset() {
    history.reset();
    _open.snap(0);
    _bridge.snap(0);
    _recoil.snap(0);
    _time = _reveal = _out = 0;
    _snapped = _pushed = _wasJoined = _settled = false;
    frame = DropletPopupStretchFrame.closed;
  }

  void snapOpen(int itemCount) {
    reset();
    _open.snap(1);
    _out = 1;
    _reveal = itemCount * .06 + .22;
    _settled = _snapped = _pushed = true;
    frame = _snapshot();
  }

  void _restore(DropletPopupStretchFrame value) {
    frame = value;
    _time = value.time;
    _open.snap(value.open);
    _bridge.snap(value.bridge);
    _recoil.snap(value.recoil);
    _reveal = value.reveal;
    _snapped = value.snapped;
  }

  DropletPopupStretchFrame _snapshot() => DropletPopupStretchFrame(
    time: _time,
    open: _open.x,
    bridge: _bridge.x,
    recoil: _recoil.x,
    reveal: _reveal,
    snapped: _snapped,
  );

  /// Returns true while the passive optical surface needs another frame.
  /// Native content is removed by its own route on close. A separately
  /// retained foreground may use the recorded reveal and list opacity;
  /// the same reveal is restored on a route opened mid-return.
  bool step({
    required bool opening,
    required double dt,
    required bool joined,
    required int itemCount,
  }) {
    if (opening && history.rewinding) {
      _restore(history.resume());
      _pushed = _open.x > .02;
      _wasJoined = joined;
      _settled = false;
    }
    if (!opening) {
      _settled = false;
      _out = math.max(0.0, _out - dt / .07);
      if (history.begin(itemCount)) {
        _restore(history.rewind(dt));
        if (frame.time <= 0) {
          reset();
          return false;
        }
        return true;
      }
      // There was no meaningful visible opening (e.g. immediate cancel).
      // Do not invent a reverse trace or retain an invisible route.
      reset();
      return false;
    }
    _out = 1;
    if (dt <= 0) return !_settled;
    // All native entries must become readable even for an exceptionally
    // long list. The time ceiling below snaps the reveal to its end.
    final shown = itemCount * .06 + .22;
    if (_settled && _reveal >= shown) return false;
    _settled = false;
    final m1 = _open.step(1, _openSpec, dt);
    final attached = _open.x < .1;
    final m2 = _bridge.step(
      attached ? 1 : 0,
      attached
          ? _attach
          : _snapped
          ? _letGo
          : _detach,
      dt,
    );
    // GOOEY.kick/weight = 1. The trigger's recoil is quantized only
    // when converted to geometry, not in the recorded spring state.
    if (!_pushed && _open.x > .02) {
      _pushed = true;
      _recoil.velocity += .5;
    }
    if (_wasJoined && !joined && !_snapped) {
      _snapped = true;
      _recoil.velocity += 1;
    }
    _wasJoined = joined;
    var m3 = _recoil.step(0, _recoilSpec, dt);
    if (m3 && _recoil.x.abs() < .006 && _recoil.velocity.abs() < .02) {
      _recoil.snap(0);
      m3 = false;
    }
    if (_open.x > .85) _reveal = math.min(shown, _reveal + dt);
    _time += dt;
    final moving = m1 || m2 || m3 || _reveal < shown;
    // Bound even a huge native list or prolonged interruption. In normal
    // use the pinned springs settle well before this exceptional ceiling.
    if (!moving || _time >= 8) {
      _open.snap(1);
      _bridge.snap(0);
      _recoil.snap(0);
      _reveal = shown;
      _settled = true;
    }
    frame = _snapshot();
    history.record(frame);
    return !_settled;
  }
}
