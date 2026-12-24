import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior, kPrimaryButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_async_action.dart';

/// A deliberate, one-shot confirmation. By default, only a drag originating on
/// the thumb and released at or beyond [threshold] requests confirmation.
/// With [confirmOnReachEnd], reaching the physical end during that drag also
/// confirms, without waiting for release. Independently, [confirmOnFastFlick]
/// allows the upstream release-time velocity shortcut. Tapping the track,
/// a short drag, a cancelled drag before confirmation, or a second pointer before
/// confirmation cannot confirm. The threshold and endpoint are based on the
/// input position, not spring overshoot.
///
/// Keyboard users can advance/reverse with arrows (RTL aware), Home/Escape
/// cancels, End or Space/Enter confirms. The screen reader activation action
/// is an equivalent deliberate confirmation; adjustable actions step through
/// the same progress. Visual progress is transient, never a success result.
///
/// [onConfirm] is caller-owned asynchronous work. Null disables the control.
/// A successful Future locks it until [resetKey] changes or [resetAfter]
/// elapses. Errors spring home and allow retry, with the original error/stack
/// delivered to [onError] for live requests. Changing [resetKey] mid-request
/// discards the result but does not unlock until the Future settles. It cannot
/// cancel caller work.
/// The duplicate guard is per mounted instance; coordinate irreversible
/// requests across remounts in application code.
///
/// The default release requirement is deliberately safer than the upstream
/// web control. Both shortcuts are independently opt-in; without
/// [confirmOnFastFlick], velocity cannot bypass [threshold]. Cancellation after
/// an immediate confirmation cannot undo caller-owned work. This uses actual optical
/// thumb geometry over a native layout and fill. The
/// upstream trailing SDF bridge, membrane, label warp and track collapse are
/// not simulated; foreground widgets remain crisp.
class LiquidSlideToConfirm extends StatefulWidget {
  const LiquidSlideToConfirm({
    super.key,
    required this.onConfirm,
    required this.child,
    this.pending,
    this.success,
    this.error,
    this.errorBuilder,
    this.onError,
    this.resetKey,
    this.resetAfter,
    this.threshold = .9,
    this.confirmOnReachEnd = false,
    this.confirmOnFastFlick = false,
    this.icon,
    this.fillColor,
    this.trackColor,
    this.material,
    this.motion,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
  }) : assert(threshold > 0 && threshold <= 1),
       assert(error == null || errorBuilder == null);

  final Future<void> Function()? onConfirm;
  final Widget child;
  final Widget? pending, success, error, icon;
  final Widget Function(BuildContext, Object, StackTrace)? errorBuilder;
  final void Function(Object, StackTrace)? onError;
  final Object? resetKey;
  final Duration? resetAfter;
  final double threshold;

  /// Also request confirmation when a valid thumb drag reaches the end of
  /// its input travel, even if the pointer is still down.
  ///
  /// Defaults to false: confirmation by a pointer requires release at
  /// [threshold]. When true, the release threshold still applies below the
  /// endpoint unless [confirmOnFastFlick] is also enabled. Spring overshoot
  /// never confirms.
  /// Enable only when committing before pointer release is appropriate.
  final bool confirmOnReachEnd;

  /// On release of a valid thumb drag, also confirm from at least half
  /// input progress and forward speed of at least 600 logical pixels/second.
  ///
  /// Defaults to false, independently of [confirmOnReachEnd]. Matches the
  /// pinned upstream event-time trail: retain at least two samples while
  /// trimming samples older than 80 ms; measure from the oldest retained
  /// sample to release (including any stationary hold), with a maximum age
  /// of 160 ms. Release position itself is not a new movement sample.
  /// Cancelled, invalid or ambiguous pointer sequences cannot use this
  /// shortcut. Speed is measured in stable track-local coordinates, RTL aware.
  final bool confirmOnFastFlick;

  final Color? fillColor, trackColor;
  final LiquidMaterial? material;
  final LiquidMotion? motion;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Required if [child] does not already expose an accessible text label.
  final String? semanticLabel;

  @override
  State<LiquidSlideToConfirm> createState() => _LiquidSlideToConfirmState();
}

