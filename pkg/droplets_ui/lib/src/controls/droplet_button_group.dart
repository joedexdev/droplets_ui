import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_source.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_button_group_body.dart';
import 'droplet_content_swap.dart';
import 'droplet_action_target.dart';

/// Related actions sharing a single elastic optical body. Use plain
/// DropletButtonGroupItem children (not independent DropletButtons), with
/// optional [DropletButtonGroupSeparator]s and passive
/// [DropletButtonGroupText] labels. A group containing subgroups spaces their
/// distinct bodies; it does not merge SDFs. A leaf group uses one shared SDF
/// optical surface when a compatible DropletScene background or explicit
/// [source] is available. Otherwise the ordinary single-body optical lens
/// remains the fallback.
///
/// Enabled actions share a roving tab stop, with arrows and Home/End for
/// traversal. Disabled native buttons are deliberately skipped, as Flutter
/// disabled controls cannot receive focus. Passive labels and separators take
/// no focus and never add a tab stop; labels remain readable in semantics.
class DropletButtonGroup extends StatefulWidget {
  const DropletButtonGroup({
    super.key,
    required this.children,
    this.direction = Axis.horizontal,
    this.enabled = true,
    this.loop = true,
    this.padding = const EdgeInsets.all(4),
    this.spacing = 8,
    this.material,
    this.motion,
    this.semanticLabel,
    this.source,
  }) : assert(spacing >= 0);

  final List<Widget> children;
  final Axis direction;
  final bool enabled, loop;
  final EdgeInsetsGeometry padding;
  final double spacing;
  final DropletMaterial? material;
  final DropletMotion? motion;
  final String? semanticLabel;

  /// Optional background image region mapped to the leaf group's full padded
  /// optical envelope, including room for press/hover growth and shadow.
  /// With no explicit source, the surrounding DropletScene supplies its
  /// geometrically mapped background. Nested groups each own their source;
  /// an outer group of groups does not pass its image to individual leaves.
  final DropletImageSource? source;

  @override
  State<DropletButtonGroup> createState() => _DropletButtonGroupState();
}

class _DropletButtonGroupState extends State<DropletButtonGroup> {
  final _localToolbar = _ToolbarFocus();
  final _motionState = _BodyInteraction();

  @override
  void dispose() {
    _localToolbar.dispose();
    _motionState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parent = _ButtonGroupScope.maybeOf(context);
    final toolbar = parent?.toolbar ?? _localToolbar;
    final enabled = widget.enabled && (parent?.enabled ?? true);
    final nested = widget.children.any((child) => child is DropletButtonGroup);
    final direction = Directionality.of(context);
    final theme = DropletTheme.of(context);
    final motion = widget.motion ?? parent?.motion ?? theme.motion;
    final material =
        widget.material ??
        parent?.material ??
        theme.buttonMaterial ??
        theme.material;
    final children = <Widget>[
      for (var i = 0; i < widget.children.length; i++) ...[
        if (nested && i > 0)
          SizedBox(
            width: widget.direction == Axis.horizontal ? widget.spacing : 0,
            height: widget.direction == Axis.vertical ? widget.spacing : 0,
          ),
        // A direct action in a group-of-groups gets its own leaf body.
        if (nested && widget.children[i] is DropletButtonGroupItem)
          DropletButtonGroup(
            direction: widget.direction,
            children: [widget.children[i]],
          )
        else
          widget.children[i],
      ],
    ];
    Widget content = Flex(
      direction: widget.direction,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
    if (!nested) {
      content = AnimatedBuilder(
        animation: _motionState,
        child: MouseRegion(
          onEnter: (_) => _motionState.setBodyHover(true),
          onExit: (_) => _motionState.setBodyHover(false),
          child: Padding(padding: widget.padding, child: content),
        ),
        builder: (context, child) => DropletButtonGroupBody(
          axis: widget.direction,
          material: material,
          motion: motion,
          source: widget.source,
          pressed: enabled && _motionState.pressed,
          hovered: enabled && _motionState.hovered,
          child: child!,
        ),
      );
    }
    content = _ButtonGroupScope(
      toolbar: toolbar,
      body: nested ? null : _motionState,
      enabled: enabled,
      direction: widget.direction,
      motion: motion,
      material: material,
      child: content,
    );
    if (parent == null) {
      content = Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (node, event) => toolbar.onKey(
          event,
          axis: widget.direction,
          direction: direction,
          loop: widget.loop,
        ),
        child: FocusTraversalGroup(child: content),
      );
    }
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel,
      child: content,
    );
  }
}

