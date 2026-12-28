import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import '../foundation/droplet_material.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_checkbox_cap.dart';
import 'droplet_reference_track.dart' show referenceAccent, referenceSurface;

/// Controlled reference glass cap over a recessed, animated checkmark.
/// Flutter Widgets handles input, checked/mixed semantics and keyboard.
/// A single explicit-source optical cap paints the control.
class DropletCheckbox extends StatefulWidget {
  const DropletCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.tristate = false,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.activeColor,
    this.checkColor,
    this.fillColor,
    this.isError = false,
    this.shape = referenceCheckboxDefaultShape,
    this.side,
    this.material,
    this.motion,
    this.boxSize = 22,
    this.swell = 1.18,
  }) : assert(tristate || value != null),
       assert(boxSize > 0 && boxSize <= 28),
       assert(swell >= 1 && swell <= 2);

  final bool? value;
  final ValueChanged<bool?>? onChanged;
  final bool tristate, autofocus, isError;
  final FocusNode? focusNode;
  final String? semanticLabel;
  final Color? activeColor, checkColor;
  final WidgetStateProperty<Color?>? fillColor;
  final OutlinedBorder shape;
  final BorderSide? side;
  final DropletMaterial? material;
  final DropletMotion? motion;

  /// Pinned reference sizes: 18, 22 (default), and 28 logical pixels.
  /// The control keeps a 48-pixel padded touch target at every size.
  final double boxSize;

  /// Multiplier of the 1.2x resting cap when pressed.
  final double swell;

  @override
  State<DropletCheckbox> createState() => _DropletCheckboxState();
}

// Retain the last cursor sample once per view. Motion-disabled controls can
// resume from a stationary cursor without running geometry work while muted.
class _ReflectionCursor extends ValueNotifier<Offset?> {
  _ReflectionCursor(this.view) : super(null) {
    GestureBinding.instance.pointerRouter.addGlobalRoute(_route);
  }

  static final _views = <ui.FlutterView, _ReflectionCursor>{};
  final ui.FlutterView view;
  int _owners = 0;
  int? _device;

  static _ReflectionCursor acquire(ui.FlutterView view) {
    final cursor = _views.putIfAbsent(view, () => _ReflectionCursor(view));
    cursor._owners++;
    return cursor;
  }

  void _route(PointerEvent event) {
    if (event.viewId != view.viewId) return;
    if (event is PointerHoverEvent || event is PointerMoveEvent) {
      _device = event.device;
      value = event.position;
    } else if (_device == event.device &&
        (event is PointerRemovedEvent ||
            event is PointerCancelEvent ||
            (event is PointerUpEvent &&
                event.kind == ui.PointerDeviceKind.touch))) {
      value = null;
    }
  }

  void release() {
    if (--_owners != 0) return;
    _views.remove(view);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_route);
    dispose();
  }
}

