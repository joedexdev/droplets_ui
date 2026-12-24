import 'dart:async';

import 'package:flutter/foundation.dart';

/// Internal shared lifecycle for the two asynchronous signature actions.
enum LiquidAsyncPhase { idle, pending, success, error }

class LiquidAsyncAction extends ChangeNotifier {
  LiquidAsyncPhase phase = LiquidAsyncPhase.idle;
  Object? error;
  StackTrace? stackTrace;
  Duration? _resetAfter;
  Timer? _resetTimer;
  bool _discardResult = false;
  bool _disposed = false;

  bool get canStart =>
      !_disposed &&
      (phase == LiquidAsyncPhase.idle || phase == LiquidAsyncPhase.error);

  void configureReset(Duration? duration) {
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
    if (phase == LiquidAsyncPhase.success &&
        duration != null &&
        duration > Duration.zero) {
      _resetTimer = Timer(duration, reset);
    }
  }

  /// Never unlock a pending request early. A reset invalidates its result,
  /// but cannot cancel an arbitrary Future or permit a duplicate request.
  void reset() {
    if (_disposed) return;
    _resetTimer?.cancel();
    _resetTimer = null;
    if (phase == LiquidAsyncPhase.pending) {
      _discardResult = true;
      return;
    }
    if (phase != LiquidAsyncPhase.idle) {
      _setPhase(LiquidAsyncPhase.idle);
    }
  }

  void _setPhase(LiquidAsyncPhase value, {Object? failure, StackTrace? stack}) {
    phase = value;
    error = failure;
    stackTrace = stack;
    _scheduleReset();
    notifyListeners();
  }

  Future<void> run(
    Future<void> Function()? callback,
    void Function(Object, StackTrace)? onError,
  ) async {
    if (!canStart || callback == null) return;
    _discardResult = false;
    // Lock synchronously before invoking user code, including reentrancy.
    _setPhase(LiquidAsyncPhase.pending);
    Object? failure;
    StackTrace? stack;
    try {
      await callback();
    } catch (caught, trace) {
      failure = caught;
      stack = trace;
    }
    if (_disposed) return;
    if (_discardResult) {
      _discardResult = false;
      _setPhase(LiquidAsyncPhase.idle);
      return;
    }
    if (failure == null) {
      _setPhase(LiquidAsyncPhase.success);
      return;
    }
    _setPhase(LiquidAsyncPhase.error, failure: failure, stack: stack);
    if (onError != null && !_disposed) {
      try {
        onError(failure, stack!);
      } catch (callbackError, callbackStack) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: callbackError,
            stack: callbackStack,
            library: 'liquidglass_ui',
            context: ErrorDescription(
              'while reporting an async liquid action error',
            ),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _resetTimer?.cancel();
    super.dispose();
  }
}
