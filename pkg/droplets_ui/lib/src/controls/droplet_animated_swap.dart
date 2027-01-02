import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_accessible_motion.dart';
import 'droplet_glyph_swap.dart';

/// Swaps the visual content of a control with the reference's glass-button
/// transition (GlassSwap of glass-layer.tsx in the pinned source).
///
/// Plain text comes in letter by letter, each letter out of a blur and the
/// dark: 400 ms ease-out with a 10 ms delay per letter, blur 10px and
/// brightness 0 at the start. Anything else (an icon or an arbitrary widget)
/// rises in as one piece: 380 ms cubic-bezier(0.2, 0.8, 0.2, 1), blur 3px and
/// 4px translate. Nothing plays for content that was there from the start.
///
/// Children are compared with [Widget.canUpdate]: a same-keyed, same-typed
/// rebuild does not animate, while a keyed or typed replacement does. A rapid
/// replacement restarts the incoming transition on the latest child; the
/// interrupted swap does not call [onEnd]. While the new child enters, the
/// previous child is kept hidden, excluded from semantics and focus and unable
/// to receive pointers, then unmounts when the swap completes.
///
/// [duration] and [curve] are optional overrides. Left null, plain text uses
/// the reference 400 ms ease-out and other children use 380 ms
/// cubic-bezier(0.2, 0.8, 0.2, 1). Pass either to override it for both.
///
/// The transition is paint-only: the incoming child is laid out normally and
/// keeps its hit testing, focus and semantics, while a single ticker runs
/// only while a swap is in flight (no idle frames or timers). System reduced
/// motion, the theme's motion policy and [TickerMode] snap the new child into
/// place without animating.
class DropletAnimatedSwap extends StatefulWidget {
  const DropletAnimatedSwap({
    super.key,
    required this.child,
    this.duration,
    this.curve,
    this.onEnd,
  });

  /// The current child. When this child is replaced by one with a different
  /// key or type, the change is animated.
  final Widget child;

  /// Optional total duration override. Null uses the reference timing for the
  /// incoming child kind (400 ms for text, 380 ms otherwise).
  final Duration? duration;

  /// Optional easing override. Null uses the reference curve for the incoming
  /// child kind (ease-out for text, cubic-bezier(0.2, 0.8, 0.2, 1) otherwise).
  final Curve? curve;

  /// Called once each time a swap completes. Interrupted swaps do not call it.
  final VoidCallback? onEnd;

  @override
  State<DropletAnimatedSwap> createState() => _DropletAnimatedSwapState();
}

class _DropletAnimatedSwapState extends State<DropletAnimatedSwap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Widget? _outgoing;
  bool _reduced = false;

  bool _isText = false;
  int _letters = 0;
  double _baseMs = 400;
  double _staggerMs = 10;
  double _totalMs = 400;
  Curve _swapCurve = Curves.easeOut;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 1)
      ..addStatusListener(_onStatus);
    _configure(widget.child);
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    if (_outgoing != null) {
      setState(() => _outgoing = null);
    }
    widget.onEnd?.call();
  }

  /// Configure the timing of an incoming child without animating it.
  void _configure(Widget child) {
    final text = _textOf(child);
    if (text != null) {
      _isText = true;
      _letters = text.$2;
      _baseMs =
          (widget.duration ?? const Duration(milliseconds: 400))
              .inMicroseconds /
          1000.0;
      _staggerMs = 10;
      _swapCurve = widget.curve ?? Curves.easeOut;
    } else {
      _isText = false;
      _letters = 0;
      _baseMs =
          (widget.duration ?? const Duration(milliseconds: 380))
              .inMicroseconds /
          1000.0;
      _staggerMs = 0;
      _swapCurve = widget.curve ?? const Cubic(0.2, 0.8, 0.2, 1);
    }
    _totalMs =
        _baseMs + (_isText && _letters > 1 ? (_letters - 1) * _staggerMs : 0);
  }

  (String, int)? _textOf(Widget child) {
    if (child is Text) {
      final text = child.data ?? child.textSpan?.toPlainText();
      if (text == null) return null;
      return (text, text.characters.length);
    }
    if (child is RichText) {
      final text = child.text.toPlainText();
      return (text, text.characters.length);
    }
    return null;
  }

  void _snap() {
    _controller.stop();
    _controller.removeStatusListener(_onStatus);
    _controller.value = 1;
    _controller.addStatusListener(_onStatus);
    _outgoing = null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        dropletReducedMotion(context) || !TickerMode.valuesOf(context).enabled;
    if (_reduced &&
        (_controller.isAnimating ||
            _controller.value < 1 ||
            _outgoing != null)) {
      _snap();
    }
  }

  @override
  void didUpdateWidget(DropletAnimatedSwap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (Widget.canUpdate(oldWidget.child, widget.child)) return;
    _reduced =
        dropletReducedMotion(context) || !TickerMode.valuesOf(context).enabled;
    _configure(widget.child);
    if (_reduced || _totalMs <= 0) {
      _snap();
      return;
    }
    _outgoing = oldWidget.child;
    _controller.duration = Duration(microseconds: (_totalMs * 1000).round());
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: AlignmentDirectional.centerStart,
    clipBehavior: Clip.none,
    children: [
      if (_outgoing != null)
        Positioned(
          left: 0,
          top: 0,
          child: ExcludeSemantics(
            child: IgnorePointer(
              ignoring: true,
              child: ExcludeFocus(
                child: TickerMode(
                  enabled: false,
                  child: Offstage(child: _outgoing!),
                ),
              ),
            ),
          ),
        ),
      _SwapIn(
        animation: _controller,
        baseMs: _baseMs,
        staggerMs: _staggerMs,
        totalMs: _totalMs,
        letters: _isText ? _letters : 0,
        isText: _isText,
        curve: _swapCurve,
        child: widget.child,
      ),
    ],
  );
}

