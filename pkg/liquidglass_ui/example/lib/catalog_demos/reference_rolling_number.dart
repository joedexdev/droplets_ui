import '../catalog_appearance.dart';

import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

// Native odometer for the two pinned NumberFlow demos. Timing and digit
// direction follow number-flow 0.6.2 (MIT, assets/licenses/number-flow.txt).
// It keeps one controller and paints only the two visible numbers per place.
class ReferenceRollingNumber extends StatefulWidget {
  const ReferenceRollingNumber({
    super.key,
    required this.text,
    required this.style,
  });
  final String text;
  final TextStyle style;

  @override
  State<ReferenceRollingNumber> createState() => _ReferenceRollingNumberState();
}

typedef _Cell = ({
  String glyph,
  double x,
  double width,
  double roll,
  double alpha,
});

class _ReferenceRollingNumberState extends State<ReferenceRollingNumber>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );
  Map<String, _Cell> _from = {}, _to = {};
  double _fromWidth = 0, _toWidth = 0;
  double? _value;
  late _Glyphs _glyphs;
  bool _hasLayout = false;
  double _height = 92, _stride = 76;

  double get _progress => const _NumberCurve().transform(_clock.value);

  Map<String, _Cell> _sample() {
    final t = _progress;
    final opacity = Curves.easeOut.transform(math.min(1, _clock.value * 2));
    return {
      for (final key in {..._from.keys, ..._to.keys})
        key: (() {
          final a = _from[key] ?? _to[key]!;
          final b = _to[key] ?? _from[key]!;
          return (
            glyph: b.glyph,
            x: lerpDouble(a.x, b.x, t)!,
            width: lerpDouble(a.width, b.width, t)!,
            roll: lerpDouble(a.roll, b.roll, t)!,
            alpha: lerpDouble(
              _from[key]?.alpha ?? 0,
              _to[key]?.alpha ?? 0,
              opacity,
            )!,
          );
        })(),
    };
  }

  void _layout({bool animate = false}) {
    final old = _sample();
    _fromWidth = lerpDouble(_fromWidth, _toWidth, _progress)!;
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    final scaler = MediaQuery.textScalerOf(context);
    if (!_hasLayout || _glyphs.style != style || _glyphs.scaler != scaler) {
      if (_hasLayout) _glyphs.dispose();
      _glyphs = _Glyphs(style, scaler);
      _hasLayout = true;
    }
    final scale = scaler.scale(style.fontSize!) / style.fontSize!;
    _height = 92 * scale;
    _stride = 76 * scale;
    final text = widget.text;
    final decimal = text.indexOf('.');
    var place = 0;
    final keys = <int, String>{};
    for (var i = (decimal < 0 ? text.length : decimal) - 1; i >= 0; i--) {
      keys[i] = int.tryParse(text[i]) == null
          ? 'symbol:$i'
          : 'integer:${place++}';
    }
    for (var i = decimal; decimal >= 0 && i < text.length; i++) {
      keys[i] = 'fraction:${i - decimal}';
    }
    var x = 0.0;
    final next = <String, _Cell>{};
    final numeric = double.parse(text.replaceAll(RegExp(r'[^0-9.]'), ''));
    final trend = (numeric - (_value ?? numeric)).sign;
    _value = numeric;
    for (var i = 0; i < text.length; i++) {
      final glyph = text[i];
      final width = _glyphs.opaque(glyph).width;
      final key = keys[i]!;
      final digit = int.tryParse(glyph);
      var end = digit?.toDouble() ?? 0;
      final start = old[key]?.roll ?? 0;
      if (digit != null) {
        end = start + (end - start % 10);
        if (trend > 0 && end < start) end += 10;
        if (trend < 0 && end > start) end -= 10;
      }
      next[key] = (glyph: glyph, x: x, width: width, roll: end, alpha: 1);
      x += width;
    }
    _from = old;
    _to = next;
    _toWidth = x;
    if (animate &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context)) {
      for (final key in next.keys) {
        _from.putIfAbsent(
          key,
          () => (
            glyph: next[key]!.glyph,
            x: next[key]!.x,
            width: next[key]!.width,
            roll: 0,
            alpha: 0,
          ),
        );
      }
      _clock.forward(from: 0);
    } else {
      _from = next;
      _fromWidth = x;
      _clock.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _layout();
  }

  @override
  void didUpdateWidget(ReferenceRollingNumber old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text && old.style == widget.style) return;
    _layout(animate: old.text != widget.text);
  }

  @override
  void dispose() {
    _clock.dispose();
    _glyphs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.text,
    liveRegion: true,
    child: AnimatedBuilder(
      animation: _clock,
      builder: (context, _) => SizedBox(
        width: lerpDouble(_fromWidth, _toWidth, _progress),
        height: _height,
        child: ClipRect(
          child: CustomPaint(painter: _Digits(_sample(), _glyphs, _stride)),
        ),
      ),
    ),
  );
}

