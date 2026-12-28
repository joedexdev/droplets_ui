import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_accessible_motion.dart';

/// A rolling odometer that mirrors the "Spinning counter" of transitions.dev
/// (glass-counter.tsx in the pinned reference): each digit sits on a ten-face
/// drum. A changing digit turns through the numbers up to its target, 130 ms a
/// number, each column 90 ms after the one before it; neighbours pass smaller,
/// dimmer and blurred, and the landing target pulls back (0.94), springs past
/// its place (1.03) and settles over 740 ms. A digit that does not change stays
/// still.
///
/// When a value changes while a drum is still turning, the drum carries on
/// from its current position instead of restarting, so a stream of updates
/// (a dragged slider or a playing clock) stays continuous. With [follow] the
/// drum turns the way the value went (up for a larger value, down for a
/// smaller one); without it, a counter always turns onward.
///
/// The counter renders the string produced by [formatter] (or
/// `value.toString()` when no formatter is supplied). Separators stay put and
/// digits in the common decimal Unicode blocks roll on the target glyph's
/// drum; other glyphs and unsupported numerals stay in place. The final
/// formatted value is announced once per change through a live semantics
/// region.
///
/// [duration] is the time of a single one-step roll (130 ms step + 100 ms
/// anticipation + 740 ms landing = 970 ms by default); longer rolls scale with
/// the number of steps and columns. [curve] eases the drum rotation and
/// defaults to the reference cubic-bezier(0.35, -0.02, 0.43, 1). The landing
/// uses the reference damped spring independent of [curve].
///
/// Animation is driven by one [Ticker] that exists only while drums are
/// rolling; at rest there are no scheduled frames, timers or active tickers.
/// System reduced motion, the theme's motion policy and [TickerMode] snap the
/// value to its target without animating.
class DropletAnimatedCounter extends StatefulWidget {
  const DropletAnimatedCounter({
    super.key,
    required this.value,
    this.formatter,
    this.style,
    this.duration = const Duration(milliseconds: 970),
    this.curve = const Cubic(0.35, -0.02, 0.43, 1),
    this.follow = false,
    this.onEnd,
  });

  /// The numeric value to display and animate toward.
  final num value;

  /// Produces the text shown by the counter. Null falls back to
  /// `value.toString()`.
  final String Function(num value)? formatter;

  /// Text style for the rendered digits. Merged over [DefaultTextStyle].
  final TextStyle? style;

  /// Duration of a one-step, single-column roll. The complete roll scales
  /// proportionally with the number of steps and columns.
  final Duration duration;

  /// Easing for the drum rotation between values.
  final Curve curve;

  /// Turn the drum in the direction the value moved: up for a larger value,
  /// down for a smaller one. When false the counter always turns onward.
  final bool follow;

  /// Called once each time a roll completes. Interrupted rolls that retarget
  /// before settling do not call it.
  final VoidCallback? onEnd;

  @override
  State<DropletAnimatedCounter> createState() => _DropletAnimatedCounterState();
}

// glass-counter.tsx REEL constants.
const double _kStepDur = 130;
const double _kStagger = 90;
const double _kSideScale = 0.7;
const double _kSideOffset = 0.52;
const double _kSideOpacity = 0.17;
const double _kCenterScale = 0.9;
const double _kCenterBlur = 0.042;
const double _kAnticDur = 100;
const double _kAnticScale = 0.94;
const double _kAnticLift = 0.125;
const double _kLandDur = 740;
const double _kLandPeak = 1.03;

const double _kEnterMs = 120;
const double _kFadeEnd = 1.8;
const double _kLandAt = 0.6;
const double _kArriveAt = 0.29;
const double _kClearMs = 200;
const double _kStepAngle = 50 * math.pi / 180;
const double _kBaseRollMs = _kStepDur + _kAnticDur + _kLandDur;

double _clamp01(double value) => value <= 0 ? 0 : (value >= 1 ? 1 : value);

double _mod10(double value) {
  final result = value % 10;
  return result < 0 ? result + 10 : result;
}

