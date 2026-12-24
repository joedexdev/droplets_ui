import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';

/// A native Flutter action button with a liquid surface behind its content.
/// Native button focus, semantics, keyboard activation, gestures and style
/// resolution are retained. Only the decorative surface expands on press.
class LiquidButton extends StatefulWidget {
  const LiquidButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.material,
    this.motion,
    this.statesController,
    this.semanticLabel,
  }) : _kind = _ButtonVariant.standard,
       tooltip = null;

  const LiquidButton._variant(
    this._kind, {
    super.key,
    required this.onPressed,
    required this.child,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.style,
    this.focusNode,
    this.autofocus = false,
    this.material,
    this.motion,
    this.statesController,
    this.semanticLabel,
    this.tooltip,
  });

  LiquidButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    VoidCallback? onLongPress,
    ValueChanged<bool>? onHover,
    ValueChanged<bool>? onFocusChange,
    ButtonStyle? style,
    FocusNode? focusNode,
    bool autofocus = false,
    LiquidMaterial? material,
    LiquidMotion? motion,
    WidgetStatesController? statesController,
    String? semanticLabel,
  }) : this(
         key: key,
         onPressed: onPressed,
         onLongPress: onLongPress,
         onHover: onHover,
         onFocusChange: onFocusChange,
         style: style,
         focusNode: focusNode,
         autofocus: autofocus,
         material: material,
         motion: motion,
         statesController: statesController,
         semanticLabel: semanticLabel,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             icon,
             const SizedBox(width: 8),
             Flexible(child: label),
           ],
         ),
       );

  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onFocusChange;
  final ButtonStyle? style;
  final FocusNode? focusNode;
  final bool autofocus;
  final LiquidMaterial? material;
  final LiquidMotion? motion;
  final WidgetStatesController? statesController;
  final String? semanticLabel;
  final Widget child;
  final _ButtonVariant _kind;
  final String? tooltip;

  @override
  State<LiquidButton> createState() => _LiquidButtonState();
}

enum _ButtonVariant { standard, filled, outlined, text, icon }

/// Filled liquid action button with the same motion and input model as [LiquidButton].
class LiquidFilledButton extends LiquidButton {
  const LiquidFilledButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.onHover,
    super.onFocusChange,
    super.style,
    super.focusNode,
    super.autofocus,
    super.material,
    super.motion,
    super.statesController,
    super.semanticLabel,
  }) : super._variant(_ButtonVariant.filled);

  LiquidFilledButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    VoidCallback? onLongPress,
    ValueChanged<bool>? onHover,
    ValueChanged<bool>? onFocusChange,
    ButtonStyle? style,
    FocusNode? focusNode,
    bool autofocus = false,
    LiquidMaterial? material,
    LiquidMotion? motion,
    WidgetStatesController? statesController,
    String? semanticLabel,
  }) : this(
         key: key,
         onPressed: onPressed,
         onLongPress: onLongPress,
         onHover: onHover,
         onFocusChange: onFocusChange,
         style: style,
         focusNode: focusNode,
         autofocus: autofocus,
         material: material,
         motion: motion,
         statesController: statesController,
         semanticLabel: semanticLabel,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             icon,
             const SizedBox(width: 8),
             Flexible(child: label),
           ],
         ),
       );
}

/// Outlined liquid action button with the same motion and input model as [LiquidButton].
class LiquidOutlinedButton extends LiquidButton {
  const LiquidOutlinedButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.onHover,
    super.onFocusChange,
    super.style,
    super.focusNode,
    super.autofocus,
    super.material,
    super.motion,
    super.statesController,
    super.semanticLabel,
  }) : super._variant(_ButtonVariant.outlined);

  LiquidOutlinedButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    VoidCallback? onLongPress,
    ValueChanged<bool>? onHover,
    ValueChanged<bool>? onFocusChange,
    ButtonStyle? style,
    FocusNode? focusNode,
    bool autofocus = false,
    LiquidMaterial? material,
    LiquidMotion? motion,
    WidgetStatesController? statesController,
    String? semanticLabel,
  }) : this(
         key: key,
         onPressed: onPressed,
         onLongPress: onLongPress,
         onHover: onHover,
         onFocusChange: onFocusChange,
         style: style,
         focusNode: focusNode,
         autofocus: autofocus,
         material: material,
         motion: motion,
         statesController: statesController,
         semanticLabel: semanticLabel,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             icon,
             const SizedBox(width: 8),
             Flexible(child: label),
           ],
         ),
       );
}

