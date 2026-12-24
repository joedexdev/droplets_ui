import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../physics/liquid_accessible_motion.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_reference_track.dart';

/// Controlled native two-thumb range slider with one optical interval source.
/// The pinned upstream RangeSlider is single-value; this dual-thumb extension
/// reuses its frosted/clear capsule geometry without replacing Flutter's
/// arbitration, keyboard, semantics, divisions or value indicators.
class LiquidRangeSlider extends StatefulWidget {
  LiquidRangeSlider({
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

  final RangeValues values;
  final ValueChanged<RangeValues>? onChanged, onChangeStart, onChangeEnd;
  final double min, max;
  final int? divisions;
  final RangeLabels? labels;
  final Color? activeColor, inactiveColor;
  final WidgetStateProperty<Color?>? overlayColor;
  final SemanticFormatterCallback? semanticFormatterCallback;
  final EdgeInsetsGeometry? padding;
  final LiquidMaterial? material;

  /// Same visual motion/track-height options as LiquidSlider.
  final LiquidMotion? motion;
  final double trackHeight;

  @override
  State<LiquidRangeSlider> createState() => _LiquidRangeSliderState();
}

typedef _RangeGeometry = ({Rect rect, Offset start, Offset end});

class _LiquidRangeSliderState extends State<LiquidRangeSlider>
    with SingleTickerProviderStateMixin {
  final _stage = GlobalKey();
  final _startPress = LiquidSpringState(0);
  final _endPress = LiquidSpringState(0);
  final _opticalFrame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  LiquidMotion _motion = LiquidMotion.elastic;
  bool _reduced = false, _focused = false, _scheduled = false;
  _RangeGeometry? _geometry, _pendingGeometry;
  Thumb? _selected, _pendingSelected;
  bool _held = false, _pendingHeld = false;
  bool _interactionActive = false;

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
  void didUpdateWidget(LiquidRangeSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure();
  }

  void _configure() {
    _motion = widget.motion ?? LiquidTheme.of(context).motion;
    _reduced =
        liquidSystemReducedMotion(context) ||
        !_motion.enabled ||
        !TickerMode.valuesOf(context).enabled;
    if (!_enabled) {
      _held = false;
      _interactionActive = false;
    }
    _wake();
  }

  double _target(Thumb thumb) =>
      _enabled && _held && _selected == thumb ? 1 : 0;

  void _wake() {
    if (_reduced) {
      _ticker.stop();
      _startPress.snap(_target(Thumb.start));
      _endPress.snap(_target(Thumb.end));
    } else if (!_ticker.isActive &&
        (_startPress.x != _target(Thumb.start) ||
            _endPress.x != _target(Thumb.end))) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1000000;
    _last = elapsed;
    final startMoving = _startPress.step(
      _target(Thumb.start),
      _motion.press,
      dt,
      absoluteVelocityThreshold: true,
    );
    final endMoving = _endPress.step(
      _target(Thumb.end),
      _motion.press,
      dt,
      absoluteVelocityThreshold: true,
    );
    if (!startMoving && !endMoving) _ticker.stop();
    _opticalFrame.value++;
  }

  // Measure the actual native render-box geometry during its track paint,
  // then publish once after the frame. No guessed thumb selection or second
  // gesture recognizer. Discrete native position animation remains authoritative.
  void _observeTrack(RenderBox box, Rect preferred, Offset start, Offset end) {
    final stage = _stage.currentContext?.findRenderObject();
    if (stage is! RenderBox ||
        !stage.attached ||
        !stage.hasSize ||
        !box.hasSize) {
      return;
    }
    final origin = box.localToGlobal(Offset.zero, ancestor: stage);
    final restHalf = 132 * widget.trackHeight / 32 / 2;
    final left = math.max(0.0, preferred.left - restHalf);
    final right = math.min(box.size.width, preferred.right + restHalf);
    final rect = Rect.fromLTRB(
      origin.dx + left,
      origin.dy + preferred.center.dy - widget.trackHeight / 2,
      origin.dx + right,
      origin.dy + preferred.center.dy + widget.trackHeight / 2,
    );
    if (!rect.isFinite || rect.isEmpty || !start.isFinite || !end.isFinite) {
      _pendingGeometry = null;
      _schedule();
      return;
    }
    _pendingGeometry = (rect: rect, start: start + origin, end: end + origin);
    // Each native track paint begins one complete thumb-paint cycle.
    _pendingSelected = null;
    _pendingHeld = false;
    _schedule();
  }

  void _observeThumb(Thumb thumb, bool onTop, bool pressed) {
    // Native paints the selected thumb last, but isOnTop only indicates
    // overlap (not selection). Keep the actual pressed thumb authoritative.
    if (pressed || !_pendingHeld) {
      _pendingSelected = thumb;
      _pendingHeld = pressed;
    }
    _schedule();
  }

  void _beginInteraction(RangeValues values) {
    // Material's paint flag retains the last selection after release.
    // The native interaction callbacks provide the actual held lifetime.
    _interactionActive = true;
    _schedule();
    widget.onChangeStart?.call(values);
  }

  void _endInteraction(RangeValues values) {
    _interactionActive = false;
    _schedule();
    widget.onChangeEnd?.call(values);
  }

  void _schedule() {
    if (_scheduled || !mounted) return;
    _scheduled = true;
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final geometry = _pendingGeometry;
      final selected = _pendingSelected;
      final held = _interactionActive && _pendingHeld && _enabled;
      if (geometry == _geometry && selected == _selected && held == _held) {
        return;
      }
      final availabilityChanged = (_geometry == null) != (geometry == null);
      _geometry = geometry;
      _selected = selected;
      _held = held;
      _wake();
      // Only the first/invalid measurement changes native fallback paint.
      // Subsequent geometry and selection belong to the optical subtree.
      if (availabilityChanged) {
        setState(() {});
      } else {
        _opticalFrame.value++;
      }
    });
  }