/// The neighbours' blur in px at a font size: max(0.067em, 0.171em - 2.1px).
double _sideBlur(double em) => math.max(0.067 * em, 0.171 * em - 2.1);

double _smooth(double x) {
  final t = _clamp01(x);
  return t * t * (3 - 2 * t);
}

/// Damped wave: starts at 1, crosses 0, swings negative (the bounce), ends at 0.
double _wave(double s) =>
    s >= 1 ? 0 : math.exp(-3 * s) * math.cos(3 * math.pi * s) * (1 - s);

final double _kWaveTrough = () {
  var low = 0.0;
  for (var i = 1; i < 400; i++) {
    low = math.min(low, _wave(i / 400));
  }
  return -low;
}();

class _Tokens {
  const _Tokens({
    required this.offset,
    required this.sideBlur,
    required this.centerBlur,
    required this.anticLift,
    required this.cellHeight,
  });

  final double offset, sideBlur, centerBlur, anticLift, cellHeight;
}

class _Look {
  const _Look(this.angle, this.scale, this.back);
  final double angle, scale, back;
}

class _Land {
  const _Land({
    required this.scale,
    required this.lift,
    required this.opacity,
    required this.arrive,
  });

  final double scale, lift, opacity, arrive;
}

class _Column {
  _Column({required this.digit, required this.blockStart});

  final int digit;
  final int blockStart;

  double pos = 0, from = 0, total = 0;
  int dir = 1;
  double start = 0;
  bool carried = false;
  double? landAt;
  _Look? landFrom;
  bool done = true;

  // Per-frame render snapshot used by the painter.
  bool resting = true;
  double middle = 1, spread = 1;
  _Land? land;
}

class _ReelItem {
  const _ReelItem.separator(this.separator, this.x, this.width) : column = null;
  const _ReelItem.column(this.column, this.x, this.width) : separator = null;

  final String? separator;
  final _Column? column;
  final double x, width;
}

class _DrawCell {
  const _DrawCell({
    required this.digit,
    required this.z,
    required this.y,
    required this.blur,
    required this.opacity,
    required this.scale,
  });

  final int digit, z;
  final double y, blur, opacity, scale;
}

class _ReelLayout {
  const _ReelLayout(this.columns, this.items, this.width);
  final List<_Column> columns;
  final List<_ReelItem> items;
  final double width;
}

/// public field so existing diagnostics/tests can read the drum position.
class _PainterCell {
  const _PainterCell(this.roll);
  final double roll;
}

_Look _look(double dist, double middle) {
  final angle = math.min(dist * _kStepAngle, math.pi / 2);
  final face =
      (math.cos(angle) - math.cos(_kStepAngle)) / (1 - math.cos(_kStepAngle));
  return _Look(
    angle,
    _kSideScale + (middle - _kSideScale) * face,
    dist <= 1
        ? 1 + (_kSideOpacity - 1) * dist
        : _kSideOpacity * (1 - (dist - 1) / (_kFadeEnd - 1)),
  );
}