class _LiquidSlideToConfirmState extends State<LiquidSlideToConfirm>
    with SingleTickerProviderStateMixin {
  final _action = LiquidAsyncAction();
  final _position = LiquidSpringState(0);
  final _frame = ValueNotifier<int>(0);
  final _pointers = <int>{};
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _reduced = false;
  bool _focused = false;
  bool _dragging = false;
  bool _blocked = false;
  double? _preview;
  double _originX = 0;
  double _originProgress = 0;
  double _dragTravel = 0;
  TextDirection? _dragDirection;
  // Pinned original glass-slide-to-confirm.tsx:83,844–880. Retaining two
  // samples even beyond the 80ms window is intentional. The hard cap is
  // a safety extension: fail closed on pathological event density rather
  // than silently alter the velocity estimate by dropping a live sample.
  static const _flickWindow = Duration(milliseconds: 80);
  static const _flickMaxAge = Duration(milliseconds: 160);
  static const _maxFlickSamples = 256;
  final _flickTrail = <({double x, Duration time})>[];
  int? _flickPointer;
  TextDirection? _flickDirection;
  Duration? _flickRelease;

  bool get _enabled => widget.onConfirm != null && _action.canStart;
  bool get _locked =>
      _action.phase == LiquidAsyncPhase.pending ||
      _action.phase == LiquidAsyncPhase.success;
  double get _target => _locked ? 1 : (_preview ?? 0);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _action.configureReset(widget.resetAfter);
    _action.addListener(_actionChanged);
  }

  void _syncMotion() {
    _reduced =
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
        !(widget.motion ?? LiquidTheme.of(context).motion).enabled;
    _wake();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_flickDirection != null &&
        Directionality.of(context) != _flickDirection) {
      _invalidateFlick();
    }
    if (_dragging && Directionality.of(context) != _dragDirection) {
      if (_pointers.isNotEmpty) _blocked = true;
      _clearPreview();
    }
    _syncMotion();
  }

  @override
  void didUpdateWidget(LiquidSlideToConfirm oldWidget) {
    super.didUpdateWidget(oldWidget);
    _action.configureReset(widget.resetAfter);
    if (oldWidget.resetKey != widget.resetKey) {
      if (_pointers.isNotEmpty) _blocked = true;
      _clearPreview();
      _action.reset();
    }
    if (!_enabled ||
        oldWidget.threshold != widget.threshold ||
        oldWidget.confirmOnReachEnd != widget.confirmOnReachEnd ||
        oldWidget.confirmOnFastFlick != widget.confirmOnFastFlick) {
      if (_pointers.isNotEmpty) _blocked = true;
      _clearPreview();
    }
    _syncMotion();
  }

  void _wake() {
    if (_reduced) {
      _ticker.stop();
      _position.snap(_target);
      _frame.value++;
    } else if (!_ticker.isActive &&
        (_position.x != _target || _position.velocity != 0)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    if (!_position.step(
      _target,
      _dragging ? LiquidSpringSpec.drag : LiquidSpringSpec.slide,
      dt,
      absoluteVelocityThreshold: true,
    )) {
      _ticker.stop();
    }
    _frame.value++;
  }

  void _clearPreview() {
    _invalidateFlick();
    _dragging = false;
    _preview = null;
    _dragDirection = null;
  }

  void _cancelPreview() {
    _invalidateFlick();
    if (_preview == null && !_dragging) return;
    setState(_clearPreview);
    _wake();
  }

  void _actionChanged() {
    setState(_clearPreview);
    _wake();
  }

  void _confirm() {
    if (!_enabled) return;
    // Consume this pointer sequence before starting caller work. Even if a
    // Future fails immediately or a reset completes while the finger is
    // down, its remaining events cannot start another confirmation.
    if (_pointers.isNotEmpty) _blocked = true;
    unawaited(_action.run(widget.onConfirm, widget.onError));
  }

  void _activate() {
    if (_dragging || _pointers.isNotEmpty || !_enabled) return;
    _confirm();
  }

  void _adjust(double delta) {
    if (!_enabled || _dragging || _pointers.isNotEmpty) return;
    final next = ((_preview ?? 0) + delta).clamp(0.0, 1.0);
    if (next >= .999999) {
      _confirm();
    } else {
      setState(() => _preview = next == 0 ? null : next);
      _wake();
    }
  }

  void _down(PointerDownEvent event) {
    _invalidateFlick();
    if (_pointers.isEmpty) {
      _blocked = !_enabled;
      if (!_blocked &&
          widget.confirmOnFastFlick &&
          event.buttons == kPrimaryButton) {
        final x = _localX(event.position);
        if (x != null) {
          _flickPointer = event.pointer;
          _flickDirection = Directionality.of(context);
          _flickTrail.add((x: x, time: event.timeStamp));
        }
      }
    } else {
      _blocked = true;
      _cancelPreview();
    }
    _pointers.add(event.pointer);
  }

  void _up(PointerUpEvent event) {
    if (_flickPointer == event.pointer && !_blocked) {
      // Listener receives the hit-tested pointer event before the gesture
      // arena routes it to onHorizontalDragEnd. Use the actual up timestamp,
      // not DragEndDetails.velocity (different estimation and age semantics).
      _flickRelease = event.timeStamp;
    }
    _pointers.remove(event.pointer);
  }

  void _invalidateFlick() {
    _flickTrail.clear();
    _flickPointer = null;
    _flickDirection = null;
    _flickRelease = null;
  }

  void _move(PointerMoveEvent event) {
    if (_flickPointer != event.pointer || _blocked || _flickTrail.isEmpty) {
      return;
    }
    final x = _localX(event.position);
    final time = event.timeStamp;
    if (x == null ||
        event.buttons != kPrimaryButton ||
        time < _flickTrail.last.time) {
      _invalidateFlick();
      return;
    }
    // Record every raw move, including those before horizontal arena
    // acceptance. The gesture recognizer still controls whether the drag
    // is valid and whether its input progress can commit.
    _flickTrail.add((x: x, time: time));
    while (_flickTrail.length > 2 &&
        time - _flickTrail.first.time > _flickWindow) {
      _flickTrail.removeAt(0);
    }
    if (_flickTrail.length > _maxFlickSamples) _invalidateFlick();
  }

  bool _fastFlick(TextDirection direction) {
    final release = _flickRelease;
    if (!widget.confirmOnFastFlick ||
        _pointers.isNotEmpty ||
        _flickPointer == null ||
        (_preview ?? 0) < .5 ||
        _flickDirection != direction ||
        release == null ||
        _flickTrail.length < 2 ||
        release < _flickTrail.last.time) {
      return false;
    }
    final first = _flickTrail.first;
    final age = release - first.time;
    if (age <= Duration.zero || age > _flickMaxAge) return false;
    final delta = _flickTrail.last.x - first.x;
    final forward = direction == TextDirection.rtl ? -delta : delta;
    // Equivalent to forward / ageSeconds >= 600, without division at the
    // exact inclusive velocity boundary. No spring/clamped-goal velocity.
    return forward.isFinite &&
        forward * Duration.microsecondsPerSecond >= 600 * age.inMicroseconds;
  }

  void _pointerCancel(PointerCancelEvent event) {
    _pointers.remove(event.pointer);
    _blocked = true;
    _cancelPreview();
  }

  void _startDrag(
    DragStartDetails details,
    double travel,
    TextDirection direction,
  ) {
    if (!_enabled || _blocked || _pointers.length > 1 || travel <= 0) return;
    final x = _localX(details.globalPosition);
    if (x == null) return;
    setState(() {
      _originX = x;
      _originProgress = _position.x.clamp(0.0, 1.0);
      _dragTravel = travel;
      _dragDirection = direction;
      _preview = _originProgress;
      _dragging = true;
    });
    _wake();
  }

  bool _validDrag(double travel, TextDirection direction) =>
      _dragging &&
      !_blocked &&
      _enabled &&
      _dragTravel == travel &&
      _dragDirection == direction;

  // The thumb moves during the gesture, so measure pointer movement against
  // the stable track coordinates (including any ancestor transform).
  double? _localX(Offset position) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final local = box.globalToLocal(position);
    return local.isFinite ? local.dx : null;
  }

  void _updateDrag(
    DragUpdateDetails details,
    double travel,
    TextDirection direction,
  ) {
    if (!_validDrag(travel, direction)) {
      _cancelPreview();
      return;
    }
    final x = _localX(details.globalPosition);
    if (x == null) {
      _cancelPreview();
      return;
    }
    final physicalDelta = x - _originX;
    final logicalDelta = direction == TextDirection.rtl
        ? -physicalDelta
        : physicalDelta;
    final inputProgress = _originProgress + logicalDelta / travel;
    if (widget.confirmOnReachEnd && inputProgress >= 1) {
      // Compare the raw input goal, not the animated thumb or velocity.
      // LiquidAsyncAction locks synchronously and its listener clears the
      // drag preview; the subsequent up/cancel cannot confirm again.
      _confirm();
      return;
    }
    setState(() {
      _preview = inputProgress.clamp(0.0, 1.0);
    });
    _wake();
  }

  void _endDrag(double travel, TextDirection direction) {
    final confirm =
        _validDrag(travel, direction) &&
        ((_preview ?? 0) >= widget.threshold || _fastFlick(direction));
    _cancelPreview();
    if (confirm) _confirm();
  }

  @override
  void dispose() {
    _action.removeListener(_actionChanged);
    _action.dispose();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.threshold.isFinite ||
        widget.threshold <= 0 ||
        widget.threshold > 1) {
      throw ArgumentError.value(widget.threshold, 'threshold');
    }
    final phase = _action.phase;
    final colors = Theme.of(context).colorScheme;
    final direction = Directionality.of(context);
    final rtl = direction == TextDirection.rtl;
    final material = widget.material ?? LiquidTheme.of(context).material;
    final active = widget.fillColor ?? colors.primaryContainer;
    final inactive = widget.trackColor ?? colors.surfaceContainerHighest;
    final label = switch (phase) {
      LiquidAsyncPhase.idle => widget.child,
      LiquidAsyncPhase.pending => widget.pending ?? const Text('Working…'),
      LiquidAsyncPhase.success => widget.success ?? const Text('Confirmed'),
      LiquidAsyncPhase.error =>
        widget.errorBuilder?.call(
              context,
              _action.error!,
              _action.stackTrace!,
            ) ??
            widget.error ??
            const Text('Try again'),
    };
    final glyph = switch (phase) {
      LiquidAsyncPhase.idle || LiquidAsyncPhase.error =>
        widget.icon ?? Icon(rtl ? Icons.chevron_left : Icons.chevron_right),
      LiquidAsyncPhase.pending =>
        _reduced
            ? const Icon(Icons.hourglass_empty)
            : const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
      LiquidAsyncPhase.success => const Icon(Icons.check),
    };
    final progress = _target.clamp(0.0, 1.0);
    final accessible = _enabled && !_dragging;
    String percent(double value) => '${(value.clamp(0.0, 1.0) * 100).round()}%';
    final status = switch (phase) {
      LiquidAsyncPhase.idle => percent(progress),
      LiquidAsyncPhase.pending => 'In progress',
      LiquidAsyncPhase.success => 'Confirmed',
      LiquidAsyncPhase.error =>
        _preview == null ? 'Failed, retry available' : percent(progress),
    };
    return MergeSemantics(
      child: Semantics(
        slider: true,
        enabled: _enabled,
        label: widget.semanticLabel,
        value: status,
        liveRegion:
            phase != LiquidAsyncPhase.idle && (_preview == null || _locked),
        onTap: accessible ? _activate : null,
        onIncrease: accessible ? () => _adjust(.1) : null,
        onDecrease: accessible ? () => _adjust(-.1) : null,
        increasedValue: accessible ? percent(progress + .1) : null,
        decreasedValue: accessible ? percent(progress - .1) : null,
        child: FocusableActionDetector(
          enabled: _enabled,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          onShowFocusHighlight: (value) => setState(() => _focused = value),
          onFocusChange: (focused) {
            if (!focused && !_dragging) _cancelPreview();
          },
          shortcuts: {
            const SingleActivator(LogicalKeyboardKey.arrowRight):
                _SlideStepIntent(rtl ? -.1 : .1),
            const SingleActivator(LogicalKeyboardKey.arrowLeft):
                _SlideStepIntent(rtl ? .1 : -.1),
            const SingleActivator(LogicalKeyboardKey.arrowUp):
                const _SlideStepIntent(.1),
            const SingleActivator(LogicalKeyboardKey.arrowDown):
                const _SlideStepIntent(-.1),
            const SingleActivator(LogicalKeyboardKey.pageUp):
                const _SlideStepIntent(.25),
            const SingleActivator(LogicalKeyboardKey.pageDown):
                const _SlideStepIntent(-.25),
            const SingleActivator(LogicalKeyboardKey.home):
                const _SlideCancelIntent(),
            const SingleActivator(LogicalKeyboardKey.escape):
                const _SlideCancelIntent(),
            const SingleActivator(
              LogicalKeyboardKey.end,
              includeRepeats: false,
            ): const ActivateIntent(),
            const SingleActivator(
              LogicalKeyboardKey.space,
              includeRepeats: false,
            ): const ActivateIntent(),
            const SingleActivator(
              LogicalKeyboardKey.enter,
              includeRepeats: false,
            ): const ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _activate();
                return null;
              },
            ),
            _SlideStepIntent: CallbackAction<_SlideStepIntent>(
              onInvoke: (intent) {
                _adjust(intent.delta);
                return null;
              },
            ),
            _SlideCancelIntent: CallbackAction<_SlideCancelIntent>(
              onInvoke: (_) {
                _cancelPreview();
                return null;
              },
            ),
          },
          child: Listener(
            onPointerDown: _down,
            onPointerMove: widget.confirmOnFastFlick ? _move : null,
            onPointerUp: _up,
            onPointerCancel: _pointerCancel,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.hasBoundedWidth
                    ? constraints.maxWidth
                    : constraints.constrainWidth(320);
                const inset = 4.0;
                final thumb = math.min(48.0, math.max(0.0, width - 2 * inset));
                final travel = math.max(0.0, width - 2 * inset - thumb);
                final labelInset = math.min(thumb + 8, width * .42);
                final dragEnabled = _enabled && travel > 0;
                return SizedBox(
                  width: width,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: AnimatedBuilder(
                      animation: _frame,
                      child: ExcludeSemantics(
                        excluding: widget.semanticLabel != null,
                        child: Padding(
                          padding: EdgeInsetsDirectional.fromSTEB(
                            _locked ? 8 : labelInset,
                            10,
                            _locked ? labelInset : 8,
                            10,
                          ),
                          child: Align(
                            widthFactor: 1,
                            heightFactor: 1,
                            child: DefaultTextStyle.merge(
                              style: TextStyle(
                                color: _enabled || _locked
                                    ? colors.onSurface
                                    : colors.onSurface.withValues(alpha: .38),
                                fontWeight: FontWeight.w500,
                              ),
                              textAlign: TextAlign.center,
                              child: label,
                            ),
                          ),
                        ),
                      ),
                      builder: (context, content) {
                        final p = _position.x.clamp(0.0, 1.0);
                        final fillWidth = p == 0
                            ? 0.0
                            : math.min(width, inset + thumb / 2 + travel * p);
                        return Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: ExcludeSemantics(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(1000),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      ColoredBox(color: inactive),
                                      if (fillWidth > 0)
                                        PositionedDirectional(
                                          start: 0,
                                          top: 0,
                                          bottom: 0,
                                          width: fillWidth,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: active,
                                              borderRadius:
                                                  BorderRadius.circular(1000),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            content!,
                            if (thumb > 0)
                              PositionedDirectional(
                                start: inset + travel * p,
                                width: thumb,
                                height: thumb,
                                child: ExcludeSemantics(
                                  child: GestureDetector(
                                    key: const ValueKey('slide-confirm-thumb'),
                                    behavior: HitTestBehavior.opaque,
                                    excludeFromSemantics: true,
                                    dragStartBehavior: DragStartBehavior.down,
                                    onHorizontalDragStart: dragEnabled
                                        ? (details) => _startDrag(
                                            details,
                                            travel,
                                            direction,
                                          )
                                        : null,
                                    onHorizontalDragUpdate: dragEnabled
                                        ? (details) => _updateDrag(
                                            details,
                                            travel,
                                            direction,
                                          )
                                        : null,
                                    onHorizontalDragEnd: dragEnabled
                                        ? (_) => _endDrag(travel, direction)
                                        : null,
                                    onHorizontalDragCancel: dragEnabled
                                        ? _cancelPreview
                                        : null,
                                    child: LiquidSurface(
                                      material:
                                          phase == LiquidAsyncPhase.success
                                          ? LiquidMaterial.solid(active)
                                          : material,
                                      child: Center(
                                        child: IconTheme.merge(
                                          data: IconThemeData(
                                            color: colors.onSurface,
                                          ),
                                          child: glyph,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (_focused && _enabled)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: ExcludeSemantics(
                                    child: DecoratedBox(
                                      decoration: ShapeDecoration(
                                        shape: StadiumBorder(
                                          side: BorderSide(
                                            color: colors.primary,
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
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

class _SlideStepIntent extends Intent {
  const _SlideStepIntent(this.delta);
  final double delta;
}

class _SlideCancelIntent extends Intent {
  const _SlideCancelIntent();
}
