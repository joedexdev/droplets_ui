// Isolated, caller-clocked lifecycle prototype. No Flutter dependencies,
// timers, global registry, images, or implicit capture. Not a public widget.
import 'dart:async';
import 'dart:math' as math;

import 'droplet_page_optics.dart';

enum PageGatherMode { timed, manual }

/// Standalone gather/lean lifecycle, corresponding to gatherPage and
/// leanPage (glass-gather.ts:514–529,574–599). No capture or ticker is
/// installed by this controller; the adapter drives time and freshness.
final class PageGatherController {
  PageGatherField? _field;
  PageOpticalSource? _source;
  PageGatherMode? _mode;
  PageGatherFrame _frame = PageGatherFrame(gather: 0, haze: 0);
  bool _frozen = false, _disposed = false;
  double _from = 0;
  Duration _elapsed = Duration.zero;

  PageGatherField? get field => _field;
  PageOpticalSource? get source => _source;
  PageGatherMode? get mode => _mode;
  PageGatherFrame get frame => _frame;
  bool get active => _mode != null;
  bool get sourceFrozen => _frozen;

  /// A second timed gather in the same field/source starts from the
  /// previously displayed lean. A changed field or source starts flat:
  /// those geometries need not be compatible. Manual lean starts flat.
  bool start({
    required PageGatherField field,
    required PageOpticalSource source,
    PageGatherMode mode = PageGatherMode.timed,
    bool reducedMotion = false,
  }) {
    if (_disposed) throw StateError('Disposed page gather controller.');
    if (reducedMotion || field.bounds == null) {
      cancel();
      return false;
    }
    if (!_matches(field, source)) {
      cancel();
      throw ArgumentError('Source does not match gather viewport.');
    }
    final from =
        mode == PageGatherMode.timed &&
            identical(field, _field) &&
            identical(source.identity, _source?.identity)
        ? _frame.gather
        : 0.0;
    _field = field;
    _source = source;
    _mode = mode;
    _frozen = false;
    _from = from;
    _elapsed = Duration.zero;
    _frame = PageGatherFrame(gather: from, haze: pageUnit(from));
    return true;
  }

  bool _matches(PageGatherField field, PageOpticalSource source) =>
      field.viewportWidth == source.logicalWidth &&
      field.viewportHeight == source.logicalHeight;

  /// Only accepts a fresh, same-viewport descriptor before [freezeSource].
  /// Capture generation checks and actual handle release belong to the
  /// adapter. An incompatible viewport cancels the visible field.
  bool replaceSource(PageOpticalSource source) {
    if (!active || _frozen) return false;
    if (!_matches(_field!, source)) {
      cancel();
      return false;
    }
    if (identical(source.identity, _source!.identity)) return false;
    _source = source;
    return true;
  }

  void freezeSource() {
    if (active) _frozen = true;
  }

  void tick(Duration elapsed) {
    if (_disposed) throw StateError('Disposed page gather controller.');
    if (_mode != PageGatherMode.timed) return;
    if (elapsed.isNegative || elapsed < _elapsed) {
      throw ArgumentError('Gather clock must be monotonic.');
    }
    _elapsed = elapsed;
    final next = PageGatherFrame.at(elapsed, _field!.reach, from: _from);
    if (next == null) {
      cancel();
    } else {
      _frame = next;
    }
  }

  void lean(double amount, {double? haze}) {
    _requireManual();
    final soft = haze ?? amount;
    if (!amount.isFinite || !soft.isFinite) {
      throw ArgumentError('Nonfinite lean.');
    }
    _frame = PageGatherFrame(
      gather: amount.clamp(0.0, 2.0),
      haze: pageUnit(soft),
      front: _frame.front,
      ring: _frame.ring,
    );
  }

  void ripple(double along, double strength) {
    _requireManual();
    if (!along.isFinite || !strength.isFinite) {
      throw ArgumentError('Nonfinite ripple.');
    }
    _frame = PageGatherFrame(
      gather: _frame.gather,
      haze: _frame.haze,
      front: pageUnit(along) * _field!.reach,
      ring: strength.clamp(0.0, 2.0),
    );
  }

  void _requireManual() {
    if (_mode != PageGatherMode.manual) {
      throw StateError('No active manual gather.');
    }
  }

  void cancel() {
    _field = null;
    _source = null;
    _mode = null;
    _frozen = false;
    _frame = PageGatherFrame(gather: 0, haze: 0);
  }

  void dispose() {
    if (_disposed) return;
    cancel();
    _disposed = true;
  }
}

enum PageSweepPhase {
  idle,
  waiting,
  strike,
  turning,
  lateTurn,
  wave,
  completed,
  fallback,
  failed,
  cancelled,
}

