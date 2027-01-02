import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior, kPrimaryButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_async_action.dart';
import 'droplet_glyph.dart';
import 'droplet_progress_indicator.dart';
import 'droplet_slide_membrane.dart';
import 'droplet_reference_track.dart' show referenceAccent, referenceSurface;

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
/// an immediate confirmation cannot undo caller-owned work. The trailing
/// membrane, fill, and static Text instruction are painted into a bounded
/// local optical source, independently of confirmation input. Arbitrary
/// instruction widgets retain a live, crisp fallback; the glyph remains
/// ordinary foreground content.
class DropletSlideToConfirm extends StatefulWidget {
  const DropletSlideToConfirm({
    super.key,
    required this.onConfirm,
    required this.child,
    this.onStarted,
    this.onCompleted,
    this.onError,
    this.contentBuilder,
    this.controller,
    this.resetKey,
    this.resetAfter,
    this.threshold = .9,
    this.confirmOnReachEnd = false,
    this.confirmOnFastFlick = false,
    this.height = 56,
    this.fill = true,
    this.mirror = false,
    this.hint = true,
    this.shimmer = true,
    this.surfaceColor,
    this.icon,
    this.fillColor,
    this.trackColor,
    this.material,
    this.motion,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
  }) : assert(threshold > 0 && threshold <= 1),
       assert(height >= 40 && height < double.infinity);

  final Future<void> Function()? onConfirm;
  final Widget child;

  /// Called exactly once, synchronously, when a confirmation starts.
  final void Function()? onStarted;

  /// Called exactly once when a confirmation completes successfully.
  final void Function()? onCompleted;

  /// Called with the original error and stack trace when a confirmation fails.
  final void Function(Object, StackTrace)? onError;

  /// Builds the label for the current phase.
  ///
  /// `child` is the default content for the current phase (the idle [child],
  /// or the built-in working/completed/failed feedback). Return `child` to
  /// keep the built-in feedback for any omitted phase.
  final Widget Function(
    BuildContext context,
    DropletActionState state,
    Widget child,
  )?
  contentBuilder;

  /// Optional external lifecycle controller. When omitted, the widget owns
  /// and disposes its controller. External owners dispose their controllers.
  final DropletActionController? controller;

  final Widget? icon;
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

  /// Minimum track height in logical pixels; 96 gives the reference XL
  /// 88px thumb and 4px inset. The default keeps the original 56px track.
  final double height;

  /// When false, the traveling thumb bends the bare bed and instruction
  /// without a trailing colored fill. [fillColor] still colors success.
  final bool fill;

  /// While the lens is clear, reflect actual neighboring pixels from a
  /// surrounding DropletScene background. Without a compatible retained
  /// scene frame, ordinary local instruction refraction remains available.
  final bool mirror;

  /// Periodically nudges the thumb gently along the track while untouched so
  /// users immediately recognize that the handle is draggable.
  final bool hint;

  /// Sweeps a light shimmer across the idle instruction label while untouched.
  final bool shimmer;

  /// Matte underneath the local optical source, when no scene pixel covers
  /// it. Defaults to the control's reference light/dark surface color.
  final Color? surfaceColor;

  final Color? fillColor, trackColor;
  final DropletMaterial? material;
  final DropletMotion? motion;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Required if [child] does not already expose an accessible text label.
  final String? semanticLabel;

  @override
  State<DropletSlideToConfirm> createState() => _DropletSlideToConfirmState();
}

