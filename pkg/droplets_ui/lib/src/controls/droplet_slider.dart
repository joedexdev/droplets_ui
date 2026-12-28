import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_reference_track.dart';
import 'droplet_slider_input.dart';

/// Controlled single-value slider with the reference expanding optical thumb.
/// Pointer, focus and semantic input stay fixed as the optical lens moves.
class DropletSlider extends StatefulWidget {
  const DropletSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.label,
    this.onChangeStart,
    this.onChangeEnd,
    this.activeColor,
    this.inactiveColor,
    this.thumbColor,
    this.semanticFormatterCallback,
    this.focusNode,
    this.autofocus = false,
    this.material,
    this.motion,
    this.trackHeight = 12,
  }) : assert(min <= max),
       assert(value >= min && value <= max),
       assert(divisions == null || divisions > 0),
       assert(trackHeight > 0 && trackHeight <= 26);

  final double value, min, max;
  final ValueChanged<double>? onChanged, onChangeStart, onChangeEnd;
  final int? divisions;
  final String? label;
  final Color? activeColor, inactiveColor, thumbColor;
  final String Function(double)? semanticFormatterCallback;
  final FocusNode? focusNode;
  final bool autofocus;
  final DropletMaterial? material;
  final DropletMotion? motion;

  /// Reference sizes are 8, 12 (default), 18 and 26 logical pixels.
  /// The resting and pressed thumb scale proportionally.
  final double trackHeight;

  @override
  State<DropletSlider> createState() => _DropletSliderState();
}