/// Text liquid action button with the same motion and input model as [LiquidButton].
class LiquidTextButton extends LiquidButton {
  const LiquidTextButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.onHover,
    super.onFocusChange,
    super.style,
    super.focusNode,
    super.autofocus,
    super.material,
    super.motion,
    super.statesController,
    super.semanticLabel,
  }) : super._variant(_ButtonVariant.text);

  LiquidTextButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    VoidCallback? onLongPress,
    ValueChanged<bool>? onHover,
    ValueChanged<bool>? onFocusChange,
    ButtonStyle? style,
    FocusNode? focusNode,
    bool autofocus = false,
    LiquidMaterial? material,
    LiquidMotion? motion,
    WidgetStatesController? statesController,
    String? semanticLabel,
  }) : this(
         key: key,
         onPressed: onPressed,
         onLongPress: onLongPress,
         onHover: onHover,
         onFocusChange: onFocusChange,
         style: style,
         focusNode: focusNode,
         autofocus: autofocus,
         material: material,
         motion: motion,
         statesController: statesController,
         semanticLabel: semanticLabel,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             icon,
             const SizedBox(width: 8),
             Flexible(child: label),
           ],
         ),
       );
}

/// Compact glass action. Provide [tooltip] or [semanticLabel] for icon-only
/// actions that do not have their own accessible label.
class LiquidIconButton extends LiquidButton {
  const LiquidIconButton({
    super.key,
    required super.onPressed,
    required Widget icon,
    super.onLongPress,
    super.onHover,
    super.onFocusChange,
    super.style,
    super.focusNode,
    super.autofocus,
    super.material,
    super.motion,
    super.statesController,
    super.semanticLabel,
    super.tooltip,
  }) : super._variant(_ButtonVariant.icon, child: icon);
}

