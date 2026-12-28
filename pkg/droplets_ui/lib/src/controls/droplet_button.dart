import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_adaptive_quality.dart';
import '../foundation/droplet_auto_merge.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_scene.dart';
import '../foundation/droplet_surface.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../physics/droplet_pull.dart';
import '../theme/droplet_theme.dart';
import 'droplet_content_swap.dart';
import 'droplet_action_target.dart';
import 'droplet_button_shadow.dart';
import 'droplet_control_action.dart';

/// Sizes of a [DropletButton], controlling its minimum hit target, label
/// padding and text scale. [DropletSize.medium] matches the zero-setup default.
enum DropletSize { small, medium, large }

/// Visual emphasis of a [DropletButton].
enum DropletButtonVariant {
  /// The zero-setup clear glass action.
  standard,

  /// A filled primary action on the theme's primary tint.
  prominent,

  /// A subtle secondary action on the theme's secondary container tint.
  subtle,
}

/// A native Flutter action button with a liquid surface behind its content.
/// Native focus, semantics and action dispatch are retained; the optical body
/// owns the visible geometry and moves independently of the stable hit bounds.
class DropletButton extends StatefulWidget {
  const DropletButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.style,
    this.size,
    this.variant,
    this.focusNode,
    this.autofocus = false,
    this.material,
    this.motion,
    this.statesController,
    this.semanticLabel,
    this.glassId,
    this.pull = true,
    this.shadows = true,
  }) : _kind = _ButtonVariant.standard,
       tooltip = null;

  const DropletButton._variant(
    this._kind, {
    super.key,
    required this.onPressed,
    required this.child,
    this.onLongPress,
    this.onHover,
    this.onFocusChange,
    this.style,
    this.size,
    this.variant,
    this.focusNode,
    this.autofocus = false,
    this.material,
    this.motion,
    this.statesController,
    this.semanticLabel,
    this.tooltip,
    this.glassId,
    this.pull = true,
    this.shadows = true,
  });

  DropletButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    VoidCallback? onLongPress,
    ValueChanged<bool>? onHover,
    ValueChanged<bool>? onFocusChange,
    DropletButtonStyle? style,
    DropletSize? size,
    DropletButtonVariant? variant,
    FocusNode? focusNode,
    bool autofocus = false,
    DropletMaterial? material,
    DropletMotion? motion,
    WidgetStatesController? statesController,
    String? semanticLabel,
    bool pull = true,
    bool shadows = true,
    double iconGap = 8,
  }) : this(
         key: key,
         onPressed: onPressed,
         onLongPress: onLongPress,
         onHover: onHover,
         onFocusChange: onFocusChange,
         style: style,
         size: size,
         variant: variant,
         focusNode: focusNode,
         autofocus: autofocus,
         material: material,
         motion: motion,
         statesController: statesController,
         semanticLabel: semanticLabel,
         pull: pull,
         shadows: shadows,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             DropletContentSwap(motion: motion, child: icon),
             SizedBox(width: iconGap),
             Flexible(
               child: DropletContentSwap(
                 motion: motion,
                 animateLabelSize: true,
                 child: label,
               ),
             ),
           ],
         ),
       );

  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onHover;
  final ValueChanged<bool>? onFocusChange;

  /// Optional per-button style overrides. Each field falls through to the
  /// scoped [DropletThemeData.buttonStyle], then size and variant defaults.
  /// See [DropletButtonStyle] for which fields affect the label, optical body
  /// and touch bounds; use [DropletButton.styleFrom] for constant overrides.
  final DropletButtonStyle? style;

  /// Optional size preset controlling the minimum hit target, label padding
  /// and label typography. When null, the zero-setup defaults apply.
  final DropletSize? size;

  /// Optional visual emphasis. When null, the constructor (or subclass) kind
  /// applies; the plain [DropletButton] defaults to
  /// [DropletButtonVariant.standard].
  final DropletButtonVariant? variant;
  final FocusNode? focusNode;
  final bool autofocus;
  final DropletMaterial? material;
  final DropletMotion? motion;
  final WidgetStatesController? statesController;
  final String? semanticLabel;

  /// Optional visual identity within a compatible retained DropletGroup.
  /// Does not key, reparent, or preserve the native button's Element.
  /// Unsupported groups and active interaction keep independent optics.
  final Object? glassId;

  /// Follow a primary held pointer through a bounded spring. The action's
  /// hit region stays fixed and cancellation remains native.
  final bool pull;

  /// Reference exterior drop shadow. Solid and high-contrast materials
  /// remain unshadowed; disable for deliberately isolated body optics.
  final bool shadows;
  final Widget child;
  final _ButtonVariant _kind;
  final String? tooltip;

  /// A [DropletButtonStyle] of constant, state-independent overrides.
  ///
  /// Each plain value becomes a `WidgetStatePropertyAll`; omitted fields stay
  /// null and fall through to the scoped theme, then the size and variant
  /// defaults. For state-dependent values, pass a [DropletButtonStyle] with
  /// explicit `WidgetStateProperty` resolvers instead.
  static DropletButtonStyle styleFrom({
    TextStyle? textStyle,
    Color? foregroundColor,
    Color? backgroundColor,
    Color? overlayColor,
    Color? iconColor,
    double? iconSize,
    EdgeInsetsGeometry? padding,
    OutlinedBorder? shape,
    BorderSide? side,
    Size? minimumSize,
    Size? fixedSize,
    Size? maximumSize,
    AlignmentGeometry? alignment,
  }) => DropletButtonStyle(
    textStyle: textStyle == null
        ? null
        : WidgetStatePropertyAll<TextStyle?>(textStyle),
    foregroundColor: foregroundColor == null
        ? null
        : WidgetStatePropertyAll<Color?>(foregroundColor),
    backgroundColor: backgroundColor == null
        ? null
        : WidgetStatePropertyAll<Color?>(backgroundColor),
    overlayColor: overlayColor == null
        ? null
        : WidgetStatePropertyAll<Color?>(overlayColor),
    iconColor: iconColor == null
        ? null
        : WidgetStatePropertyAll<Color?>(iconColor),
    iconSize: iconSize == null
        ? null
        : WidgetStatePropertyAll<double?>(iconSize),
    padding: padding == null
        ? null
        : WidgetStatePropertyAll<EdgeInsetsGeometry?>(padding),
    shape: shape == null
        ? null
        : WidgetStatePropertyAll<OutlinedBorder?>(shape),
    side: side == null ? null : WidgetStatePropertyAll<BorderSide?>(side),
    minimumSize: minimumSize == null
        ? null
        : WidgetStatePropertyAll<Size?>(minimumSize),
    fixedSize: fixedSize == null
        ? null
        : WidgetStatePropertyAll<Size?>(fixedSize),
    maximumSize: maximumSize == null
        ? null
        : WidgetStatePropertyAll<Size?>(maximumSize),
    alignment: alignment,
  );

  @override
  State<DropletButton> createState() => _DropletButtonState();
}

