import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../physics/droplet_accessible_motion.dart';
import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_reference_track.dart';
import 'droplet_slider_input.dart';

@immutable
class DropletRangeValues {
  const DropletRangeValues(this.start, this.end) : assert(start <= end);
  final double start, end;
  @override
  bool operator ==(Object other) =>
      other is DropletRangeValues && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
}

@immutable
class DropletRangeLabels {
  const DropletRangeLabels(this.start, this.end);
  final String start, end;
  @override
  bool operator ==(Object other) =>
      other is DropletRangeLabels && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(start, end);
}

enum DropletThumb { start, end }

/// Choose the active endpoint for a pointer at a logical track fraction.
/// Positions and delta increase from min to max, including in RTL.
typedef DropletThumbSelector = DropletThumb Function(
  DropletRangeValues values,
  double value,
  double delta,
);

/// Controlled two-thumb range slider. The optical interval, focus targets
/// and gesture mapping share the same logical track bounds.
class DropletRangeSlider extends StatefulWidget {
  DropletRangeSlider({
    super.key,
    required this.values,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.labels,
    this.onChangeStart,
    this.onChangeEnd,
    this.activeColor,
    this.inactiveColor,
    this.overlayColor,
    this.thumbSelector,
    this.semanticFormatterCallback,
    this.padding,
    this.material,
    this.motion,
    this.trackHeight = 12,
  }) : assert(min <= max),
       assert(values.start <= values.end),
       assert(values.start >= min && values.end <= max),
       assert(divisions == null || divisions > 0),
       assert(trackHeight > 0 && trackHeight <= 26);

  final DropletRangeValues values;
  final ValueChanged<DropletRangeValues>? onChanged, onChangeStart, onChangeEnd;
  final double min, max;
  final int? divisions;
  final DropletRangeLabels? labels;
  final Color? activeColor, inactiveColor;
  final WidgetStateProperty<Color?>? overlayColor;
  final String Function(double)? semanticFormatterCallback;
  final DropletThumbSelector? thumbSelector;
  final EdgeInsetsGeometry? padding;
  final DropletMaterial? material;

  /// Same visual motion/track-height options as DropletSlider.
  final DropletMotion? motion;
  final double trackHeight;

  @override
  State<DropletRangeSlider> createState() => _DropletRangeSliderState();
}

