import 'dart:async';

import 'package:flutter/foundation.dart';

/// The lifecycle phase of a [DropletActionController].
enum DropletActionPhase {
  /// No operation is in flight and no result is showing. The control can
  /// start a new operation.
  idle,

  /// The operation is in flight. The lock is held until its Future settles.
  running,

  /// The most recent operation completed successfully. The control stays
  /// locked until [DropletActionController.reset] or a timed reset.
  completed,

  /// The most recent operation failed. The control can retry immediately.
  failed,
}

/// An immutable snapshot of a [DropletActionController]'s current state.
///
/// Failure details ([error] and [stackTrace]) are only present when [phase]
/// is [DropletActionPhase.failed]. [isRunning] is a convenience alias for
/// `phase == DropletActionPhase.running`.
@immutable
class DropletActionState {
  const DropletActionState({
    this.phase = DropletActionPhase.idle,
    this.error,
    this.stackTrace,
  }) : assert(
         phase != DropletActionPhase.failed || error != null,
         'A failed state must carry the original error.',
       );

  /// The current lifecycle phase.
  final DropletActionPhase phase;

  /// The original failure when [phase] is [DropletActionPhase.failed].
  final Object? error;

  /// The original stack trace when [phase] is [DropletActionPhase.failed].
  final StackTrace? stackTrace;

  /// Whether the operation is currently in flight.
  bool get isRunning => phase == DropletActionPhase.running;

  /// Whether no operation is in flight and no result is showing.
  bool get isIdle => phase == DropletActionPhase.idle;

  /// Whether the most recent operation completed successfully.
  bool get isCompleted => phase == DropletActionPhase.completed;

  /// Whether the most recent operation failed.
  bool get isFailed => phase == DropletActionPhase.failed;

  @override
  bool operator ==(Object other) =>
      other is DropletActionState &&
      other.phase == phase &&
      other.error == error &&
      other.stackTrace == stackTrace;

  @override
  int get hashCode => Object.hash(phase, error, stackTrace);

  @override
  String toString() =>
      'DropletActionState($phase, isRunning: $isRunning'
      '${error == null ? '' : ', error: $error'})';
}

/// Drives the shared asynchronous lifecycle of [DropletActionButton] and
/// [DropletSlideToConfirm].
///
/// The controller exposes an immutable [DropletActionState] through
/// [ValueListenable]. It owns exactly one submitting control and any number
/// of observers. When a control is built without a controller, it creates and
/// disposes its own; when an owner supplies one, the owner disposes it.
///
/// [reset] returns a completed or failed control to idle, and marks an
/// in-flight result as discarded without cancelling the underlying Future or
/// releasing the lock early. There is no public phase setter.
class DropletActionController extends ChangeNotifier
    implements ValueListenable<DropletActionState> {
  DropletActionController({Duration? resetAfter}) : _defaultReset = resetAfter {
    configureReset(resetAfter);
  }

  DropletActionState _value = const DropletActionState();
  final Duration? _defaultReset;
  Duration? _resetAfter;
  Timer? _resetTimer;
  bool _discardResult = false;
  bool _disposed = false;
  Object? _owner;

  @override
  DropletActionState get value => _value;

  /// Whether a new operation may start: idle, or failed and ready to retry.
  bool get canStart =>
      !_disposed &&
      (_value.phase == DropletActionPhase.idle ||
          _value.phase == DropletActionPhase.failed);

  bool get isRunning => _value.isRunning;

  /// Configures the automatic reset after a completed operation.
  ///
  /// Null restores the controller default. Zero keeps the control locked until
  /// an explicit [reset]. Failed results are never auto-reset so a retry
  /// stays available.
  void configureReset(Duration? duration) {
    duration ??= _defaultReset;
    if (duration != null && duration.isNegative) {
      throw ArgumentError.value(duration, 'resetAfter', 'Must be nonnegative');
    }
    if (_resetAfter == duration) return;
    _resetAfter = duration;
    _scheduleReset();
  }

  void _scheduleReset() {
    _resetTimer?.cancel();
    _resetTimer = null;
    final duration = _resetAfter;
    if (_value.phase == DropletActionPhase.completed &&
        duration != null &&
        duration > Duration.zero) {
      _resetTimer = Timer(duration, reset);
    }
  }

  /// Resets a completed or failed control back to idle.
  ///
  /// Resetting while running marks the in-flight result to be discarded but
  /// keeps the lock until the Future settles; it cannot cancel caller work
  /// or permit a duplicate request.
  void reset() {
    if (_disposed) return;
    _resetTimer?.cancel();
    _resetTimer = null;
    if (_value.phase == DropletActionPhase.running) {
      _discardResult = true;
      return;
    }
    if (_value.phase != DropletActionPhase.idle) {
      _setValue(const DropletActionState());
    }
  }

  void _setValue(DropletActionState next) {
    if (_disposed || next == _value) return;
    _value = next;
    _scheduleReset();
    notifyListeners();
  }

  /// Runs [operation] through the lifecycle.
  ///
  /// The lock is acquired synchronously, [onStarted] is called once, then
  /// [operation] is invoked. For a current result it delivers exactly one of
  /// [onCompleted] or [onError], preserving the original stack. Exceptions
  /// thrown by the callbacks are reported through the Flutter error pipeline
  /// without replaying work or changing the resulting phase.
  Future<void> run({
    Future<void> Function()? operation,
    void Function()? onStarted,
    void Function()? onCompleted,
    void Function(Object, StackTrace)? onError,
  }) async {
    if (operation == null || !canStart) return;
    _discardResult = false;
    // Lock synchronously before invoking user code, including reentrancy.
    _setValue(const DropletActionState(phase: DropletActionPhase.running));
    _report(() {
      onStarted?.call();
    });

    Object? failure;
    StackTrace? stack;
    try {
      await operation();
    } catch (caught, trace) {
      failure = caught;
      stack = trace;
    }

    if (_disposed) return;
    if (_discardResult) {
      _discardResult = false;
      _setValue(const DropletActionState());
      return;
    }

    if (failure == null) {
      _setValue(const DropletActionState(phase: DropletActionPhase.completed));
      _report(() {
        onCompleted?.call();
      });
      return;
    }

    final error = failure;
    final trace = stack;
    _setValue(
      DropletActionState(
        phase: DropletActionPhase.failed,
        error: error,
        stackTrace: trace,
      ),
    );
    _report(() {
      onError?.call(error, trace!);
    });
  }

  void _report(void Function() callback) {
    try {
      callback();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'droplets_ui',
          context: ErrorDescription(
            'while reporting a droplet action callback',
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _owner = null;
    _disposed = true;
    _resetTimer?.cancel();
    super.dispose();
  }
}

/// Library-internal binding. Observers can listen without becoming submitters.
extension DropletActionBinding on DropletActionController {
  void attachAction(Object owner) {
    if (_disposed || _owner != null) {
      throw StateError(
        'A DropletActionController requires a single live submitting control.',
      );
    }
    _owner = owner;
  }

  void detachAction(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    if (isRunning) reset();
  }
}