  ReferenceRangeLens _lens(
    Offset center,
    double rawPress,
    double unit,
    LiquidMaterial? material,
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
    final theme = LiquidTheme.of(context);
    final brightness = Theme.of(context).brightness;
    final active = widget.activeColor ?? referenceAccent;
    final inactive = widget.inactiveColor ?? referenceTrack(brightness);
    final material =
        widget.material ??
        (theme.material == LiquidMaterial.clear ? null : theme.material);
    final unit = widget.trackHeight / 32;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : constraints.constrainWidth(320);
        if (!width.isFinite || width <= 0) return const SizedBox.shrink();
        final nativeTheme = SliderTheme.of(context).copyWith(
          trackHeight: widget.trackHeight,
          rangeTrackShape: _MeasuredRangeTrack(
            _observeTrack,
            _geometry == null,
          ),
          rangeThumbShape: _MeasuredRangeThumb(
            Size(math.min(132 * unit, width / 2), 68 * unit),
            _observeThumb,
            _geometry == null,
          ),
          // Preserve the framework's own overlay and indicator geometry,
          // plus an explicitly supplied overlayColor. Only default paint hides.
          overlayColor: Colors.transparent,
          rangeTickMarkShape: const RoundRangeSliderTickMarkShape(
            tickMarkRadius: 0,
          ),
          activeTickMarkColor: Colors.transparent,
          inactiveTickMarkColor: Colors.transparent,
          disabledActiveTickMarkColor: Colors.transparent,
          disabledInactiveTickMarkColor: Colors.transparent,
        );
        return SizedBox(
          width: width,
          child: Stack(
            key: _stage,
            clipBehavior: Clip.none,
            children: [
              if (_geometry != null)
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final size = box.biggest;
                      return AnimatedBuilder(
                        animation: _opticalFrame,
                        builder: (context, _) {
                          final geometry = _geometry;
                          if (geometry == null) return const SizedBox.shrink();
                          final visualWidth = math.max(
                            1.0,
                            geometry.rect.width,
                          );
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
                            startOnTop: _selected == Thumb.start,
                            surface: referenceSurface(brightness),
                            enabled: _enabled,
                            focused: _focused,
                            customMaterial: material != null,
                          );
                        },
                      );
                    },
                  ),
                ),
              FocusableActionDetector(
                includeFocusSemantics: false,
                skipTraversal: true,
                enabled: _enabled,
                onShowFocusHighlight: (value) {
                  if (mounted && _focused != value) {
                    setState(() => _focused = value);
                  }
                },
                child: SliderTheme(
                  data: nativeTheme,
                  child: RangeSlider(
                    values: widget.values,
                    onChanged: widget.onChanged,
                    min: widget.min,
                    max: widget.max,
                    divisions: widget.divisions,
                    labels: widget.labels,
                    onChangeStart: _beginInteraction,
                    onChangeEnd: _endInteraction,
                    activeColor: widget.activeColor,
                    inactiveColor: widget.inactiveColor,
                    overlayColor: widget.overlayColor,
                    semanticFormatterCallback: widget.semanticFormatterCallback,
                    padding: widget.padding,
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
    _ticker.dispose();
    _opticalFrame.dispose();
    super.dispose();
  }
}

typedef _TrackObservation = void Function(
  RenderBox box,
  Rect preferred,
  Offset start,
  Offset end,
);

/// The native track shape still determines the exact layout/gesture interval.
/// Its paint is replaced by the shared optical interval behind the native UI.
class _MeasuredRangeTrack extends RoundedRectRangeSliderTrackShape {
  const _MeasuredRangeTrack(this.observe, this.fallback);
  final _TrackObservation observe;
  final bool fallback;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset startThumbCenter,
    required Offset endThumbCenter,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
    double additionalActiveTrackHeight = 2,
  }) {
    observe(
      parentBox,
      getPreferredRect(
        parentBox: parentBox,
        sliderTheme: sliderTheme,
        isEnabled: isEnabled,
        isDiscrete: isDiscrete,
      ),
      startThumbCenter - offset,
      endThumbCenter - offset,
    );
    // The first painted frame precedes publication of measured geometry.
    // Native paint remains visible until that measurement is available.
    if (fallback) {
      super.paint(
        context,
        offset,
        parentBox: parentBox,
        sliderTheme: sliderTheme,
        enableAnimation: enableAnimation,
        startThumbCenter: startThumbCenter,
        endThumbCenter: endThumbCenter,
        isEnabled: isEnabled,
        isDiscrete: isDiscrete,
        textDirection: textDirection,
        additionalActiveTrackHeight: 0,
      );
    }
  }
}

class _MeasuredRangeThumb extends RangeSliderThumbShape {
  const _MeasuredRangeThumb(this.size, this.observe, this.fallback);
  final Size size;
  final void Function(Thumb thumb, bool onTop, bool pressed) observe;
  final bool fallback;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => size;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    bool isDiscrete = false,
    bool isEnabled = false,
    bool isOnTop = false,
    TextDirection textDirection = TextDirection.ltr,
    required SliderThemeData sliderTheme,
    Thumb thumb = Thumb.start,
    bool isPressed = false,
  }) {
    observe(thumb, isOnTop, isPressed);
    if (fallback) {
      context.canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: center,
            width: size.width,
            height: size.height,
          ),
          Radius.circular(size.shortestSide / 2),
        ),
        Paint()
          ..color = const Color(0xFFFFFFFF)
              .withValues(alpha: isEnabled ? 1 : .4),
      );
    }
  }
}