enum _ButtonVariant { standard, filled, tonal, outlined, text, icon }

/// Filled liquid action button with the same motion and input model as [DropletButton].
class DropletFilledButton extends DropletButton {
  const DropletFilledButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.onHover,
    super.onFocusChange,
    super.style,
    super.size,
    super.variant,
    super.focusNode,
    super.autofocus,
    super.material,
    super.motion,
    super.statesController,
    super.semanticLabel,
    super.pull,
    super.shadows,
  }) : super._variant(_ButtonVariant.filled);

  DropletFilledButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    VoidCallback? onLongPress,
    ValueChanged<bool>? onHover,
    ValueChanged<bool>? onFocusChange,
    DropletButtonStyle? style,
    DropletSize? size,
    DropletButtonVariant? variant,
    FocusNode? focusNode,
    bool autofocus = false,
    DropletMaterial? material,
    DropletMotion? motion,
    WidgetStatesController? statesController,
    String? semanticLabel,
    bool shadows = true,
  }) : this(
         key: key,
         onPressed: onPressed,
         onLongPress: onLongPress,
         onHover: onHover,
         onFocusChange: onFocusChange,
         style: style,
         size: size,
         variant: variant,
         focusNode: focusNode,
         autofocus: autofocus,
         material: material,
         motion: motion,
         statesController: statesController,
         semanticLabel: semanticLabel,
         shadows: shadows,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             DropletContentSwap(motion: motion, child: icon),
             const SizedBox(width: 8),
             Flexible(
               child: DropletContentSwap(
                 motion: motion,
                 animateLabelSize: true,
                 child: label,
               ),
             ),
           ],
         ),
       );

  /// Tonal filled liquid button matching Material 3 [FilledButton.tonal].
  const DropletFilledButton.tonal({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.onHover,
    super.onFocusChange,
    super.style,
    super.size,
    super.variant,
    super.focusNode,
    super.autofocus,
    super.material,
    super.motion,
    super.statesController,
    super.semanticLabel,
    super.pull,
    super.shadows,
  }) : super._variant(_ButtonVariant.tonal);

  /// Tonal filled liquid button with a leading icon, matching [FilledButton.tonalIcon].
  DropletFilledButton.tonalIcon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    VoidCallback? onLongPress,
    ValueChanged<bool>? onHover,
    ValueChanged<bool>? onFocusChange,
    DropletButtonStyle? style,
    DropletSize? size,
    DropletButtonVariant? variant,
    FocusNode? focusNode,
    bool autofocus = false,
    DropletMaterial? material,
    DropletMotion? motion,
    WidgetStatesController? statesController,
    String? semanticLabel,
    bool pull = true,
    bool shadows = true,
  }) : this.tonal(
         key: key,
         onPressed: onPressed,
         onLongPress: onLongPress,
         onHover: onHover,
         onFocusChange: onFocusChange,
         style: style,
         size: size,
         variant: variant,
         focusNode: focusNode,
         autofocus: autofocus,
         material: material,
         motion: motion,
         statesController: statesController,
         semanticLabel: semanticLabel,
         pull: pull,
         shadows: shadows,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             DropletContentSwap(motion: motion, child: icon),
             const SizedBox(width: 8),
             Flexible(
               child: DropletContentSwap(
                 motion: motion,
                 animateLabelSize: true,
                 child: label,
               ),
             ),
           ],
         ),
       );

  /// A [DropletButtonStyle] of constant overrides, matching
  /// [DropletButton.styleFrom].
  static DropletButtonStyle styleFrom({
    TextStyle? textStyle,
    Color? foregroundColor,
    Color? backgroundColor,
    Color? overlayColor,
    Color? iconColor,
    double? iconSize,
    EdgeInsetsGeometry? padding,
    OutlinedBorder? shape,
    BorderSide? side,
    Size? minimumSize,
    Size? fixedSize,
    Size? maximumSize,
    AlignmentGeometry? alignment,
  }) => DropletButton.styleFrom(
    textStyle: textStyle,
    foregroundColor: foregroundColor,
    backgroundColor: backgroundColor,
    overlayColor: overlayColor,
    iconColor: iconColor,
    iconSize: iconSize,
    padding: padding,
    shape: shape,
    side: side,
    minimumSize: minimumSize,
    fixedSize: fixedSize,
    maximumSize: maximumSize,
    alignment: alignment,
  );
}