class _DropletSlideToConfirmState extends State<DropletSlideToConfirm>
    with TickerProviderStateMixin {
  late DropletActionController _controller;
  bool _ownsController = false;
  final _position = DropletSpringState(0);
  final _tail = DropletSpringState(0);
  final _press = DropletSpringState(0);
  final _membrane = DropletSpringState(0);
  final _collapse = DropletSpringState(0);
  final _white = DropletSpringState(0);
  final _frame = ValueNotifier<int>(0);
  final _pointers = <int>{};
  late final Ticker _ticker;
  // Upstream glass-slide-to-confirm.tsx:148,378-392: SHIMMER.seconds = 2,
  // continuous independent of HINT_EVERY = 4200 ms.
  late final AnimationController _shimmerController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  Duration _last = Duration.zero;
  bool _reduced = false;
  bool _tickerEnabled = true;
  DropletMotion _visualMotion = DropletMotion.elastic;
  bool _focused = false;
  bool _dragging = false;
  bool _blocked = false;
  bool _nudged = false;
  Timer? _hintTimer;
  double? _preview;
  double _originX = 0;
  double _originProgress = 0;
  double _dragTravel = 0;
  TextDirection? _dragDirection;
  double _visualTravel = 264;
  double _visualThumb = 48;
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

  bool get _enabled => widget.onConfirm != null && _controller.canStart;
  bool get _locked {
    final phase = _controller.value.phase;
    return phase == DropletActionPhase.running ||
        phase == DropletActionPhase.completed;
  }

  double get _target => _locked ? 1 : (_preview ?? 0);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _attachController();
    _scheduleHint();
  }

  void _detachController() {
    _controller.removeListener(_actionChanged);
    _controller.detachAction(this);
    if (_ownsController) _controller.dispose();
  }

  void _attachController() {
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? DropletActionController();
    _controller.attachAction(this);
    _controller.configureReset(widget.resetAfter);
    _controller.addListener(_actionChanged);
  }

  void _scheduleHint() {
    _hintTimer?.cancel();
    _hintTimer = null;
    if (_nudged || _reduced || !_enabled || _locked || !widget.hint) {
      return;
    }
    // Upstream glass-slide-to-confirm.tsx:138,1083-1087: HINT_EVERY = 4200 ms
    // via setInterval from mount (independent of continuous 2000 ms shimmer).
    _hintTimer = Timer.periodic(
      const Duration(milliseconds: 4200),
      (_) => _fireHintCue(),
    );
  }

  void _fireHintCue() {
    if (!mounted ||
        _nudged ||
        _reduced ||
        !_enabled ||
        _locked ||
        _dragging ||
        !widget.hint ||
        !TickerMode.valuesOf(context).enabled) {
      return;
    }
    if (_visualTravel > 1) {
      // Upstream glass-slide-to-confirm.tsx:965: x.v = 8 * d
      _position.velocity = (8.0 * _visualThumb) / _visualTravel;
      _wake();
    }
  }

  void _markInteracted() {
    if (_nudged) return;
    _nudged = true;
    _hintTimer?.cancel();
    _hintTimer = null;
  }

  void _syncShimmer() {
    final phase = _controller.value.phase;
    final labelFade = _locked ? 1.0 : 1.0 - 0.7 * _position.x.clamp(0.0, 1.0);
    // Upstream glass-slide-to-confirm.tsx:266,378-392,610: runs continuously
    // while enabled, idle (not locked/failed), visible (TickerMode on),
    // unfaded (opacity >= 0.01), and not reduced. Independent of hint nudge.
    final active =
        widget.shimmer &&
        widget.onConfirm != null &&
        phase != DropletActionPhase.failed &&
        !_locked &&
        !_reduced &&
        _tickerEnabled &&
        labelFade >= 0.01;
    if (active) {
      if (!_shimmerController.isAnimating) {
        _shimmerController.repeat();
      }
    } else if (_shimmerController.isAnimating) {
      _shimmerController.stop();
    }
  }

  bool _syncMotion() {
    final motion = widget.motion ?? DropletTheme.of(context).motion;
    final reduced =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        !motion.enabled;
    final changed = motion != _visualMotion || reduced != _reduced;
    _visualMotion = motion;
    _reduced = reduced;
    if (_reduced || _nudged || !_enabled || _locked || !widget.hint) {
      _hintTimer?.cancel();
      _hintTimer = null;
    } else if (_hintTimer == null) {
      _scheduleHint();
    }
    _syncShimmer();
    return changed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    final previousTarget = _target;
    if (_flickDirection != null &&
        Directionality.of(context) != _flickDirection) {
      _invalidateFlick();
    }
    if (_dragging && Directionality.of(context) != _dragDirection) {
      if (_pointers.isNotEmpty) _blocked = true;
      _clearPreview();
    }
    final motionChanged = _syncMotion();
    if (motionChanged || _target != previousTarget) _wake();
  }

  @override
  void didUpdateWidget(DropletSlideToConfirm oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previousTarget = _target;
    if (oldWidget.controller != widget.controller) {
      _detachController();
      _attachController();
      _clearPreview();
    } else {
      _controller.configureReset(widget.resetAfter);
    }
    if (oldWidget.resetKey != widget.resetKey) {
      if (_pointers.isNotEmpty) _blocked = true;
      _clearPreview();
      _controller.reset();
    }
    if (!_enabled ||
        oldWidget.threshold != widget.threshold ||
        oldWidget.height != widget.height ||
        oldWidget.confirmOnReachEnd != widget.confirmOnReachEnd ||
        oldWidget.confirmOnFastFlick != widget.confirmOnFastFlick) {
      if (_pointers.isNotEmpty) _blocked = true;
      _clearPreview();
    }
    final motionChanged = _syncMotion();
    if (motionChanged || _target != previousTarget) _wake();
  }

  void _wake() {
    if (_reduced) {
      _ticker.stop();
      _position.snap(_target);
      _tail.snap(_target);
      _press.snap(_dragging && _enabled ? 1 : 0);
      _membrane.snap(0);
      _collapse.snap(_locked ? 1 : 0);
      _white.snap(_locked ? 1 : 0);
      _frame.value++;
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    final moving = _position.step(
      _target,
      _dragging ? DropletSpringSpec.drag : DropletSpringSpec.slide,
      dt,
      absoluteVelocityThreshold: true,
    );
    final open =
        (_dragging && _enabled) ||
        (_position.x - _target).abs() * _visualTravel > _visualThumb * .06;
    final pressing = _press.step(
      open ? 1 : 0,
      _visualMotion.press,
      dt,
      absoluteVelocityThreshold: true,
    );
    final trailing = _tail.step(
      _position.x,
      const DropletSpringSpec(omega: 17, zeta: .8),
      dt,
      absoluteVelocityThreshold: true,
    );
    final swelling = _membrane.step(
      _dragging && _enabled ? 1 : 0,
      const DropletSpringSpec(omega: 24, zeta: .32),
      dt,
      absoluteVelocityThreshold: true,
    );
    // Only visual retreat, after the existing async lock is established.
    // It cannot delay, initiate, or rearm caller-owned confirmation.
    final arrived =
        _locked &&
        (_position.x - 1).abs() * _visualTravel <= _visualThumb * .06;
    final collapsing = _collapse.step(
      arrived ? 1 : 0,
      const DropletSpringSpec(omega: 13.4, zeta: 1),
      dt,
      absoluteVelocityThreshold: true,
    );
    // Upstream glass-slide-to-confirm.tsx:126,361,713: WHITEN = {omega: 24, zeta: 1}.
    final whitening = _white.step(
      _locked ? 1 : 0,
      const DropletSpringSpec(omega: 24, zeta: 1),
      dt,
      absoluteVelocityThreshold: true,
    );
    if (!(moving ||
        pressing ||
        trailing ||
        swelling ||
        collapsing ||
        whitening)) {
      _ticker.stop();
    }
    _syncShimmer();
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
    _syncShimmer();
    _wake();
  }

  void _confirm() {
    if (!_enabled) return;
    // Consume this pointer sequence before starting caller work. Even if a
    // Future fails immediately or a reset completes while the finger is
    // down, its remaining events cannot start another confirmation.
    if (_pointers.isNotEmpty) _blocked = true;
    unawaited(
      _controller.run(
        operation: widget.onConfirm,
        onStarted: widget.onStarted,
        onCompleted: widget.onCompleted,
        onError: widget.onError,
      ),
    );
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
    _markInteracted();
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
      // DropletActionController locks synchronously and its listener clears the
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
    _hintTimer?.cancel();
    _detachController();
    _shimmerController.dispose();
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
    if (!widget.height.isFinite || widget.height < 40) {
      throw ArgumentError.value(
        widget.height,
        'height',
        'Must be finite and at least 40',
      );
    }
    final state = _controller.value;
    final phase = state.phase;
    final colors = DropletPalette.of(context);
    final direction = Directionality.of(context);
    final rtl = direction == TextDirection.rtl;
    final themeMaterial = DropletTheme.maybeOf(context)?.material;
    final material =
        widget.material ??
        (themeMaterial == null || themeMaterial == DropletMaterial.clear
            ? null
            : themeMaterial);
    final brightness = DropletTheme.brightnessOf(context);
    final active = widget.fillColor ?? referenceAccent;
    final inactive =
        widget.trackColor ??
        (brightness == Brightness.dark
            ? const Color.from(alpha: .1, red: 1, green: 1, blue: 1)
            : const Color.from(alpha: .06, red: 0, green: 0, blue: 0));
    final ink = widget.fillColor == null || active.computeLuminance() < .35
        ? const Color(0xffffffff)
        : const Color(0xFF17181C);
    final travelInk = widget.fill
        ? ink
        : brightness == Brightness.dark
        ? const Color(0xffffffff)
        : const Color(0xFF17181C);
    final xl = ((widget.height - 56) / 40).clamp(0.0, 1.0);
    final labelFontSize = widget.height < 56
        ? 13 + (widget.height - 40) / 8
        : 15 + 5 * xl;
    final glyphSize = widget.height < 56
        ? 16 + (widget.height - 40) / 4
        : xl > 0
        ? 24 + 8 * xl
        : null;
    final defaultLabel = switch (phase) {
      DropletActionPhase.idle => widget.child,
      DropletActionPhase.running => const Text('Working…'),
      DropletActionPhase.completed => const Text('Confirmed'),
      DropletActionPhase.failed => const Text('Try again'),
    };
    final label =
        widget.contentBuilder?.call(context, state, defaultLabel) ??
        defaultLabel;
    final glyph = switch (phase) {
      DropletActionPhase.idle || DropletActionPhase.failed =>
        widget.icon ??
            DropletSymbol(
              rtl ? DropletGlyph.left : DropletGlyph.right,
              size: glyphSize,
            ),
      DropletActionPhase.running =>
        _reduced
            ? DropletSymbol(DropletGlyph.pending, size: glyphSize)
            : SizedBox.square(
                dimension: 18 + 14 * xl,
                child: const DropletCircularProgressIndicator(strokeWidth: 2),
              ),
      DropletActionPhase.completed => DropletSymbol(
        DropletGlyph.check,
        size: glyphSize,
      ),
    };
    final shimmerColorsActive =
        widget.shimmer &&
        _enabled &&
        phase != DropletActionPhase.failed &&
        !_locked &&
        !_reduced;
    // Upstream glass-slide-to-confirm.tsx:1174: dim base when shimmer is
    // active (motion-safe neutral-400 light / neutral-500 dark); preserve
    // original base colors for non-shimmer/reduced/disabled/failed/locked.
    final labelColor = shimmerColorsActive
        ? (brightness == Brightness.dark
              ? const Color(0xFF737373)
              : const Color(0xFFA3A3A3))
        : _enabled || _locked
        ? (phase == DropletActionPhase.failed
              ? colors.error
              : brightness == Brightness.dark
              ? const Color(0xFFD4D4D4)
              : const Color(0xFF525252))
        : colors.onSurface.withValues(alpha: .38);
    final progress = _target.clamp(0.0, 1.0);
    final accessible = _enabled && !_dragging;
    String percent(double value) => '${(value.clamp(0.0, 1.0) * 100).round()}%';
    final status = switch (phase) {
      DropletActionPhase.idle => percent(progress),
      DropletActionPhase.running => 'In progress',
      DropletActionPhase.completed => 'Confirmed',
      DropletActionPhase.failed =>
        _preview == null ? 'Failed, retry available' : percent(progress),
    };
    return MergeSemantics(
      child: Semantics(
        slider: true,
        enabled: _enabled,
        label: widget.semanticLabel,
        value: status,
        liveRegion:
            phase != DropletActionPhase.idle && (_preview == null || _locked),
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
            // The membrane is passive paint. Keep the full original track
            // hit region so an additional finger on empty track still
            // invalidates an in-progress confirmation.
            behavior: HitTestBehavior.opaque,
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
                final height = constraints.hasBoundedHeight
                    ? math.min(widget.height, constraints.maxHeight)
                    : widget.height;
                final thumb = math.min(
                  math.max(0.0, height - 8),
                  math.max(0.0, width - 2 * inset),
                );
                final travel = math.max(0.0, width - 2 * inset - thumb);
                _visualTravel = travel;
                _visualThumb = thumb;
                final labelInset = math.min(thumb + 8, width * .42);
                final dragEnabled = _enabled && travel > 0;
                return SizedBox(
                  width: width,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: height),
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
                                color: labelColor,
                                fontWeight: FontWeight.w500,
                                fontSize: labelFontSize,
                              ),
                              textAlign: TextAlign.center,
                              child: label,
                            ),
                          ),
                        ),
                      ),
                      builder: (context, content) {
                        final p = _position.x.clamp(0.0, 1.0);
                        final motion = SlideMembraneMotion(
                          progress: p,
                          tail: _tail.x,
                          press: _press.x,
                          membrane: _membrane.x,
                          collapse: _collapse.x,
                          velocity: _position.velocity,
                          thumb: thumb,
                          inset: inset,
                          rtl: rtl,
                          locked: _locked,
                          reduced: _reduced,
                          white: _white.x,
                        );
                        return Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            SizedBox(
                              width: width,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(minHeight: height),
                                child: SlideMembraneVisual(
                                  motion: motion,
                                  track: inactive,
                                  fill: active,
                                  paintTravelFill: widget.fill,
                                  mirror: widget.mirror,
                                  ink: ink,
                                  surface:
                                      widget.surfaceColor ??
                                      referenceSurface(brightness),
                                  material: material,
                                  captureToken: (
                                    label,
                                    width,
                                    widget.height,
                                    labelInset,
                                    constraints.maxHeight,
                                    direction,
                                    phase,
                                    brightness,
                                    colors.onSurface,
                                    colors.error,
                                    _enabled,
                                    shimmerColorsActive,
                                    DefaultTextStyle.of(context).style,
                                    IconTheme.of(context),
                                  ),
                                  captureLabel:
                                      label is Text &&
                                      (label.data != null ||
                                          _textOnly(label.textSpan)),
                                  success:
                                      phase == DropletActionPhase.completed,
                                  shimmerListenable:
                                      widget.shimmer &&
                                          widget.onConfirm != null &&
                                          phase != DropletActionPhase.failed
                                      ? _shimmerController
                                      : null,
                                  shimmerLetters: label is Text
                                      ? (label.data ??
                                                label.textSpan?.toPlainText() ??
                                                '')
                                            .length
                                      : null,
                                  child: content!,
                                ),
                              ),
                            ),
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
                                    child: Center(
                                      child: IconTheme.merge(
                                        data: IconThemeData(
                                          color:
                                              phase ==
                                                  DropletActionPhase.completed
                                              ? ink
                                              : Color.lerp(
                                                  material?.isSolid == true
                                                      ? colors.onSurface
                                                      : (brightness ==
                                                                    Brightness
                                                                        .dark &&
                                                                !_reduced &&
                                                                !(MediaQuery.maybeHighContrastOf(
                                                                      context,
                                                                    ) ??
                                                                    false)
                                                            ? const Color(
                                                                0xFFFFFFFF,
                                                              )
                                                            : const Color(
                                                                0xFF17181C,
                                                              )),
                                                  travelInk,
                                                  motion.pc,
                                                ),
                                          shadows:
                                              widget.mirror &&
                                                  !motion.reduced &&
                                                  !_locked &&
                                                  motion.pc > 0
                                              ? [
                                                  Shadow(
                                                    color:
                                                        const Color(
                                                          0xffffffff,
                                                        ).withValues(
                                                          alpha:
                                                              .35 * motion.pc,
                                                        ),
                                                    blurRadius: 5,
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: glyph,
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

bool _textOnly(InlineSpan? span) =>
    span is TextSpan && (span.children?.every(_textOnly) ?? true);

class _SlideCancelIntent extends Intent {
  const _SlideCancelIntent();
}
