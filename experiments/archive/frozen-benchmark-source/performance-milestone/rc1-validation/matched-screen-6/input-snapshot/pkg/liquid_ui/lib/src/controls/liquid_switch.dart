import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';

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
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;
  final Color? inactiveTrackColor;
  final LiquidMaterial? material;
  final LiquidMotion? motion;
  final FocusNode? focusNode;
  final bool autofocus;
  final String? semanticLabel;

  @override
  State<LiquidSwitch> createState() => _LiquidSwitchState();
}

class _LiquidSwitchState extends State<LiquidSwitch>
    with SingleTickerProviderStateMixin {
  // Upstream Switch.tsx:33–62 (60 design units → 28 logical pixels).
  static const _trackHeight = 28.0;
  static const _trackWidth = 137 * _trackHeight / 60;
  static const _knobWidth = 81 * _trackHeight / 60;
  static const _knobHeight = 51 * _trackHeight / 60;
  static const _travel =
      _trackWidth - _knobWidth - (_trackHeight - _knobHeight);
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
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (_motion != motion || _reduced != reduced) {
      _motion = motion;
      _reduced = reduced;
      _wake();
    }
  }

  @override
  void didUpdateWidget(LiquidSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_enabled) {
      _pressed = false;
      _dragPosition = null;
    }
    if (oldWidget.value != widget.value ||
        oldWidget.motion != widget.motion ||
        (oldWidget.onChanged == null) != (widget.onChanged == null)) {
      _wake();
    }
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    final target = _target;
    if (!_motion.enabled || _reduced) {
      _position.snap(target);
      _press.snap(0);
      _ticker.stop();
    } else {
      final travelling =
          _enabled &&
          _dragPosition == null &&
          (_position.x - target).abs() > 0.08;
      final a = _position.step(
        target,
        _dragPosition == null
            ? LiquidSpringSpec.switchTravel
            : LiquidSpringSpec.switchDrag,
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
    _motion = widget.motion ?? theme.motion;
    final colors = Theme.of(context).colorScheme;
    final active = widget.activeColor ?? colors.primary;
    final inactive =
        widget.inactiveTrackColor ?? colors.surfaceContainerHighest;
    final material = widget.material ?? theme.switchMaterial ?? theme.material;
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
                final fraction = press.clamp(0.0, 1.0);
                final scale = 1 + (_lensScale - 1) * press;
                final trackColor = Color.lerp(inactive, active, p)!;
                final thumb = LiquidMaterial.lerp(
                  const LiquidMaterial.solid(Colors.white),
                  material,
                  fraction,
                ).copyWith(isSolid: fraction == 0 || material.isSolid);
                return Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [
                    SizedBox(
                      width: _trackWidth,
                      height: _trackHeight,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _enabled
                              ? trackColor
                              : Color.lerp(trackColor, colors.surface, 0.5),
                          borderRadius: BorderRadius.circular(_trackHeight / 2),
                          border: _focused
                              ? Border.all(color: colors.primary, width: 2)
                              : null,
                        ),
                      ),
                    ),
                    Transform.translate(
                      offset: Offset((position - 0.5) * _travel, 0),
                      child: SizedBox(
                        width: _knobWidth * scale,
                        height: _knobHeight * scale,
                        child: LiquidSurface(
                          shape: const StadiumBorder(),
                          material: thumb,
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