class _DropletAnimatedCounterState extends State<DropletAnimatedCounter>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  final ValueNotifier<int> _repaint = ValueNotifier<int>(0);

  _Glyphs? _glyphs;
  _Tokens? _tokens;
  List<_Column> _columns = const [];
  List<_ReelItem> _items = const [];
  String _text = '';
  num? _value;
  double _width = 0, _height = 0;
  double _lastNow = 0;
  double _timeScale = 1;
  bool _tickerActive = false, _rolling = false;
  bool _reduced = false, _visible = true, _hasLayout = false;
  int _version = 0;

  String _format(num value) =>
      widget.formatter?.call(value) ?? value.toString();

  bool get _canAnimate =>
      !_reduced && _visible && widget.duration > Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = dropletReducedMotion(context);
    _visible = TickerMode.valuesOf(context).enabled;
    _timeScale = widget.duration.inMicroseconds / (_kBaseRollMs * 1000);
    final styleChanged = _syncStyle();
    final text = _format(widget.value);
    if (!_hasLayout || styleChanged || !_canAnimate) {
      _restLayout(text);
    } else if (text != _text) {
      _roll(text);
    } else {
      _value = widget.value;
    }
  }

  @override
  void didUpdateWidget(DropletAnimatedCounter oldWidget) {
    super.didUpdateWidget(oldWidget);
    _timeScale = widget.duration.inMicroseconds / (_kBaseRollMs * 1000);
    final styleChanged = oldWidget.style != widget.style ? _syncStyle() : false;
    final text = _format(widget.value);
    if (styleChanged ||
        !_canAnimate ||
        oldWidget.duration <= Duration.zero ||
        widget.duration <= Duration.zero) {
      _restLayout(text);
      return;
    }
    if (text != _text) {
      _roll(text);
    } else {
      _value = widget.value;
    }
  }

  bool _syncStyle() {
    var style = DefaultTextStyle.of(context).style.merge(widget.style);
    if (style.fontSize == null) style = style.copyWith(fontSize: 14);
    final scaler = MediaQuery.textScalerOf(context);
    final old = _glyphs;
    if (old != null && old.style == style && old.scaler == scaler) {
      return false;
    }
    old?.dispose();
    final glyphs = _Glyphs(style, scaler);
    _glyphs = glyphs;
    final em = glyphs.em;
    final tokens = _Tokens(
      offset: _kSideOffset * em,
      sideBlur: _sideBlur(em),
      centerBlur: _kCenterBlur * em,
      anticLift: _kAnticLift * em,
      cellHeight: 1.2 * em,
    );
    _tokens = tokens;
    _height = tokens.cellHeight;
    return true;
  }

  _ReelLayout _buildLayout(String text) {
    final glyphs = _glyphs!;
    final columns = <_Column>[];
    final items = <_ReelItem>[];
    var x = 0.0;
    for (final ch in text.characters) {
      final info = _digitInfo(ch);
      if (info == null) {
        final width = glyphs.opaque(ch).width;
        items.add(_ReelItem.separator(ch, x, width));
        x += width;
      } else {
        final column = _Column(digit: info.$1, blockStart: info.$2);
        final width = glyphs.digitWidth(info.$2);
        columns.add(column);
        items.add(_ReelItem.column(column, x, width));
        x += width;
      }
    }
    return _ReelLayout(columns, items, x);
  }

  void _rest(_Column column, double digit) {
    column.pos = digit;
    column.middle = 1;
    column.spread = 1;
    column.land = null;
    column.resting = true;
  }

  void _stopTicker() {
    if (_tickerActive) {
      _ticker.stop();
      _tickerActive = false;
    }
    _lastNow = 0;
  }

  void _restLayout(String text) {
    _stopTicker();
    _rolling = false;
    final layout = _buildLayout(text);
    _columns = layout.columns;
    _items = layout.items;
    _width = layout.width;
    _text = text;
    _value = widget.value;
    for (final column in _columns) {
      _rest(column, column.digit.toDouble());
      column.done = true;
    }
    _hasLayout = true;
    _bump();
  }

  void _roll(String text) {
    final tokens = _tokens!;
    final before = _columns;
    final oldText = _text;
    final oldValue = _value;
    final dir = widget.follow && oldValue != null && widget.value < oldValue
        ? -1
        : 1;
    final oldDigits = <int>[];
    for (final ch in oldText.characters) {
      final info = _digitInfo(ch);
      if (info != null) oldDigits.add(info.$1);
    }
    final now = _tickerActive ? _lastNow : 0.0;
    final layout = _buildLayout(text);
    final cols = layout.columns;
    final scale = _timeScale;
    final stagger = _kStagger * scale;
    for (var i = 0; i < cols.length; i++) {
      final column = cols[i];
      final fromEnd = cols.length - 1 - i;
      final wasIndex = before.length - 1 - fromEnd;
      final was = wasIndex >= 0 && wasIndex < before.length
          ? before[wasIndex]
          : null;
      column.carried = was != null && !was.done;
      if (was != null &&
          column.carried &&
          was.digit == column.digit &&
          was.blockStart == column.blockStart &&
          was.start <= now) {
        column
          ..from = was.from
          ..total = was.total
          ..dir = was.dir
          ..start = was.start
          ..landAt = was.landAt
          ..landFrom = was.landFrom
          ..done = false
          ..pos = was.pos
          ..middle = was.middle
          ..spread = was.spread
          ..land = was.land
          ..resting = was.resting;
        _step(column, now, tokens);
        continue;
      }
      column.from = column.carried
          ? _mod10(was!.pos)
          : (oldDigits.length - 1 - fromEnd >= 0
                ? oldDigits[oldDigits.length - 1 - fromEnd].toDouble()
                : 0.0);
      column.dir = dir;
      column.total = _mod10((column.digit - column.from) * dir);
      // A drum caught a hair past its digit goes back to it, not all the way
      // round.
      if (column.carried && column.total > 9.5) {
        column.dir = -dir;
        column.total = 10 - column.total;
      }
      column.start = column.carried ? now : now + i * stagger;
      column.landAt = null;
      column.landFrom = null;
      column.done = !column.carried && column.from == column.digit.toDouble();
      if (column.done) {
        _rest(column, column.digit.toDouble());
        column.done = true;
      } else if (column.carried) {
        _step(column, now + 0.01, tokens);
      } else {
        _rest(column, column.from);
        column.done = false;
      }
    }
    _columns = cols;
    _items = layout.items;
    _width = layout.width;
    _text = text;
    _value = widget.value;
    _hasLayout = true;
    final running = cols.any((column) => !column.done);
    _rolling = running;
    if (running) {
      if (!_tickerActive) {
        _lastNow = 0;
        _ticker.start();
        _tickerActive = true;
      }
    } else {
      _stopTicker();
    }
    _bump();
  }

  /// One frame of one column at [t]. Returns whether it is still going.
  bool _step(_Column column, double t, _Tokens tokens) {
    if (column.done) return false;
    final scale = _timeScale;
    final stepDur = _kStepDur * scale;
    final enterDur = _kEnterMs * scale;
    final anticDur = _kAnticDur * scale;
    final landDur = _kLandDur * scale;
    final clearDur = _kClearMs * scale;
    final local = t - column.start;
    if (local <= 0) return true;
    final share = column.total > 0 ? local / (column.total * stepDur) : 1.0;
    final eased = widget.curve.transform(_clamp01(share));
    final left =
        column.total * (1 - (column.carried ? math.min(1.0, share) : eased));
    final pos = column.from + column.dir * (column.total - left);
    column.pos = pos;
    final enter = column.carried ? 1.0 : math.min(1.0, local / enterDur);
    if (column.landAt == null && left < _kLandAt) column.landAt = t;
    final since = column.landAt == null ? -1.0 : t - column.landAt!;
    if (since >= anticDur + landDur) {
      _rest(column, column.digit.toDouble());
      column.done = true;
      return false;
    }
    final middle = 1 + (_kCenterScale - 1) * enter;
    var spread = enter;
    _Land? land;
    if (since >= 0) {
      final landFrom = column.landFrom ??= _look(left, middle);
      final arrive = 1 - _smooth(since / (anticDur + landDur * _kArriveAt));
      if (since < anticDur) {
        final a = _smooth(since / anticDur);
        land = _Land(
          scale: landFrom.scale + (_kAnticScale - landFrom.scale) * a,
          lift: -tokens.anticLift * a,
          opacity: landFrom.back + (1 - landFrom.back) * a,
          arrive: arrive,
        );
      } else {
        final sp = since - anticDur;
        final sn = sp / landDur;
        final w = _wave(sn);
        land = _Land(
          scale: sn < 1 / 6
              ? 1 + (_kAnticScale - 1) * w
              : 1 - ((_kLandPeak - 1) * w) / _kWaveTrough,
          lift: -tokens.anticLift * w,
          opacity: 1,
          arrive: arrive,
        );
        spread = 1 - math.min(1.0, sp / clearDur);
      }
    }
    column
      ..resting = false
      ..middle = middle
      ..spread = spread
      ..land = land;
    return true;
  }

  void _onTick(Duration elapsed) {
    final now = elapsed.inMicroseconds / 1000.0;
    _lastNow = now;
    final tokens = _tokens;
    if (tokens == null) return;
    var running = false;
    for (final column in _columns) {
      if (!column.done && _step(column, now, tokens)) running = true;
    }
    _bump();
    if (!running) {
      _ticker.stop();
      _tickerActive = false;
      _lastNow = 0;
      if (_rolling) {
        _rolling = false;
        widget.onEnd?.call();
      }
    }
  }

  void _bump() {
    _version++;
    _repaint.value++;
  }

  Map<String, _PainterCell> _debugCells() {
    final map = <String, _PainterCell>{};
    for (var i = 0; i < _columns.length; i++) {
      map['col$i'] = _PainterCell(_columns[i].pos);
    }
    return map;
  }

  String _glyphFor(_Column column, int digit) =>
      _rolledGlyph(column.blockStart, digit);

  @override
  void dispose() {
    _ticker.stop();
    _ticker.dispose();
    _glyphs?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: _text,
    liveRegion: true,
    child: SizedBox(
      width: _width,
      height: _height,
      child: CustomPaint(
        size: Size(_width, _height),
        painter: _ReelPainter(this, _version, repaint: _repaint),
      ),
    ),
  );
}

