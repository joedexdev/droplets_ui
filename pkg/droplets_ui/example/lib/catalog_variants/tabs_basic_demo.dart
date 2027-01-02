import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'tab_bar_support.dart';

const _distance = <String, num>{
  'Day': 8.4,
  'Week': 52.1,
  'Month': 214,
  'Year': 2480,
};
const _periods = ['Day', 'Week', 'Month', 'Year'];

const _focusRing = Color(0xFF3291FF);

// Upstream FROSTED.shadow.control (glass-surface.tsx): for shorter <= 64 px
// (48 px lg and 36 px sm), y = 7, sigma = 2.2, alpha = 0.012.
// Flutter BoxShadow.blurRadius = (sigma - 0.5) / 0.57735.
const _controlShadow = <BoxShadow>[
  BoxShadow(
    color: Color(0x03000000),
    offset: Offset(0, 7),
    blurRadius: (2.2 - 0.5) / 0.57735,
  ),
];

/// Pinned example: glass-tabs-basic. Controlled selection and a real traveling
/// optical lens over a hybrid glass track. Uses `size="lg"` (48 px) from 360 px
/// wide and `size="sm"` (36 px) below 360 px, with the counter and unit aligned
/// on the CSS alphabetic baseline.
class TabsBasicDemo extends StatefulWidget {
  const TabsBasicDemo({super.key});

  @override
  State<TabsBasicDemo> createState() => _TabsBasicDemoState();
}

class _TabsBasicDemoState extends State<TabsBasicDemo> {
  String _selected = 'Week';

