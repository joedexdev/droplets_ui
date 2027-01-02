import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shared laid-out glyph entry for paint-only swap transitions.
final class DropletSwapGlyph {
  const DropletSwapGlyph(this.index, this.painter, this.offset);

  final int index;
  final TextPainter painter;
  final Offset offset;
}

/// Shared glyph planning, filter creation, and lifecycle for paint-only swaps.
mixin DropletGlyphSwap on RenderProxyBox {
  Animation<double> get animation;
  int get glyphCount;
  double get swapBoundsInflation;
  double get blurThreshold;
  double get darkenThreshold;

  bool isValidGlyphText(String text);

  List<DropletSwapGlyph>? _glyphs;
  InlineSpan? _glyphText;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    animation.removeListener(markNeedsPaint);
    clearGlyphs();
    super.detach();
  }

  void clearGlyphs() {
    _disposeGlyphs(_glyphs);
    _glyphs = null;
    _glyphText = null;
  }

  void _disposeGlyphs(List<DropletSwapGlyph>? glyphs) {
    for (final glyph in glyphs ?? const <DropletSwapGlyph>[]) {
      glyph.painter.dispose();
    }
  }

  @override
  void performLayout() {
    super.performLayout();
    clearGlyphs();
  }

  @override
  void dispose() {
    clearGlyphs();
    super.dispose();
  }

  @override
  Rect get paintBounds => (Offset.zero & size).inflate(
    animation.value < 1 ? swapBoundsInflation : 0,
  );

  Paint swapFilter(double phase, double sigma, {required bool darken}) =>
      Paint()
        ..color = Color.fromARGB((phase * 255).round(), 255, 255, 255)
        ..imageFilter = sigma > blurThreshold
            ? ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma)
            : null
        ..colorFilter = darken && phase < darkenThreshold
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

  List<DropletSwapGlyph>? planGlyphs(RenderParagraph paragraph) {
    final span = paragraph.text;
    if (_glyphText == span) return _glyphs;
    clearGlyphs();
    if (span is! TextSpan ||
        span.children?.isNotEmpty == true ||
        span.text == null ||
        span.text!.length != glyphCount) {
      return null;
    }
    final text = span.text!;
    if (!isValidGlyphText(text)) return null;
    final baseline = paragraph.getDistanceToBaseline(TextBaseline.alphabetic);
    if (baseline == null) return null;
    final glyphs = <DropletSwapGlyph>[];
    double? lineTop;
    for (var i = 0; i < text.length; i++) {
      if (text[i] == ' ') continue;
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      );
      if (boxes.length != 1) {
        _disposeGlyphs(glyphs);
        return null;
      }
      final box = boxes.first;
      if (box.left < -.5 ||
          box.right > paragraph.size.width + .5 ||
          (lineTop != null && (lineTop - box.top).abs() > 1)) {
        _disposeGlyphs(glyphs);
        return null;
      }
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
        DropletSwapGlyph(
          i,
          painter,
          Offset(box.left, baseline - glyphBaseline),
        ),
      );
    }
    _glyphText = span;
    return _glyphs = glyphs;
  }
}