class _DropletSliderState extends State<DropletSlider>
    with SingleTickerProviderStateMixin {
  final _localFocus = FocusNode();
  FocusNode get _focus => widget.focusNode ?? _localFocus;
  double? _request;

  void _start() {
    if (_request != null || !_enabled) return;
    _focus.requestFocus();
    _request = widget.value;
    widget.onChangeStart?.call(widget.value);
    if (widget.label != null) setState(() {});
  }

  void _requestValue(double value) {
    if (_request == null || !_enabled || value == _request) return;
    _request = value;
    widget.onChanged?.call(value);
  }

  void _end() {
    final value = _request;
    if (value == null) return;
    _request = null;
    widget.onChangeEnd?.call(value);
    if (widget.label != null) setState(() {});
  }

  void _step(double value) {
    _start();
    _requestValue(value);
    _end();
  }

  double _valueForFraction(double fraction) {
    final f = fraction.clamp(0.0, 1.0);
    final steps = widget.divisions;
    final snapped = steps == null
        ? f
        : ((f * steps).round() / steps).clamp(0.0, 1.0);
    return widget.min + (widget.max - widget.min) * snapped;
  }

  /// RangeSlider.tsx:167–196. The press opens immediately; a press far from
  /// the optical thumb jumps to the pointer, while a press inside the thumb
  /// drags relative to the value it found.
  void _pointerDown(PointerDownEvent event) {
    if (!_enabled ||
        _pointer != null ||
        (event.buttons & kPrimaryButton) == 0 ||
        _width <= 0 ||
        !_width.isFinite) {
      return;
    }
    _pointer = event.pointer;
    _before = widget.value;
    _downX = event.localPosition.dx;
    _moved = false;
    _start();
    _setPressed(true);
    final unit = widget.trackHeight / 32;
    final press = _press.x.clamp(-.12, 1.15);
    final pc = press.clamp(0.0, 1.0);
    final lensWidth = (132 + (245 - 132) * press) * unit;
    final inset = math.min(_width / 2, lensWidth / 2 * (1 - .44 * pc));
    final logical = (_position.x.clamp(0.0, 1.0) * _width - 22 * unit * pc)
        .clamp(inset, _width - inset);
    final center = _rtl ? _width - logical : logical;
    final x = event.localPosition.dx;
    final rawFraction = ((_rtl ? _width - x : x) / _width).clamp(0.0, 1.0);
    if ((x - center).abs() > lensWidth / 2 + 8 * unit) {
      _startFraction = rawFraction;
      _requestValue(_valueForFraction(rawFraction));
    } else {
      _startFraction = _fraction;
    }
  }

  void _dragTo(double localX) {
    if (_pointer == null || !_enabled || _downX == null) return;
    final dx = localX - _downX!;
    if (!_moved && dx.abs() > 3) _moved = true;
    final fraction = ((_startFraction ?? _fraction) + dx / _width).clamp(
      0.0,
      1.0,
    );
    _requestValue(_valueForFraction(fraction));
  }

  // Pointer capture in RangeSlider.tsx tracks every move immediately, before
  // any platform drag threshold; the horizontal recognizer below only keeps
  // ancestor scrollables from claiming the gesture.
  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _dragTo(event.localPosition.dx);
  }

  void _finishPointer({required bool cancelled}) {
    if (_pointer == null) return;
    final before = _before;
    final moved = _moved;
    _pointer = null;
    _downX = null;
    _startFraction = null;
    _before = null;
    _moved = false;
    _setPressed(false);
    if (cancelled && !moved && before != null) {
      final changed = widget.value != before;
      _request = before;
      if (changed) widget.onChanged?.call(before);
    }
    _end();
  }

  late final DropletSpringState _position;
  final _press = DropletSpringState(0);
  final _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  DropletMotion _motion = DropletMotion.elastic;
  bool _reduced = false, _pressed = false, _focused = false;
  double _stretch = 0, _width = 0;
  int? _pointer;
  double? _downX, _startFraction, _before;
  bool _moved = false;
  bool get _enabled => widget.onChanged != null && widget.max > widget.min;
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;
  double get _fraction => widget.max > widget.min
      ? ((widget.value - widget.min) / (widget.max - widget.min)).clamp(
          0.0,
          1.0,
        )
      : 0;

  @override
  void initState() {
    super.initState();
    _position = DropletSpringState(_fraction);
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = widget.motion ?? DropletTheme.of(context).motion;
    _reduced = dropletSystemReducedMotion(context);
    _wake(notify: false);
  }

  @override
  void didUpdateWidget(DropletSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion = widget.motion ?? DropletTheme.of(context).motion;
    if (!_enabled) {
      _pressed = false;
      _pointer = null;
      _request = null;
      _downX = null;
      _startFraction = null;
      _before = null;
      _moved = false;
    }
    if (oldWidget.value != widget.value ||
        oldWidget.min != widget.min ||
        oldWidget.max != widget.max ||
        oldWidget.motion != widget.motion ||
        (oldWidget.onChanged == null) != (widget.onChanged == null) ||
        oldWidget.trackHeight != widget.trackHeight) {
      _wake(notify: false);
    }
  }

  void _wake({bool notify = true}) {
    if (_reduced || !_motion.enabled) {
      _snapToTarget();
      if (notify) _frame.value++;
      return;
    }
    // A fresh callback closure or an inherited widget rebuild does not
    // change either spring target. Leave resting siblings asleep.
    if (_ticker.isActive) return;
    if (_position.x == _fraction &&
        _press.x == (_enabled && _pressed ? 1 : 0) &&
        _stretch == 0) {
      return;
    }
    _last = Duration.zero;
    _ticker.start();
  }

  void _snapToTarget() {
    _position.snap(_fraction);
    _press.snap(_enabled && _pressed ? 1 : 0);
    _stretch = 0;
    _ticker.stop();
  }

  void _setPressed(bool pressed) {
    if (_pressed == pressed) return;
    _pressed = pressed;
    _wake();
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    final target = _enabled && _pressed ? 1.0 : 0.0;
    if (_reduced || !_motion.enabled) {
      _snapToTarget();
    } else {
      // RangeSlider.tsx: motionSmoothing=30, critical damping; velocity
      // measured in design units, stretch limited to .04, smoothing 18/s.
      final moving = _position.step(
        _fraction,
        const DropletSpringSpec(omega: 30, zeta: 1),
        dt,
        absoluteVelocityThreshold: true,
      );
      final unit = widget.trackHeight / 32;
      final speed = _position.velocity * _width / unit;
      final stretch = (speed * 3e-5 * 3).clamp(-.04, .04);
      _stretch += (stretch - _stretch) * math.min(1.0, dt * 18);
      final pressing = _press.step(
        target,
        _motion.press,
        dt,
        absoluteVelocityThreshold: true,
      );
      if (!moving && !pressing && _stretch.abs() <= .0001) {
        _stretch = 0;
        _ticker.stop();
      }
    }
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final brightness = DropletTheme.brightnessOf(context);
    final rtl = _rtl;
    final active = widget.activeColor ?? referenceAccent;
    final inactive = widget.inactiveColor ?? referenceTrack(brightness);
    final material =
        widget.material ??
        (theme.material == DropletMaterial.clear ? null : theme.material);
    final unit = widget.trackHeight / 32;
    final height = math.max(48.0, 68 * unit + 8);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : constraints.constrainWidth(320);
        if (!width.isFinite || width <= 0) return const SizedBox.shrink();
        _width = width;
        return SizedBox(
          width: width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _frame,
                  builder: (context, _) {
                    final press = _press.x.clamp(-.12, 1.15);
                    final pc = press.clamp(0.0, 1.0);
                    final p = _position.x.clamp(0.0, 1.0);
                    final w = (132 + (245 - 132) * press) * unit;
                    final h = (68 + (120 - 68) * press) * unit;
                    final inset = math.min(width / 2, w / 2 * (1 - .44 * pc));
                    final logical = (p * width - 22 * unit * pc).clamp(
                      inset,
                      width - inset,
                    );
                    final center = Offset(
                      rtl ? width - logical : logical,
                      height / 2,
                    );
                    final lens = Rect.fromCenter(
                      center: center,
                      width: w * (1 + _stretch.abs()),
                      height: h * (1 - _stretch.abs() * .45),
                    );
                    return ReferenceControlGlass(
                      size: Size(width, height),
                      track: ControlTrack(
                        rect: Rect.fromLTWH(
                          0,
                          (height - widget.trackHeight) / 2,
                          width,
                          widget.trackHeight,
                        ),
                        inactive: inactive,
                        active: active,
                        progress: p,
                        rtl: rtl,
                      ),
                      lens: lens,
                      // Upstream keeps the corner radius on the unstretched
                      // lens height; velocity stretch changes only the rect.
                      radius: math.max(0.0, h / 2 - unit),
                      press: press,
                      material: referenceLens(
                        press: press,
                        unit: unit,
                        height: h,
                        restHeight: 68,
                        pressedRefraction: 37,
                        restRefraction: 6,
                        bevel: 62,
                        override: material,
                      ),
                      surface: referenceSurface(brightness),
                      bevel: (68 * .42 + (62 - 68 * .42) * pc) * unit,
                      shadowSoftness: 34 * unit * (.6 + .4 * pc),
                      shadowOffset: 22 * unit * (.5 + .5 * pc),
                      enabled: _enabled,
                      focused: _focused,
                      customMaterial: material != null,
                      restColor: widget.thumbColor ?? const Color(0xffffffff),
                      sourceShift: Offset(
                        (rtl ? 1 : -1) * _stretch * 60 * unit,
                        0,
                      ),
                    );
                  },
                ),
              ),
              Positioned.fill(
                child: FocusableActionDetector(
                  includeFocusSemantics: false,
                  skipTraversal: true,
                  enabled: _enabled,
                  onShowFocusHighlight: (value) {
                    if (mounted && _focused != value) {
                      setState(() => _focused = value);
                    }
                  },
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _enabled ? _pointerDown : null,
                    onPointerMove: _pointerMove,
                    onPointerUp: (event) {
                      if (_pointer != event.pointer) return;
                      _finishPointer(cancelled: false);
                    },
                    onPointerCancel: (event) {
                      if (_pointer != event.pointer) return;
                      _finishPointer(cancelled: true);
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      dragStartBehavior: DragStartBehavior.down,
                      onHorizontalDragStart: _enabled
                          ? (details) => _dragTo(details.localPosition.dx)
                          : null,
                      onHorizontalDragUpdate: _enabled
                          ? (details) => _dragTo(details.localPosition.dx)
                          : null,
                      onHorizontalDragCancel: _enabled
                          ? () => _finishPointer(cancelled: true)
                          : null,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(
                            child: DropletThumbInput(
                              value: widget.value,
                              min: widget.min,
                              max: widget.max,
                              divisions: widget.divisions,
                              focusNode: _focus,
                              autofocus: widget.autofocus,
                              format: widget.semanticFormatterCallback,
                              onStep: _enabled ? _step : null,
                            ),
                          ),
                          if (widget.label != null && _request != null)
                            Positioned(
                              left:
                                  ((rtl ? 1 - _fraction : _fraction) * width -
                                          25)
                                      .clamp(0.0, math.max(0.0, width - 50)),
                              width: 50,
                              top: -18,
                              child: IgnorePointer(
                                child: ExcludeSemantics(
                                  child: Center(
                                    child: DecoratedBox(
                                      decoration: ShapeDecoration(
                                        shape: const StadiumBorder(),
                                        color: DropletPalette.of(context)
                                            .onSurface,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 3,
                                        ),
                                        child: Text(
                                          widget.label!,
                                          style: TextStyle(
                                            color: DropletPalette.of(context)
                                                .surface,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _localFocus.dispose();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }
}
