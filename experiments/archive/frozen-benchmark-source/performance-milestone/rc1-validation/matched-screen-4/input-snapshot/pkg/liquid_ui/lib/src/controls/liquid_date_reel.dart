import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoLocalizations,
        DefaultCupertinoLocalizations,
        DatePickerDateOrder;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

export 'package:cupertino_ui/cupertino_ui.dart' show DatePickerDateOrder;

enum LiquidDateReelMode { date, time, dateAndTime }

/// Names for localized accessibility labels. Visual month/day-period labels
/// and date order come from the application's Cupertino localizations.
enum LiquidDateReelField { year, month, day, hour, minute, dayPeriod }

/// A controlled date/time picker using native, lazy, fixed-extent wheels.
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
/// Wheels are bounded (no wrap/carry); each builds visible rows lazily. The
/// dateAndTime mode puts date and time on separate rows for narrow screens.
/// Provide bounded width and enough vertical space (or a scrolling parent)
/// for five visible rows per band at the current text scale.
/// The original selection band is flat, not an optical glass surface.
/// Native direct manipulation remains available under reduced motion; there
/// is no decorative entrance or programmatic scrolling animation.
class LiquidDateReel extends StatelessWidget {
  const LiquidDateReel({
    super.key,
    required this.value,
    required this.onChanged,
    this.mode = LiquidDateReelMode.dateAndTime,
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
  final LiquidDateReelMode mode;
  final DateTime? minimumDate, maximumDate;
  final int minuteInterval;
  final bool? use24HourFormat;
  final DatePickerDateOrder? dateOrder;
  final double itemExtent;
  final Color? selectionColor;
  final String? semanticsLabel;
  final Map<LiquidDateReelField, String> fieldLabels;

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
    LiquidDateReelField field,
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
    final local =
        Localizations.of<CupertinoLocalizations>(
          context,
          CupertinoLocalizations,
        ) ??
        const DefaultCupertinoLocalizations();
    final twentyFour =
        use24HourFormat ??
        (MediaQuery.maybeOf(context)?.alwaysUse24HourFormat ?? false);
    final enabled = onChanged != null;
    final color =
        selectionColor ??
        Theme.of(context).colorScheme.onSurface.withValues(alpha: .08);
    // Allow scaled labels to fit each row without reducing text size.
    final extent = math.max(
      itemExtent,
      MediaQuery.textScalerOf(context).scale(18) + 12,
    );

    Widget wheel(
      LiquidDateReelField field,
      int first,
      int count,
      int step,
      int selected,
      String Function(int) label,
      int flex,
    ) {
      DateTime? target(int index) =>
          _candidate(field, first + index * step, twentyFour, min, max);
      final selectedIndex = (selected - first) ~/ step;
      return Expanded(
        key: ValueKey(field),
        flex: flex,
        child: _ReelColumn(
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

    final List<LiquidDateReelField> dateColumns = switch (dateOrder ??
        local.datePickerDateOrder) {
      .dmy => [LiquidDateReelField.day, .month, .year],
      .mdy => [LiquidDateReelField.month, .day, .year],
      .ymd => [LiquidDateReelField.year, .month, .day],
      .ydm => [LiquidDateReelField.year, .day, .month],
    };
    final firstMonth = value.year == min.year ? min.month : 1;
    final lastMonth = value.year == max.year ? max.month : 12;
    final firstDay = value.year == min.year && value.month == min.month
        ? min.day
        : 1;
    final lastDay = value.year == max.year && value.month == max.month
        ? max.day
        : _days(value.year, value.month);
    Widget dateWheel(LiquidDateReelField field) => switch (field) {
      .year => wheel(
        field,
        min.year,
        max.year - min.year + 1,
        1,
        value.year,
        local.datePickerYear,
        2,
      ),
      .month => wheel(
        field,
        firstMonth,
        lastMonth - firstMonth + 1,
        1,
        value.month,
        local.datePickerMonth,
        3,
      ),
      .day => wheel(
        field,
        firstDay,
        lastDay - firstDay + 1,
        1,
        value.day,
        local.datePickerDayOfMonth,
        2,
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
    Widget hourWheel() => wheel(
      .hour,
      reelFirstHour,
      reelLastHour - reelFirstHour + 1,
      1,
      value.hour - periodStart,
      (n) => local.datePickerHour(!twentyFour && n == 0 ? 12 : n),
      2,
    );
    Widget minuteWheel() => wheel(
      .minute,
      firstMinute,
      (lastMinute - firstMinute) ~/ minuteInterval + 1,
      minuteInterval,
      value.minute,
      local.datePickerMinute,
      2,
    );
    Widget periodWheel() => wheel(
      .dayPeriod,
      firstHour ~/ 12,
      lastHour ~/ 12 - firstHour ~/ 12 + 1,
      1,
      value.hour ~/ 12,
      (n) => n == 0
          ? local.anteMeridiemAbbreviation
          : local.postMeridiemAbbreviation,
      2,
    );
    final periodFirst = switch (local.datePickerDateTimeOrder) {
      .date_dayPeriod_time || .dayPeriod_time_date => true,
      _ => false,
    };
    Widget band(List<Widget> columns) => SizedBox(
      height: extent * 5,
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
          Row(children: columns),
        ],
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticsLabel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (mode != .time)
            band([for (final field in dateColumns) dateWheel(field)]),
          if (mode != .date)
            band([
              if (!twentyFour && periodFirst) periodWheel(),
              hourWheel(),
              minuteWheel(),
              if (!twentyFour && !periodFirst) periodWheel(),
            ]),
        ],
      ),
    );
  }
}

class _ReelColumn extends StatefulWidget {
  const _ReelColumn({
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

  final DateTime value;
  final int selected, count;
  final double itemExtent;
  final String label;
  final String Function(int) text;
  final bool enabled;
  final bool Function(int) canChoose;
  final ValueChanged<int> onSelected;

  @override
  State<_ReelColumn> createState() => _ReelColumnState();
}

class _ReelColumnState extends State<_ReelColumn> {
  late final FixedExtentScrollController _controller;
  final _focus = FocusNode();
  bool _syncPending = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _controller = FixedExtentScrollController(
      initialItem: widget.selected,
      keepScrollOffset: false,
    );
  }

  @override
  void didUpdateWidget(_ReelColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value ||
        oldWidget.count != widget.count ||
        oldWidget.selected != widget.selected ||
        oldWidget.itemExtent != widget.itemExtent ||
        oldWidget.enabled != widget.enabled) {
      _sync();
    }
  }

  void _sync() {
    if (_syncPending) return;
    _syncPending = true;
    // A scroll notification can arrive after layout. Reconcile only after
    // the next frame, giving the parent's controlled value time to rebuild.
    WidgetsBinding.instance.scheduleFrameCallback((_) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          if (_controller.hasClients &&
              (_controller.selectedItem != widget.selected ||
                  _controller.position.isScrollingNotifier.value ||
                  _controller.offset != widget.selected * widget.itemExtent)) {
            _controller.jumpToItem(widget.selected);
          }
        } finally {
          _syncPending = false;
        }
      });
    });
  }

  void _choose(int index) {
    if (_syncPending || !widget.enabled) return;
    if (index < 0 || index >= widget.count) return;
    if (index == widget.selected) return;
    _sync();
    if (widget.canChoose(index)) widget.onSelected(index);
  }

  bool _canStep(int delta) {
    final index = widget.selected + delta;
    return widget.enabled &&
        index >= 0 &&
        index < widget.count &&
        widget.canChoose(index);
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canIncrease = _canStep(1), canDecrease = _canStep(-1);
    return Focus(
      focusNode: _focus,
      canRequestFocus: widget.enabled,
      includeSemantics: false,
      onFocusChange: (value) => setState(() => _focused = value),
      onKeyEvent: (node, event) {
        if (!widget.enabled || event is KeyUpEvent) {
          return KeyEventResult.ignored;
        }
        final delta = switch (event.logicalKey) {
          LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.arrowRight => 1,
          LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowLeft => -1,
          _ => 0,
        };
        if (delta == 0) return KeyEventResult.ignored;
        if (_canStep(delta)) _choose(widget.selected + delta);
        return KeyEventResult.handled;
      },
      child: Semantics(
        container: true,
        label: widget.label,
        value: widget.text(widget.selected),
        enabled: widget.enabled,
        focusable: widget.enabled,
        focused: _focused,
        increasedValue: canIncrease ? widget.text(widget.selected + 1) : null,
        decreasedValue: canDecrease ? widget.text(widget.selected - 1) : null,
        onIncrease: canIncrease ? () => _choose(widget.selected + 1) : null,
        onDecrease: canDecrease ? () => _choose(widget.selected - 1) : null,
        child: ExcludeSemantics(
          child: AbsorbPointer(
            absorbing: !widget.enabled,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: _focused
                    ? Border.all(color: Theme.of(context).colorScheme.primary)
                    : null,
                borderRadius: BorderRadius.circular(8),
              ),
              child: ListWheelScrollView.useDelegate(
                controller: _controller,
                physics: const FixedExtentScrollPhysics(),
                itemExtent: widget.itemExtent,
                diameterRatio: 1.5,
                overAndUnderCenterOpacity: .45,
                changeReportingBehavior: ChangeReportingBehavior.onScrollEnd,
                onSelectedItemChanged: _choose,
                childDelegate: ListWheelChildBuilderDelegate(
                  childCount: widget.count,
                  builder: (context, index) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _focus.requestFocus();
                      _choose(index);
                    },
                    child: Center(
                      child: Text(
                        widget.text(index),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18),
                      ),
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