/// Outlined liquid action button with the same motion and input model as [DropletButton].
class DropletOutlinedButton extends DropletButton {
  const DropletOutlinedButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.onHover,
    super.onFocusChange,
    super.style,
    super.size,
    super.variant,
    super.focusNode,
    super.autofocus,
    super.material,
    super.motion,
    super.statesController,
    super.semanticLabel,
    super.pull,
    super.shadows,
  }) : super._variant(_ButtonVariant.outlined);

  DropletOutlinedButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    VoidCallback? onLongPress,
    ValueChanged<bool>? onHover,
    ValueChanged<bool>? onFocusChange,
    DropletButtonStyle? style,
    DropletSize? size,
    DropletButtonVariant? variant,
    FocusNode? focusNode,
    bool autofocus = false,
    DropletMaterial? material,
    DropletMotion? motion,
    WidgetStatesController? statesController,
    String? semanticLabel,
    bool shadows = true,
  }) : this(
         key: key,
         onPressed: onPressed,
         onLongPress: onLongPress,
         onHover: onHover,
         onFocusChange: onFocusChange,
         style: style,
         size: size,
         variant: variant,
         focusNode: focusNode,
         autofocus: autofocus,
         material: material,
         motion: motion,
         statesController: statesController,
         semanticLabel: semanticLabel,
         shadows: shadows,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             DropletContentSwap(motion: motion, child: icon),
             const SizedBox(width: 8),
             Flexible(
               child: DropletContentSwap(
                 motion: motion,
                 animateLabelSize: true,
                 child: label,
               ),
             ),
           ],
         ),
       );

  /// A [DropletButtonStyle] of constant overrides, matching
  /// [DropletButton.styleFrom].
  static DropletButtonStyle styleFrom({
    TextStyle? textStyle,
    Color? foregroundColor,
    Color? backgroundColor,
    Color? overlayColor,
    Color? iconColor,
    double? iconSize,
    EdgeInsetsGeometry? padding,
    OutlinedBorder? shape,
    BorderSide? side,
    Size? minimumSize,
    Size? fixedSize,
    Size? maximumSize,
    AlignmentGeometry? alignment,
  }) => DropletButton.styleFrom(
    textStyle: textStyle,
    foregroundColor: foregroundColor,
    backgroundColor: backgroundColor,
    overlayColor: overlayColor,
    iconColor: iconColor,
    iconSize: iconSize,
    padding: padding,
    shape: shape,
    side: side,
    minimumSize: minimumSize,
    fixedSize: fixedSize,
    maximumSize: maximumSize,
    alignment: alignment,
  );
}

/// Text liquid action button with the same motion and input model as [DropletButton].
class DropletTextButton extends DropletButton {
  const DropletTextButton({
    super.key,
    required super.onPressed,
    required super.child,
    super.onLongPress,
    super.onHover,
    super.onFocusChange,
    super.style,
    super.size,
    super.variant,
    super.focusNode,
    super.autofocus,
    super.material,
    super.motion,
    super.statesController,
    super.semanticLabel,
    super.pull,
    super.shadows,
  }) : super._variant(_ButtonVariant.text);

  DropletTextButton.icon({
    Key? key,
    required VoidCallback? onPressed,
    required Widget icon,
    required Widget label,
    VoidCallback? onLongPress,
    ValueChanged<bool>? onHover,
    ValueChanged<bool>? onFocusChange,
    DropletButtonStyle? style,
    DropletSize? size,
    DropletButtonVariant? variant,
    FocusNode? focusNode,
    bool autofocus = false,
    DropletMaterial? material,
    DropletMotion? motion,
    WidgetStatesController? statesController,
    String? semanticLabel,
    bool shadows = true,
  }) : this(
         key: key,
         onPressed: onPressed,
         onLongPress: onLongPress,
         onHover: onHover,
         onFocusChange: onFocusChange,
         style: style,
         size: size,
         variant: variant,
         focusNode: focusNode,
         autofocus: autofocus,
         material: material,
         motion: motion,
         statesController: statesController,
         semanticLabel: semanticLabel,
         shadows: shadows,
         child: Row(
           mainAxisSize: MainAxisSize.min,
           children: [
             DropletContentSwap(motion: motion, child: icon),
             const SizedBox(width: 8),
             Flexible(
               child: DropletContentSwap(
                 motion: motion,
                 animateLabelSize: true,
                 child: label,
               ),
             ),
           ],
         ),
       );

  /// A [DropletButtonStyle] of constant overrides, matching
  /// [DropletButton.styleFrom].
  static DropletButtonStyle styleFrom({
    TextStyle? textStyle,
    Color? foregroundColor,
    Color? backgroundColor,
    Color? overlayColor,
    Color? iconColor,
    double? iconSize,
    EdgeInsetsGeometry? padding,
    OutlinedBorder? shape,
    BorderSide? side,
    Size? minimumSize,
    Size? fixedSize,
    Size? maximumSize,
    AlignmentGeometry? alignment,
  }) => DropletButton.styleFrom(
    textStyle: textStyle,
    foregroundColor: foregroundColor,
    backgroundColor: backgroundColor,
    overlayColor: overlayColor,
    iconColor: iconColor,
    iconSize: iconSize,
    padding: padding,
    shape: shape,
    side: side,
    minimumSize: minimumSize,
    fixedSize: fixedSize,
    maximumSize: maximumSize,
    alignment: alignment,
  );
}

