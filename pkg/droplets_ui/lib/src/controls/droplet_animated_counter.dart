import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../physics/droplet_accessible_motion.dart';

/// A rolling odometer that animates the digit columns that changed between two
/// numeric values.
///
/// The counter renders the string produced by [formatter] (or `value.toString()`
/// when no formatter is supplied) and, on a change, rolls only the digit
/// columns whose place value moved. Sign, currency and separators stay put and
/// cross-fade, so a value like `$1,299.00` keeps its grouping aligned while the
/// digits turn. Integer digits are keyed by place value (units, tens, …), so
/// `9 → 10` rolls the units through zero and fades a new tens column in.
/// Fractional digits are keyed by position after the decimal separator.
///
/// Locale digits outside the common Latin/Arabic-Indic blocks are preserved and
/// rendered in place; they cross-fade rather than roll. The final formatted
/// value is announced once per change through a live semantics region.
///
/// Follows the implicit-animation shape: [duration], [curve] and [onEnd] are
/// honoured, a rapid replacement retargets from the current roll, and system
/// reduced motion, the theme's motion policy and [TickerMode] snap the value
/// to its target without animating.
class DropletAnimatedCounter extends StatefulWidget {
  const DropletAnimatedCounter({
    super.key,
    required this.value,
    this.formatter,
    this.style,
    this.duration = const Duration(milliseconds: 700),
    this.curve = Curves.easeOutCubic,
    this.onEnd,
  });

  /// The numeric value to display and animate toward.
  final num value;

  /// Produces the text shown by the counter. Null falls back to
  /// `value.toString()`.
  final String Function(num value)? formatter;

  /// Text style for the rendered digits. Merged over [DefaultTextStyle].
  final TextStyle? style;

  /// Total duration of a single roll.
  final Duration duration;

  /// Easing for the roll progress.
  final Curve curve;

  /// Called once each time a roll completes.
  final VoidCallback? onEnd;

  @override
  State<DropletAnimatedCounter> createState() => _DropletAnimatedCounterState();
}

typedef _Cell = ({
  String glyph,
  double x,
  double width,
  double roll,
  double alpha,
});

