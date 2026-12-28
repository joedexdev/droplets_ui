import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';

/// A bounded paint-only content transition for ordinary text and icons.
/// Pinned glass-layer.tsx:297–312, 353–380; engine.ts:675–680.
/// No outgoing child or duplicate semantics, no animation on initial mount.
/// Short simple labels use their laid-out paragraph's glyph positions; longer
/// or complex labels fade/blur as one unit, preserving the real child layout.
class DropletContentSwap extends StatefulWidget {
  const DropletContentSwap({
    super.key,
    required this.child,
    this.motion,
    this.animateLabelSize = false,
  });

  final Widget child;
  final DropletMotion? motion;
  final bool animateLabelSize;

  @override
  State<DropletContentSwap> createState() => _DropletContentSwapState();
}

class _DropletContentSwapState extends State<DropletContentSwap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  DropletMotion _themeMotion = DropletMotion.elastic;
  bool _reduced = false, _visible = true;
  int _baseMs = 400, _letters = 0;

  static Object? _look(Widget child) => switch (child) {
    Text(:final data, :final textSpan) => (
      Text,
      child.key,
      data ?? textSpan?.toPlainText(),
    ),
    Icon(:final icon) => (Icon, child.key, icon),
    _ => null,
  };

  DropletMotion get _motion => widget.motion ?? _themeMotion;
  bool get _text => widget.child is Text;
  bool get _quick => _motion.tempo == DropletTempo.quick;

  int _letterCount() {
    final child = widget.child;
    if (child is! Text) return 0;
    final text = child.data;
    if (text == null || !RegExp(r'^[\x20-\x7e]{1,24}$').hasMatch(text)) {
      return 0;
    }
    return text.length;
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _themeMotion = DropletTheme.of(context).motion;
    final reduced =
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        (MediaQuery.maybeAccessibleNavigationOf(context) ?? false) ||
        (MediaQuery.maybeHighContrastOf(context) ?? false);
    final visible = TickerMode.valuesOf(context).enabled;
    if ((_controller.value != 1 || _controller.isAnimating) &&
        (!_motion.enabled || !visible || reduced != _reduced)) {
      _controller.value = 1;
    }
    _reduced = reduced;
    _visible = visible;
  }

  @override
  void didUpdateWidget(DropletContentSwap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final look = _look(widget.child);
    if (!_motion.enabled || !_visible || look == null) {
      if (_controller.value != 1 || _controller.isAnimating) {
        _controller.value = 1;
      }
    } else if (look != _look(oldWidget.child)) {
      _letters = _reduced ? 0 : _letterCount();
      _baseMs = _reduced
          ? 150
          : _quick
          ? 250
          : _text
          ? 400
          : 380;
      _controller.duration = Duration(
        milliseconds: _baseMs + (_letters > 0 ? (_letters - 1) * 10 : 0),
      );
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_look(widget.child) == null) return widget.child;
    final paint = _SwapPaint(
      animation: _controller,
      baseMs: _baseMs,
      letters: _letters,
      text: _text,
      quick: _quick,
      reduced: _reduced,
      child: widget.child,
    );
    // Keep the rim and icon from jumping sideways on the first invisible
    // frame of a longer label. Let the incoming glyphs blur into the padding.
    if (!widget.animateLabelSize ||
        !_text ||
        _reduced ||
        !_visible ||
        !_motion.enabled) {
      return paint;
    }
    return AnimatedSize(
      duration: Duration(milliseconds: _quick ? 150 : 200),
      curve: Curves.easeInOut,
      alignment: AlignmentDirectional.centerStart,
      clipBehavior: Clip.none,
      child: paint,
    );
  }
}

class _SwapPaint extends SingleChildRenderObjectWidget {
  const _SwapPaint({
    required this.animation,
    required this.baseMs,
    required this.letters,
    required this.text,
    required this.quick,
    required this.reduced,
    required super.child,
  });

  final Animation<double> animation;
  final int baseMs, letters;
  final bool text, quick, reduced;

  @override
  _RenderSwap createRenderObject(BuildContext context) =>
      _RenderSwap(animation)..configure(baseMs, letters, text, quick, reduced);

  @override
  void updateRenderObject(BuildContext context, _RenderSwap renderObject) {
    renderObject.configure(baseMs, letters, text, quick, reduced);
  }
}

class _Glyph {
  const _Glyph(this.index, this.painter, this.offset);
  final int index;
  final TextPainter painter;
  final Offset offset;
}

class _RenderSwap extends RenderProxyBox {
  _RenderSwap(this.animation);
  final Animation<double> animation;
  int _baseMs = 400, _letters = 0;
  bool _text = true, _quick = false, _reduced = false;
  List<_Glyph>? _glyphs;
  InlineSpan? _glyphText;