class _DropletCheckboxState extends State<DropletCheckbox>
    with SingleTickerProviderStateMixin {
  late final DropletSpringState _fill, _mixed;
  final _press = DropletSpringState(0);
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  DropletMotion _motion = DropletMotion.elastic;
  bool _reduced = false, _pressed = false, _focused = false, _hovered = false;
  int? _pointer;
  int _nativeEpoch = 0;
  double _mixedTarget = 0;
  Offset _lightDir = const Offset(1, 0);
  double _aimMix = 0;
  bool _pointerNearby = false;
  _ReflectionCursor? _cursor;
  bool _listening = false;
  double get _aimTarget => _hovered || _pointerNearby || _pressed ? 1 : 0;

  bool get _enabled => widget.onChanged != null;
  bool get _selected => widget.value != false;
  double get _fillTarget => _selected ? 1 : 0;
  double get _pressTarget => _enabled && _pressed ? 1 : 0;

  @override
  void initState() {
    super.initState();
    _mixedTarget = widget.value == null ? 1 : 0;
    _fill = DropletSpringState(_fillTarget);
    _mixed = DropletSpringState(_mixedTarget);
    _ticker = createTicker(_tick);
  }

  void _listen(bool enabled) {
    if (enabled == _listening) return;
    _listening = enabled;
    if (enabled) {
      _cursor!.addListener(_updateAim);
      if (_cursor!.value != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _listening) _updateAim();
        });
      }
    } else {
      _cursor!.removeListener(_updateAim);
      _pointerNearby = false;
      _aimMix = 0;
    }
  }

  void _updateAim() {
    final position = _cursor!.value;
    if (position == null) {
      if (_pointerNearby) {
        _pointerNearby = false;
        _wake();
      }
      return;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final local = box.globalToLocal(position);
    final center = box.size.center(Offset.zero);
    final delta = local - center;
    final dist = delta.distance;
    // Track cursor reflection cleanly when mouse moves within 240px of cap.
    final nearby = dist < 240.0;
    if (nearby && dist > 0.5) {
      _lightDir = Offset(delta.dx / dist, delta.dy / dist);
    }
    if (nearby != _pointerNearby || nearby) {
      _pointerNearby = nearby;
      _wake();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final view = View.of(context);
    if (view != _cursor?.view) {
      _listen(false);
      _cursor?.release();
      _cursor = _ReflectionCursor.acquire(view);
    }
    _motion = widget.motion ?? DropletTheme.of(context).motion;
    _reduced =
        dropletSystemReducedMotion(context) ||
        (MediaQuery.maybeHighContrastOf(context) ?? false) ||
        !TickerMode.valuesOf(context).enabled;
    _wake(notify: false);
  }

  @override
  void didUpdateWidget(DropletCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion = widget.motion ?? DropletTheme.of(context).motion;
    if (_selected) _mixedTarget = widget.value == null ? 1 : 0;
    if (!_enabled) {
      // Flutter's ToggleableStateMixin can receive a synchronous tap-cancel
      // while its descendant RawGestureDetector is rebuilding when disabled.
      // Retire the old native gesture subtree in the held-pointer case so
      // cancellation happens on an inactive element, not during its build.
      if (oldWidget.onChanged != null && _pointer != null) _nativeEpoch++;
      _pressed = false;
      _pointer = null;
    }
    if (oldWidget.value != widget.value ||
        oldWidget.motion != widget.motion ||
        (oldWidget.onChanged == null) != (widget.onChanged == null)) {
      _wake(notify: false);
    }
  }

  void _wake({bool notify = true}) {
    if (!notify) _listen(!_reduced && _motion.enabled);
    if (_reduced || !_motion.enabled) {
      _snapToTarget();
      if (notify) _frame.value++;
      return;
    }
    if (!notify &&
        _fill.x == _fillTarget &&
        _mixed.x == _mixedTarget &&
        _press.x == _pressTarget &&
        _aimMix == _aimTarget) {
      return;
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _snapToTarget() {
    _fill.snap(_fillTarget);
    _mixed.snap(_mixedTarget);
    _press.snap(_pressTarget);
    _ticker.stop();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    if (_reduced || !_motion.enabled) {
      _snapToTarget();
    } else {
      const fillSpec = DropletSpringSpec(omega: 18, zeta: 1);
      final a = _fill.step(
        _fillTarget,
        fillSpec,
        dt,
        absoluteVelocityThreshold: true,
      );
      final b = _press.step(
        _pressTarget,
        _motion.press,
        dt,
        absoluteVelocityThreshold: true,
      );
      final c = _mixed.step(
        _mixedTarget,
        fillSpec,
        dt,
        absoluteVelocityThreshold: true,
      );
      final aimGoal = _aimTarget;
      final prevAim = _aimMix;
      _aimMix = (_aimMix + (aimGoal - _aimMix) * math.min(1.0, dt * 6)).clamp(
        0.0,
        1.0,
      );
      final aimMoving =
          (_aimMix - aimGoal).abs() > 0.005 ||
          (_aimMix - prevAim).abs() > 0.001;
      if (!(a || b || c || aimMoving)) {
        _aimMix = aimGoal;
        _ticker.stop();
      }
    }
    _frame.value++;
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    _pressed = value;
    // State-dependent custom colors must change at pointer down/up even
    // before the first spring tick.
    setState(() {});
    _wake();
  }

  Set<WidgetState> _states(bool selected) => {
    if (selected) WidgetState.selected,
    if (!_enabled) WidgetState.disabled,
    if (widget.isError) WidgetState.error,
    if (_focused) WidgetState.focused,
    if (_hovered) WidgetState.hovered,
    if (_pressed) WidgetState.pressed,
  };

  BorderSide _side() {
    final side = widget.side;
    if (side is WidgetStateBorderSide) {
      return side.resolve(_states(_selected)) ?? BorderSide.none;
    }
    if (side != null && !_selected) return side;
    if (side == null && widget.shape.side != BorderSide.none) {
      return widget.shape.side;
    }
    return BorderSide.none;
  }

  @override
  Widget build(BuildContext context) {
    final dropletTheme = DropletTheme.of(context);
    final brightness = DropletTheme.brightnessOf(context);
    final surface = referenceSurface(brightness);
    final wellOverride = widget.fillColor?.resolve(_states(false));
    final accentOverride = widget.fillColor?.resolve(_states(true));
    final well =
        wellOverride ??
        (brightness == Brightness.dark
            ? const Color.from(alpha: .06, red: 1, green: 1, blue: 1)
            : const Color.from(alpha: .055, red: 0, green: 0, blue: 0));
    final accent =
        accentOverride ??
        (widget.isError
            ? (brightness == Brightness.dark
                  ? const Color(0xffffb4ab)
                  : const Color(0xffba1a1a))
            : widget.activeColor ?? referenceAccent);
    final materialOverride =
        widget.material ??
        (dropletTheme.material == DropletMaterial.clear
            ? null
            : dropletTheme.material);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final contrastSurface = brightness == Brightness.dark
        ? const Color(0xff000000)
        : const Color(0xffffffff);
    final contrastEdge = brightness == Brightness.dark
        ? const Color(0xffffffff)
        : const Color(0xff000000);
    final contrastWell =
        wellOverride ??
        (_enabled
            ? contrastSurface
            : brightness == Brightness.dark
            ? const Color(0xFF303030)
            : const Color(0xFFE0E0E0));
    final contrastAccent =
        !_enabled &&
            accentOverride == null &&
            widget.activeColor == null &&
            !widget.isError
        ? brightness == Brightness.dark
              ? const Color(0xFFBDBDBD)
              : const Color(0xFF444444)
        : accent;
    Color contrastMark() {
      if (widget.checkColor != null) return widget.checkColor!;
      if (contrastWell.colorSpace != ui.ColorSpace.sRGB ||
          contrastAccent.colorSpace != ui.ColorSpace.sRGB) {
        return const Color(0xffffffff);
      }
      final actual = Color.alphaBlend(
        contrastAccent,
        Color.alphaBlend(contrastWell, contrastSurface),
      );
      final l = actual.computeLuminance();
      return (l + .05) / .05 >= 1.05 / (l + .05)
          ? const Color(0xff000000)
          : const Color(0xffffffff);
    }

    final direction = Directionality.of(context);
    return SizedBox.square(
      dimension: 48,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _frame,
              builder: (context, _) {
                final press = highContrast ? 0.0 : _press.x.clamp(-.12, 1.15);
                final frame = CheckboxMarkFrame(
                  box: widget.boxSize,
                  shape: widget.shape,
                  direction: direction,
                  well: highContrast ? contrastWell : well,
                  accent: highContrast ? contrastAccent : accent,
                  mark: highContrast
                      ? contrastMark()
                      : widget.checkColor ?? const Color(0xffffffff),
                  surface: highContrast ? contrastSurface : surface,
                  fill: _fill.x.clamp(0.0, 1.0),
                  mixed: _mixed.x.clamp(0.0, 1.0),
                  side:
                      highContrast &&
                          !_selected &&
                          widget.side == null &&
                          widget.shape.side == BorderSide.none
                      ? BorderSide(color: contrastEdge, width: 2)
                      : _side(),
                );
                final capRadius = widget.boxSize * 1.2 * widget.swell * 0.9;
                final pc = press.clamp(0.0, 1.0);
                final pressLight =
                    !highContrast && (_aimMix > 0.005 || pc > 0.005)
                    ? DropletPressLight(
                        direction: _lightDir,
                        directionalMix: _aimMix,
                        white: DropletLightSpot(
                          center: _lightDir * (widget.boxSize * 0.25),
                          radius: capRadius,
                          amount:
                              pc * (brightness == Brightness.dark ? .16 : .30),
                        ),
                      )
                    : null;
                return ReferenceCheckboxCap(
                  frame: frame,
                  press: press,
                  swell: widget.swell,
                  material:
                      materialOverride ??
                      checkboxCapMaterial(
                        widget.boxSize,
                        widget.swell,
                        press,
                        pressLight: pressLight,
                      ),
                  enabled: _enabled,
                  focused: _focused,
                );
              },
            ),
          ),
          // Keep one toggleable interaction and semantics node.
          // The painter behind it owns the visible focus ring and feedback.
          Positioned.fill(
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onFocusChange: (value) {
                if (mounted) setState(() => _focused = value);
              },
              child: MouseRegion(
                onEnter: (event) {
                  setState(() => _hovered = true);
                  if (_listening) _wake();
                },
                onExit: (_) {
                  setState(() => _hovered = false);
                  _setPressed(false);
                  if (_listening) _wake();
                },
                child: Listener(
                  onPointerDown: _enabled
                      ? (event) {
                          if (_pointer != null ||
                              event.buttons != kPrimaryButton) {
                            return;
                          }
                          _pointer = event.pointer;
                          _setPressed(true);
                        }
                      : null,
                  onPointerUp: (event) {
                    if (_pointer != event.pointer) return;
                    _pointer = null;
                    _setPressed(false);
                  },
                  onPointerMove: (event) {
                    if (_pointer != event.pointer) return;
                    final box = context.findRenderObject() as RenderBox?;
                    if (box != null &&
                        !(Offset.zero & box.size).contains(
                          event.localPosition,
                        )) {
                      _setPressed(false);
                    }
                  },
                  onPointerCancel: (event) {
                    if (_pointer != event.pointer) return;
                    _pointer = null;
                    _setPressed(false);
                  },
                  child: _CheckboxInput(
                    key: ValueKey(_nativeEpoch),
                    control: widget,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _listen(false);
    _cursor?.release();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }
}

// Flutter owns the toggle cycle, gestures and keyboard actions. A transparent
// hit target avoids mounting a second animated checkbox painter beneath glass.
class _CheckboxInput extends StatefulWidget {
  const _CheckboxInput({super.key, required this.control});
  final DropletCheckbox control;
  @override
  State<_CheckboxInput> createState() => _CheckboxInputState();
}

class _CheckboxInputState extends State<_CheckboxInput>
    with TickerProviderStateMixin, ToggleableStateMixin {
  @override
  bool? get value => widget.control.value;
  @override
  bool get tristate => widget.control.tristate;
  @override
  ValueChanged<bool?>? get onChanged => widget.control.onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.control.semanticLabel,
    checked: value ?? false,
    mixed: tristate ? value == null : null,
    child: buildToggleableWithChild(
      focusNode: widget.control.focusNode,
      autofocus: widget.control.autofocus,
      mouseCursor: WidgetStatePropertyAll(
        isInteractive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      ),
      child: const Listener(
        behavior: HitTestBehavior.opaque,
        child: SizedBox.expand(),
      ),
    ),
  );
}
