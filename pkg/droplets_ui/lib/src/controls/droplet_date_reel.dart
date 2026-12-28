import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../physics/droplet_accessible_motion.dart';
import '../theme/droplet_theme.dart';

/// Calendar column order. Defaults to the active locale's short date pattern.
enum DropletDateOrder { mdy, dmy, ymd, ydm }

DropletDateOrder _localeOrder(String pattern) {
  final fields = pattern.replaceAll(RegExp("[^yMd]"), "");
  if (fields.startsWith('y')) {
    return fields.indexOf('M') < fields.indexOf('d')
        ? DropletDateOrder.ymd
        : DropletDateOrder.ydm;
  }
  return fields.startsWith('d') ? DropletDateOrder.dmy : DropletDateOrder.mdy;
}

enum DropletDateReelMode { date, time, dateAndTime }

/// Names for localized accessibility labels. Visual month/day-period labels
/// and date order come from the active intl locale, with en_US as the fallback.
enum DropletDateReelField { year, month, day, hour, minute, dayPeriod }

/// A controlled date/time picker with a projected cylindrical drum.
///
/// The caller owns [value]. User drags commit on scroll end; tapping a row,
/// arrow keys and accessibility increment/decrement commit immediately.
/// External changes and rejected selections resynchronize without emitting
/// another callback. Null [onChanged] disables all input.
///
/// Date mode accepts midnight values, time and dateAndTime accept minute
/// precision aligned to [minuteInterval]. Bounds share the value's UTC/local
/// representation and precision. Time mode stays on the value's calendar
/// day. Changing month/year clamps the day, and a selection outside the
/// allowed interval clamps to the nearest bound if the selected field is
/// preserved; otherwise that selection is unavailable. Nonexistent local wall
/// times are rejected; ambiguous times use Dart's DateTime constructor.
///
/// Unrestricted month, day, hour and minute drums wrap independently during
/// direct manipulation (no calendar carry); years, periods, restricted fields
/// and keyboard/accessibility adjustments stop at the allowed endpoints.
/// Date and time share a band whenever their localized entries fit, and
/// split into two bands on narrower layouts.
/// Provide bounded width and room for a 6.72-row-high drum per band.
/// The selection band is flat, not an optical glass surface. Reduced motion
/// keeps direct manipulation and skips decorative entrance and settling.
/// Hardware digits enter a segment, Enter confirms it; A/P selects AM/PM.
class DropletDateReel extends StatelessWidget {
  const DropletDateReel({
    super.key,
    required this.value,
    required this.onChanged,
    this.mode = DropletDateReelMode.dateAndTime,
    this.minimumDate,
    this.maximumDate,
    this.minuteInterval = 1,
    this.use24HourFormat,
    this.dateOrder,
    this.itemExtent = 36,
    this.selectionColor,
    this.semanticsLabel,
    this.fieldLabels = const {},
  });

  final DateTime value;
  final ValueChanged<DateTime>? onChanged;
  final DropletDateReelMode mode;
  final DateTime? minimumDate, maximumDate;
  final int minuteInterval;
  final bool? use24HourFormat;
  final DropletDateOrder? dateOrder;
  final double itemExtent;
  final Color? selectionColor;
  final String? semanticsLabel;
  final Map<DropletDateReelField, String> fieldLabels;

  bool get _dateOnly => mode == .date;

  DateTime _make(int y, int m, int d, [int h = 0, int minute = 0]) =>
      value.isUtc
      ? DateTime.utc(y, m, d, h, minute)
      : DateTime(y, m, d, h, minute);

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _validPrecision(DateTime date) =>
      date.second == 0 &&
      date.millisecond == 0 &&
      date.microsecond == 0 &&
      (_dateOnly
          ? date.hour == 0 && date.minute == 0
          : date.minute % minuteInterval == 0);

  int _days(int year, int month) => DateTime.utc(year, month + 1, 0).day;

  ({DateTime min, DateTime max}) _bounds() {
    if (minuteInterval <= 0 ||
        60 % minuteInterval != 0 ||
        !itemExtent.isFinite ||
        itemExtent <= 0) {
      throw ArgumentError(
        'Expected positive itemExtent and minuteInterval dividing 60.',
      );
    }
    final timeOnly = mode == .time;
    final min =
        minimumDate ??
        (timeOnly ? _make(value.year, value.month, value.day) : _make(1, 1, 1));
    final max =
        maximumDate ??
        (timeOnly
            ? _make(value.year, value.month, value.day, 23, 60 - minuteInterval)
            : _make(
                9999,
                12,
                31,
                _dateOnly ? 0 : 23,
                _dateOnly ? 0 : 60 - minuteInterval,
              ));
    for (final date in [min, max, value]) {
      if (date.isUtc != value.isUtc ||
          date.year < 1 ||
          date.year > 9999 ||
          !_validPrecision(date) ||
          (timeOnly && !_sameDay(date, value))) {
        throw ArgumentError(
          'Date reel values and bounds must share calendar/precision and UTC/local mode.',
        );
      }
    }
    if (min.isAfter(max) || value.isBefore(min) || value.isAfter(max)) {
      throw ArgumentError('Date reel value must be within the ordered bounds.');
    }
    return (min: min, max: max);
  }