class _ButtonGroupScope extends InheritedWidget {
  const _ButtonGroupScope({
    required this.toolbar,
    required this.body,
    required this.enabled,
    required this.direction,
    required this.motion,
    required this.material,
    required super.child,
  });
  final _ToolbarFocus toolbar;
  final _BodyInteraction? body;
  final bool enabled;
  final Axis direction;
  final DropletMotion motion;
  final DropletMaterial material;

  static _ButtonGroupScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ButtonGroupScope>();

  @override
  bool updateShouldNotify(_ButtonGroupScope oldWidget) =>
      toolbar != oldWidget.toolbar ||
      body != oldWidget.body ||
      enabled != oldWidget.enabled ||
      direction != oldWidget.direction ||
      motion != oldWidget.motion ||
      material != oldWidget.material;
}

class _BodyInteraction extends ChangeNotifier {
  final _states = <Object, Set<WidgetState>>{};
  bool _pending = false;
  bool _disposed = false;
  bool _bodyHovered = false;
  bool get pressed =>
      _states.values.any((s) => s.contains(WidgetState.pressed));
  bool get hovered =>
      _bodyHovered ||
      _states.values.any((s) => s.contains(WidgetState.hovered));

  void setBodyHover(bool value) {
    final wasHovered = hovered;
    _bodyHovered = value;
    if (wasHovered != hovered) _notify();
  }

  void update(Object item, Set<WidgetState> states) {
    final wasPressed = pressed;
    final wasHovered = hovered;
    _states[item] = Set.of(states);
    if (wasPressed != pressed || wasHovered != hovered) _notify();
  }

  void remove(Object item) {
    final wasPressed = pressed;
    final wasHovered = hovered;
    _states.remove(item);
    if (wasPressed != pressed || wasHovered != hovered) _notify();
  }