/// Compact glass action. Provide [tooltip] or [semanticLabel] for icon-only
/// actions that do not have their own accessible label.
class DropletIconButton extends DropletButton {
  const DropletIconButton({
    super.key,
    required super.onPressed,
    required this.icon,
    this.iconSize,
    this.isSelected,
    this.selectedIcon,
    super.onLongPress,
    super.onHover,
    super.onFocusChange,
    super.style,
    super.size,
    super.variant,
    super.focusNode,
    super.autofocus,
    super.material,
    super.motion,
    super.statesController,
    super.semanticLabel,
    super.tooltip,
    super.glassId,
    super.pull,
    super.shadows,
  }) : assert(
         iconSize == null || (iconSize >= 0 && iconSize < double.infinity),
       ),
       super._variant(
         _ButtonVariant.icon,
         child: isSelected == true && selectedIcon != null
             ? selectedIcon
             : icon,
       );

  final Widget icon;

  /// Default glyph size, overridden by an explicit DropletButtonStyle.iconSize
  /// or by an Icon with its own explicit size.
  final double? iconSize;

  /// Caller-controlled selection. Null is an ordinary action; non-null
  /// exposes selection in native semantics and WidgetState.selected.
  final bool? isSelected;

  /// Used when isSelected is true; otherwise the ordinary icon is shown.
  final Widget? selectedIcon;

  /// A [DropletButtonStyle] of constant overrides, matching
  /// [DropletButton.styleFrom].
  static DropletButtonStyle styleFrom({
    TextStyle? textStyle,
    Color? foregroundColor,
    Color? backgroundColor,
    Color? overlayColor,
    Color? iconColor,
    double? iconSize,
    EdgeInsetsGeometry? padding,
    OutlinedBorder? shape,
    BorderSide? side,
    Size? minimumSize,
    Size? fixedSize,
    Size? maximumSize,
    AlignmentGeometry? alignment,
  }) => DropletButton.styleFrom(
    textStyle: textStyle,
    foregroundColor: foregroundColor,
    backgroundColor: backgroundColor,
    overlayColor: overlayColor,
    iconColor: iconColor,
    iconSize: iconSize,
    padding: padding,
    shape: shape,
    side: side,
    minimumSize: minimumSize,
    fixedSize: fixedSize,
    maximumSize: maximumSize,
    alignment: alignment,
  );
}

