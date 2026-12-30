import 'dart:async';
import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, KeyRepeatEvent, LogicalKeyboardKey;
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
const _pillLight = Color(0x13000000); // black / 7.5%
const _pillDark = Color(0x57000000); // black / 34%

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

  double _measureTrackWidth(
    bool narrow,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final style = _tabsLabelStyle(narrow);
    final padX = narrow ? 12.0 : 16.0;
    var sum = 0.0;
    for (final label in _periods) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      sum += painter.width + padX * 2;
      painter.dispose();
    }
    return 2 * 4.0 + sum + (_periods.length - 1) * 4.0;
  }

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
          _measureTrackWidth(narrow, scaler, direction),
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

class _HorizontalTabTrackState extends State<_HorizontalTabTrack> {
  static const double _pad = 4;
  static const double _gap = 4;

  late int _selectedIndex;
  late List<FocusNode> _focusNodes;
  // Drives only DropletTabsOpticalLens during hold/drag/apart/settle so the
  // hybrid track surface, focus nodes, and static labels never rebuild.
  final _lensRevision = ValueNotifier<int>(0);

  bool? _cachedNarrow;
  TextScaler? _cachedScaler;
  TextDirection? _cachedDirection;
  List<double> _cachedNaturalWidths = const [];

  int? _pointer;
  int? _pressIndex;
  double _downX = 0, _moveX = 0;
  double? _lensX;
  bool _active = false, _apart = false, _dragging = false, _moved = false;
  bool _reduced = false, _snapNext = false, _suppressTap = false;
  bool _settleNext = false;
  Timer? _holdTimer;
  Timer? _graceTimer;