  // Native DropletActionTarget may update its state controller during build. Notify
  // after that frame instead of marking the parent dirty inside build.
  void _notify() {
    if (_pending || _disposed) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      if (!_disposed) notifyListeners();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class _ToolbarFocus {
  final _nodes = <FocusNode, bool>{};
  final _oldSkip = <FocusNode, bool>{};
  FocusNode? _active;
  bool _disposed = false;
  bool _pending = false;

  void register(FocusNode node, bool enabled) {
    if (!_nodes.containsKey(node)) {
      _oldSkip[node] = node.skipTraversal;
      node.addListener(_focusChanged);
    }
    _nodes[node] = enabled;
    _schedule();
  }

  void unregister(FocusNode node) {
    if (!_nodes.containsKey(node)) return;
    node.removeListener(_focusChanged);
    _nodes.remove(node);
    node.skipTraversal = _oldSkip.remove(node)!;
    if (_active == node) _active = null;
    _schedule();
  }

  void _focusChanged() {
    if (_disposed) return;
    for (final entry in _nodes.entries) {
      if (entry.value && entry.key.hasFocus) {
        _active = entry.key;
        break;
      }
    }
    _schedule();
  }

  List<FocusNode> _ordered() => ReadingOrderTraversalPolicy.sort(
    _nodes.entries
        .where(
          (entry) =>
              entry.value &&
              entry.key.context != null &&
              entry.key.canRequestFocus,
        )
        .map((entry) => entry.key),
  ).toList();

  void _schedule() {
    if (_pending || _disposed) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      if (_disposed) return;
      final enabled = _ordered();
      if (!enabled.contains(_active)) {
        _active = enabled.firstOrNull;
      }
      for (final node in _nodes.keys) {
        final skip = node != _active;
        if (node.skipTraversal != skip) node.skipTraversal = skip;
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  KeyEventResult onKey(
    KeyEvent event, {
    required Axis axis,
    required TextDirection direction,
    required bool loop,
  }) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final ordered = _ordered();
    final current = ordered.indexWhere((node) => node.hasFocus);
    if (current < 0) return KeyEventResult.ignored;
    final key = event.logicalKey;
    int next;
    if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = ordered.length - 1;
    } else {
      final forward = axis == Axis.horizontal
          ? (direction == TextDirection.ltr
                ? LogicalKeyboardKey.arrowRight
                : LogicalKeyboardKey.arrowLeft)
          : LogicalKeyboardKey.arrowDown;
      final backward = axis == Axis.horizontal
          ? (direction == TextDirection.ltr
                ? LogicalKeyboardKey.arrowLeft
                : LogicalKeyboardKey.arrowRight)
          : LogicalKeyboardKey.arrowUp;
      if (key != forward && key != backward) return KeyEventResult.ignored;
      next = current + (key == forward ? 1 : -1);
      next = loop ? next % ordered.length : next.clamp(0, ordered.length - 1);
    }
    ordered[next].requestFocus();
    return KeyEventResult.handled;
  }

  void dispose() {
    _disposed = true;
    for (final node in _nodes.keys) {
      node.removeListener(_focusChanged);
      node.skipTraversal = _oldSkip[node]!;
    }
    _nodes.clear();
    _oldSkip.clear();
  }
}

/// A native action inside a shared DropletButtonGroup. Its own background
/// stays transparent; a reveal label grows on hover/focus or touch.
class DropletButtonGroupItem extends StatefulWidget {
  const DropletButtonGroupItem({
    super.key,
    required this.child,
    required this.onPressed,
    this.onLongPress,
    this.focusNode,
    this.autofocus = false,
    this.style,
    this.semanticLabel,
    this.reveal,
  });

  final Widget child;
  final VoidCallback? onPressed, onLongPress;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Optional item style overrides. Each field falls through to the scoped
  /// [DropletThemeData.buttonStyle], then the group item defaults. The shared
  /// group body remains the item's optical background.
  final DropletButtonStyle? style;
  final String? semanticLabel, reveal;

  @override
  State<DropletButtonGroupItem> createState() => _DropletButtonGroupItemState();
}

class _DropletButtonGroupItemState extends State<DropletButtonGroupItem> {
  final _states = WidgetStatesController();
  late FocusNode _focus;
  _ButtonGroupScope? _group;
  Timer? _touchHold;
  bool _reveal = false;
  bool _touching = false;
  bool _hovered = false;

  bool get _enabled =>
      (_group?.enabled ?? true) &&
      (widget.onPressed != null || widget.onLongPress != null);

  @override
  void initState() {
    super.initState();
    _focus = widget.focusNode ?? FocusNode();
    _states.addListener(_stateChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final group = _ButtonGroupScope.maybeOf(context);
    if (_group?.toolbar != group?.toolbar) _group?.toolbar.unregister(_focus);
    if (_group?.body != group?.body) _group?.body?.remove(this);
    _group = group;
    if (!_enabled) {
      _touchHold?.cancel();
      _reveal = _touching = _hovered = false;
    }
    _register();
  }

  void _register() {
    _group?.toolbar.register(_focus, _enabled);
    if (_enabled) {
      _group?.body?.update(this, _states.value);
    } else {
      _group?.body?.remove(this);
    }
  }

  @override
  void didUpdateWidget(DropletButtonGroupItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      _group?.toolbar.unregister(_focus);
      if (oldWidget.focusNode == null) _focus.dispose();
      _focus = widget.focusNode ?? FocusNode();
    }
    if (!_enabled || widget.reveal == null) {
      _touchHold?.cancel();
      _reveal = _touching = _hovered = false;
    }
    _register();
  }

  void _stateChanged() {
    if (_enabled) _group?.body?.update(this, _states.value);
  }

  void _setReveal(bool show) {
    if (!_enabled || widget.reveal == null || _reveal == show) return;
    setState(() => _reveal = show);
  }

  void _updateReveal() => _setReveal(
    _hovered ||
        _touching ||
        (_focus.hasFocus &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional),
  );

  void _holdTouch() {
    _touchHold?.cancel();
    _touchHold = Timer(const Duration(milliseconds: 1200), () {
      _touching = false;
      if (mounted) _updateReveal();
    });
  }

  // Material text-button activation does not consistently request focus on
  // pointer input. A toolbar needs an actual focused item as its roving-key
  // anchor. Do this only on successful native activation, not pointer-down
  // (which may cancel or become a drag), and never for disabled actions.
  void _activate(VoidCallback callback) {
    if (!_enabled) return;
    if (_group != null && _focus.canRequestFocus) _focus.requestFocus();
    callback();
  }

  @override
  void dispose() {
    _touchHold?.cancel();
    _group?.toolbar.unregister(_focus);
    _group?.body?.remove(this);
    _states.removeListener(_stateChanged);
    _states.dispose();
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final motion = _group?.motion ?? theme.motion;
    final reduced = dropletSystemReducedMotion(context);
    final reveal = widget.reveal;
    final label = widget.semanticLabel ?? reveal;
    final animateReveal =
        !reduced && motion.enabled && TickerMode.valuesOf(context).enabled;
    final defaults = const DropletButtonStyle(
      shape: WidgetStatePropertyAll(StadiumBorder()),
      minimumSize: WidgetStatePropertyAll(Size(48, 48)),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
    );
    // Explicit item style wins, then the component button theme, then the
    // group item's own defaults.
    final baseStyle = (widget.style ?? const DropletButtonStyle())
        .merge(theme.buttonStyle)
        .merge(defaults);
    final style = baseStyle.copyWith(
      backgroundColor: const WidgetStatePropertyAll(Color(0x00000000)),
      // The group's glass answers for pointer interaction. Keep a caller's
      // explicit overlay (item style or theme style) and the native keyboard
      // focus overlay.
      overlayColor:
          _group != null &&
              widget.style?.overlayColor == null &&
              theme.buttonStyle?.overlayColor == null
          ? WidgetStateProperty.resolveWith<Color?>(
              (states) => states.contains(WidgetState.focused)
                  ? null
                  : const Color(0x00000000),
            )
          : baseStyle.overlayColor,
    );
    final face = DropletContentSwap(motion: motion, child: widget.child);
    // GlassReveal opens the word, its gap and the item's two insets on
    // one clock. The native minimum size still sets the closed hit target.
    Widget revealAt(double progress, Widget word) => Padding(
      padding:
          (style.padding?.resolve(_states.value) ?? EdgeInsets.zero) * progress,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          face,
          ClipRect(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: progress,
              heightFactor: 1,
              child: Opacity(opacity: progress, child: word),
            ),
          ),
        ],
      ),
    );
    final word = reveal == null
        ? null
        : Padding(
            padding: const EdgeInsetsDirectional.only(start: 8),
            child: Text(reveal, softWrap: false, maxLines: 1),
          );
    return Listener(
      onPointerDown: reveal == null
          ? null
          : (event) {
              if (event.kind == PointerDeviceKind.touch && _enabled) {
                _touchHold?.cancel();
                _touching = true;
                _updateReveal();
              }
            },
      onPointerUp: (_) {
        if (_touching) _holdTouch();
      },
      onPointerCancel: (_) {
        _touchHold?.cancel();
        _touching = false;
        _updateReveal();
      },
      child: DropletActionTarget(
        onPressed: _enabled && widget.onPressed != null
            ? () => _activate(widget.onPressed!)
            : null,
        onLongPress: _enabled && widget.onLongPress != null
            ? () => _activate(widget.onLongPress!)
            : null,
        focusNode: _focus,
        autofocus: widget.autofocus,
        statesController: _states,
        onHover: (value) {
          _hovered = value;
          _updateReveal();
        },
        onFocusChange: (_) => _updateReveal(),
        style: reveal == null
            ? style
            : style.copyWith(
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              ),
        child: Semantics(
          label: label,
          excludeSemantics: label != null,
          child: word == null
              ? face
              : !animateReveal
              ? (_reveal ? revealAt(1, word) : face)
              : TweenAnimationBuilder<double>(
                  tween: Tween(end: _reveal ? 1.0 : 0.0),
                  duration: const Duration(milliseconds: 320),
                  curve: const Cubic(.4, 0, .6, 1),
                  child: word,
                  builder: (context, progress, child) =>
                      revealAt(progress, child!),
                ),
        ),
      ),
    );
  }
}