  void configure(int baseMs, int letters, bool text, bool quick, bool reduced) {
    if (_baseMs == baseMs &&
        _letters == letters &&
        _text == text &&
        _quick == quick &&
        _reduced == reduced) {
      return;
    }
    _baseMs = baseMs;
    _letters = letters;
    _text = text;
    _quick = quick;
    _reduced = reduced;
    _clear();
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    animation.removeListener(markNeedsPaint);
    _clear();
    super.detach();
  }

  void _clear() {
    for (final glyph in _glyphs ?? const <_Glyph>[]) {
      glyph.painter.dispose();
    }
    _glyphs = null;
    _glyphText = null;
  }

  @override
  void performLayout() {
    super.performLayout();
    _clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Rect get paintBounds =>
      (Offset.zero & size).inflate(animation.value < 1 ? 32 : 0);

  double _ease(double t) =>
      (_quick && !_reduced
              ? const Cubic(.23, 1, .32, 1)
              : _text || _reduced
              ? Curves.easeOut
              : const Cubic(.2, .8, .2, 1))
          .transform(t.clamp(0.0, 1.0));

  double _phase(int index) {
    final total = _baseMs + (_letters > 0 ? (_letters - 1) * 10 : 0);
    return _ease((animation.value * total - index * 10) / _baseMs);
  }

  Paint _filter(double phase, double sigma, {required bool darken}) => Paint()
    ..color = Color.fromARGB((phase * 255).round(), 255, 255, 255)
    ..imageFilter = sigma > .001
        ? ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma)
        : null
    ..colorFilter = darken && phase < 1
        ? ui.ColorFilter.matrix([
            phase,
            0,
            0,
            0,
            0,
            0,
            phase,
            0,
            0,
            0,
            0,
            0,
            phase,
            0,
            0,
            0,
            0,
            0,
            1,
            0,
          ])
        : null;

  List<_Glyph>? _plan(RenderParagraph paragraph) {
    final span = paragraph.text;
    if (_glyphText == span) return _glyphs;
    _clear();
    if (span is! TextSpan ||
        span.children?.isNotEmpty == true ||
        span.text == null ||
        span.text!.length != _letters) {
      return null;
    }
    final text = span.text!;
    if (!RegExp(r'^[\x20-\x7e]{1,24}$').hasMatch(text)) return null;
    final baseline = paragraph.getDistanceToBaseline(TextBaseline.alphabetic);
    if (baseline == null) return null;
    final glyphs = <_Glyph>[];
    double? lineTop;
    for (var i = 0; i < text.length; i++) {
      if (text[i] == ' ') continue;
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      );
      if (boxes.length != 1 ||
          boxes.first.left < -.5 ||
          boxes.first.right > paragraph.size.width + .5 ||
          (lineTop != null && (lineTop - boxes.first.top).abs() > 1)) {
        for (final glyph in glyphs) {
          glyph.painter.dispose();
        }
        return null;
      }
      final box = boxes.first;
      lineTop ??= box.top;
      final painter = TextPainter(
        text: TextSpan(text: text[i], style: span.style),
        textDirection: paragraph.textDirection,
        textScaler: paragraph.textScaler,
        locale: paragraph.locale,
      )..layout();
      final glyphBaseline = painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      glyphs.add(
        _Glyph(i, painter, Offset(box.left, baseline - glyphBaseline)),
      );
    }
    _glyphText = span;
    return _glyphs = glyphs;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (animation.value >= 1 || child == null) {
      _clear();
      super.paint(context, offset);
      return;
    }
    // Use actual glyph geometry; never replace a custom composited subtree.
    final target = child!;
    if (target.needsCompositing) {
      super.paint(context, offset);
      return;
    }
    final canvas = context.canvas;
    if (_letters > 0 && target is RenderParagraph && !_reduced) {
      final glyphs = _plan(target);
      if (glyphs != null) {
        for (final glyph in glyphs) {
          final phase = _phase(glyph.index);
          if (phase <= 0) continue;
          final position = offset + glyph.offset;
          if (phase < 1) {
            final sigma = 10 * (1 - phase);
            canvas.saveLayer(
              (position & glyph.painter.size).inflate(sigma * 3 + 2),
              _filter(phase, sigma, darken: true),
            );
            glyph.painter.paint(canvas, position);
            canvas.restore();
          } else {
            glyph.painter.paint(canvas, position);
          }
        }
        return;
      }
    }
    final phase = _phase(0);
    if (phase <= 0) return;
    final sigma = _reduced ? 0.0 : (_text ? 10.0 : 3.0) * (1 - phase);
    final shift = _text || _reduced ? Offset.zero : Offset(0, 4 * (1 - phase));
    canvas.saveLayer(
      (offset & size).inflate(sigma * 3 + 6),
      _filter(phase, sigma, darken: _text && !_reduced),
    );
    context.paintChild(target, offset + shift);
    canvas.restore();
  }
}