// The two demos use a fixed alphabet of digits, punctuation and currency.
// Keep opaque paragraphs through rolling frames. Transient fade colors never
// enter the cache, and a typography change retires the whole set.
class _Glyphs {
  _Glyphs(this.style, this.scaler);
  final TextStyle style;
  final TextScaler scaler;
  final _opaque = <String, TextPainter>{};
  late final double fade =
      2 * (scaler.scale(style.fontSize!) / 8).roundToDouble();

  TextPainter opaque(String glyph) =>
      _opaque.putIfAbsent(glyph, () => layout(glyph, 1));

  TextPainter layout(String glyph, double alpha) => TextPainter(
    text: TextSpan(
      text: glyph,
      style: style.copyWith(
        color: (style.color ?? const Color(0xff171717)).withValues(
          alpha: alpha,
        ),
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();

  void dispose() {
    for (final painter in _opaque.values) {
      painter.dispose();
    }
  }
}

class _Digits extends CustomPainter {
  _Digits(this.cells, this.glyphs, this.stride);
  final Map<String, _Cell> cells;
  final _Glyphs glyphs;
  final double stride;
  @override
  void paint(Canvas canvas, Size size) {
    // NumberFlow rounds half the quarter-em fade to a whole CSS pixel.
    // Isolate just the rolling glyphs so dstIn cannot dim the stage.
    final mask =
        glyphs.fade > 0 &&
        size.height > glyphs.fade * 2 &&
        cells.values.any((cell) => cell.roll != cell.roll.floorToDouble());
    final bounds = Offset.zero & size;
    if (mask) canvas.saveLayer(bounds, Paint());
    for (final cell in cells.values) {
      if (cell.alpha < .001) continue;
      final digit = int.tryParse(cell.glyph);
      final base = cell.roll.floor();
      for (var value = base; value <= cell.roll.ceil(); value++) {
        final y = digit == null ? 0.0 : (value - cell.roll) * stride;
        final glyph = digit == null ? cell.glyph : '${value % 10}';
        final painter = cell.alpha == 1
            ? glyphs.opaque(glyph)
            : glyphs.layout(glyph, cell.alpha);
        painter.paint(
          canvas,
          Offset(cell.x, (size.height - painter.height) / 2 + y),
        );
        if (cell.alpha != 1) painter.dispose();
      }
    }
    if (mask) {
      final edge = glyphs.fade / size.height;
      canvas.drawRect(
        bounds,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [
              CatalogAppearance.transparent,
              CatalogAppearance.black,
              CatalogAppearance.black,
              CatalogAppearance.transparent,
            ],
            stops: [0, edge, 1 - edge, 1],
          ).createShader(bounds),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Digits old) => true;
}

// The upstream 900 ms CSS linear() easing, sampled at its declared stops.
class _NumberCurve extends Curve {
  const _NumberCurve();
  static const _stops = [
    0.0,
    .005,
    .019,
    .039,
    .066,
    .096,
    .129,
    .165,
    .202,
    .24,
    .278,
    .316,
    .354,
    .39,
    .426,
    .461,
    .494,
    .526,
    .557,
    .586,
    .614,
    .64,
    .665,
    .689,
    .711,
    .731,
    .751,
    .769,
    .786,
    .802,
    .817,
    .831,
    .844,
    .856,
    .867,
    .877,
    .887,
    .896,
    .904,
    .912,
    .919,
    .925,
    .931,
    .937,
    .942,
    .947,
    .951,
    .955,
    .959,
    .962,
    .965,
    .968,
    .971,
    .973,
    .976,
    .978,
    .98,
    .981,
    .983,
    .984,
    .986,
    .987,
    .988,
    .989,
    .99,
    .991,
    .992,
    .992,
    .993,
    .994,
    .994,
    .995,
    .995,
    .996,
    .996,
    .9963,
    .9967,
    .9969,
    .9972,
    .9975,
    .9977,
    .9979,
    .9981,
    .9982,
    .9984,
    .9985,
    .9987,
    .9988,
    .9989,
    1.0,
  ];
  @override
  double transformInternal(double t) {
    final at = t * (_stops.length - 1);
    final i = at.floor();
    return lerpDouble(
      _stops[i],
      _stops[math.min(i + 1, _stops.length - 1)],
      at - i,
    )!;
  }
}
