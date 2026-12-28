import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_reference_track.dart';

/// Controlled switch; toggles on tap, keyboard activation or horizontal drag.
/// The caller owns [value]. Drag previews never mutate that value internally.
class DropletSwitch extends StatefulWidget {
  const DropletSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor,
    this.inactiveTrackColor,
    this.material,
    this.motion,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.trackHeight = 28,
  }) : assert(trackHeight > 0 && trackHeight <= 36);

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;
  final Color? inactiveTrackColor;
  final DropletMaterial? material;
  final DropletMotion? motion;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;

  /// Reference sizes are 22, 28 (default), and 36 logical pixels.
  final double trackHeight;

  @override
  State<DropletSwitch> createState() => _DropletSwitchState();
}

class _DropletSwitchState extends State<DropletSwitch>
    with SingleTickerProviderStateMixin {
  // Upstream Switch.tsx:33–62 (60 design units → 28 logical pixels).
  double get _trackHeight => widget.trackHeight;
  double get _trackWidth => 137 * _trackHeight / 60;
  double get _knobWidth => 81 * _trackHeight / 60;
  double get _knobHeight => 51 * _trackHeight / 60;
  double get _travel => _trackWidth - _knobWidth - (_trackHeight - _knobHeight);
  static const _lensScale = 1.55;
  static const _flickSpeed = 110.0; // logical pixels/second
  late final DropletSpringState _position;
  final _press = DropletSpringState(0);
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _pressed = false;
  bool _focused = false;
  double? _dragPosition;
  int? _pointer;
  double _downX = 0, _dragStart = 0;
  final _trail = <({double x, Duration t})>[];
  DropletMotion _motion = DropletMotion.elastic;
  bool _reduced = false;

  bool get _enabled => widget.onChanged != null;
  double get _target => _dragPosition ?? (widget.value ? 1 : 0);
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  @override
  void initState() {
    super.initState();
    _position = DropletSpringState(widget.value ? 1 : 0);
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = widget.motion ?? DropletTheme.of(context).motion;
    final reduced = dropletSystemReducedMotion(context);
    if (_motion != motion || _reduced != reduced) {
      _motion = motion;
      _reduced = reduced;
      _wake(notify: false);
    }
  }

  @override
  void didUpdateWidget(DropletSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    final motion = widget.motion ?? DropletTheme.of(context).motion;
    final motionChanged = motion != _motion;
    _motion = motion;
    if (!_enabled) {
      _pressed = false;
      _dragPosition = null;
      _pointer = null;
      _trail.clear();
    }
    if (oldWidget.trackHeight != widget.trackHeight) {
      _pressed = false;
      _dragPosition = null;
      _pointer = null;
      _trail.clear();
    }
    if (oldWidget.value != widget.value ||
        motionChanged ||
        oldWidget.motion != widget.motion ||
        oldWidget.trackHeight != widget.trackHeight ||
        (oldWidget.onChanged == null) != (widget.onChanged == null)) {
      _wake(notify: false);
    }
  }

  void _wake({bool notify = true}) {
    if (!_motion.enabled || _reduced) {
      _snapToTarget();
      if (notify) _frame.value++;
      return;
    }
    if (!notify &&
        _dragPosition == null &&
        _position.x == _target &&
        _press.x == (_enabled && _pressed ? 1 : 0)) {
      return;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _snapToTarget() {
    _position.snap(_target);
    _press.snap(_enabled && _pressed ? 1 : 0);
    _ticker.stop();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    final target = _target;
    if (!_motion.enabled || _reduced) {
      _snapToTarget();
    } else {
      final travelling =
          _enabled &&
          _dragPosition == null &&
          (_position.x - target).abs() > 0.08;
      final a = _position.step(
        target,
        _dragPosition == null
            ? DropletSpringSpec.switchTravel
            : DropletSpringSpec.switchDrag,
        dt,
        absoluteVelocityThreshold: true,
      );
      final b = _press.step(
        _enabled && (_pressed || travelling || _dragPosition != null) ? 1 : 0,
        _motion.press,
        dt,
        absoluteVelocityThreshold: true,
      );
      if (!(a || b)) _ticker.stop();
    }
    _frame.value++;
  }

  void _setPressed(bool value) {
    _pressed = value;
    _wake();
  }

  void _toggle() {
    if (_enabled) widget.onChanged!(!widget.value);
  }

  // Upstream Switch.tsx:123–159. Press, drag and release are one pointer
  // gesture: the press opens at pointerdown, drag distance counts from that
  // point after 3 px, and release considers a flick over the last 80 ms.
  void _down(PointerDownEvent event) {
    if (!_enabled ||
        _pointer != null ||
        (event.buttons & kPrimaryButton) == 0) {
      return;
    }
    _pointer = event.pointer;
    _downX = event.localPosition.dx;
    _dragStart = widget.value ? 1 : 0;
    _dragPosition = null;
    _trail
      ..clear()
      ..add((x: _downX, t: event.timeStamp));
    _setPressed(true);
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final x = event.localPosition.dx;
    _trail.add((x: x, t: event.timeStamp));
    while (_trail.length > 2 &&
        event.timeStamp - _trail.first.t > const Duration(milliseconds: 80)) {
      _trail.removeAt(0);
    }
    final dx = x - _downX;
    if (_dragPosition == null && dx.abs() < 3) return;
    final logical = _rtl ? -dx : dx;
    _dragPosition = (_dragStart + logical / _travel).clamp(0.0, 1.0);
    _wake();
  }

  void _up(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    final first = _trail.first;
    final spanMs = (event.timeStamp - first.t).inMicroseconds / 1000;
    final physical = spanMs > 0 && spanMs <= 160
        ? (event.localPosition.dx - first.x) / spanMs
        : 0.0;
    final speed = _rtl ? -physical : physical;
    final drag = _dragPosition;
    final moved = drag != null;
    final next = !moved
        ? !widget.value
        : speed.abs() >= _flickSpeed / 1000
        ? speed > 0
        : drag > 0.5;
    _pointer = null;
    _dragPosition = null;
    _trail.clear();
    _setPressed(false);
    if (_enabled && next != widget.value) widget.onChanged!(next);
  }

  void _cancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    _dragPosition = null;
    _trail.clear();
    _setPressed(false);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final brightness = DropletTheme.brightnessOf(context);
    final active = widget.activeColor ?? referenceAccent;
    final inactive = widget.inactiveTrackColor ?? referenceTrack(brightness);
    final material =
        widget.material ??
        theme.switchMaterial ??
        (theme.material == DropletMaterial.clear ? null : theme.material);
    final direction = Directionality.of(context);
    return Semantics(
      label: widget.semanticLabel,
      toggled: widget.value,
      enabled: _enabled,
      onTap: _enabled ? _toggle : null,
      child: FocusableActionDetector(
        enabled: _enabled,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        mouseCursor: _enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _toggle();
              return null;
            },
          ),
        },
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _enabled ? _down : null,
          onPointerMove: _enabled ? _move : null,
          onPointerUp: _enabled ? _up : null,
          onPointerCancel: _enabled ? _cancel : null,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            // Claim horizontal drags away from ancestors without adding a
            // second tap recognizer; raw pointer events own the press.
            onHorizontalDragStart: _enabled ? (_) {} : null,
            onHorizontalDragUpdate: _enabled ? (_) {} : null,
            onHorizontalDragEnd: _enabled ? (_) {} : null,
            onHorizontalDragCancel: _enabled ? () {} : null,
            child: SizedBox(
              width: _trackWidth,
              height: 48,
              child: AnimatedBuilder(
                animation: _frame,
                builder: (context, _) {
                  final p = _position.x.clamp(0.0, 1.0);
                  final position = direction == TextDirection.rtl
                      ? 1 - _position.x
                      : _position.x;
                  final press = _press.x.clamp(-0.12, 1.15);
                  final scale = 1 + (_lensScale - 1) * press;
                  final unit = _trackHeight / 60;
                  const k = 51 * _lensScale / 120;
                  final pc = press.clamp(0.0, 1.0);
                  final lens = Rect.fromCenter(
                    center: Offset(
                      _trackWidth / 2 + (position - .5) * _travel,
                      24,
                    ),
                    width: _knobWidth * scale,
                    height: _knobHeight * scale,
                  );
                  return ReferenceControlGlass(
                    size: Size(_trackWidth, 48),
                    track: ControlTrack(
                      rect: Rect.fromCenter(
                        center: Offset(_trackWidth / 2, 24),
                        width: _trackWidth,
                        height: _trackHeight,
                      ),
                      active: active,
                      inactive: inactive,
                      progress: p,
                      rtl: direction == TextDirection.rtl,
                      wholeFill: true,
                    ),
                    lens: lens,
                    radius: math.max(
                      0.0,
                      math.min(lens.width, lens.height) / 2 - unit,
                    ),
                    press: press,
                    material: referenceLens(
                      press: press,
                      unit: unit,
                      height: lens.height,
                      restHeight: 51,
                      pressedRefraction: 26,
                      restRefraction: 6 * k,
                      bevel: 62 * k,
                      override: material,
                    ),
                    surface: referenceSurface(brightness),
                    bevel: (51 * .42 + (62 * k - 51 * .42) * pc) * unit,
                    shadowSoftness: 34 * k * unit * (.6 + .4 * pc),
                    shadowOffset: 22 * k * unit * (.5 + .5 * pc),
                    enabled: _enabled,
                    focused: _focused,
                    customMaterial: material != null,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