class _DropletRangeSliderState extends State<DropletRangeSlider>
    with SingleTickerProviderStateMixin {
  final _startFocus = FocusNode();
  final _endFocus = FocusNode();
  DropletRangeValues? _proposal;
  DropletThumb? _selected;
  bool _held = false;
  final _startPress = DropletSpringState(0);
  final _endPress = DropletSpringState(0);
  final _opticalFrame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  DropletMotion _motion = DropletMotion.elastic;
  bool _reduced = false, _focused = false;

  bool get _enabled => widget.onChanged != null && widget.max > widget.min;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configure();
  }

  @override
  void didUpdateWidget(DropletRangeSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure();
  }

  void _configure() {
    _motion = widget.motion ?? DropletTheme.of(context).motion;
    _reduced =
        dropletSystemReducedMotion(context) ||
        !_motion.enabled ||
        !TickerMode.valuesOf(context).enabled;
    if (!_enabled) {
      _held = false;
      _proposal = null;
    }
    _wake();
  }

  double _target(DropletThumb thumb) =>
      _enabled && _held && _selected == thumb ? 1 : 0;

  void _wake() {
    if (_reduced) {
      _ticker.stop();
      _startPress.snap(_target(DropletThumb.start));
      _endPress.snap(_target(DropletThumb.end));
    } else if (!_ticker.isActive &&
        (_startPress.x != _target(DropletThumb.start) ||
            _endPress.x != _target(DropletThumb.end))) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    final startMoving = _startPress.step(
      _target(DropletThumb.start),
      _motion.press,
      dt,
      absoluteVelocityThreshold: true,
    );
    final endMoving = _endPress.step(
      _target(DropletThumb.end),
      _motion.press,
      dt,
      absoluteVelocityThreshold: true,
    );
    if (!startMoving && !endMoving) _ticker.stop();
    _opticalFrame.value++;
  }

  void _begin(DropletThumb thumb) {
    if (!_enabled || _held) return;
    _selected = thumb;
    _proposal = widget.values;
    _held = true;
    (thumb == DropletThumb.start ? _startFocus : _endFocus).requestFocus();
    _wake();
    setState(() {});
    widget.onChangeStart?.call(widget.values);
  }

  void _propose(double value) {
    if (!_held || !_enabled) return;
    final current = widget.values;
    final next = _selected == DropletThumb.start
        ? DropletRangeValues(math.min(value, current.end), current.end)
        : DropletRangeValues(current.start, math.max(value, current.start));
    if (next != _proposal) {
      _proposal = next;
      widget.onChanged?.call(next);
    }
  }

  void _end() {
    if (!_held) return;
    final result = _proposal!;
    _held = false;
    _proposal = null;
    _wake();
    setState(() {});
    widget.onChangeEnd?.call(result);
  }

  ReferenceRangeLens _lens(
    Offset center,
    double rawPress,
    double unit,
    DropletMaterial? material,
    double availableWidth,
  ) {
    final press = rawPress.clamp(-.12, 1.15);
    final pc = press.clamp(0.0, 1.0);
    final width = math.min((132 + (245 - 132) * press) * unit, availableWidth);
    final height = (68 + (120 - 68) * press) * unit;
    final rect = Rect.fromCenter(center: center, width: width, height: height);
    return ReferenceRangeLens(
      rect: rect,
      radius: math.max(0.0, rect.shortestSide / 2 - unit),
      press: press,
      material: referenceLens(
        press: press,
        unit: unit,
        height: height,
        restHeight: 68,
        pressedRefraction: 37,
        restRefraction: 6,
        bevel: 62,
        override: material,
      ),
      bevel: (68 * .42 + (62 - 68 * .42) * pc) * unit,
      shadowSoftness: 34 * unit * (.6 + .4 * pc),
      shadowOffset: 22 * unit * (.5 + .5 * pc),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final brightness = DropletTheme.brightnessOf(context);
    final active = widget.activeColor ?? referenceAccent;
    final inactive = widget.inactiveColor ?? referenceTrack(brightness);
    final material =
        widget.material ??
        (theme.material == DropletMaterial.clear ? null : theme.material);
    final unit = widget.trackHeight / 32;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : constraints.constrainWidth(320);
        if (!width.isFinite || width <= 0) return const SizedBox.shrink();

        final rtl = Directionality.of(context) == TextDirection.rtl;
        final padding = (widget.padding ?? EdgeInsets.zero).resolve(
          Directionality.of(context),
        );
        final height = constraints.constrainHeight(
          math.max(48.0, 68 * unit + 8) + padding.vertical,
        );
        final size = Size(width, height);
        final left = padding.left.clamp(0.0, width);
        final right = (width - padding.right).clamp(left, width);
        final cy = (height + padding.top - padding.bottom) / 2;
        final rect = Rect.fromLTRB(
          left,
          cy - widget.trackHeight / 2,
          right,
          cy + widget.trackHeight / 2,
        );
        final inset = math.min(rect.width / 2, 66 * unit);
        final travel = math.max(0.0, rect.width - 2 * inset);
        Offset point(double value) {
          final t = widget.max == widget.min
              ? 0.0
              : (value - widget.min) / (widget.max - widget.min);
          return Offset(left + inset + (rtl ? 1 - t : t) * travel, cy);
        }

        final geometry = (
          rect: rect,
          start: point(widget.values.start),
          end: point(widget.values.end),
        );
        double valueAt(double x) => sliderValueAt(
          x - left - inset,
          travel,
          rtl,
          widget.min,
          widget.max,
          widget.divisions,
        );
        void begin(double x, double dx) {
          final value = valueAt(x);
          final logical = rtl ? -dx : dx;
          // At coincidence a stationary down cannot select a side. Let the
          // first directional motion break the tie, even after a long hold.
          if (widget.thumbSelector == null &&
              widget.values.start == widget.values.end &&
              value == widget.values.start &&
              logical == 0) {
            return;
          }
          final midpoint = (widget.values.start + widget.values.end) / 2;
          final selected =
              widget.thumbSelector?.call(widget.values, value, logical) ??
              (value < midpoint || (value == midpoint && logical < 0)
                  ? DropletThumb.start
                  : DropletThumb.end);
          _begin(selected);
          _propose(value);
        }

        Widget thumb(DropletThumb which, Offset center) {
          final start = which == DropletThumb.start;
          final value = start ? widget.values.start : widget.values.end;
          final label = start ? widget.labels?.start : widget.labels?.end;
          final active = _held && _selected == which;
          final overlay = widget.overlayColor?.resolve({
            if (active) WidgetState.pressed,
            if (!_enabled) WidgetState.disabled,
            if ((start ? _startFocus : _endFocus).hasFocus) WidgetState.focused,
          });
          return Positioned(
            left: center.dx - 24,
            top: center.dy - 24,
            width: 48,
            height: 48,
            child: DropletThumbInput(
              focusNode: start ? _startFocus : _endFocus,
              value: value,
              min: widget.min,
              max: widget.max,
              divisions: widget.divisions,
              label: label,
              showLabel: active,
              format: widget.semanticFormatterCallback,
              onStep: _enabled
                  ? (next) {
                      _begin(which);
                      _propose(next);
                      _end();
                    }
                  : null,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: overlay,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          );
        }

        return SizedBox(
          width: width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _opticalFrame,
                    builder: (context, _) {
                      final visualWidth = math.max(1.0, geometry.rect.width);
                      return ReferenceRangeGlass(
                        size: size,
                        track: ReferenceRangeTrack(
                          rect: geometry.rect,
                          start: geometry.start,
                          end: geometry.end,
                          active: active,
                          inactive: inactive,
                        ),
                        start: _lens(
                          geometry.start,
                          _startPress.x,
                          unit,
                          material,
                          visualWidth,
                        ),
                        end: _lens(
                          geometry.end,
                          _endPress.x,
                          unit,
                          material,
                          visualWidth,
                        ),
                        startOnTop: _selected == DropletThumb.start,
                        animating: _ticker.isActive,
                        surface: referenceSurface(brightness),
                        enabled: _enabled,
                        focused: _focused,
                        customMaterial: material != null,
                      );
                    },
                  ),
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
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTapDown: _enabled
                        ? (event) => begin(event.localPosition.dx, 0)
                        : null,
                    onTapUp: _enabled ? (_) => _end() : null,
                    onHorizontalDragStart: _enabled
                        ? (event) {
                            if (!_held) begin(event.localPosition.dx, 0);
                            _propose(valueAt(event.localPosition.dx));
                          }
                        : null,
                    onHorizontalDragUpdate: _enabled
                        ? (event) {
                            if (!_held) {
                              begin(event.localPosition.dx, event.delta.dx);
                            }
                            _propose(valueAt(event.localPosition.dx));
                          }
                        : null,
                    onHorizontalDragEnd: _enabled ? (_) => _end() : null,
                    onHorizontalDragCancel: _enabled ? _end : null,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        thumb(DropletThumb.start, geometry.start),
                        thumb(DropletThumb.end, geometry.end),
                      ],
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
    _startFocus.dispose();
    _endFocus.dispose();
    _ticker.dispose();
    _opticalFrame.dispose();
    super.dispose();
  }
}