class _SwapIn extends SingleChildRenderObjectWidget {
  const _SwapIn({
    required this.animation,
    required this.baseMs,
    required this.staggerMs,
    required this.totalMs,
    required this.letters,
    required this.isText,
    required this.curve,
    required super.child,
  });

  final Animation<double> animation;
  final double baseMs, staggerMs, totalMs;
  final int letters;
  final bool isText;
  final Curve curve;

  @override
  _RenderSwapIn createRenderObject(BuildContext context) => _RenderSwapIn(
    animation,
    baseMs,
    staggerMs,
    totalMs,
    letters,
    isText,
    curve,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderSwapIn renderObject) {
    renderObject.configure(
      baseMs: baseMs,
      staggerMs: staggerMs,
      totalMs: totalMs,
      letters: letters,
      isText: isText,
      curve: curve,
    );
  }
}

class _RenderSwapIn extends RenderProxyBox with DropletGlyphSwap {
  _RenderSwapIn(
    this.animation,
    this._baseMs,
    this._staggerMs,
    this._totalMs,
    this._letters,
    this._isText,
    this._curve,
  );

  @override
  final Animation<double> animation;
  double _baseMs, _staggerMs, _totalMs;
  int _letters;
  bool _isText;
  Curve _curve;

  void configure({
    required double baseMs,
    required double staggerMs,
    required double totalMs,
    required int letters,
    required bool isText,
    required Curve curve,
  }) {
    if (_baseMs == baseMs &&
        _staggerMs == staggerMs &&
        _totalMs == totalMs &&
        _letters == letters &&
        _isText == isText &&
        _curve == curve) {
      return;
    }
    _baseMs = baseMs;
    _staggerMs = staggerMs;
    _totalMs = totalMs;
    _letters = letters;
    _isText = isText;
    _curve = curve;
    clearGlyphs();
    markNeedsPaint();
  }

  @override
  int get glyphCount => _letters;

  @override
  double get swapBoundsInflation => 36;

  @override
  double get blurThreshold => .01;

  @override
  double get darkenThreshold => .999;

  @override
  bool isValidGlyphText(String text) => text.characters.length == text.length;

  double _ease(double t) {
    final clamped = t <= 0 ? 0.0 : (t >= 1 ? 1.0 : t);
    return _curve.transform(clamped);
  }

  double _phase(int index, double elapsedMs) {
    if (_baseMs <= 0) return 1;
    return _ease((elapsedMs - index * _staggerMs) / _baseMs);
  }

  void _paintGlyph(
    PaintingContext context,
    TextPainter painter,
    Offset position,
    double phase,
  ) {
    if (phase <= 0) return;
    if (phase >= 1) {
      painter.paint(context.canvas, position);
      return;
    }
    final sigma = 10 * (1 - phase);
    final bounds = Rect.fromLTWH(
      position.dx,
      position.dy,
      painter.width,
      painter.height,
    ).inflate(sigma * 3 + 3);
    context.canvas.saveLayer(bounds, swapFilter(phase, sigma, darken: true));
    painter.paint(context.canvas, position);
    context.canvas.restore();
  }

  void _paintUnit(
    PaintingContext context,
    RenderBox target,
    Offset offset,
    double phase, {
    required double blur,
    required bool darken,
    double shift = 0,
  }) {
    if (phase <= 0) return;
    final sigma = blur * (1 - phase);
    final bounds = (offset & size).inflate(sigma * 3 + shift + 8);
    context.canvas.saveLayer(bounds, swapFilter(phase, sigma, darken: darken));
    context.paintChild(target, offset + Offset(0, shift * (1 - phase)));
    context.canvas.restore();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (animation.value >= 1 || child == null) {
      clearGlyphs();
      super.paint(context, offset);
      return;
    }
    final target = child!;
    if (target.needsCompositing) {
      super.paint(context, offset);
      return;
    }
    final elapsedMs = animation.value * _totalMs;
    if (_isText) {
      if (target is RenderParagraph) {
        final glyphs = planGlyphs(target);
        if (glyphs != null) {
          for (final glyph in glyphs) {
            _paintGlyph(
              context,
              glyph.painter,
              offset + glyph.offset,
              _phase(glyph.index, elapsedMs),
            );
          }
          return;
        }
      }
      // Longer or complex text keeps its real layout and enters as one piece
      // with the same out-of-blur-and-dark treatment.
      _paintUnit(
        context,
        target,
        offset,
        _ease(animation.value),
        blur: 10,
        darken: true,
      );
      return;
    }
    _paintUnit(
      context,
      target,
      offset,
      _ease(animation.value),
      blur: 3,
      darken: false,
      shift: 4,
    );
  }
}