class _ReelPainter extends CustomPainter {
  _ReelPainter(this._state, this._version, {super.repaint});

  final _DropletAnimatedCounterState _state;
  final int _version;

  /// Current drum positions, exposed for diagnostics and tests.
  Map<String, _PainterCell> get cells => _state._debugCells();

  @override
  void paint(Canvas canvas, Size size) {
    final glyphs = _state._glyphs;
    final tokens = _state._tokens;
    if (glyphs == null || tokens == null) return;

    // Separators stay put and never blur.
    for (final item in _state._items) {
      final separator = item.separator;
      if (separator == null) continue;
      final painter = glyphs.opaque(separator);
      painter.paint(
        canvas,
        Offset(
          item.x + (item.width - painter.width) / 2,
          (size.height - painter.height) / 2,
        ),
      );
    }

    for (final item in _state._items) {
      final column = item.column;
      if (column == null) continue;
      final cx = item.x + item.width / 2;
      if (column.resting) {
        final painter = glyphs.opaque(
          _state._glyphFor(column, ((column.pos.round() % 10) + 10) % 10),
        );
        painter.paint(
          canvas,
          Offset(cx - painter.width / 2, (size.height - painter.height) / 2),
        );
        continue;
      }
      final radius = tokens.offset / math.sin(_kStepAngle);
      final drawable = <_DrawCell>[];
      for (var d = 0; d < 10; d++) {
        var p = (((d - column.pos) % 10) + 10) % 10;
        if (p > 5) p -= 10;
        final dist = p.abs();
        if (dist >= _kFadeEnd) continue;
        final look = _look(dist, column.middle);
        // Upcoming digits sit above the middle, so the drum turns downward.
        var y = (p < 0 ? 1.0 : -1.0) * radius * math.sin(look.angle);
        final blur =
            (tokens.centerBlur +
                (tokens.sideBlur - tokens.centerBlur) * math.min(dist, 1)) *
            column.spread;
        final away = _clamp01((dist - 0.3) / 0.5);
        var opacity = look.back * (1 - (1 - column.spread) * away);
        var scale = look.scale;
        var z = 100 - (dist * 10).round();
        final land = column.land;
        if (land != null && d == column.digit) {
          y = y * land.arrive + land.lift;
          scale = land.scale;
          opacity = land.opacity;
          z = 200;
        }
        if (opacity < 0.001) continue;
        drawable.add(
          _DrawCell(
            digit: d,
            z: z,
            y: y,
            blur: blur,
            opacity: opacity,
            scale: scale,
          ),
        );
      }
      drawable.sort((a, b) => a.z.compareTo(b.z));
      for (final cell in drawable) {
        _paintGlyph(
          canvas,
          glyphs,
          _state._glyphFor(column, cell.digit),
          cx,
          size.height / 2 + cell.y,
          scale: cell.scale,
          blur: cell.blur,
          opacity: cell.opacity,
        );
      }
    }
  }