class _DropletButtonState extends State<DropletButton>
    with SingleTickerProviderStateMixin {
  final _press = DropletSpringState(0);
  final _hoverX = DropletSpringState(0);
  final _hoverY = DropletSpringState(0);
  final _pull = DropletPullState();
  late final _pullTracking = DropletPullTracking(
    _pull,
    box: () => mounted ? _hitBox : null,
    wake: _wake,
  );
  final _hitKey = GlobalKey();
  int? _pointer;
  Offset? _lightPoint;
  // Upstream engine.ts GLOW press flash & hover cursor-aimed specular rim.
  double _glowTarget = 0;
  final _glow = DropletSpringState(0);
  final _spread = DropletSpringState(0);
  Offset _flashPoint = Offset.zero;
  double _wide = 1;
  double _scaleCap = .08;
  double _glowHold = 0;
  double _hoverAimMix = 0;
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  late WidgetStatesController _states;
  // WidgetStatesController mutates its set in place. Each spring has a
  // separate target, including presses while a pointer is still hovering.
  bool _wasPressed = false;
  bool _wasHovered = false;
  Duration _last = Duration.zero;
  DropletMotion _motion = DropletMotion.elastic;
  bool _reduced = false;
  bool _tickerEnabled = true;
  bool _staticFrameScheduled = false;
  bool _animateLight = true;
  // A content replacement may paint animated glyphs outside the native
  // foreground bounds. Leave that element independent thereafter.
  bool _autoMergeContentChanged = false;

  bool get _enabled => widget.onPressed != null || widget.onLongPress != null;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _attachStates();
  }

  void _attachStates() {
    _states = widget.statesController ?? WidgetStatesController();
    final icon = widget;
    if (icon is DropletIconButton && icon.isSelected != null) {
      _states.update(WidgetState.selected, icon.isSelected!);
    }
    _wasPressed = _states.value.contains(WidgetState.pressed);
    _wasHovered = _states.value.contains(WidgetState.hovered);
    _states.addListener(_onStatesChanged);
  }

  void _detachStates(WidgetStatesController? external) {
    _states.removeListener(_onStatesChanged);
    if (external == null) _states.dispose();
  }

  void _onStatesChanged() {
    final states = _states.value;
    final pressed = states.contains(WidgetState.pressed);
    final hovered = states.contains(WidgetState.hovered);
    if (pressed != _wasPressed || hovered != _wasHovered) {
      _wasPressed = pressed;
      _wasHovered = hovered;
      _wake();
      return;
    }
    // Focus/selected/disabled changes affect static paint only; they never
    // retarget the spring ticker. Refresh once without waking a resting ticker.
    if (!_ticker.isActive) {
      if (!_motion.enabled || _reduced) _snapRest();
      _bumpFrame();
    }
  }

  @override
  void didUpdateWidget(DropletButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.child != widget.child) _autoMergeContentChanged = true;
    final motion = widget.motion ?? DropletTheme.of(context).motion;
    final motionChanged = motion != _motion;
    _motion = motion;
    if (oldWidget.statesController != widget.statesController) {
      _detachStates(oldWidget.statesController);
      _attachStates();
      _wake();
    }
    final icon = widget;
    if (icon is DropletIconButton &&
        oldWidget is DropletIconButton &&
        oldWidget.isSelected != icon.isSelected) {
      _states.update(WidgetState.selected, icon.isSelected ?? false);
    }
    if (!widget.pull || !_enabled) {
      final hadPull =
          _pointer != null || _pull.held || _pull.offset != Offset.zero;
      _pointer = null;
      _pullTracking.release();
      if (hadPull) _wake();
    }
    if (motionChanged ||
        oldWidget.motion != widget.motion ||
        (oldWidget.onPressed == null) != (widget.onPressed == null) ||
        (oldWidget.onLongPress == null) != (widget.onLongPress == null)) {
      _wake();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final theme = DropletTheme.of(context);
    final motion = widget.motion ?? theme.motion;
    final reduction = DropletAdaptiveQuality.effectReduction(
      context,
      theme.quality,
    );
    final animateLight = reduction < 2;
    if (_animateLight && !animateLight) {
      // Stop the long lighting tail without disturbing a held pull or press.
      _glow.snap(0);
      _spread.snap(0);
      _glowHold = _glowTarget = _hoverAimMix = 0;
    }
    _animateLight = animateLight;
    // High contrast keeps the opaque body aligned with the focus border.
    final reduced =
        dropletSystemReducedMotion(context) ||
        (MediaQuery.maybeHighContrastOf(context) ?? false);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (!_tickerEnabled) {
      _motion = motion;
      _reduced = reduced;
      _snapRest();
    } else if (motion != _motion || reduced != _reduced) {
      _motion = motion;
      _reduced = reduced;
      _wake();
    }
  }

  void _wake() {
    if (!_tickerEnabled) {
      // Discard hidden pointer effects. A muted ticker would otherwise replay
      // its entire press and lighting tail when this subtree becomes visible.
      _snapRest();
      return;
    }
    if (!_motion.enabled || _reduced) {
      _snapRest();
      _bumpFrame();
      return;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _bumpFrame() {
    // Native state listeners may fire while DropletActionTarget is building.
    // Refresh the sibling surface after that build instead of marking it
    // dirty during build.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (!_staticFrameScheduled) {
        _staticFrameScheduled = true;
        SchedulerBinding.instance.addPostFrameCallback((_) {
          _staticFrameScheduled = false;
          if (mounted) _frame.value++;
        });
      }
    } else {
      _frame.value++;
    }
  }

  void _snapRest() {
    _press.snap(0);
    _hoverX.snap(0);
    _hoverY.snap(0);
    _pull.reset();
    _pointer = null;
    _lightPoint = null;
    _glowTarget = 0;
    _glow.snap(0);
    _spread.snap(0);
    _glowHold = 0;
    _hoverAimMix = 0;
    _ticker.stop();
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1000000).clamp(0.0, 0.05);
    _last = elapsed;
    final state = _states.value;
    final active = _enabled && _motion.enabled && !_reduced;
    final p = active && (state.contains(WidgetState.pressed) || _pull.held)
        ? 1.0
        : 0.0;
    final h = active && state.contains(WidgetState.hovered) ? 1.0 : 0.0;
    if (!_motion.enabled || _reduced) {
      _snapRest();
    } else {
      final a = _press.step(p, _motion.press, dt);
      final b = _hoverX.step(h, _motion.hoverX, dt);
      final c = _hoverY.step(h, _motion.hoverY, dt);
      final d = _pull.step(dt);
      if (!_animateLight) {
        if (!(a || b || c || d)) _ticker.stop();
        _frame.value++;
        return;
      }
      // engine.ts stepFlash. A held press stays lit even outside the hit
      // target. Once the springs settle, pointer up wakes the ticker.
      final lit = _pointer != null || _glowHold > 0;
      _glowHold = math.max(0.0, _glowHold - dt);
      final fading = _glow.step(
        lit ? _glowTarget : 0,
        DropletSpringSpec(omega: lit ? 24 + 36 * _wide : 5.5, zeta: 1),
        dt,
      );
      final spreading =
          (lit || _glow.x > .004) &&
          _spread.step(1, const DropletSpringSpec(omega: 5, zeta: 1), dt);
      var e = fading || spreading || _glowHold > 0;
      // Smooth cursor-aimed specular rim mix on hover/press.
      final aimGoal = (h > 0 || p > 0) && _lightPoint != null ? 1.0 : 0.0;
      if ((aimGoal - _hoverAimMix).abs() > 0.002) {
        _hoverAimMix += (aimGoal - _hoverAimMix) * math.min(1.0, dt * 14.0);
        e = true;
      } else {
        _hoverAimMix = aimGoal;
      }
      if (!(a || b || c || d || e)) _ticker.stop();
    }
    _frame.value++;
  }

  double get _contentScale {
    final cap = _scaleCap;
    return 1 +
        math.min(.08, cap) * _press.x +
        math.min(.04, cap) * _hoverX.x * (1 - _press.x.clamp(0.0, 1.0));
  }

  RenderBox? get _hitBox {
    final box = _hitKey.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  void _down(PointerDownEvent event) {
    if (!_enabled ||
        _reduced ||
        !_motion.enabled ||
        _pointer != null ||
        event.buttons & kPrimaryButton == 0) {
      return;
    }
    final box = _hitBox;
    if (box == null) return;
    _pointer = event.pointer;
    _scaleCap = 12 / math.max(1.0, box.size.width);
    _lightPoint =
        box.globalToLocal(event.position) - box.size.center(Offset.zero);
    if (_animateLight) {
      _flashPoint = _lightPoint!;
      final t = (box.size.aspectRatio * 2.5 - 5).clamp(0.0, 1.0);
      _wide = t * t * (3 - 2 * t); // GLOW_SMALL → GLOW over aspect 2–2.4.
      if (_glow.x < .08) _spread.snap(0);
      _glowTarget = math.min(3.0, _glow.x + 1);
      _glowHold = 0.2;
    }
    if (widget.pull) _pullTracking.begin(event.position);
    _wake();
  }

  void _hoverPointer(PointerHoverEvent event) {
    if (!_enabled || _reduced || !_motion.enabled || !_animateLight) return;
    final box = _hitBox;
    if (box == null) return;
    _scaleCap = 12 / math.max(1.0, box.size.width);
    _lightPoint =
        box.globalToLocal(event.position) - box.size.center(Offset.zero);
    _wake();
  }

  void _move(PointerMoveEvent event) {
    if (_pointer != event.pointer) return;
    final box = _hitBox;
    if (box == null) return;
    final point = box.globalToLocal(event.position);
    _lightPoint = point - box.size.center(Offset.zero);
    _pullTracking.move(event.position);
    _wake();
  }

  void _up(PointerEvent event) {
    if (_pointer != event.pointer) return;
    _pointer = null;
    _pullTracking.release();
    _wake();
  }

  final _neighborKey = Object();
  final _opticalBodyKey = GlobalKey();
  bool _reportedNeighbor = false;
  void Function(Object)? _removeNeighborFn;

  void _syncNeighbor(DropletMaterial baseMaterial, Size size) {
    final shouldReport =
        !baseMaterial.isSolid && baseMaterial.tint.a >= 0.70 && !size.isEmpty;
    if (!shouldReport) {
      if (_reportedNeighbor) {
        _reportedNeighbor = false;
        _removeNeighborFn?.call(_neighborKey);
        _removeNeighborFn = null;
      }
      return;
    }
    _reportedNeighbor = true;
    _removeNeighborFn = DropletScene.neighborRemoverOf(context);
    final color = baseMaterial.tint.withValues(alpha: 1.0);
    final radius = BorderRadius.circular(size.shortestSide / 2);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ro = _opticalBodyKey.currentContext?.findRenderObject();
      if (ro is RenderBox && ro.attached && ro.hasSize) {
        DropletScene.reportNeighbor(context, _neighborKey, ro, radius, color);
      }
    });
  }

  @override
  void dispose() {
    _pullTracking.dispose();
    if (_reportedNeighbor) {
      _removeNeighborFn?.call(_neighborKey);
      _removeNeighborFn = null;
    }
    _detachStates(widget.statesController);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final colors = DropletPalette.of(context);
    final kind = switch (widget.variant) {
      DropletButtonVariant.standard => _ButtonVariant.standard,
      DropletButtonVariant.prominent => _ButtonVariant.filled,
      DropletButtonVariant.subtle => _ButtonVariant.tonal,
      null => widget._kind,
    };
    final material =
        widget.material ??
        theme.buttonMaterial ??
        (kind == _ButtonVariant.filled
            ? theme.material.copyWith(
                tint: colors.primary.withValues(alpha: 0.9),
              )
            : kind == _ButtonVariant.tonal
            ? theme.material.copyWith(
                tint: colors.secondaryContainer.withValues(alpha: 0.9),
              )
            : theme.material);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    // Caller paint choices remain authoritative. Only promise a contrast
    // pair when both the foreground and its paint environment are ours.
    bool hasCustomPaint(DropletButtonStyle? style) =>
        style?.foregroundColor != null ||
        style?.iconColor != null ||
        style?.backgroundColor != null ||
        style?.overlayColor != null;
    final paired =
        highContrast &&
        material.tint.colorSpace == ui.ColorSpace.sRGB &&
        !hasCustomPaint(widget.style) &&
        !hasCustomPaint(theme.buttonStyle);
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final neutral = dark ? const Color(0xff000000) : const Color(0xffffffff);
    final defaultMaterial =
        paired &&
        widget.material == null &&
        theme.buttonMaterial == null &&
        (theme.material == DropletMaterial.clear ||
            theme.material ==
                DropletMaterial.clear.copyWith(tint: const Color(0x1F000000)));
    Color contrastBacker(Set<WidgetState> states) {
      if (defaultMaterial && states.contains(WidgetState.disabled)) {
        return dark ? const Color(0xFF303030) : const Color(0xFFE0E0E0);
      }
      if (defaultMaterial &&
          kind != _ButtonVariant.filled &&
          kind != _ButtonVariant.tonal) {
        return neutral;
      }
      return material.tint.a == 0
          ? neutral
          : material.tint.withValues(alpha: 1);
    }

    Color contrastInk(Set<WidgetState> states) {
      final luminance = contrastBacker(states).computeLuminance();
      // Choose the larger of the black/white WCAG contrast ratios. At least
      // one reaches 4.5:1 on any opaque sRGB backer.
      return (luminance + .05) / .05 >= 1.05 / (luminance + .05)
          ? const Color(0xff000000)
          : const Color(0xffffffff);
    }

    final (sizeHeight, sizePadding, sizeTextStyle) = switch (widget.size) {
      DropletSize.small => (
        32.0,
        const EdgeInsets.symmetric(horizontal: 12),
        const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      DropletSize.large => (
        56.0,
        const EdgeInsets.symmetric(horizontal: 24),
        const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      DropletSize.medium || null => (
        48.0,
        const EdgeInsets.symmetric(horizontal: 20),
        const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    };
    final defaults = DropletButtonStyle(
      shape: WidgetStatePropertyAll(
        kind == _ButtonVariant.icon
            ? const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(1000)),
              )
            : const StadiumBorder(),
      ),
      minimumSize: WidgetStatePropertyAll(Size(sizeHeight, sizeHeight)),
      textStyle: WidgetStatePropertyAll(sizeTextStyle),
      padding: kind == _ButtonVariant.icon
          ? const WidgetStatePropertyAll(EdgeInsets.zero)
          : WidgetStatePropertyAll(sizePadding),
      side: paired
          ? WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.focused) &&
                  !states.contains(WidgetState.disabled)) {
                return BorderSide(color: contrastInk(states), width: 3);
              }
              return kind == _ButtonVariant.outlined
                  ? BorderSide(color: contrastInk(states))
                  : BorderSide.none;
            })
          : kind == _ButtonVariant.outlined
          ? WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: states.contains(WidgetState.disabled)
                    ? colors.onSurface.withValues(alpha: 0.12)
                    : colors.outline,
              ),
            )
          : null,
      foregroundColor: paired
          ? WidgetStateProperty.resolveWith(contrastInk)
          : kind == _ButtonVariant.filled
          ? WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? colors.onSurface.withValues(alpha: 0.38)
                  : colors.onPrimary,
            )
          : kind == _ButtonVariant.tonal
          ? WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? colors.onSurface.withValues(alpha: 0.38)
                  : colors.onSecondaryContainer,
            )
          : WidgetStateProperty.resolveWith(
              (states) => colors.onSurface.withValues(
                alpha: states.contains(WidgetState.disabled) ? .4 : 1,
              ),
            ),
      iconColor: paired ? WidgetStateProperty.resolveWith(contrastInk) : null,
      backgroundColor: const WidgetStatePropertyAll(Color(0x00000000)),
      overlayColor: paired
          ? const WidgetStatePropertyAll(Color(0x00000000))
          : WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? colors.onSurface.withValues(alpha: .08)
                  : const Color(0x00000000),
            ),
    );
    // DropletButtonStyle.merge fills missing fields from its argument.
    final icon = widget;
    final iconSize = icon is DropletIconButton ? icon.iconSize : null;
    final style = (widget.style ?? const DropletButtonStyle())
        .merge(
          iconSize == null
              ? null
              : DropletButtonStyle(iconSize: WidgetStatePropertyAll(iconSize)),
        )
        .merge(theme.buttonStyle)
        .merge(defaults);
    final semanticLabel = widget.semanticLabel ?? widget.tooltip;
    final content = DropletContentSwap(
      motion: widget.motion,
      child: widget.child,
    );
    final labeled = semanticLabel == null
        ? content
        : Semantics(
            label: semanticLabel,
            excludeSemantics: true,
            child: content,
          );
    final label = icon is DropletIconButton && icon.isSelected != null
        ? Semantics(selected: icon.isSelected, child: labeled)
        : labeled;
    final button = DropletActionTarget(
      onPressed: widget.onPressed,
      onLongPress: widget.onLongPress,
      onHover: widget.onHover,
      onFocusChange: widget.onFocusChange,
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      statesController: _states,
      style: style,
      child: AnimatedBuilder(
        animation: _frame,
        child: label,
        builder: (context, child) => Transform.translate(
          offset: _pull.offset,
          transformHitTests: false,
          child: Transform.scale(
            scaleX: _pull.stretch.dx * _contentScale,
            scaleY: _pull.stretch.dy * _contentScale,
            transformHitTests: false,
            child: child,
          ),
        ),
      ),
    );
    final result = Stack(
      // The passive glass fills this stack. Forward tight caller constraints
      // to the native button too, so its real hit area matches the glass.
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Reuse the surface across motion-only frames; the wrapper
                // changes its paint transform, not its layout or child.
                OutlinedBorder? lastShape;
                DropletMaterial? lastMaterial;
                Widget? surface;
                return AnimatedBuilder(
                  animation: _frame,
                  builder: (context, _) {
                    final shape =
                        style.shape?.resolve(_states.value) ??
                        const StadiumBorder();
                    final state = _states.value;
                    final baseMaterial = paired
                        ? DropletMaterial.solid(contrastBacker(state))
                        : kind == _ButtonVariant.text &&
                              widget.material == null &&
                              theme.buttonMaterial == null &&
                              !state.contains(WidgetState.hovered) &&
                              !state.contains(WidgetState.pressed) &&
                              !state.contains(WidgetState.focused)
                        ? const DropletMaterial.solid(Color(0x00000000))
                        : (kind == _ButtonVariant.filled ||
                                  kind == _ButtonVariant.tonal) &&
                              !_enabled &&
                              widget.material == null &&
                              theme.buttonMaterial == null
                        ? theme.material.copyWith(
                            tint: colors.onSurface.withValues(alpha: 0.12),
                          )
                        : material;
                    final press = _press.x.clamp(-0.12, 1.15);
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;
                    _syncNeighbor(baseMaterial, Size(w, h));
                    final point = (_lightPoint ?? Offset.zero) - _pull.offset;
                    final sceneFrame = DropletSceneFrame.maybeOf(context)
                        ?.value;
                    final autoReflect =
                        !baseMaterial.isSolid &&
                        baseMaterial.blurSigma <= 0.01 &&
                        baseMaterial.tint.a < 0.35 &&
                        baseMaterial.optics.bendMode == DropletBendMode.edge &&
                        baseMaterial.optics.reflection == 0 &&
                        (sceneFrame?.hasNeighbors ?? false);
                    final eligible =
                        !baseMaterial.isSolid &&
                        baseMaterial.optics.bendMode == DropletBendMode.edge &&
                        baseMaterial.optics.pressLight == null;
                    final glowRadius =
                        h * (.7 + .95 * _wide + (.7 + 2.3 * _wide) * _spread.x);
                    final effectiveMaterial = eligible && _animateLight
                        ? baseMaterial.copyWith(
                            optics: baseMaterial.optics.copyWith(
                              reflection: autoReflect
                                  ? 1.0
                                  : baseMaterial.optics.reflection,
                              reflectionReach: autoReflect
                                  ? (h * 0.85).clamp(24.0, 48.0)
                                  : baseMaterial.optics.reflectionReach,
                              pressLight: DropletPressLight(
                                direction: point,
                                directionalMix: _hoverAimMix.clamp(0.0, 1.0),
                                glow: DropletLightSpot(
                                  center: _flashPoint,
                                  radius: glowRadius.clamp(24.0, 480.0),
                                  amount: _glow.x * 3.55,
                                ),
                                white: DropletLightSpot(
                                  center: _flashPoint,
                                  radius: (w * .9).clamp(36.0, 180.0),
                                  amount:
                                      press.clamp(0.0, 1.0) *
                                      (dark ? .16 : .30),
                                ),
                              ),
                            ),
                          )
                        : baseMaterial;
                    if (shape != lastShape ||
                        effectiveMaterial != lastMaterial ||
                        surface == null) {
                      lastShape = shape;
                      lastMaterial = effectiveMaterial;
                      surface = DropletSurface(
                        key: _opticalBodyKey,
                        shape: shape,
                        material: effectiveMaterial,
                        child: const SizedBox.expand(),
                      );
                    }
                    // Upstream glass-layer.tsx:210–212 (MAX_GROW_PX = 6) and 835–849.
                    final hoverGrowPx = math.min(0.16 * h, 12.0);
                    final sx = w > 0
                        ? 1 +
                              math.min(0.08, 12.0 / w) * press +
                              (hoverGrowPx / w) * _hoverX.x
                        : 1.0;
                    final sy = h > 0
                        ? 1 +
                              math.min(0.08, 12.0 / math.max(w, 1.0)) * press +
                              (hoverGrowPx / h) * _hoverY.x
                        : 1.0;
                    // Draw the actual enlarged body, not a stretched image
                    // of its rest-state refraction. The enclosing scene can
                    // remap its source to these true bounds.
                    final width = w * sx * _pull.stretch.dx;
                    final height = h * sy * _pull.stretch.dy;
                    final body = Transform.translate(
                      offset: _pull.offset,
                      child: OverflowBox(
                        minWidth: width,
                        maxWidth: width,
                        minHeight: height,
                        maxHeight: height,
                        child: DropletButtonShadow(
                          shape: shape,
                          restSize: Size(w, h),
                          bodySize: Size(width, height),
                          press: press,
                          enabled: widget.shadows && !baseMaterial.isSolid,
                          child: surface!,
                        ),
                      ),
                    );
                    final registration = DropletAutoMergeScope.registrationOf(
                      context,
                      widget,
                    );
                    if (registration == null) return body;
                    final foreground = widget.child;
                    final simpleForeground = switch (foreground) {
                      Text text =>
                        text.data != null &&
                            text.style == null &&
                            text.textSpan == null &&
                            text.overflow != TextOverflow.visible,
                      Icon glyph => glyph.size == null && glyph.shadows == null,
                      _ => false,
                    };
                    return registration.body(
                      context,
                      pull:
                          simpleForeground &&
                              eligible &&
                              _enabled &&
                              !highContrast &&
                              !state.contains(WidgetState.focused)
                          ? (
                              bounds: Rect.fromCenter(
                                center: Offset(w / 2, h / 2) + _pull.offset,
                                width: width,
                                height: height,
                              ),
                              moving: _pull.offset.distanceSquared > .0001,
                              light:
                                  effectiveMaterial.optics.pressLight ??
                                  DropletPressLight.none,
                              press: press.clamp(0.0, 1.0),
                            )
                          : null,
                      eligible:
                          !_autoMergeContentChanged &&
                          simpleForeground &&
                          widget.style == null &&
                          theme.buttonStyle == null &&
                          widget.tooltip == null &&
                          iconSize == null &&
                          !highContrast &&
                          eligible &&
                          _enabled &&
                          !_ticker.isActive &&
                          _pointer == null &&
                          !state.contains(WidgetState.pressed) &&
                          !state.contains(WidgetState.hovered) &&
                          !state.contains(WidgetState.focused) &&
                          press == 0 &&
                          _glow.x == 0 &&
                          _hoverAimMix == 0 &&
                          width == w &&
                          height == h &&
                          _pull.offset == Offset.zero &&
                          _pull.stretch == const Offset(1, 1),
                      shape: shape,
                      material: baseMaterial,
                      glassId: widget.glassId,
                      shadows: widget.shadows,
                      child: body,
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
    final interactive = Listener(
      key: _hitKey,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerHover: _hoverPointer,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: result,
    );
    return widget.tooltip == null
        ? interactive
        : DropletTooltip(
            label: widget.tooltip!,
            announce: false,
            child: interactive,
          );
  }
}