/// CPU-side lifecycle for the pinned sweep's work -> lean -> strike ->
/// turn -> wave. Source metadata is not a resource lease: the adapter must
/// retain/dispose real images and verify capture epochs independently.
///
/// The clock is elapsed wall time since the accepted start, supplied by the
/// caller. Asynchronous readiness is observed at the next tick; no timer
/// or implicit task continues after disposal. At most one run is active.
/// Cancelling never pretends to cancel an arbitrary Future or undo a route
/// change that was already invoked.
final class PageSweepController {
  PageSweepPhase _phase = PageSweepPhase.idle;
  PageSweepPhase get phase => _phase;
  bool get active => switch (_phase) {
    PageSweepPhase.waiting ||
    PageSweepPhase.strike ||
    PageSweepPhase.turning ||
    PageSweepPhase.lateTurn ||
    PageSweepPhase.wave => true,
    _ => false,
  };

  bool _disposed = false;
  int _generation = 0;
  Duration _elapsed = Duration.zero;
  double _phaseAt = 0;
  double _leanFrom = 0, _hazeFrom = 0, _snapFrom = 0, _breakFrom = 0;
  bool _workReady = false, _changeReady = false;
  bool _changeInvoked = false;
  bool _changeInFlight = false;
  bool get changeInvoked => _changeInvoked;

  /// An invoked change cannot be cancelled. Block another start until it
  /// settles, even after optical cancellation.
  bool get changeInFlight => _changeInFlight;
  Object? error;
  StackTrace? errorStack;

  PageGatherField? _gatherField;
  PageWaveField? _waveField;
  PageGatherField? get gatherField => _gatherField;
  PageWaveField? get waveField => _waveField;
  PageOpticalSource? _old, _new, _pending;
  PageOpticalSource? get oldSource => _old;
  PageOpticalSource? get newSource => _new;
  FutureOr<PageOpticalSource> Function()? _change;
  PageGatherFrame _lean = PageGatherFrame(gather: 0, haze: 0);
  PageGatherFrame get lean => _lean;
  PageWaveFront? _front;
  PageWaveFront? get front => _front;

  static const minGatherMs = 1500.0;
  static const hold = 1.35;
  static const strike = 1.8;
  static const strikeMs = 700.0;
  static const turnBudgetMs = 200.0;
  static const releaseMs = 240.0;

  /// A false return (reduced motion, unsupported source field, or busy)
  /// invokes neither callback; the caller owns its normal fallback action.
  /// The old source is a full explicit viewport snapshot. [change] must
  /// perform the actual turn once and return fresh captured new metadata.
  /// It runs only after successful work and the strike.
  bool start({
    required PageGatherField gather,
    required PageWaveField wave,
    required PageOpticalSource oldSource,
    required FutureOr<void> Function() work,
    required FutureOr<PageOpticalSource> Function() change,
    bool reducedMotion = false,
    double leanFrom = 0,
    double hazeFrom = 0,
  }) {
    if (_disposed) throw StateError('Disposed page sweep controller.');
    if (active || _changeInFlight || reducedMotion || gather.bounds == null) {
      return false;
    }
    if (gather.viewportWidth != wave.width ||
        gather.viewportHeight != wave.height ||
        gather.origin != wave.origin ||
        oldSource.logicalWidth != wave.width ||
        oldSource.logicalHeight != wave.height ||
        !leanFrom.isFinite ||
        leanFrom < 0 ||
        leanFrom > 2 ||
        !hazeFrom.isFinite ||
        hazeFrom < 0 ||
        hazeFrom > 1) {
      throw ArgumentError(
        'Sweep fields and explicit source must share viewport and origin.',
      );
    }
    final generation = ++_generation;
    _elapsed = Duration.zero;
    _phaseAt = 0;
    _leanFrom = leanFrom;
    _hazeFrom = hazeFrom;
    _workReady = _changeReady = _changeInvoked = false;
    error = null;
    errorStack = null;
    _old = oldSource;
    _new = _pending = null;
    _gatherField = gather;
    _waveField = wave;
    _change = change;
    _front = null;
    _lean = PageGatherFrame(gather: leanFrom, haze: hazeFrom);
    _phase = PageSweepPhase.waiting;
    Future<void>.sync(work).then<void>(
      (_) {
        if (_current(generation)) _workReady = true;
      },
      onError: (Object e, StackTrace stack) {
        if (_current(generation)) _fail(e, stack);
      },
    );
    return true;
  }

  bool _current(int generation) =>
      !_disposed && generation == _generation && active;

  void _fail(Object e, StackTrace stack) {
    error = e;
    errorStack = stack;
    _finish(PageSweepPhase.failed);
  }

  void _finish(PageSweepPhase phase) {
    ++_generation;
    _phase = phase;
    _old = _new = _pending = null;
    _gatherField = null;
    _waveField = null;
    _change = null;
    _front = null;
    _lean = PageGatherFrame(gather: 0, haze: 0);
  }