  void _paintGlyph(
    Canvas canvas,
    _Glyphs glyphs,
    String glyph,
    double cx,
    double cy, {
    required double scale,
    required double blur,
    required double opacity,
  }) {
    final alpha = _clamp01(opacity);
    if (alpha < 0.001) return;
    final painter = blur > 0.01
        ? glyphs.blurred(glyph, blur)
        : glyphs.opaque(glyph);
    final scaled = (scale - 1).abs() > 0.0005;
    if (alpha >= 0.999) {
      if (!scaled) {
        painter.paint(
          canvas,
          Offset(cx - painter.width / 2, cy - painter.height / 2),
        );
        return;
      }
      canvas.save();
      canvas.translate(cx, cy);
      canvas.scale(scale, scale);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
      return;
    }
    final reach = blur * 3 + 2;
    final factor = math.max(1.0, scale.abs());
    final bounds = Rect.fromCenter(
      center: Offset(cx, cy),
      width: (painter.width + reach * 2) * factor + 4,
      height: (painter.height + reach * 2) * factor + 4,
    );
    canvas.saveLayer(
      bounds,
      Paint()..color = Color.fromARGB((alpha * 255).round(), 255, 255, 255),
    );
    if (scaled) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.scale(scale, scale);
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
    } else {
      painter.paint(
        canvas,
        Offset(cx - painter.width / 2, cy - painter.height / 2),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ReelPainter oldDelegate) =>
      oldDelegate._version != _version || oldDelegate._state != _state;
}

/// One code point per character; the rolling odometer lays glyphs out
/// left-to-right like the native reference. Opaque glyphs are cached so
/// transient fade colors never pollute the cache; blurred glyphs are cached by
/// glyph and quarter-pixel sigma while a drum is turning.
class _Glyphs {
  _Glyphs(this.style, this.scaler)
    : em = scaler.scale(style.fontSize!),
      ink = style.color ?? const Color(0xff171717);