  DateTime? _candidate(
    DropletDateReelField field,
    int number,
    bool twentyFour,
    DateTime min,
    DateTime max,
  ) {
    var y = value.year, m = value.month, d = value.day;
    var h = value.hour, minute = value.minute;
    switch (field) {
      case .year:
        y = number;
      case .month:
        m = number;
      case .day:
        d = number;
      case .hour:
        h = twentyFour ? number : number + (value.hour ~/ 12) * 12;
      case .minute:
        minute = number;
      case .dayPeriod:
        h = value.hour % 12 + number * 12;
    }
    d = math.min(d, _days(y, m));
    final date = _make(y, m, d, h, minute);
    if (date.year != y ||
        date.month != m ||
        date.day != d ||
        date.hour != h ||
        date.minute != minute) {
      return null;
    }
    final clamped = date.isBefore(min) ? min : (date.isAfter(max) ? max : date);
    final selected = switch (field) {
      .year => clamped.year,
      .month => clamped.month,
      .day => clamped.day,
      .hour => twentyFour ? clamped.hour : clamped.hour % 12,
      .minute => clamped.minute,
      .dayPeriod => clamped.hour ~/ 12,
    };
    return selected == number ? clamped : null;
  }

  @override
  Widget build(BuildContext context) {
    final (:min, :max) = _bounds();
    final requested =
        Localizations.maybeLocaleOf(context)?.toString() ?? 'en_US';
    final language = requested.split('_').first;
    final locale = DateFormat.localeExists(requested)
        ? requested
        : DateFormat.localeExists(language)
        ? language
        : 'en_US';
    final date = DateFormat.yMd(locale);
    final symbols = date.dateSymbols;
    final numbers = NumberFormat('0', locale);
    final padded = NumberFormat('00', locale);
    String monthLabel(int month) => (language == 'en'
        ? symbols.SHORTMONTHS
        : symbols.STANDALONEMONTHS)[month - 1];
    final twentyFour =
        use24HourFormat ??
        (MediaQuery.maybeAlwaysUse24HourFormatOf(context) ?? false);
    final enabled = onChanged != null;
    final color =
        selectionColor ??
        (DropletTheme.brightnessOf(context) == Brightness.dark
            ? const Color(0xffffffff).withValues(alpha: .10)
            : const Color(0xff000000).withValues(alpha: .05));
    // Allow scaled labels to fit each row without reducing text size.
    final extent = math.max(
      itemExtent,
      MediaQuery.textScalerOf(context).scale(18) + 12,
    );

    var order = 0;
    ({Widget child, double width}) wheel(
      DropletDateReelField field,
      int first,
      int count,
      int step,
      int selected,
      String Function(int) label, {
      required bool cyclic,
    }) {
      DateTime? target(int index) =>
          _candidate(field, first + index * step, twentyFour, min, max);
      final selectedIndex = (selected - first) ~/ step;
      // The pinned reel's columns size to the widest localized entry,
      // including 8px on either side (glass-date-reel.tsx:786-795).
      // Measure with the same font as the actual sharp drum. Use the
      // complete label domain so boundary selection doesn't resize the
      // band or remount reels while they are turning. Year labels use
      // tabular digits: the endpoints cover the longest digit count.
      final painter = TextPainter(
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: 1,
      );
      final style = DefaultTextStyle.of(context).style.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      var widest = 0.0;
      final labels = switch (field) {
        .year => [min.year, max.year],
        .month => Iterable<int>.generate(12, (i) => i + 1),
        .day => Iterable<int>.generate(31, (i) => i + 1),
        .hour => Iterable<int>.generate(twentyFour ? 24 : 12),
        .minute => Iterable<int>.generate(
          60 ~/ minuteInterval,
          (i) => i * minuteInterval,
        ),
        .dayPeriod => [0, 1],
      };
      for (final value in labels) {
        painter.text = TextSpan(text: label(value), style: style);
        painter.layout();
        widest = math.max(widest, painter.width);
      }
      painter.dispose();
      return (
        width: widest + 16,
        child: _ReelColumn(
          key: ValueKey(field),
          field: field,
          first: first,
          step: step,
          order: order++,
          cyclic: cyclic && count > 1,
          twentyFour: twentyFour,
          value: value,
          selected: selectedIndex,
          count: count,
          itemExtent: extent,
          label:
              fieldLabels[field] ??
              switch (field) {
                .year => 'Year',
                .month => 'Month',
                .day => 'Day',
                .hour => 'Hour',
                .minute => 'Minute',
                .dayPeriod => 'AM or PM',
              },
          text: (index) => label(first + index * step),
          enabled: enabled,
          canChoose: (index) {
            final next = target(index);
            return next != null && next != value;
          },
          onSelected: (index) {
            final next = target(index);
            if (next != null && next != value) onChanged?.call(next);
          },
        ),
      );
    }

    final List<DropletDateReelField> dateColumns = switch (dateOrder ??
        _localeOrder(date.pattern ?? 'M/d/y')) {
      .dmy => [DropletDateReelField.day, .month, .year],
      .mdy => [DropletDateReelField.month, .day, .year],
      .ymd => [DropletDateReelField.year, .month, .day],
      .ydm => [DropletDateReelField.year, .day, .month],
    };
    final firstMonth = value.year == min.year ? min.month : 1;
    final lastMonth = value.year == max.year ? max.month : 12;
    final firstDay = value.year == min.year && value.month == min.month
        ? min.day
        : 1;
    final lastDay = value.year == max.year && value.month == max.month
        ? max.day
        : _days(value.year, value.month);
    ({Widget child, double width}) dateWheel(DropletDateReelField field) =>
        switch (field) {
          .year => wheel(
            field,
            min.year,
            max.year - min.year + 1,
            1,
            value.year,
            numbers.format,
            cyclic: false,
          ),
          .month => wheel(
            field,
            firstMonth,
            lastMonth - firstMonth + 1,
            1,
            value.month,
            monthLabel,
            cyclic: firstMonth == 1 && lastMonth == 12,
          ),
          .day => wheel(
            field,
            firstDay,
            lastDay - firstDay + 1,
            1,
            value.day,
            numbers.format,
            cyclic: firstDay == 1 && lastDay == _days(value.year, value.month),
          ),
          _ => throw StateError('Invalid date field'),
        };
    final firstHour = _sameDay(value, min) ? min.hour : 0;
    final lastHour = _sameDay(value, max) ? max.hour : 23;
    final periodStart = twentyFour ? 0 : (value.hour ~/ 12) * 12;
    final reelFirstHour = math.max(firstHour, periodStart) - periodStart;
    final reelLastHour =
        math.min(lastHour, periodStart + (twentyFour ? 23 : 11)) - periodStart;
    final firstMinute = _sameDay(value, min) && value.hour == min.hour
        ? min.minute
        : 0;
    final lastMinute = _sameDay(value, max) && value.hour == max.hour
        ? max.minute
        : 60 - minuteInterval;
    ({Widget child, double width}) hourWheel() => wheel(
      .hour,
      reelFirstHour,
      reelLastHour - reelFirstHour + 1,
      1,
      value.hour - periodStart,
      (n) => twentyFour ? padded.format(n) : numbers.format(n == 0 ? 12 : n),
      cyclic: reelFirstHour == 0 && reelLastHour == (twentyFour ? 23 : 11),
    );
    ({Widget child, double width}) minuteWheel() => wheel(
      .minute,
      firstMinute,
      (lastMinute - firstMinute) ~/ minuteInterval + 1,
      minuteInterval,
      value.minute,
      padded.format,
      cyclic: firstMinute == 0 && lastMinute == 60 - minuteInterval,
    );
    ({Widget child, double width}) periodWheel() => wheel(
      .dayPeriod,
      firstHour ~/ 12,
      lastHour ~/ 12 - firstHour ~/ 12 + 1,
      1,
      value.hour ~/ 12,
      (n) => n == 0 ? symbols.AMPMS[0] : symbols.AMPMS[1],
      cyclic: false,
    );
    final periodFirst =
        DateFormat.jm(locale).pattern?.trimLeft().startsWith('a') ?? false;
    double bandWidth(List<({Widget child, double width})> columns) =>
        columns.fold(0.0, (width, column) => width + column.width);
    Widget band(
      List<({Widget child, double width})> columns,
      double available,
    ) {
      final natural = bandWidth(columns);
      final width = math.min(available, natural);
      final scale = width / natural;
      return SizedBox(
        width: width,
        height: extent * 2 * _ReelGeometry.radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: Center(
                child: Container(
                  height: extent,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                for (final column in columns)
                  SizedBox(
                    key: column.child.key,
                    width: column.width * scale,
                    child: column.child,
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticsLabel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              order = 0;
              final dates = [
                if (mode != .time)
                  for (final field in dateColumns) dateWheel(field),
              ];
              final times = [
                if (mode != .date) ...[
                  if (!twentyFour && periodFirst) periodWheel(),
                  hourWheel(),
                  minuteWheel(),
                  if (!twentyFour && !periodFirst) periodWheel(),
                ],
              ];
              final combined = [...dates, ...times];
              if (mode == .dateAndTime &&
                  constraints.maxWidth >= bandWidth(combined)) {
                return band(combined, constraints.maxWidth);
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dates.isNotEmpty) band(dates, constraints.maxWidth),
                  if (times.isNotEmpty) band(times, constraints.maxWidth),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// Pinned DATE_REEL geometry and engine.ts near-critical spring.
abstract final class _ReelGeometry {
  static const row = 36.0, angle = math.pi / 9, radius = 3.36;
  static const depth = 4.0, fade = 1.5, drag = 42.0, friction = 3.0;
  static const spring = 17.5, set = 12.75, wheel = 60.0, wheelSpring = 52.5;
  static const stagger = .07, intro = 6, revealDuration = .36, revealTurn = .12;

  static double stretch(double offset) =>
      offset.sign * 3 * (1 - 1 / (offset.abs() * .5 / 3 + 1));
}

enum _ReelMotion { rest, drag, glide, spring, wheel }

class _ReelColumn extends StatefulWidget {
  const _ReelColumn({
    super.key,
    required this.field,
    required this.first,
    required this.step,
    required this.order,
    required this.cyclic,
    required this.twentyFour,
    required this.value,
    required this.selected,
    required this.count,
    required this.itemExtent,
    required this.label,
    required this.text,
    required this.enabled,
    required this.canChoose,
    required this.onSelected,
  });

  final DropletDateReelField field;
  final DateTime value;
  final int first, step, order, selected, count;
  final double itemExtent;
  final String label;
  final String Function(int) text;
  final bool enabled, cyclic, twentyFour;
  final bool Function(int) canChoose;
  final ValueChanged<int> onSelected;

  @override
  State<_ReelColumn> createState() => _ReelColumnState();
}

class _ReelColumnState extends State<_ReelColumn>
    with SingleTickerProviderStateMixin {
  final _focus = FocusNode();
  late final Ticker _ticker;
  late double _position = widget.selected.toDouble();
  late double _target = _position;
  double _velocity = 0, _omega = _ReelGeometry.spring;
  double _rate = _ReelGeometry.friction, _wait = 0, _wheelIdle = 0;
  double _dragOrigin = 0, _dragDistance = 0;
  double _reveal = 1, _introElapsed = 0;
  _ReelMotion _motion = .rest;
  Duration _last = Duration.zero;
  bool _reduced = false, _introduced = false, _introPlaying = false;
  bool _commitOnRest = false, _focused = false, _pointerFocus = false;
  int _epoch = 0;
  int? _requested;
  int? _dragPointer;
  final _samples = <({Duration time, double y})>[];
  Duration? _releasedAt;
  Timer? _typing;
  String _digits = '';

  double get _dragPixels =>
      widget.itemExtent * _ReelGeometry.drag / _ReelGeometry.row;
  double get _wheelPixels =>
      widget.itemExtent * _ReelGeometry.wheel / _ReelGeometry.row;

  int _index(int n) =>
      widget.cyclic ? n % widget.count : n.clamp(0, widget.count - 1).toInt();

  // JavaScript's Math.round chooses the upper entry at an exact half row.
  int _round(double n) => (n + .5).floor();

  double _land(double position) => widget.cyclic
      ? _round(position).toDouble()
      : _round(position).clamp(0, widget.count - 1).toDouble();

  double _nearest(int index) {
    if (!widget.cyclic) return index.toDouble();
    final n = widget.count;
    return (index + _round((_position - index) / n) * n).toDouble();
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _target = _position;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = dropletReducedMotion(context);
    if (_introduced && reduced && !_reduced) {
      _interrupt();
      _position = _target = widget.selected.toDouble();
    }
    _reduced = reduced;
    if (_introduced) return;
    _introduced = true;
    if (_reduced || !widget.enabled || widget.count <= 1) return;
    final to = widget.selected.toDouble();
    final distance = _ReelGeometry.intro + widget.order;
    var from = to - distance;
    if (!widget.cyclic && from < 0) {
      from = to + distance < widget.count
          ? to + distance
          : to == 0
          ? math.min(widget.count - 1, 1).toDouble()
          : 0.0;
    }
    _position = from;
    _target = to;
    _motion = .glide;
    _rate = _ReelGeometry.friction;
    _wait = widget.order * _ReelGeometry.stagger + _ReelGeometry.revealTurn;
    _introPlaying = true;
    _reveal = 0;
    _wake();
  }

  @override
  void didUpdateWidget(_ReelColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    final domainChanged =
        oldWidget.first != widget.first ||
        oldWidget.step != widget.step ||
        oldWidget.count != widget.count ||
        oldWidget.cyclic != widget.cyclic;
    if (domainChanged || oldWidget.enabled != widget.enabled) {
      // An index may represent another value after a calendar-domain change.
      _interrupt();
      _position = _target = widget.selected.toDouble();
      return;
    }
    if (oldWidget.value == widget.value &&
        oldWidget.selected == widget.selected) {
      return;
    }
    if (_requested == widget.selected) {
      _requested = null;
      return;
    }
    if (oldWidget.selected == widget.selected &&
        !_commitOnRest &&
        _motion != .drag) {
      return;
    }
    final velocity = _motion == .drag ? 0.0 : _velocity;
    _interrupt();
    _velocity = velocity;
    _settle(
      _nearest(widget.selected),
      omega: _ReelGeometry.set,
      wait: widget.order * _ReelGeometry.stagger,
    );
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _stop() {
    _ticker.stop();
    _last = Duration.zero;
  }

  void _interrupt() {
    _epoch++;
    _requested = null;
    _typing?.cancel();
    _digits = '';
    _introPlaying = false;
    _reveal = 1;
    _motion = .rest;
    _commitOnRest = false;
    _velocity = 0;
    _wait = 0;
    _stop();
  }

  void _settle(
    double target, {
    bool commit = false,
    double omega = _ReelGeometry.spring,
    double wait = 0,
  }) {
    _target = target;
    _omega = omega;
    _wait = wait;
    _commitOnRest = commit;
    _motion = .spring;
    if (_reduced || (_position - _target).abs() < .00001 && _velocity == 0) {
      _finish();
    } else {
      _wake();
    }
  }

  void _finish() {
    final commit = _commitOnRest;
    final index = _index(_target.round());
    _position = _target = index.toDouble();
    _motion = .rest;
    _velocity = 0;
    _commitOnRest = false;
    if (!_introPlaying) _stop();
    if (commit) _emit(index);
  }

  void _emit(int index) {
    if (!widget.enabled) return;
    if (index != widget.selected && widget.canChoose(index)) {
      _requested = index;
      widget.onSelected(index);
    }
    // The parent owns the value. A rejected selection restores the drum.
    final epoch = _epoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || epoch != _epoch) return;
      _requested = null;
      if (_index(_target.round()) != widget.selected) {
        _velocity = 0;
        _settle(_nearest(widget.selected), omega: _ReelGeometry.set);
        if (mounted) setState(() {});
      }
    });
  }

  // The pinned engine treats zeta > .9995 as critically damped (both 1.04
  // and 1.18). Use absolute sub-row termination to avoid large-year snapping.
  bool _springStep(double target, double omega, double dt) {
    final d = _position - target;
    final b = _velocity + omega * d;
    final e = math.exp(-omega * dt);
    _position = target + (d + b * dt) * e;
    _velocity = (_velocity - omega * b * dt) * e;
    return (_position - target).abs() >= .0005 || _velocity.abs() >= .005;
  }

  void _tick(Duration elapsed) {
    final dt = math.min(
      .05,
      math.max(0.0, (elapsed - _last).inMicroseconds / 1000000),
    );
    _last = elapsed;
    if (_introPlaying) {
      _introElapsed += dt;
      final t =
          ((_introElapsed - widget.order * _ReelGeometry.stagger) /
                  _ReelGeometry.revealDuration)
              .clamp(0.0, 1.0)
              .toDouble();
      _reveal = const Cubic(.22, 1, .36, 1).transform(t);
      if (t == 1) _introPlaying = false;
    }
    if (_motion != .rest && _motion != .drag) {
      if (_wait > 0) {
        _wait -= dt;
      } else if (_motion == .wheel) {
        _wheelIdle += dt;
        if (_wheelIdle > .15) _target = _land(_target);
        final moving = _reduced
            ? false
            : _springStep(_target, _ReelGeometry.wheelSpring, dt);
        if (_reduced) _position = _target;
        if (!moving && _wheelIdle > .15) _finish();
      } else if (_reduced) {
        _finish();
      } else if (_motion == .glide) {
        final left = (_target - _position) * math.exp(-_rate * dt);
        _position = _target - left;
        _velocity = _rate * left;
        if (left.abs() < .002) _finish();
      } else if (!_springStep(_target, _omega, dt)) {
        _finish();
      }
    }
    if (_motion == .rest && !_introPlaying) _stop();
    if (mounted) setState(() {});
  }

  void _focusFromPointer() {
    _pointerFocus = true;
    _focus.requestFocus();
  }

  void _startDrag(DragStartDetails details) {
    if (!widget.enabled) return;
    // The raw primary press already caught the drum at its displayed phase.
    // Do not restart the origin when the vertical recognizer wins the arena.
    if (_motion == .drag) return;
    _focusFromPointer();
    _interrupt();
    _dragOrigin = _position;
    _dragDistance = 0;
    _motion = .drag;
    setState(() {});
  }

  void _pointerDown(PointerDownEvent event) {
    if (!widget.enabled ||
        _dragPointer != null ||
        event.buttons != kPrimaryButton) {
      return;
    }
    _dragPointer = event.pointer;
    _releasedAt = null;
    _samples
      ..clear()
      ..add((time: event.timeStamp, y: event.position.dy));
    // Reference pointerdown catches an already turning drum immediately,
    // including the interval before the drag recognizer crosses its slop.
    _focusFromPointer();
    _interrupt();
    _dragOrigin = _position;
    _dragDistance = 0;
    _motion = .drag;
    setState(() {});
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _dragPointer) return;
    _samples.add((time: event.timeStamp, y: event.position.dy));
    if (_samples.length > 8) _samples.removeAt(0);
  }

  void _pointerEnd(PointerEvent event) {
    if (event.pointer != _dragPointer) return;
    _releasedAt = event.timeStamp;
    _dragPointer = null;
    if (event is PointerCancelEvent) {
      // A recognizer may report an end rather than a cancel after winning
      // the arena. Raw cancellation must never commit a landed row.
      _cancelDrag();
      return;
    }
    // The tap/drag recognizers may finish before or after this raw listener.
    // If neither owns the release (e.g. an ancestor won the arena), restore
    // the controlled selection instead of leaving a caught drum stranded.
    final epoch = _epoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          epoch == _epoch &&
          _dragPointer == null &&
          _motion == .drag) {
        _cancelDrag();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  double _releaseVelocity(DragEndDetails details) {
    final now = _releasedAt;
    if (now != null &&
        _samples.length >= 2 &&
        _samples.last.time > _samples.first.time) {
      final recent = _samples
          .where(
            (sample) => now - sample.time < const Duration(milliseconds: 60),
          )
          .toList();
      if (recent.length < 2) return 0;
      final span = (recent.last.time - recent.first.time).inMicroseconds / 1e6;
      return span > .004
          ? -(recent.last.y - recent.first.y) / _dragPixels / span
          : 0;
    }
    // Flutter's recognizer estimate covers platforms that omit timestamps.
    return -(details.primaryVelocity ?? 0) / _dragPixels;
  }

  void _updateDrag(DragUpdateDetails details) {
    if (_motion != .drag) return;
    _dragDistance += details.delta.dy;
    final raw = _dragOrigin - _dragDistance / _dragPixels;
    final last = (widget.count - 1).toDouble();
    _position = widget.cyclic
        ? raw
        : raw < 0
        ? _ReelGeometry.stretch(raw)
        : raw > last
        ? last + _ReelGeometry.stretch(raw - last)
        : raw;
    setState(() {});
  }

  void _endDrag(DragEndDetails details) {
    if (_motion != .drag) return;
    final v = _releaseVelocity(details);
    _velocity = _reduced ? 0 : v;
    final past =
        !widget.cyclic && (_position < 0 || _position > widget.count - 1);
    if (!_reduced && !past && v.abs() > .5) {
      final target = _land(_position + v / _ReelGeometry.friction);
      final rate = v / (target - _position);
      if (rate > 1 && rate < 8) {
        _target = target;
        _rate = rate;
        _motion = .glide;
        _commitOnRest = true;
        _wake();
      } else {
        _settle(target, commit: true);
      }
    } else {
      _settle(_land(_position), commit: true);
    }
    setState(() {});
  }

  void _cancelDrag() {
    if (_motion != .drag) return;
    _velocity = 0;
    _settle(_nearest(widget.selected));
    setState(() {});
  }

  void _tap(TapUpDetails details) {
    _focusFromPointer();
    _interrupt();
    final radius = _ReelGeometry.radius * widget.itemExtent;
    final y = ((details.localPosition.dy - radius) / radius)
        .clamp(-1.0, 1.0)
        .toDouble();
    final rows = math.asin(y) / _ReelGeometry.angle;
    _settle(_land(_position + rows), commit: true);
    setState(() {});
  }

  void _scroll(PointerSignalEvent event) {
    if (!widget.enabled ||
        event is! PointerScrollEvent ||
        event.scrollDelta.dy == 0) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (signal) {
      if (!mounted || !widget.enabled) return;
      final delta = (signal as PointerScrollEvent).scrollDelta.dy;
      if (_motion != .wheel) {
        final velocity = _velocity;
        _interrupt();
        _velocity = velocity;
        _target = _position;
      }
      _motion = .wheel;
      _commitOnRest = true;
      _wheelIdle = 0;
      _target += delta / _wheelPixels;
      if (!widget.cyclic) {
        _target = _target.clamp(0.0, (widget.count - 1).toDouble()).toDouble();
      }
      _wake();
      setState(() {});
    });
  }

  bool _canChoose(int index) =>
      widget.enabled &&
      index >= 0 &&
      index < widget.count &&
      widget.canChoose(index);

  void _chooseNow(int index) {
    if (!_canChoose(index)) return;
    _interrupt();
    _settle(_nearest(index));
    _emit(index);
    setState(() {});
  }

  // Hardware segment input without a hidden EditableText competing with
  // direct manipulation or summoning the phone keyboard during a drag.
  int? _digit(String? character) {
    if (character == null || character.runes.length != 1) return null;
    final c = character.runes.single;
    for (final zero in [0x30, 0x660, 0x6f0, 0x966, 0xff10]) {
      if (c >= zero && c <= zero + 9) return c - zero;
    }
    return null;
  }

  void _submitDigits() {
    _typing?.cancel();
    final entered = int.tryParse(_digits);
    _digits = '';
    if (entered == null || !widget.enabled) {
      if (mounted) setState(() {});
      return;
    }
    final number = widget.field == .hour && !widget.twentyFour && entered == 12
        ? 0
        : entered;
    final index = ((number - widget.first) / widget.step).round();
    if (widget.field == .minute && number >= 0 && number <= 59) {
      _chooseNow(index.clamp(0, widget.count - 1).toInt());
    } else if (number >= widget.first &&
        number <= widget.first + (widget.count - 1) * widget.step) {
      _chooseNow(index);
    }
    if (mounted) setState(() {});
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (!widget.enabled || event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final delta = switch (key) {
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.pageDown => widget.field == .year ? 5 : 3,
      LogicalKeyboardKey.pageUp => widget.field == .year ? -5 : -3,
      _ => 0,
    };
    if (delta != 0 ||
        key == LogicalKeyboardKey.home ||
        key == LogicalKeyboardKey.end) {
      _pointerFocus = false;
      _typing?.cancel();
      _digits = '';
      final index = key == LogicalKeyboardKey.home
          ? 0
          : key == LogicalKeyboardKey.end
          ? widget.count - 1
          : (widget.selected + delta).clamp(0, widget.count - 1).toInt();
      _chooseNow(index);
      setState(() {});
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter && _digits.isNotEmpty) {
      _submitDigits();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _digits.isNotEmpty) {
      _typing?.cancel();
      setState(() => _digits = '');
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace && _digits.isNotEmpty) {
      setState(() => _digits = _digits.substring(0, _digits.length - 1));
      return KeyEventResult.handled;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (widget.field == .dayPeriod) {
      final c = event.character?.toLowerCase();
      if (c == 'a' || c == 'p') {
        _pointerFocus = false;
        _chooseNow((c == 'a' ? 0 : 1) - widget.first);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final digit = _digit(event.character);
    if (digit == null) return KeyEventResult.ignored;
    final previous = _digits;
    _interrupt();
    _position = _target = widget.selected.toDouble();
    _pointerFocus = false;
    _digits = '$previous$digit';
    final width = widget.field == .year ? 4 : 2;
    if (_digits.length >= width) {
      _submitDigits();
    } else {
      _typing = Timer(const Duration(milliseconds: 800), _submitDigits);
      setState(() {});
    }
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    _typing?.cancel();
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canIncrease = _canChoose(widget.selected + 1);
    final canDecrease = _canChoose(widget.selected - 1);
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    return Focus(
      focusNode: _focus,
      canRequestFocus: widget.enabled,
      includeSemantics: false,
      onFocusChange: (focused) {
        if (!mounted) return;
        if (!focused) {
          _typing?.cancel();
          _digits = '';
          _pointerFocus = false;
        }
        setState(() => _focused = focused);
      },
      onKeyEvent: _key,
      child: Semantics(
        container: true,
        label: widget.label,
        value: widget.text(widget.selected),
        enabled: widget.enabled,
        focusable: widget.enabled,
        focused: _focused,
        increasedValue: canIncrease ? widget.text(widget.selected + 1) : null,
        decreasedValue: canDecrease ? widget.text(widget.selected - 1) : null,
        onIncrease: canIncrease ? () => _chooseNow(widget.selected + 1) : null,
        onDecrease: canDecrease ? () => _chooseNow(widget.selected - 1) : null,
        child: ExcludeSemantics(
          child: MouseRegion(
            cursor: !widget.enabled
                ? SystemMouseCursors.basic
                : _motion == .drag
                ? SystemMouseCursors.grabbing
                : SystemMouseCursors.grab,
            child: Listener(
              onPointerDown: _pointerDown,
              onPointerMove: _pointerMove,
              onPointerUp: _pointerEnd,
              onPointerCancel: _pointerEnd,
              onPointerSignal: _scroll,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                dragStartBehavior: DragStartBehavior.down,
                onTapUp: widget.enabled ? _tap : null,
                onVerticalDragStart: widget.enabled ? _startDrag : null,
                onVerticalDragUpdate: widget.enabled ? _updateDrag : null,
                onVerticalDragEnd: widget.enabled ? _endDrag : null,
                onVerticalDragCancel: widget.enabled ? _cancelDrag : null,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: _focused && !_pointerFocus
                        ? Border.all(color: const Color(0xFF3291FF), width: 2)
                        : null,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: RepaintBoundary(
                    child: CustomPaint(
                      key: ValueKey(
                        'liquid-date-reel-drum-${widget.field.name}',
                      ),
                      painter: _DrumPainter(
                        position: _position,
                        extent: widget.itemExtent,
                        count: widget.count,
                        cyclic: widget.cyclic,
                        text: widget.text,
                        ink: dark
                            ? const Color(0xffffffff)
                            : const Color(0xFF171717),
                        faint: dark
                            ? const Color(0xFFA3A3A3)
                            : const Color(0xFF737373),
                        alpha: _reveal * (widget.enabled ? 1 : .5),
                        direction: Directionality.of(context),
                        scaler: MediaQuery.textScalerOf(context),
                        locale: Localizations.maybeLocaleOf(context),
                        style: DefaultTextStyle.of(context).style,
                        digits: _digits,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Eleven candidate nodes, with a sharp copy clipped to the selection band.
/// y = R sin(theta), sx = D/(D+R(1-cos(theta))), sy = sx cos(theta).
class _DrumPainter extends CustomPainter {
  const _DrumPainter({
    required this.position,
    required this.extent,
    required this.count,
    required this.cyclic,
    required this.text,
    required this.ink,
    required this.faint,
    required this.alpha,
    required this.direction,
    required this.scaler,
    required this.locale,
    required this.style,
    required this.digits,
  });

  final double position, extent, alpha;
  final int count;
  final bool cyclic;
  final String Function(int) text;
  final Color ink, faint;
  final TextDirection direction;
  final TextScaler scaler;
  final Locale? locale;
  final TextStyle style;
  final String digits;

  void _row(Canvas canvas, Size size, int index, double radius, bool sharp) {
    if (!cyclic && (index < 0 || index >= count)) return;
    final theta = (index - position) * _ReelGeometry.angle;
    if (theta.abs() >= math.pi / 2 - .001) return;
    final cos = math.cos(theta);
    final perspective = _ReelGeometry.depth / (_ReelGeometry.depth + 1 - cos);
    final rowY = radius * math.sin(theta);
    final halfRow = extent / 2 * perspective * cos;
    if (sharp && rowY.abs() - halfRow >= extent / 2) return;
    if (!sharp && rowY.abs() + halfRow <= extent / 2) return;
    final opacity = sharp ? alpha : alpha * math.pow(cos, _ReelGeometry.fade);
    final color = (sharp ? ink : faint).withValues(alpha: opacity.toDouble());
    final label = sharp && digits.isNotEmpty && index == (position + .5).floor()
        ? digits
        : text(index % count);
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: style.copyWith(
          fontSize: 18,
          fontWeight: sharp ? FontWeight.w500 : FontWeight.w400,
          fontFeatures: const [FontFeature.tabularFigures()],
          color: color,
        ),
      ),
      textDirection: direction,
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: math.max(0.0, size.width - 16));
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2 + rowY);
    canvas.scale(perspective, perspective * cos);
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
    painter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0 || size.isEmpty) return;
    final center = size.height / 2;
    final radius = extent * _ReelGeometry.radius;
    final base = (position + .5).floor();
    final band = Rect.fromLTWH(0, center - extent / 2, size.width, extent);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // The band is painted once across all reels by the parent.
    canvas.save();
    canvas.clipPath(
      Path()
        ..addRect(Rect.fromLTRB(0, 0, size.width, band.top))
        ..addRect(Rect.fromLTRB(0, band.bottom, size.width, size.height)),
    );
    for (var k = -5; k <= 5; k++) {
      _row(canvas, size, base + k, radius, false);
    }
    canvas.restore();
    canvas.save();
    canvas.clipRect(band);
    for (var k = -5; k <= 5; k++) {
      _row(canvas, size, base + k, radius, true);
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DrumPainter oldDelegate) =>
      position != oldDelegate.position ||
      extent != oldDelegate.extent ||
      count != oldDelegate.count ||
      cyclic != oldDelegate.cyclic ||
      text != oldDelegate.text ||
      ink != oldDelegate.ink ||
      faint != oldDelegate.faint ||
      alpha != oldDelegate.alpha ||
      direction != oldDelegate.direction ||
      scaler != oldDelegate.scaler ||
      locale != oldDelegate.locale ||
      style != oldDelegate.style ||
      digits != oldDelegate.digits;
}
