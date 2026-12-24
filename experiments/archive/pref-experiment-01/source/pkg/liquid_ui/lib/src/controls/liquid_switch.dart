import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import '../physics/liquid_accessible_motion.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_reference_track.dart';

/// Controlled switch; toggles on tap, keyboard activation or horizontal drag.
/// The caller owns [value]. Drag previews never mutate that value internally.
class LiquidSwitch extends StatefulWidget {
  const LiquidSwitch({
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
  final LiquidMaterial? material;
  final LiquidMotion? motion;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;

  /// Reference sizes are 22, 28 (default), and 36 logical pixels.
  final double trackHeight;

  @override
  State<LiquidSwitch> createState() => _LiquidSwitchState();
}

class _LiquidSwitchState extends State<LiquidSwitch>
    with SingleTickerProviderStateMixin {
  // Upstream Switch.tsx:33–62 (60 design units → 28 logical pixels).
  double get _trackHeight => widget.trackHeight;
  double get _trackWidth => 137 * _trackHeight / 60;
  double get _knobWidth => 81 * _trackHeight / 60;
  double get _knobHeight => 51 * _trackHeight / 60;
  double get _travel => _trackWidth - _knobWidth - (_trackHeight - _knobHeight);
  static const _lensScale = 1.55;
  static const _flickSpeed = 110.0; // logical pixels/second
  late final LiquidSpringState _position;
  final _press = LiquidSpringState(0);
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _pressed = false;
  bool _focused = false;
  double? _dragPosition;
  LiquidMotion _motion = LiquidMotion.elastic;
  bool _reduced = false;

  bool get _enabled => widget.onChanged != null;
  double get _target => _dragPosition ?? (widget.value ? 1 : 0);
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  @override
  void initState() {
    super.initState();
    _position = LiquidSpringState(widget.value ? 1 : 0);
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = widget.motion ?? LiquidTheme.of(context).motion;
    final reduced = liquidSystemReducedMotion(context);
    if (_motion != motion || _reduced != reduced) {
      _motion = motion;
      _reduced = reduced;
      _wake(notify: false);
    }
  }

  @override
  void didUpdateWidget(LiquidSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    final motion = widget.motion ?? LiquidTheme.of(context).motion;
    final motionChanged = motion != _motion;
    _motion = motion;
    if (!_enabled) {
      _pressed = false;
      _dragPosition = null;
    }
    if (oldWidget.trackHeight != widget.trackHeight) {
      _pressed = false;
      _dragPosition = null;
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
      final travellingToTarget = _position.step(
        target,
        _dragPosition == null
            ? LiquidSpringSpec.switchTravel
            : LiquidSpringSpec.switchDrag,
        dt,
        absoluteVelocityThreshold: true,
      );
      final pressMoving = _press.step(
        _enabled && (_pressed || travelling || _dragPosition != null) ? 1 : 0,
        _motion.press,
        dt,
        absoluteVelocityThreshold: true,
      );
      if (!(travellingToTarget || pressMoving)) _ticker.stop();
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

  void _startDrag(DragStartDetails details) {
    _dragPosition = _position.x.clamp(0.0, 1.0);
    _setPressed(true);
  }

  void _updateDrag(DragUpdateDetails details) {
    final delta = details.primaryDelta ?? 0;
    _dragPosition =
        ((_dragPosition ?? _position.x) + (_rtl ? -delta : delta) / _travel)
            .clamp(0.0, 1.0);
    _wake();
  }

  void _endDrag(DragEndDetails details) {
    if (_dragPosition == null) return;
    final physicalSpeed = details.primaryVelocity ?? 0;
    final speed = _rtl ? -physicalSpeed : physicalSpeed;
    final next = speed.abs() >= _flickSpeed
        ? speed > 0
        : (_dragPosition ?? _position.x) > 0.5;
    _dragPosition = null;
    _setPressed(false);
    if (_enabled && next != widget.value) widget.onChanged!(next);
  }

  void _cancelDrag() {
    _dragPosition = null;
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
    final theme = LiquidTheme.of(context);
    final brightness = LiquidTheme.brightnessOf(context);
    final active = widget.activeColor ?? referenceAccent;
    final inactive = widget.inactiveTrackColor ?? referenceTrack(brightness);
    final material =
        widget.material ??
        theme.switchMaterial ??
        (theme.material == LiquidMaterial.clear ? null : theme.material);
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
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: _enabled ? (_) => _setPressed(true) : null,
          onTapUp: _enabled ? (_) => _setPressed(false) : null,
          onTapCancel: _enabled ? () => _setPressed(false) : null,
          onTap: _enabled ? _toggle : null,
          onHorizontalDragStart: _enabled ? _startDrag : null,
          onHorizontalDragUpdate: _enabled ? _updateDrag : null,
          onHorizontalDragEnd: _enabled ? _endDrag : null,
          onHorizontalDragCancel: _enabled ? _cancelDrag : null,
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
    );
  }
}