  final TextStyle style;
  final TextScaler scaler;
  final double em;
  final Color ink;
  final Map<String, TextPainter> _opaque = {};
  final Map<String, TextPainter> _blurred = {};
  final Map<int, double> _digitWidths = {};

  TextPainter _build(String glyph, {Paint? foreground}) {
    final effective = foreground == null
        ? style
        : style.copyWith(foreground: foreground);
    return TextPainter(
      text: TextSpan(text: glyph, style: effective),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
  }

  TextPainter opaque(String glyph) =>
      _opaque.putIfAbsent(glyph, () => _build(glyph));

  TextPainter blurred(String glyph, double sigma) {
    final quantized = math.max(0.0, (sigma * 10).round() / 10);
    final key = '$glyph\u0000$quantized';
    return _blurred.putIfAbsent(key, () {
      final paint = Paint()
        ..color = ink
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, quantized);
      return _build(glyph, foreground: paint);
    });
  }

  double digitWidth(int blockStart) => _digitWidths.putIfAbsent(
    blockStart,
    () => opaque(String.fromCharCode(blockStart)).width,
  );

  void dispose() {
    for (final painter in _opaque.values) {
      painter.dispose();
    }
    for (final painter in _blurred.values) {
      painter.dispose();
    }
    _opaque.clear();
    _blurred.clear();
    _digitWidths.clear();
  }
}

/// Unicode decimal-digit blocks used to roll locale digits. Each entry is the
/// code point of `0` for a contiguous run of ten decimal digits.
const List<int> _digitBlocks = [
  0x30, // Latin
  0x660, // Arabic-Indic
  0x6f0, // Extended Arabic-Indic (Persian/Urdu)
  0xff10, // Fullwidth
];

(int, int)? _digitInfo(String glyph) {
  if (glyph.length != 1) return null;
  final unit = glyph.codeUnitAt(0);
  for (final start in _digitBlocks) {
    if (unit >= start && unit < start + 10) {
      return (unit - start, start);
    }
  }
  return null;
}

String _rolledGlyph(int blockStart, int digit) =>
    String.fromCharCode(blockStart + (((digit % 10) + 10) % 10));