class _DropletAnimatedCounterState extends State<DropletAnimatedCounter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock;
  Map<String, _Cell> _from = {}, _to = {};
  double _fromWidth = 0, _toWidth = 0;
  double? _value;
  late _Glyphs _glyphs;
  bool _hasLayout = false;
  bool _rolling = false;
  double _height = 0, _stride = 0;
  bool _reduced = false, _visible = true;
  String _lastFormatted = '';

  double get _progress => widget.curve.transform(_clock.value);

  String get _formatted =>
      widget.formatter?.call(widget.value) ?? widget.value.toString();

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(
      vsync: this,
      duration: widget.duration,
      value: 1,
    )..addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (_rolling && status == AnimationStatus.completed) {
      _rolling = false;
      widget.onEnd?.call();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        dropletReducedMotion(context) || !TickerMode.valuesOf(context).enabled;
    _visible = TickerMode.valuesOf(context).enabled;
    _layout(animate: false);
  }

  @override
  void didUpdateWidget(DropletAnimatedCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _clock.duration = widget.duration;
    }
    final changed =
        oldWidget.value != widget.value ||
        oldWidget.formatter != widget.formatter ||
        oldWidget.style != widget.style ||
        _formatted != _lastFormatted;
    if (changed) _layout(animate: _formatted != _lastFormatted);
  }

  @override
  void dispose() {
    _clock.dispose();
    if (_hasLayout) _glyphs.dispose();
    super.dispose();
  }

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

  void _layout({required bool animate}) {
    final old = _sample();
    _fromWidth = lerpDouble(_fromWidth, _toWidth, _progress)!;
    var style = DefaultTextStyle.of(context).style.merge(widget.style);
    if (style.fontSize == null) {
      style = style.copyWith(fontSize: 14);
    }
    final scaler = MediaQuery.textScalerOf(context);
    if (!_hasLayout || _glyphs.style != style || _glyphs.scaler != scaler) {
      if (_hasLayout) _glyphs.dispose();
      _glyphs = _Glyphs(style, scaler);
      _hasLayout = true;
    }
    _height = _glyphs.opaque('0').height;
    _stride = _height;

    _lastFormatted = _formatted;
    final text = _lastFormatted.characters.toList(growable: false);
    final decimal = _decimalIndex(text);
    var place = 0;
    final keys = <int, String>{};
    for (var i = (decimal < 0 ? text.length : decimal) - 1; i >= 0; i--) {
      keys[i] = _digitValue(text[i]) == null
          ? 'symbol:$i'
          : 'integer:${place++}';
    }
    for (var i = decimal; decimal >= 0 && i < text.length; i++) {
      keys[i] = 'fraction:${i - decimal}';
    }

    var x = 0.0;
    final next = <String, _Cell>{};
    final numeric = widget.value.toDouble();
    final trend = (numeric - (_value ?? numeric)).sign;
    _value = numeric;
    for (var i = 0; i < text.length; i++) {
      final glyph = text[i];
      final width = _glyphs.opaque(glyph).width;
      final key = keys[i]!;
      final digit = _digitValue(glyph);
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
    if (animate && !_reduced && _visible && widget.duration > Duration.zero) {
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
      _rolling = true;
      _clock.forward(from: 0);
    } else {
      _from = next;
      _fromWidth = x;
      _rolling = false;
      _clock.value = 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: _lastFormatted,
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
}

/// One code point per character; the rolling odometer lays glyphs out
/// left-to-right like the native reference. Opaque glyphs are cached so
/// transient fade colors never pollute the cache.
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
          alpha: (style.color?.a ?? 1) * alpha,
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
    final rolling = cells.values.any(
      (cell) => cell.roll != cell.roll.floorToDouble(),
    );
    final mask = glyphs.fade > 0 && size.height > glyphs.fade * 2 && rolling;
    final bounds = Offset.zero & size;
    if (mask) canvas.saveLayer(bounds, Paint());
    for (final cell in cells.values) {
      if (cell.alpha < .001) continue;
      final digit = _digitValue(cell.glyph);
      final base = cell.roll.floor();
      for (var value = base; value <= cell.roll.ceil(); value++) {
        final y = digit == null ? 0.0 : (value - cell.roll) * stride;
        final glyph = digit == null
            ? cell.glyph
            : _rolledDigit(cell.glyph, value);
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
              Color(0x00000000),
              Color(0xffffffff),
              Color(0xffffffff),
              Color(0x00000000),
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

/// Unicode decimal-digit blocks used to roll locale digits. Each entry is the
/// code point of `0` for a contiguous run of ten decimal digits.
const List<int> _digitBlocks = [
  0x30, // Latin
  0x660, // Arabic-Indic
  0x6f0, // Extended Arabic-Indic (Persian/Urdu)
  0xff10, // Fullwidth
];

int? _digitValue(String glyph) {
  if (glyph.length != 1) return null;
  final unit = glyph.codeUnitAt(0);
  for (final start in _digitBlocks) {
    if (unit >= start && unit < start + 10) return unit - start;
  }
  return null;
}

String _rolledDigit(String glyph, int value) {
  final unit = glyph.codeUnitAt(0);
  for (final start in _digitBlocks) {
    if (unit >= start && unit < start + 10) {
      return String.fromCharCode(start + (value % 10));
    }
  }
  return glyph;
}

/// Position of the decimal separator, choosing the last recognized separator
/// so a single grouping comma or a localized decimal mark both resolve.
int _decimalIndex(List<String> text) {
  var index = -1;
  for (var i = 0; i < text.length; i++) {
    final u = text[i].codeUnitAt(0);
    if (u == 0x2e || u == 0x2c || u == 0x066b || u == 0xff0e) index = i;
  }
  if (index >= 0 &&
      text[index] != '٫' &&
      text.skip(index + 1).where((s) => _digitValue(s) != null).length == 3 &&
      !text
          .take(index)
          .any((s) => (s == '.' || s == ',') && s != text[index])) {
    return -1;
  }
  return index;
}