  void _turn(double now) {
    _phase = PageSweepPhase.turning;
    _phaseAt = now;
    _breakFrom = _lean.gather;
    _changeInvoked = true;
    _changeInFlight = true;
    final callback = _change!;
    _change = null;
    final generation = _generation;
    Future<PageOpticalSource>.sync(callback).then<void>(
      (source) {
        _changeInFlight = false;
        if (!_current(generation)) return;
        _pending = source;
        _changeReady = true;
      },
      onError: (Object e, StackTrace stack) {
        _changeInFlight = false;
        if (_current(generation)) _fail(e, stack);
      },
    );
  }

  /// Advance the state with real elapsed time. The pinned formulas are
  /// glass-sweep.ts:863–947, ease/land:951–953. A late turn conservatively
  /// drops optical work, waits for the already-invoked callback, then
  /// reports fallback (rather than synthesizing a second source or retrying
  /// navigation). Readiness is observed on ticks; no exact async completion
  /// timestamp is claimed, so missed frames may conservatively fall back.
  void tick(Duration elapsed) {
    if (_disposed) throw StateError('Disposed page sweep controller.');
    if (!active) return;
    if (elapsed.isNegative || elapsed < _elapsed) {
      throw ArgumentError('Sweep clock must be monotonic.');
    }
    _elapsed = elapsed;
    final now = elapsed.inMicroseconds / 1000;
    switch (_phase) {
      case PageSweepPhase.waiting:
        final p = pageUnit(now / minGatherMs);
        final gather =
            _leanFrom + math.max(0, hold - _leanFrom) * pageSmooth(0, 1, p) * p;
        _lean = PageGatherFrame(gather: gather, haze: _hazeFrom);
        if (_workReady && now >= minGatherMs) {
          _phase = PageSweepPhase.strike;
          _phaseAt = now;
          _snapFrom = gather;
        }
      case PageSweepPhase.strike:
        final top = math.max(strike, _snapFrom);
        final length = strikeMs * (1 - _snapFrom / top);
        final p = length > 0 ? pageUnit((now - _phaseAt) / length) : 1.0;
        final land = 1 - math.pow(1 - p, 3).toDouble();
        _lean = PageGatherFrame(
          gather: _snapFrom + (top - _snapFrom) * land,
          haze: _hazeFrom + (1 - _hazeFrom) * pageSmooth(0, 1, p),
        );
        if (p >= 1) _turn(now);
      case PageSweepPhase.turning:
        final source = _pending;
        if (now - _phaseAt > turnBudgetMs) {
          _phase = PageSweepPhase.lateTurn;
          _old = _new = null;
          _gatherField = null;
          _waveField = null;
          _lean = PageGatherFrame(gather: 0, haze: 0);
          if (_changeReady) _finish(PageSweepPhase.fallback);
        } else if (_changeReady && source != null) {
          if (!_old!.matchesViewport(source) ||
              identical(_old!.identity, source.identity)) {
            _finish(PageSweepPhase.fallback);
            return;
          }
          _new = source;
          _pending = null;
          _phase = PageSweepPhase.wave;
          _phaseAt = now;
          _front = _waveField!.at(Duration.zero);
        }
      case PageSweepPhase.lateTurn:
        if (_changeReady) _finish(PageSweepPhase.fallback);
      case PageSweepPhase.wave:
        final since = now - _phaseAt;
        final front = _waveField!.at(
          Duration(microseconds: (since * 1000).round()),
        );
        if (front.done) {
          _finish(PageSweepPhase.completed);
          return;
        }
        _front = front;
        final go = math.pow(math.max(0, 1 - since / releaseMs), 2).toDouble();
        _lean = _old == null
            ? PageGatherFrame(gather: 0, haze: 0)
            : PageGatherFrame(
                gather: _breakFrom * go,
                haze: math.min(1, _breakFrom) * go,
              );
        if (front.hasCleared) releaseOld();
      default:
        return;
    }
  }

  /// The old route/snapshot can be released early on input or once the
  /// front clears it. The remaining wave samples the new source only.
  /// The adapter must release actual image handles and restore route input.
  bool releaseOld() {
    if (_phase != PageSweepPhase.wave || _old == null) return false;
    _old = null;
    _gatherField = null;
    _lean = PageGatherFrame(gather: 0, haze: 0);
    return true;
  }

  /// Invoke for source invalidation, route removal, resize, reduced-motion
  /// change or explicit interruption. Subsequent Future completions are
  /// consumed but ignored, even if another run has since started.
  void cancel() {
    if (active) _finish(PageSweepPhase.cancelled);
  }

  void dispose() {
    if (_disposed) return;
    cancel();
    _disposed = true;
    ++_generation;
  }
}