  double _unitBottomPadding(
    TextStyle counterStyle,
    TextStyle unitStyle,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final em = scaler.scale(counterStyle.fontSize!);
    final reelHeight = 1.2 * em;
    final counterPainter = TextPainter(
      text: TextSpan(text: '0', style: counterStyle),
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    final counterBaseline =
        (reelHeight - counterPainter.height) / 2 +
        counterPainter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    counterPainter.dispose();

    final unitPainter = TextPainter(
      text: TextSpan(text: 'km', style: unitStyle),
      textDirection: direction,
      textScaler: scaler,
    )..layout();
    final unitBelowBaseline =
        unitPainter.height -
        unitPainter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    unitPainter.dispose();

    return math.max(0.0, (reelHeight - counterBaseline) - unitBelowBaseline);
  }

  double _measureSubtitleHeight(
    String text,
    TextStyle style,
    TextScaler scaler,
    TextDirection direction,
    double maxWidth,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: direction,
      textScaler: scaler,
    )..layout(maxWidth: maxWidth);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  double _measureCounterRowWidth(
    String valueText,
    TextStyle counterStyle,
    TextStyle unitStyle,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final counterPainter = TextPainter(
      text: TextSpan(text: valueText, style: counterStyle),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final unitPainter = TextPainter(
      text: TextSpan(text: 'km', style: unitStyle),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = counterPainter.width + 6.0 + unitPainter.width;
    counterPainter.dispose();
    unitPainter.dispose();
    return width;
  }

  double _measureTrackWidth(bool narrow) =>
      2 * 4.0 +
      _widths(_periods, narrow, context).fold<double>(0, (s, w) => s + w) +
      (_periods.length - 1) * 4.0;

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final dark = brightness == Brightness.dark;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final counterStyle = TextStyle(
      fontFamily: 'Geist',
      fontSize: 60,
      height: 1,
      leadingDistribution: TextLeadingDistribution.even,
      fontWeight: FontWeight.w600,
      letterSpacing: -1.5,
      color: dark ? const Color(0xffffffff) : const Color(0xff171717),
      fontFeatures: const [FontFeature.tabularFigures()],
      decoration: TextDecoration.none,
    );
    const unitStyle = TextStyle(
      fontFamily: 'Geist',
      fontSize: 24,
      height: 1,
      leadingDistribution: TextLeadingDistribution.even,
      fontWeight: FontWeight.w500,
      letterSpacing: 0,
      color: Color(0xff737373),
      decoration: TextDecoration.none,
    );
    final subtitleStyle = TextStyle(
      fontFamily: 'Geist',
      fontSize: 14,
      height: 20 / 14,
      leadingDistribution: TextLeadingDistribution.even,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
      color: dark ? const Color(0xffa1a1a1) : const Color(0xff525252),
      decoration: TextDecoration.none,
    );
    final unitBottom = _unitBottomPadding(
      counterStyle,
      unitStyle,
      scaler,
      direction,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : double.infinity;
        // Upstream NARROW = '(max-width: 359px)'.
        final narrow = available.isFinite && available <= 359;
        final scenePadX = narrow ? 8.0 : 20.0;
        const scenePadY = 20.0;
        final innerMaxWidth = available.isFinite
            ? math.max(0.0, available - 2 * scenePadX)
            : double.infinity;
        final distanceValue = _distance[_selected]!;
        final valueText = distanceValue == 2480
            ? '2,480'
            : distanceValue.toString();
        final subtitleText = 'Distance this ${_selected.toLowerCase()}';
        final counterHeight = 1.2 * scaler.scale(60.0);
        final subtitleHeight = _measureSubtitleHeight(
          subtitleText,
          subtitleStyle,
          scaler,
          direction,
          innerMaxWidth,
        );
        final baseItemHeight = narrow ? 28.0 : 40.0;
        final baseLineHeight = narrow ? 16.0 : 20.0;
        final itemHeight = math.max(
          baseItemHeight,
          scaler.scale(baseLineHeight) + 4.0,
        );
        final trackHeight = 2 * 4.0 + itemHeight;
        final contentHeight =
            counterHeight + 8.0 + subtitleHeight + 32.0 + trackHeight;
        final naturalWidth = math.max(
          _measureCounterRowWidth(
            valueText,
            counterStyle,
            unitStyle,
            scaler,
            direction,
          ),
          _measureTrackWidth(narrow),
        );
        final sceneWidth = available.isFinite
            ? math.min(available, naturalWidth + 2 * scenePadX)
            : naturalWidth + 2 * scenePadX;
        final sceneHeight = contentHeight + 2 * scenePadY;
        return SizedBox(
          width: sceneWidth,
          height: sceneHeight,
          child: DropletScene.painted(
            painter: TabBarStageBackdrop(brightness),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      DropletAnimatedCounter(
                        value: distanceValue,
                        formatter: (value) =>
                            value == 2480 ? '2,480' : value.toString(),
                        style: counterStyle,
                      ),
                      Padding(
                        padding: EdgeInsets.only(left: 6, bottom: unitBottom),
                        child: const Text('km', style: unitStyle),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(subtitleText, style: subtitleStyle),
                  const SizedBox(height: 32),
                  _HorizontalTabTrack(
                    labels: _periods,
                    selected: _selected,
                    onChanged: (value) => setState(() => _selected = value),
                    semanticLabel: 'Distance period',
                    narrow: narrow,
                    maxTrackWidth: innerMaxWidth,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

TextStyle _tabsLabelStyle(bool narrow) => TextStyle(
  fontFamily: 'Geist',
  fontSize: narrow ? 12 : 14,
  height: narrow ? 16 / 12 : 20 / 14,
  leadingDistribution: TextLeadingDistribution.even,
  fontWeight: FontWeight.w600,
  letterSpacing: 0,
  decoration: TextDecoration.none,
);

List<double> _widths(List<String> labels, bool narrow, BuildContext context) {
  final style = _tabsLabelStyle(narrow);
  final padX = narrow ? 12.0 : 16.0;
  final direction = Directionality.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  final widths = <double>[];
  for (final label in labels) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    widths.add(painter.width + padX * 2);
    painter.dispose();
  }
  return widths;
}

class _HorizontalTabTrack extends StatefulWidget {
  const _HorizontalTabTrack({
    required this.labels,
    required this.selected,
    required this.onChanged,
    required this.semanticLabel,
    required this.narrow,
    required this.maxTrackWidth,
  });

  final List<String> labels;
  final String selected, semanticLabel;
  final ValueChanged<String> onChanged;
  final bool narrow;
  final double maxTrackWidth;

  @override
  State<_HorizontalTabTrack> createState() => _HorizontalTabTrackState();
}

class _HorizontalTabTrackState extends TabDemoTrackState<_HorizontalTabTrack> {
  bool? _cachedNarrow;
  TextScaler? _cachedScaler;
  TextDirection? _cachedDirection;
  List<double> _cachedNaturalWidths = const [];

  List<double> _itemWidths = const [];
  double _itemHeight = 40;
  double _trackWidth = 0;
  bool _rtl = false;

  @override
  Axis get trackAxis => Axis.horizontal;
  @override
  double get trackWidth => _trackWidth;
  @override
  double get trackHeight => 2 * trackPad + _itemHeight;
  @override
  bool get rtl => _rtl;
  @override
  int get tabCount => widget.labels.length;
  @override
  double get crossAxisCenter => trackPad + _itemHeight / 2;
  @override
  int selectedIndexInWidget() => widget.labels.indexOf(widget.selected);
  @override
  String valueAt(int index) => widget.labels[index];
  @override
  String focusDebugLabel(int index) => 'Range ${widget.labels[index]}';
  @override
  void notifyChanged(int index) => widget.onChanged(valueAt(index));
  @override
  double itemMainExtent(int index) => _itemWidths[index];
  @override
  double itemCrossExtent(int index) => _itemHeight;

  @override
  double startOf(int index) {
    var x = trackPad;
    if (_rtl) {
      for (var i = widget.labels.length - 1; i > index; i--) {
        x += _itemWidths[i] + trackGap;
      }
    } else {
      for (var i = 0; i < index; i++) {
        x += _itemWidths[i] + trackGap;
      }
    }
    return x;
  }

  List<double> _measureNaturalWidths(
    bool narrow,
    TextScaler scaler,
    TextDirection direction,
  ) {
    if (_cachedNarrow == narrow &&
        _cachedScaler == scaler &&
        _cachedDirection == direction &&
        _cachedNaturalWidths.length == widget.labels.length) {
      return _cachedNaturalWidths;
    }
    final widths = _widths(widget.labels, narrow, context);
    _cachedNarrow = narrow;
    _cachedScaler = scaler;
    _cachedDirection = direction;
    _cachedNaturalWidths = widths;
    return widths;
  }

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final ink = tabBarInkColor(brightness);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    _rtl = direction == TextDirection.rtl;

    final natural = _measureNaturalWidths(widget.narrow, scaler, direction);
    final totalGaps = (widget.labels.length - 1) * trackGap;
    final naturalSum = natural.fold<double>(0, (sum, w) => sum + w);
    final naturalTrackWidth = 2 * trackPad + naturalSum + totalGaps;
    final availableForItems = widget.maxTrackWidth.isFinite
        ? math.max(0.0, widget.maxTrackWidth - 2 * trackPad - totalGaps)
        : naturalSum;
    final scale = naturalSum > 0 && availableForItems < naturalSum
        ? availableForItems / naturalSum
        : 1.0;
    _itemWidths = [for (final w in natural) w * scale];
    _trackWidth = widget.maxTrackWidth.isFinite
        ? math.min(naturalTrackWidth, widget.maxTrackWidth)
        : naturalTrackWidth;
    final baseItemHeight = widget.narrow ? 28.0 : 40.0;
    final baseLineHeight = widget.narrow ? 16.0 : 20.0;
    _itemHeight = math.max(baseItemHeight, scaler.scale(baseLineHeight) + 4.0);
    final labelStyle = _tabsLabelStyle(widget.narrow).copyWith(color: ink);

    return buildTrack(
      context: context,
      semanticLabel: widget.semanticLabel,
      shape: const StadiumBorder(),
      shadows: _controlShadow,
      trackRadius: 100,
      items: RadioGroup<String>(
        groupValue: widget.selected,
        onChanged: (value) {
          if (value == null) return;
          final idx = widget.labels.indexOf(value);
          if (idx >= 0) handleTap(idx);
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: trackGap,
          children: [
            for (var i = 0; i < widget.labels.length; i++)
              SizedBox(
                width: _itemWidths[i],
                height: _itemHeight,
                child: _item(i, labelStyle),
              ),
          ],
        ),
      ),
    );
  }

  Widget _item(int index, TextStyle labelStyle) {
    final label = widget.labels[index];
    return Builder(
      builder: (context) => RawRadio<String>(
        value: label,
        focusNode: focusNodes[index],
        autofocus: false,
        toggleable: false,
        enabled: true,
        groupRegistry: RadioGroup.maybeOf<String>(context),
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        builder: (context, state) {
          final focused = state.states.contains(WidgetState.focused);
          return Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: focused ? Border.all(color: _focusRing, width: 2) : null,
            ),
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              style: labelStyle,
            ),
          );
        },
      ),
    );
  }
}