  List<double> _itemWidths = const [];
  double _itemHeight = 40;
  double _trackWidth = 0;
  bool _rtl = false;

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
    final style = _tabsLabelStyle(narrow);
    final padX = narrow ? 12.0 : 16.0;
    final widths = <double>[];
    for (final label in widget.labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      widths.add(painter.width + padX * 2);
      painter.dispose();
    }
    _cachedNarrow = narrow;
    _cachedScaler = scaler;
    _cachedDirection = direction;
    _cachedNaturalWidths = widths;
    return widths;
  }

  double _leftOf(int index) {
    var x = _pad;
    if (_rtl) {
      for (var i = widget.labels.length - 1; i > index; i--) {
        x += _itemWidths[i] + _gap;
      }
    } else {
      for (var i = 0; i < index; i++) {
        x += _itemWidths[i] + _gap;
      }
    }
    return x;
  }

  double _centerOf(int index) => _leftOf(index) + _itemWidths[index] / 2;

  double _minCenter() =>
      _rtl ? _centerOf(widget.labels.length - 1) : _centerOf(0);

  double _maxCenter() =>
      _rtl ? _centerOf(0) : _centerOf(widget.labels.length - 1);

  @override
  void initState() {
    super.initState();
    _selectedIndex = math.max(0, widget.labels.indexOf(widget.selected));
    _focusNodes = [
      for (var i = 0; i < widget.labels.length; i++)
        FocusNode(
          debugLabel: 'Range ${widget.labels[i]}',
          skipTraversal: i != _selectedIndex,
        ),
    ];
  }

  @override
  void didUpdateWidget(_HorizontalTabTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.labels.indexOf(widget.selected);
    if (next >= 0 && next != _selectedIndex) {
      _selectedIndex = next;
      _cancelGrace();
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lensX = null;
    }
    _syncTabStops();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.maybeOf(context);
    final reduced =
        !DropletTheme.of(context).motion.enabled ||
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
    if (reduced && !_reduced) {
      _holdTimer?.cancel();
      _holdTimer = null;
      _cancelGrace();
      _pointer = null;
      _pressIndex = null;
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lensX = null;
    }
    _reduced = reduced;
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _graceTimer?.cancel();
    _lensRevision.dispose();
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _notifyLens() {
    if (mounted) _lensRevision.value++;
  }

  void _afterFrame(VoidCallback callback) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        callback();
        _notifyLens();
      }
    });
  }

  void _syncTabStops() {
    for (var i = 0; i < _focusNodes.length; i++) {
      _focusNodes[i].skipTraversal = i != _selectedIndex;
    }
  }

  int _indexAtX(double x) {
    for (var i = 0; i < widget.labels.length; i++) {
      final left = _leftOf(i);
      if (x >= left && x <= left + _itemWidths[i]) return i;
    }
    return -1;
  }

  int _nearestIndex(double x) {
    var best = 0;
    var distance = double.infinity;
    for (var i = 0; i < widget.labels.length; i++) {
      final d = (_centerOf(i) - x).abs();
      if (d < distance) {
        distance = d;
        best = i;
      }
    }
    return best;
  }

  Rect _restRect() {
    final index = _selectedIndex.clamp(0, widget.labels.length - 1);
    return Rect.fromLTWH(_leftOf(index), _pad, _itemWidths[index], _itemHeight);
  }

  Rect _lensRect() {
    final count = widget.labels.length;
    if (_active && _lensX != null && count > 0) {
      final x = _lensX!.clamp(_minCenter(), _maxCenter()).toDouble();
      final idx = _nearestIndex(x);
      return Rect.fromCenter(
        center: Offset(x, _pad + _itemHeight / 2),
        width: _itemWidths[idx],
        height: _itemHeight,
      );
    }
    return _restRect();
  }

  void _cancelHold() {
    _holdTimer?.cancel();
    _holdTimer = null;
  }

  void _cancelGrace() {
    _graceTimer?.cancel();
    _graceTimer = null;
  }

  void _applyActionSelection(int index) {
    if (index == _selectedIndex) {
      if (_apart) {
        _cancelGrace();
        _active = false;
        _apart = false;
        _dragging = false;
        _moved = false;
        _settleNext = false;
        _lensX = null;
        _notifyLens();
      }
      return;
    }
    _cancelHold();
    _cancelGrace();
    setState(() {
      _selectedIndex = index;
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lensX = null;
      _pointer = null;
      _pressIndex = null;
    });
    _syncTabStops();
    widget.onChanged(widget.labels[index]);
  }

  void _handleTap(int index) {
    if (_suppressTap) return;
    _applyActionSelection(index);
  }

  void _selectByKeyboard(int index) {
    if (index == _selectedIndex) return;
    _cancelHold();
    _cancelGrace();
    setState(() {
      _selectedIndex = index;
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lensX = null;
      _snapNext = true;
    });
    _syncTabStops();
    widget.onChanged(widget.labels[index]);
    _afterFrame(() => _snapNext = false);
  }

  void _onDown(PointerDownEvent event) {
    if (event.buttons & kPrimaryButton == 0 || _reduced) return;
    _cancelGrace();
    _settleNext = false;
    if (_pointer != null) return;
    _suppressTap = false;
    final x = event.localPosition.dx;
    final index = _indexAtX(x);
    if (index < 0) return;
    _pointer = event.pointer;
    _pressIndex = index;
    _downX = x;
    _moveX = x;
    _moved = false;
    _dragging = false;
    _apart = false;
    _lensX = null;
    _cancelHold();
    if (index == _selectedIndex || _active) {
      _active = true;
      _notifyLens();
    } else {
      _holdTimer = Timer(const Duration(milliseconds: 100), () {
        _holdTimer = null;
        if (!mounted ||
            _pointer == null ||
            _pressIndex == null ||
            _moved ||
            _pressIndex == _selectedIndex) {
          return;
        }
        _active = true;
        _apart = true;
        _dragging = false;
        _lensX = _downX.clamp(_minCenter(), _maxCenter()).toDouble();
        _notifyLens();
      });
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final x = event.localPosition.dx;
    _moveX = x;
    if (!_moved && (x - _downX).abs() < 4) return;
    if (!_moved) {
      _moved = true;
      _holdTimer?.cancel();
      _holdTimer = null;
      if (!_active) {
        _active = true;
        _apart = _pressIndex != _selectedIndex;
      }
      _dragging = true;
      _lensX = x;
      _notifyLens();
    } else if (_active) {
      _dragging = true;
      _lensX = x;
      _notifyLens();
    }
  }

  void _onUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    final cancelled = event is PointerCancelEvent;
    final old = _selectedIndex;
    final wasActive = _active;
    final wasApart = _apart;
    final wasMoved = _moved;
    final wasDragging = _dragging;
    final lensX = _lensX;
    _pointer = null;
    _pressIndex = null;
    _cancelHold();

    if (cancelled) {
      _cancelGrace();
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lensX = null;
      _notifyLens();
      return;
    }
    if (!wasActive) {
      _moved = false;
      _dragging = false;
      _apart = false;
      _settleNext = false;
      _lensX = null;
      return;
    }

    if (wasApart && !wasMoved) {
      _cancelGrace();
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _notifyLens();
      _graceTimer = Timer(const Duration(milliseconds: 80), () {
        _graceTimer = null;
        if (!mounted || _pointer != null || !_apart) return;
        _active = false;
        _apart = false;
        _dragging = false;
        _moved = false;
        _settleNext = false;
        _lensX = null;
        _notifyLens();
      });
      return;
    }
    final int? chosen = (wasMoved && wasDragging)
        ? _nearestIndex(lensX ?? _moveX)
        : null;
    final settleBack = wasMoved && wasDragging && wasApart && chosen == old;
    _cancelGrace();
    _suppressTap = true;
    scheduleMicrotask(() => _suppressTap = false);

    if (chosen != null && chosen != old) {
      setState(() {
        _selectedIndex = chosen;
        _active = false;
        _apart = false;
        _dragging = false;
        _moved = false;
        _settleNext = false;
        _lensX = null;
      });
      _syncTabStops();
      widget.onChanged(widget.labels[chosen]);
    } else {
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = settleBack;
      _lensX = null;
      _notifyLens();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final forward = _rtl ? -1 : 1;
    int? next;
    if (key == LogicalKeyboardKey.arrowLeft) {
      next = _selectedIndex - forward;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      next = _selectedIndex + forward;
    } else if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = widget.labels.length - 1;
    }
    if (next == null) return KeyEventResult.ignored;
    next = next.clamp(0, widget.labels.length - 1);
    if (next != _selectedIndex) {
      _selectByKeyboard(next);
      _focusNodes[next].requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final dark = brightness == Brightness.dark;
    final ink = tabBarInkColor(brightness);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    _rtl = direction == TextDirection.rtl;
    final reduced =
        _reduced ||
        !DropletTheme.of(context).motion.enabled ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);

    final natural = _measureNaturalWidths(widget.narrow, scaler, direction);
    final totalGaps = (widget.labels.length - 1) * _gap;
    final naturalSum = natural.fold<double>(0, (sum, w) => sum + w);
    final naturalTrackWidth = 2 * _pad + naturalSum + totalGaps;
    final availableForItems = widget.maxTrackWidth.isFinite
        ? math.max(0.0, widget.maxTrackWidth - 2 * _pad - totalGaps)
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
    final trackHeight = 2 * _pad + _itemHeight;
    final labelStyle = _tabsLabelStyle(widget.narrow).copyWith(color: ink);

    return SizedBox(
      width: _trackWidth,
      height: trackHeight,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: widget.semanticLabel,
        child: FocusTraversalGroup(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _onKey,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: (_) {},
                onHorizontalDragUpdate: (_) {},
                onHorizontalDragEnd: (_) {},
                child: TabBarGlassSurface(
                  material: tabBarSurfaceMaterial(brightness),
                  shape: const StadiumBorder(),
                  shadows: _controlShadow,
                  rim: tabBarRim(brightness),
                  child: SizedBox(
                    width: _trackWidth,
                    height: trackHeight,
                    child: AnimatedBuilder(
                      animation: _lensRevision,
                      builder: (context, items) => DropletTabsOpticalLens(
                        target: _lensRect(),
                        selectedTarget: _restRect(),
                        axis: Axis.horizontal,
                        trackColor: dark
                            ? const Color(0xFF25272B)
                            : const Color(0xFFF3F3F5),
                        surfaceColor: tabBarStageColor(brightness),
                        material: DropletMaterial.clear,
                        restingColor: dark ? _pillDark : _pillLight,
                        pressed: _active && _pointer != null,
                        dragging: _dragging && _active,
                        apart: _apart,
                        settle: _settleNext,
                        snap: reduced || _snapNext,
                        paintTrack: false,
                        trackInset: EdgeInsets.zero,
                        trackRadius: 100,
                        child: items!,
                      ),
                      child: SizedBox(
                        width: _trackWidth,
                        height: trackHeight,
                        child: Padding(
                          padding: const EdgeInsets.all(_pad),
                          child: RadioGroup<String>(
                            groupValue: widget.selected,
                            onChanged: (value) {
                              if (value == null) return;
                              final idx = widget.labels.indexOf(value);
                              if (idx >= 0) _handleTap(idx);
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: _gap,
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
                        ),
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

  Widget _item(int index, TextStyle labelStyle) {
    final label = widget.labels[index];
    return Builder(
      builder: (context) => RawRadio<String>(
        value: label,
        focusNode: _focusNodes[index],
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
