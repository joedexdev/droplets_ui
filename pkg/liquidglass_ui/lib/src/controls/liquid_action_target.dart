import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/liquid_theme.dart';

/// A stable hit region for Liquid actions. The optical surface can move
/// independently while gestures, focus and semantics stay attached here.
class LiquidActionTarget extends StatefulWidget {
  const LiquidActionTarget({
    super.key,
    required this.child,
    required this.onPressed,
    this.onLongPress,
    this.onFocusChange,
    this.onHover,
    this.focusNode,
    this.autofocus = false,
    this.statesController,
    this.selected,
    this.style = const LiquidButtonStyle(),
  });
  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onFocusChange;
  final ValueChanged<bool>? onHover;
  final FocusNode? focusNode;
  final bool autofocus;
  final WidgetStatesController? statesController;
  final bool? selected;
  final LiquidButtonStyle style;

  @override
  State<LiquidActionTarget> createState() => _LiquidActionTargetState();
}

class _LiquidActionTargetState extends State<LiquidActionTarget> {
  late WidgetStatesController _states;
  bool get _enabled => widget.onPressed != null || widget.onLongPress != null;

  @override
  void initState() {
    super.initState();
    _states = widget.statesController ?? WidgetStatesController();
    _sync();
  }

  void _sync() {
    if (widget.selected case final value?) {
      _states.update(WidgetState.selected, value);
    }
    _states.update(WidgetState.disabled, !_enabled);
    if (!_enabled) {
      _states.update(WidgetState.hovered, false);
      _states.update(WidgetState.pressed, false);
      _states.update(WidgetState.focused, false);
    }
  }

  @override
  void didUpdateWidget(LiquidActionTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.statesController != widget.statesController) {
      final previous = _states;
      _states = widget.statesController ?? WidgetStatesController();
      for (final state in [
        WidgetState.pressed,
        WidgetState.hovered,
        WidgetState.focused,
      ]) {
        _states.update(state, previous.value.contains(state));
      }
      if (oldWidget.statesController == null) previous.dispose();
    }
    _sync();
  }

  @override
  void dispose() {
    if (widget.statesController == null) _states.dispose();
    super.dispose();
  }

  void _press(bool value) =>
      _states.update(WidgetState.pressed, value && _enabled);
  void _hover(bool value) {
    if (!_enabled) return;
    _states.update(WidgetState.hovered, value);
    widget.onHover?.call(value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: _enabled,
    child: FocusableActionDetector(
      enabled: _enabled,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (focused) {
        _states.update(WidgetState.focused, focused && _enabled);
        widget.onFocusChange?.call(focused);
      },
      mouseCursor: _enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            (widget.onPressed ?? widget.onLongPress)?.call();
            return null;
          },
        ),
      },
      child: MouseRegion(
        onEnter: (_) => _hover(true),
        onExit: (_) => _hover(false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          onLongPress: widget.onLongPress,
          onTapDown: _enabled ? (_) => _press(true) : null,
          onTapCancel: _enabled ? () => _press(false) : null,
          onTapUp: _enabled ? (_) => _press(false) : null,
          onLongPressStart: widget.onLongPress == null
              ? null
              : (_) => _press(true),
          onLongPressEnd: widget.onLongPress == null
              ? null
              : (_) => _press(false),
          child: ValueListenableBuilder(
            valueListenable: _states,
            builder: _face,
            child: widget.child,
          ),
        ),
      ),
    ),
  );

  Widget _face(BuildContext context, Set<WidgetState> states, Widget? child) {
    final style = widget.style;
    final palette = LiquidPalette.of(context);
    final foreground =
        style.foregroundColor?.resolve(states) ??
        (_enabled
            ? palette.onSurface
            : palette.onSurface.withValues(alpha: .38));
    final shape = style.shape?.resolve(states) ?? const StadiumBorder();
    final side = style.side?.resolve(states);
    final min = style.minimumSize?.resolve(states) ?? const Size(48, 48);
    final max = style.maximumSize?.resolve(states) ?? Size.infinite;
    var constraints = BoxConstraints(
      minWidth: min.width,
      minHeight: min.height,
      maxWidth: max.width,
      maxHeight: max.height,
    );
    final fixed = style.fixedSize?.resolve(states);
    if (fixed != null) {
      constraints = constraints.tighten(
        width: fixed.width.isFinite ? fixed.width : null,
        height: fixed.height.isFinite ? fixed.height : null,
      );
    }
    final overlay =
        style.overlayColor?.resolve(states) ??
        (states.contains(WidgetState.focused)
            ? palette.onSurface.withValues(alpha: .1)
            : null);
    final base = style.backgroundColor?.resolve(states);
    return ConstrainedBox(
      constraints: constraints,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: side == null ? shape : shape.copyWith(side: side),
          color: overlay == null
              ? base
              : Color.alphaBlend(overlay, base ?? const Color(0x00000000)),
        ),
        child: Padding(
          padding: style.padding?.resolve(states) ?? EdgeInsets.zero,
          child: Align(
            alignment: style.alignment ?? Alignment.center,
            widthFactor: 1,
            heightFactor: 1,
            child: IconTheme.merge(
              data: IconThemeData(
                color: style.iconColor?.resolve(states) ?? foreground,
                size: style.iconSize?.resolve(states),
              ),
              child: DefaultTextStyle.merge(
                style:
                    (style.textStyle?.resolve(states) ??
                            const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ))
                        .copyWith(color: foreground),
                child: child!,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
