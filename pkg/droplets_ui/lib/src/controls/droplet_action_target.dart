import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/droplet_theme.dart';

/// Builds the visual face of a [DropletActionTarget] from a read-only
/// snapshot of the current [WidgetState]s and the stable [child].
///
/// The callback runs only when an interaction state changes (press, hover,
/// focus, selection or enablement), never per optical frame. Forward [child]
/// to keep the default content for any state you do not override.
typedef DropletActionTargetBuilder = Widget Function(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
);

/// A stable hit region for Liquid actions. The optical surface can move
/// independently while gestures, focus and semantics stay attached here.
class DropletActionTarget extends StatefulWidget {
  const DropletActionTarget({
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
    this.style = const DropletButtonStyle(),
  }) : builder = null;

  /// Composes a caller-owned visual face inside the stable hit region.
  ///
  /// [DropletActionTarget] still owns the hit region, a single semantics node,
  /// keyboard activation, hover, focus, cancellation and long press. The
  /// [builder] receives an immutable snapshot of the current widget states and
  /// the stable [child], so interaction transitions rebuild only the face and
  /// can animate inside the fixed hit bounds. The plain constructor remains
  /// for the built-in styled face.
  const DropletActionTarget.builder({
    super.key,
    required this.child,
    required this.onPressed,
    required this.builder,
    this.onLongPress,
    this.onFocusChange,
    this.onHover,
    this.focusNode,
    this.autofocus = false,
    this.statesController,
    this.selected,
  }) : style = const DropletButtonStyle();

  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onFocusChange;
  final ValueChanged<bool>? onHover;
  final FocusNode? focusNode;
  final bool autofocus;
  final WidgetStatesController? statesController;
  final bool? selected;
  final DropletButtonStyle style;

  /// When set, replaces the built-in styled face with a caller-owned builder.
  final DropletActionTargetBuilder? builder;

  @override
  State<DropletActionTarget> createState() => _DropletActionTargetState();
}

class _DropletActionTargetState extends State<DropletActionTarget> {
  late WidgetStatesController _states;
  bool get _enabled => widget.onPressed != null || widget.onLongPress != null;
  // Last value pushed by the controlled `selected` parameter, used to clear a
  // stale selection when the control becomes uncontrolled (null).
  bool? _lastSelected;
  // Pointer-down feedback must be immediate, before the tap recognizer has
  // waited for press timeout or won the gesture arena against long press.
  final _pressedPointers = <int>{};

  @override
  void initState() {
    super.initState();
    _states = widget.statesController ?? WidgetStatesController();
    _sync();
  }

  void _sync() {
    final selected = widget.selected;
    if (selected != null) {
      _states.update(WidgetState.selected, selected);
    } else if (_lastSelected != null) {
      // The widget pushed the previous selection. Drop it when `selected`
      // becomes null so it does not linger on the controller as stale state.
      // A selection this widget never controlled is left untouched.
      _states.update(WidgetState.selected, false);
    }
    _lastSelected = selected;
    _states.update(WidgetState.disabled, !_enabled);
    if (!_enabled) {
      _pressedPointers.clear();
      _states.update(WidgetState.hovered, false);
      _states.update(WidgetState.pressed, false);
      _states.update(WidgetState.focused, false);
    }
  }

  @override
  void didUpdateWidget(DropletActionTarget oldWidget) {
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
      // A replacement controller's selection belongs to its caller until
      // this widget explicitly controls it again through `selected`.
      _lastSelected = null;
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

  void _pointerDown(PointerDownEvent event) {
    if (!_enabled || event.buttons & kPrimaryButton == 0) return;
    _pressedPointers.add(event.pointer);
    _press(true);
  }

  void _pointerEnded(PointerEvent event) {
    if (!_pressedPointers.remove(event.pointer)) return;
    if (_pressedPointers.isEmpty) _press(false);
  }

  void _cancelPress() {
    _pressedPointers.clear();
    _press(false);
  }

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
        child: Listener(
          onPointerDown: _pointerDown,
          onPointerUp: _pointerEnded,
          onPointerCancel: _pointerEnded,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onPressed,
            onLongPress: widget.onLongPress,
            onTapDown: _enabled ? (_) => _press(true) : null,
            onTapCancel: _enabled ? _cancelPress : null,
            onTapUp: _enabled ? (_) => _press(false) : null,
            onLongPressStart: widget.onLongPress == null
                ? null
                : (_) => _press(true),
            onLongPressEnd: widget.onLongPress == null
                ? null
                : (_) => _press(false),
            child: ValueListenableBuilder<Set<WidgetState>>(
              valueListenable: _states,
              builder: widget.builder == null
                  ? _face
                  : (context, states, child) => widget.builder!(
                      context,
                      Set<WidgetState>.unmodifiable(states),
                      child,
                    ),
              child: widget.child,
            ),
          ),
        ),
      ),
    ),
  );

  Widget _face(BuildContext context, Set<WidgetState> states, Widget? child) {
    final style = widget.style;
    final palette = DropletPalette.of(context);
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