/// Decorative separator following the nearest group's axis.
class DropletButtonGroupSeparator extends StatelessWidget {
  const DropletButtonGroupSeparator({super.key, this.color});
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final vertical =
        _ButtonGroupScope.maybeOf(context)?.direction == Axis.vertical;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          width: vertical ? 20 : 1,
          height: vertical ? 1 : 20,
          child: ColoredBox(
            color: color ?? DropletPalette.of(context).outlineVariant,
          ),
        ),
      ),
    );
  }
}

/// A passive, non-interactive label inside a [DropletButtonGroup].
///
/// Unlike [DropletButtonGroupItem], a label takes no focus, is not part of the
/// toolbar's roving tab stop, and cannot be activated. Place it between items
/// and [DropletButtonGroupSeparator]s to annotate the group. Roving focus,
/// arrow navigation and the single toolbar tab stop are preserved.
class DropletButtonGroupText extends StatelessWidget {
  const DropletButtonGroupText(
    this.label, {
    super.key,
    this.style,
    this.padding = const EdgeInsets.symmetric(horizontal: 8),
  });

  /// The text to display. Short passive labels work best; wrap a complex or
  /// wrapped caption in a wider layout instead.
  final String label;

  /// Optional text style. Defaults to a muted group label.
  final TextStyle? style;

  /// Optional inset around the label. Defaults to horizontal 8 px insets.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final palette = DropletPalette.of(context);
    // A passive label still belongs in the semantics tree; it simply exposes
    // no button role, focus target or activation action.
    return Padding(
      padding: padding,
      child: Center(
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          style:
              style ??
              TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: palette.onSurface.withValues(alpha: .72),
              ),
        ),
      ),
    );
  }
}