class _LiquidButtonState extends State<LiquidButton>
    with SingleTickerProviderStateMixin {
  final _press = LiquidSpringState(0);
  final _hoverX = LiquidSpringState(0);
  final _hoverY = LiquidSpringState(0);
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  late WidgetStatesController _states;
  Duration _last = Duration.zero;
  LiquidMotion _motion = LiquidMotion.elastic;
  bool _reduced = false;

  bool get _enabled => widget.onPressed != null || widget.onLongPress != null;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _attachStates();
  }

  void _attachStates() {
    _states = widget.statesController ?? WidgetStatesController();
    _states.addListener(_wake);
  }

  void _detachStates(WidgetStatesController? external) {
    _states.removeListener(_wake);
    if (external == null) _states.dispose();
  }

  @override
  void didUpdateWidget(LiquidButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.statesController != widget.statesController) {
      _detachStates(oldWidget.statesController);
      _attachStates();
      _wake();
    }
    if (oldWidget.motion != widget.motion ||
        (oldWidget.onPressed == null) != (widget.onPressed == null) ||
        (oldWidget.onLongPress == null) != (widget.onLongPress == null)) {
      _wake();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = widget.motion ?? LiquidTheme.of(context).motion;
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (motion != _motion || reduced != _reduced) {
      _motion = motion;
      _reduced = reduced;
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
    final state = _states.value;
    final active = _enabled && _motion.enabled && !_reduced;
    final p = active && state.contains(WidgetState.pressed) ? 1.0 : 0.0;
    final h = active && state.contains(WidgetState.hovered) ? 1.0 : 0.0;
    if (!_motion.enabled || _reduced) {
      _press.snap(0);
      _hoverX.snap(0);
      _hoverY.snap(0);
      _ticker.stop();
    } else {
      final a = _press.step(p, _motion.press, dt);
      final b = _hoverX.step(h, _motion.hoverX, dt);
      final c = _hoverY.step(h, _motion.hoverY, dt);
      if (!(a || b || c)) _ticker.stop();
    }
    _frame.value++;
  }

  @override
  void dispose() {
    _detachStates(widget.statesController);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = LiquidTheme.of(context);
    _motion = widget.motion ?? theme.motion;
    final colors = Theme.of(context).colorScheme;
    final kind = widget._kind;
    final material =
        widget.material ??
        theme.buttonMaterial ??
        (kind == _ButtonVariant.filled
            ? theme.material.copyWith(
                tint: colors.primary.withValues(alpha: 0.9),
              )
            : theme.material);
    final defaults = ButtonStyle(
      shape: WidgetStatePropertyAll(
        kind == _ButtonVariant.icon
            ? const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(1000)),
              )
            : const StadiumBorder(),
      ),
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: kind == _ButtonVariant.icon
          ? const WidgetStatePropertyAll(EdgeInsets.zero)
          : null,
      side: kind == _ButtonVariant.outlined
          ? WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: states.contains(WidgetState.disabled)
                    ? colors.onSurface.withValues(alpha: 0.12)
                    : colors.outline,
              ),
            )
          : null,
      foregroundColor: kind == _ButtonVariant.filled
          ? WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? colors.onSurface.withValues(alpha: 0.38)
                  : colors.onPrimary,
            )
          : null,
      backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    // ButtonStyle.merge fills missing fields from its argument.
    final style = (widget.style ?? const ButtonStyle())
        .merge(theme.buttonStyle)
        .merge(defaults);
    final semanticLabel = widget.semanticLabel ?? widget.tooltip;
    final button = TextButton(
      onPressed: widget.onPressed,
      onLongPress: widget.onLongPress,
      onHover: widget.onHover,
      onFocusChange: widget.onFocusChange,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      statesController: _states,
      style: style,
      child: semanticLabel == null
          ? widget.child
          : Semantics(
              label: semanticLabel,
              excludeSemantics: true,
              child: widget.child,
            ),
    );
    final result = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Reuse the surface across motion-only frames; the wrapper
                // changes its paint transform, not its layout or child.
                OutlinedBorder? lastShape;
                LiquidMaterial? lastMaterial;
                Widget? surface;
                return AnimatedBuilder(
                  animation: _frame,
                  builder: (context, _) {
                    final shape =
                        style.shape?.resolve(_states.value) ??
                        const StadiumBorder();
                    final state = _states.value;
                    final effectiveMaterial =
                        kind == _ButtonVariant.text &&
                            widget.material == null &&
                            theme.buttonMaterial == null &&
                            !state.contains(WidgetState.hovered) &&
                            !state.contains(WidgetState.pressed) &&
                            !state.contains(WidgetState.focused)
                        ? const LiquidMaterial.solid(Colors.transparent)
                        : kind == _ButtonVariant.filled &&
                              !_enabled &&
                              widget.material == null &&
                              theme.buttonMaterial == null
                        ? theme.material.copyWith(
                            tint: colors.onSurface.withValues(alpha: 0.12),
                          )
                        : material;
                    if (shape != lastShape ||
                        effectiveMaterial != lastMaterial ||
                        surface == null) {
                      lastShape = shape;
                      lastMaterial = effectiveMaterial;
                      surface = LiquidSurface(
                        shape: shape,
                        material: effectiveMaterial,
                        child: const SizedBox.expand(),
                      );
                    }
                    // Upstream glass-layer.tsx:210–212 and 835–849.
                    final press = _press.x.clamp(-0.12, 1.15);
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;
                    final sx = w > 0
                        ? 1 + 0.08 * press + 0.16 * h / w * _hoverX.x
                        : 1.0;
                    final sy = 1 + 0.08 * press + 0.16 * _hoverY.x;
                    return Transform.scale(
                      scaleX: sx,
                      scaleY: sy,
                      child: surface,
                    );
                  },
                );
              },
            ),
          ),
        ),
        button,
      ],
    );
    return widget.tooltip == null
        ? result
        : Tooltip(
            message: widget.tooltip!,
            excludeFromSemantics: true,
            child: result,
          );
  }
}
