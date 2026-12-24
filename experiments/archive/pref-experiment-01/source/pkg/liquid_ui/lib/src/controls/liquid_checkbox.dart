import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart'
    show GestureBinding, PointerHoverEvent, kPrimaryButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show CheckboxTheme, Theme;

import '../foundation/liquid_material.dart';
import '../physics/liquid_accessible_motion.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_checkbox_cap.dart';
import 'liquid_reference_track.dart' show referenceAccent, referenceSurface;

/// Controlled reference glass cap over a recessed, animated checkmark.
/// Flutter's gesture, focus and action primitives handle input; the optical
/// cap is the only animated visual, including checked/mixed state.
class LiquidCheckbox extends StatefulWidget {
  const LiquidCheckbox({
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
  final LiquidMaterial? material;
  final LiquidMotion? motion;

  /// Pinned reference sizes: 18, 22 (default), and 28 logical pixels.
  /// The control keeps a 48-pixel padded touch target at every size.
  final double boxSize;

  /// Multiplier of the 1.2x resting cap when pressed.
  final double swell;

  @override
  State<LiquidCheckbox> createState() => _LiquidCheckboxState();
}

class _LiquidCheckboxState extends State<LiquidCheckbox>
    with SingleTickerProviderStateMixin {
  late final LiquidSpringState _fill, _mixed;
  final _press = LiquidSpringState(0);
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  LiquidMotion _motion = LiquidMotion.elastic;
  bool _reduced = false, _pressed = false, _focused = false, _hovered = false;
  int? _pointer;
  double _mixedTarget = 0;
  Offset _lightDir = const Offset(1, 0);
  double _aimMix = 0;
  bool _pointerNearby = false;
  bool _globalListening = false;

  bool get _enabled => widget.onChanged != null;
  bool get _selected => widget.value != false;
  double get _fillTarget => _selected ? 1 : 0;
  double get _pressTarget => _enabled && _pressed ? 1 : 0;

  @override
  void initState() {
    super.initState();
    _mixedTarget = widget.value == null ? 1 : 0;
    _fill = LiquidSpringState(_fillTarget);
    _mixed = LiquidSpringState(_mixedTarget);
    _ticker = createTicker(_tick);
  }

  late int _viewId;

  void _listenForReflections(bool listen) {
    if (_globalListening == listen) return;
    _globalListening = listen;
    final router = GestureBinding.instance.pointerRouter;
    if (listen) {
      router.addGlobalRoute(_onGlobalPointer);
    } else {
      router.removeGlobalRoute(_onGlobalPointer);
    }
  }

  void _onGlobalPointer(PointerEvent event) {
    if (event is! PointerHoverEvent && event is! PointerMoveEvent) return;
    if (event.viewId != _viewId) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final local = box.globalToLocal(event.position);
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
    _viewId = View.of(context).viewId;
    _motion = widget.motion ?? LiquidTheme.of(context).motion;
    _reduced =
        liquidSystemReducedMotion(context) ||
        (MediaQuery.maybeHighContrastOf(context) ?? false);
    _wake(notify: false);
  }

  @override
  void didUpdateWidget(LiquidCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion = widget.motion ?? LiquidTheme.of(context).motion;
    if (_selected) _mixedTarget = widget.value == null ? 1 : 0;
    if (!_enabled) {
      _pressed = false;
      _pointer = null;
    }
    if (oldWidget.value != widget.value ||
        oldWidget.motion != widget.motion ||
        (oldWidget.onChanged == null) != (widget.onChanged == null)) {
      _wake(notify: false);
    }
  }

  double get _aimTarget => _hovered || _pointerNearby || _pressed ? 1 : 0;

  void _wake({bool notify = true}) {
    if (!notify) _listenForReflections(!_reduced && _motion.enabled);
    if (_reduced || !_motion.enabled) {
      _snapToTarget();
      if (notify) _frame.value++;
      return;
    }
    // Pointer updates can change the light direction even at full intensity.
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
      const fillSpec = LiquidSpringSpec(omega: 18, zeta: 1);
      final fillMoving = _fill.step(
        _fillTarget,
        fillSpec,
        dt,
        absoluteVelocityThreshold: true,
      );
      final pressMoving = _press.step(
        _pressTarget,
        _motion.press,
        dt,
        absoluteVelocityThreshold: true,
      );
      final mixedMoving = _mixed.step(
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
      if (!(fillMoving || pressMoving || mixedMoving || aimMoving)) {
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

  void _activate(BuildContext inputContext) {
    if (!_enabled) return;
    final next = switch (widget.value) {
      false => true,
      true => widget.tristate ? null : false,
      null => false,
    };
    widget.onChanged!(next);
    if (mounted) {
      inputContext.findRenderObject()?.sendSemanticsEvent(
        const TapSemanticEvent(),
      );
    }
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
    final theme = Theme.of(context);
    final liquidTheme = LiquidTheme.of(context);
    final brightness = theme.brightness;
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
            ? theme.colorScheme.error
            : widget.activeColor ?? referenceAccent);
    final materialOverride =
        widget.material ??
        (liquidTheme.material == LiquidMaterial.clear
            ? null
            : liquidTheme.material);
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
                    ? LiquidPressLight(
                        direction: _lightDir,
                        directionalMix: _aimMix,
                        white: LiquidLightSpot(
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
          // A single framework gesture/action/semantics target; no invisible
          // Material painter or separate animation controllers.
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
                  _pointerNearby = true;
                  _wake();
                },
                onHover: (event) {
                  final center = const Offset(24, 24);
                  final delta = event.localPosition - center;
                  final dist = delta.distance;
                  if (dist > 0.5) {
                    _lightDir = Offset(delta.dx / dist, delta.dy / dist);
                    _pointerNearby = true;
                    _wake();
                  }
                },
                onExit: (_) {
                  setState(() => _hovered = false);
                  _setPressed(false);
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
                  child: Semantics(
                    label: widget.semanticLabel,
                    checked: widget.value ?? false,
                    mixed: widget.tristate ? widget.value == null : null,
                    enabled: _enabled,
                    child: Builder(
                      builder: (inputContext) {
                        final cursorStates = _states(_selected)
                          ..remove(WidgetState.error)
                          ..remove(WidgetState.pressed);
                        return FocusableActionDetector(
                          enabled: _enabled,
                          focusNode: widget.focusNode,
                          autofocus: widget.autofocus,
                          mouseCursor:
                              CheckboxTheme.of(context).mouseCursor
                                  ?.resolve(cursorStates) ??
                              WidgetStateMouseCursor.adaptiveClickable.resolve(
                                cursorStates,
                              ),
                          actions: {
                            ActivateIntent: CallbackAction<ActivateIntent>(
                              onInvoke: (_) {
                                _activate(inputContext);
                                return null;
                              },
                            ),
                          },
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            excludeFromSemantics: !_enabled,
                            onTap: _enabled
                                ? () => _activate(inputContext)
                                : null,
                            child: const SizedBox.expand(),
                          ),
                        );
                      },
                    ),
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
    _listenForReflections(false);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }
}
