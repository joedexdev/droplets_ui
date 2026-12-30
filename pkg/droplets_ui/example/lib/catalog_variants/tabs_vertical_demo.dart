import 'dart:async';
import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart'
    show KeyDownEvent, KeyEvent, KeyRepeatEvent, LogicalKeyboardKey;
import 'package:flutter/widgets.dart';

import 'tab_bar_support.dart';

const _copyEn = <String, _ToolCopy>{
  'select': _ToolCopy('Select', 'Move, align and resize layers'),
  'crop': _ToolCopy('Crop', 'Trim frame to 16:9 or 4:5'),
  'text': _ToolCopy('Type', 'Add heading or caption text'),
  'layers': _ToolCopy('Layers', 'Group, mask and reorder'),
};

const _copyTr = <String, _ToolCopy>{
  'select': _ToolCopy('Seç', 'Katmanları taşı, hizala, boyutlandır'),
  'crop': _ToolCopy('Kırp', 'Kareyi 16:9 ya da 4:5 olarak kırp'),
  'text': _ToolCopy('Yazı', 'Başlık ya da alt yazı ekle'),
  'layers': _ToolCopy('Katmanlar', 'Grupla, maskele, yeniden sırala'),
};

class _ToolCopy {
  const _ToolCopy(this.title, this.hint);
  final String title, hint;
}

const _optionStyle = TextStyle(
  fontFamily: 'Geist',
  fontSize: 14,
  height: 20 / 14,
  fontWeight: FontWeight.w600,
  letterSpacing: 0,
  decoration: TextDecoration.none,
);

const _cardTitleStyle = TextStyle(
  fontFamily: 'Geist',
  fontSize: 14,
  height: 20 / 14,
  fontWeight: FontWeight.w600,
  letterSpacing: 0,
  decoration: TextDecoration.none,
);

const _cardHintStyle = TextStyle(
  fontFamily: 'Geist',
  fontSize: 12,
  height: 19.5 / 12,
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
  decoration: TextDecoration.none,
);

const _values = ['select', 'crop', 'text', 'layers'];
const _glyphs = [
  TabBarGlyphIcon.cursor01,
  TabBarGlyphIcon.crop,
  TabBarGlyphIcon.text,
  TabBarGlyphIcon.layers01,
];

const _focusRing = Color(0xFF3291FF);
const _cardLight = Color(0x0A000000); // black / 4%
const _cardDark = Color(0x0FFFFFFF); // white / 6%

/// Pinned example: glass-tabs-vertical. A large vertical segmented control
/// whose lens travels and drags up and down, beside a tool card that speaks
/// the page's language.
class TabsVerticalDemo extends StatefulWidget {
  const TabsVerticalDemo({super.key});

  @override
  State<TabsVerticalDemo> createState() => _TabsVerticalDemoState();
}

class _TabsVerticalDemoState extends State<TabsVerticalDemo> {
  String _tool = 'select';
  String? _cachedLang;
  TextScaler? _cachedScaler;
  TextDirection? _cachedDirection;
  double _cachedMaxTextWidth = 0;

  double _measureMaxTextWidth(
    Map<String, _ToolCopy> copy,
    String? lang,
    TextScaler scaler,
    TextDirection direction,
  ) {
    if (_cachedLang == lang &&
        _cachedScaler == scaler &&
        _cachedDirection == direction) {
      return _cachedMaxTextWidth;
    }
    var maxTextWidth = 0.0;
    for (final value in _values) {
      final painter = TextPainter(
        text: TextSpan(text: copy[value]!.title, style: _optionStyle),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > maxTextWidth) maxTextWidth = painter.width;
      painter.dispose();
    }
    _cachedLang = lang;
    _cachedScaler = scaler;
    _cachedDirection = direction;
    _cachedMaxTextWidth = maxTextWidth;
    return maxTextWidth;
  }

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final dark = brightness == Brightness.dark;
    final locale = Localizations.maybeLocaleOf(context);
    final lang = locale?.languageCode;
    final copy = lang == 'tr' ? _copyTr : _copyEn;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);

    final maxTextWidth = _measureMaxTextWidth(copy, lang, scaler, direction);
    final itemWidth = 56.0 + maxTextWidth;
    final itemHeight = math.max(40.0, scaler.scale(20.0) + 4.0);
    final trackWidth = itemWidth + 8.0;
    final cardWidth = 176.0;
    const gap = 32.0;
    final current = copy[_tool]!;
    final labels = [for (final value in _values) copy[value]!.title];

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : double.infinity;
        final fitsRow =
            !available.isFinite || available >= trackWidth + gap + cardWidth;
        final effectiveTrackWidth = available.isFinite
            ? math.min(trackWidth, math.max(0.0, available))
            : trackWidth;
        final effectiveCardWidth = available.isFinite
            ? math.min(cardWidth, math.max(0.0, available))
            : cardWidth;
        final track = _VerticalTabTrack(
          values: _values,
          labels: labels,
          glyphs: _glyphs,
          selected: _tool,
          onChanged: (value) => setState(() => _tool = value),
          semanticLabel: 'Tools',
          trackWidth: effectiveTrackWidth,
          itemWidth: math.max(0.0, effectiveTrackWidth - 8.0),
          itemHeight: itemHeight,
        );
        final card = _ToolCard(
          width: effectiveCardWidth,
          title: current.title,
          hint: current.hint,
          dark: dark,
        );
        final content = fitsRow
            ? Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  track,
                  const SizedBox(width: gap),
                  card,
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  track,
                  const SizedBox(height: gap),
                  card,
                ],
              );
        final rootWidth = fitsRow
            ? trackWidth + gap + cardWidth
            : (available.isFinite
                  ? available
                  : math.max(trackWidth, cardWidth));
        final cardTextWidth = math.max(0.0, effectiveCardWidth - 32.0);
        final titlePainter = TextPainter(
          text: TextSpan(text: current.title, style: _cardTitleStyle),
          textDirection: direction,
          textScaler: scaler,
        )..layout(maxWidth: cardTextWidth);
        final hintPainter = TextPainter(
          text: TextSpan(text: current.hint, style: _cardHintStyle),
          textDirection: direction,
          textScaler: scaler,
        )..layout(maxWidth: cardTextWidth);
        final cardHeight =
            32.0 + titlePainter.height + 4.0 + hintPainter.height;
        titlePainter.dispose();
        hintPainter.dispose();
        final trackHeight =
            2 * 4.0 + _values.length * itemHeight + (_values.length - 1) * 4.0;
        final contentHeight = fitsRow
            ? math.max(trackHeight, cardHeight + 1.0)
            : trackHeight + gap + cardHeight + 1.0;
        return SizedBox(
          width: rootWidth,
          height: contentHeight,
          child: DropletScene.painted(
            painter: TabBarStageBackdrop(brightness),
            child: Center(child: content),
          ),
        );
      },
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.width,
    required this.title,
    required this.hint,
    required this.dark,
  });

  final double width;
  final String title, hint;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: dark ? _cardDark : _cardLight,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: _cardTitleStyle.copyWith(
            color: dark ? const Color(0xFFFFFFFF) : const Color(0xFF171717),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          hint,
          style: _cardHintStyle.copyWith(
            color: dark ? const Color(0xFFA1A1A1) : const Color(0xFF737373),
          ),
        ),
      ],
    ),
  );
}

class _VerticalTabTrack extends StatefulWidget {
  const _VerticalTabTrack({
    required this.values,
    required this.labels,
    required this.glyphs,
    required this.selected,
    required this.onChanged,
    required this.semanticLabel,
    required this.trackWidth,
    required this.itemWidth,
    required this.itemHeight,
  });

  final List<String> values, labels;
  final List<TabBarGlyphIcon> glyphs;
  final String selected, semanticLabel;
  final ValueChanged<String> onChanged;
  final double trackWidth, itemWidth, itemHeight;

  @override
  State<_VerticalTabTrack> createState() => _VerticalTabTrackState();
}

class _VerticalTabTrackState extends State<_VerticalTabTrack> {
  static const double _pad = 4;
  static const double _gap = 4;

  late int _selectedIndex;
  late List<FocusNode> _focusNodes;
  // Drives only DropletTabsOpticalLens during pointer hold/drag/apart/settle
  // so the track surface, focus scopes, and static option rows never rebuild.
  final _lensRevision = ValueNotifier<int>(0);

  int? _pointer;
  int? _pressIndex;
  double _downY = 0, _moveY = 0;
  double? _lensY;
  bool _active = false, _apart = false, _dragging = false, _moved = false;
  bool _reduced = false, _snapNext = false, _suppressTap = false;
  bool _settleNext = false;
  Timer? _holdTimer;
  Timer? _graceTimer;

  double get _trackHeight =>
      2 * _pad +
      widget.values.length * widget.itemHeight +
      (widget.values.length - 1) * _gap;

  double _topOf(int index) => _pad + index * (widget.itemHeight + _gap);
  double _centerOf(int index) => _topOf(index) + widget.itemHeight / 2;

  @override
  void initState() {
    super.initState();
    _selectedIndex = math.max(0, widget.values.indexOf(widget.selected));
    _focusNodes = [
      for (var i = 0; i < widget.values.length; i++)
        FocusNode(
          debugLabel: 'Tool ${widget.labels[i]}',
          skipTraversal: i != _selectedIndex,
        ),
    ];
  }

  @override
  void didUpdateWidget(_VerticalTabTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.values.indexOf(widget.selected);
    if (next >= 0 && next != _selectedIndex) {
      // An owner-driven change (not one of our taps or keys, which already
      // updated the local index) takes upstream GlassLens' sync(true) path:
      // the lens travels there instead of jumping.
      _selectedIndex = next;
      _cancelGrace();
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lensY = null;
    }
    if (oldWidget.values.length != widget.values.length) {
      for (final node in _focusNodes) {
        node.dispose();
      }
      _focusNodes = [
        for (var i = 0; i < widget.values.length; i++)
          FocusNode(
            debugLabel: 'Tool ${widget.labels[i]}',
            skipTraversal: i != _selectedIndex,
          ),
      ];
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
      _lensY = null;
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

  int _indexAtY(double y) {
    for (var i = 0; i < widget.values.length; i++) {
      final top = _topOf(i);
      if (y >= top && y <= top + widget.itemHeight) return i;
    }
    return -1;
  }

  int _nearestIndex(double y) {
    var best = 0;
    var distance = double.infinity;
    for (var i = 0; i < widget.values.length; i++) {
      final d = (_centerOf(i) - y).abs();
      if (d < distance) {
        distance = d;
        best = i;
      }
    }
    return best;
  }

  Rect _lensRect() {
    final count = widget.values.length;
    if (_active && _lensY != null && count > 0) {
      final y = _lensY!.clamp(_centerOf(0), _centerOf(count - 1)).toDouble();
      return Rect.fromCenter(
        center: Offset(widget.trackWidth / 2, y),
        width: widget.itemWidth,
        height: widget.itemHeight,
      );
    }
    final index = _selectedIndex.clamp(0, count - 1);
    return Rect.fromLTWH(
      _pad,
      _topOf(index),
      widget.itemWidth,
      widget.itemHeight,
    );
  }

  Rect _restRect() {
    final count = widget.values.length;
    final index = _selectedIndex.clamp(0, count - 1);
    return Rect.fromLTWH(
      _pad,
      _topOf(index),
      widget.itemWidth,
      widget.itemHeight,
    );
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
      // A click on the held option during the 80 ms grace confirms it; the
      // apart glass settles into the controlled selection.
      if (_apart) {
        _cancelGrace();
        _active = false;
        _apart = false;
        _dragging = false;
        _moved = false;
        _settleNext = false;
        _lensY = null;
        _notifyLens();
      }
      return;
    }
    _cancelHold();
    _cancelGrace();
    setState(() {
      _selectedIndex = index;
      // A quick click sends the lens travelling as upstream GlassLens does:
      // DropletAnimatedLens opens on travel (> 6% of the target) and closes on
      // arrival, driven by the same slide spring (omega 14, zeta 0.75).
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lensY = null;
      _pointer = null;
      _pressIndex = null;
    });
    _syncTabStops();
    widget.onChanged(widget.values[index]);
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
      _lensY = null;
      _snapNext = true;
    });
    _syncTabStops();
    widget.onChanged(widget.values[index]);
    _afterFrame(() => _snapNext = false);
  }

  void _onDown(PointerDownEvent event) {
    if (event.buttons & kPrimaryButton == 0 || _reduced) return;
    _cancelGrace();
    _settleNext = false;
    if (_pointer != null) return;
    _suppressTap = false;
    final local = event.localPosition;
    final index = _indexAtY(local.dy);
    if (index < 0) return;
    _pointer = event.pointer;
    _pressIndex = index;
    _downY = local.dy;
    _moveY = local.dy;
    _moved = false;
    _dragging = false;
    _apart = false;
    _lensY = null;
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
        _lensY = _downY
            .clamp(_centerOf(0), _centerOf(widget.values.length - 1))
            .toDouble();
        _notifyLens();
      });
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final y = event.localPosition.dy;
    _moveY = y;
    if (!_moved && (y - _downY).abs() < 4) return;
    if (!_moved) {
      _moved = true;
      _holdTimer?.cancel();
      _holdTimer = null;
      if (!_active) {
        _active = true;
        _apart = _pressIndex != _selectedIndex;
      }
      _dragging = true;
      _lensY = y;
      _notifyLens();
    } else if (_active) {
      _dragging = true;
      _lensY = y;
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
    final lensY = _lensY;
    _pointer = null;
    _pressIndex = null;
    _cancelHold();

    if (cancelled) {
      // Pointer-cancel chooses nothing; the apart glass shrinks back into
      // the press point on the press spring (GlassLens leave()).
      _cancelGrace();
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = false;
      _lensY = null;
      _notifyLens();
      return;
    }
    if (!wasActive) {
      // A quick click on another option: the native action selects it and the
      // travelling lens opens on the way (upstream quick-click path).
      _moved = false;
      _dragging = false;
      _apart = false;
      _settleNext = false;
      _lensY = null;
      return;
    }

    if (wasApart && !wasMoved) {
      // Let go where it appeared: the click that follows chooses the option.
      // pressed drops now (pointer released), while apart holds the glass up;
      // if no click arrives inside GRACE (80 ms), it fades back out.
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
        _lensY = null;
        _notifyLens();
      });
      return;
    }
    final int? chosen = (wasMoved && wasDragging)
        ? _nearestIndex(lensY ?? _moveY)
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
        _lensY = null;
      });
      _syncTabStops();
      widget.onChanged(widget.values[chosen]);
    } else {
      _active = false;
      _apart = false;
      _dragging = false;
      _moved = false;
      _settleNext = settleBack;
      _lensY = null;
      _notifyLens();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    int? next;
    if (key == LogicalKeyboardKey.arrowUp) {
      next = _selectedIndex - 1;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      next = _selectedIndex + 1;
    } else if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = widget.values.length - 1;
    }
    if (next == null) return KeyEventResult.ignored;
    next = next.clamp(0, widget.values.length - 1);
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
    final reduced =
        _reduced ||
        !DropletTheme.of(context).motion.enabled ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
        (MediaQuery.maybeAccessibleNavigationOf(context) ?? false);
    final trackHeight = _trackHeight;
    return SizedBox(
      width: widget.trackWidth,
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
                onVerticalDragStart: (_) {},
                onVerticalDragUpdate: (_) {},
                onVerticalDragEnd: (_) {},
                child: TabBarGlassSurface(
                  material: tabBarSurfaceMaterial(brightness),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  shadows: tabBarShadow(brightness, floating: false),
                  rim: tabBarRim(brightness),
                  child: SizedBox(
                    width: widget.trackWidth,
                    height: trackHeight,
                    child: AnimatedBuilder(
                      animation: _lensRevision,
                      builder: (context, items) => DropletTabsOpticalLens(
                        target: _lensRect(),
                        selectedTarget: _restRect(),
                        axis: Axis.vertical,
                        trackColor: dark
                            ? const Color(0xFF25272B)
                            : const Color(0xFFF3F3F5),
                        surfaceColor: tabBarStageColor(brightness),
                        material: DropletMaterial.clear,
                        restingColor: dark
                            ? const Color(0x57000000)
                            : const Color(0x13000000),
                        pressed: _active && _pointer != null,
                        dragging: _dragging && _active,
                        apart: _apart,
                        settle: _settleNext,
                        snap: reduced || _snapNext,
                        paintTrack: false,
                        trackInset: EdgeInsets.zero,
                        trackRadius: 24,
                        child: items!,
                      ),
                      child: SizedBox(
                        width: widget.trackWidth,
                        height: trackHeight,
                        child: Padding(
                          padding: const EdgeInsets.all(_pad),
                          child: Column(
                            spacing: _gap,
                            children: [
                              for (var i = 0; i < widget.values.length; i++)
                                SizedBox(
                                  width: widget.itemWidth,
                                  height: widget.itemHeight,
                                  child: _item(i, ink),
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
    );
  }

  Widget _item(int index, Color ink) {
    final selected = index == _selectedIndex;
    final horizontal = math.min(
      16.0,
      math.max(0.0, (widget.itemWidth - 24) / 2),
    );
    return Semantics(
      container: true,
      button: true,
      enabled: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: widget.labels[index],
      onTap: () => _handleTap(index),
      excludeSemantics: true,
      child: DropletActionTarget.builder(
        focusNode: _focusNodes[index],
        selected: selected,
        onPressed: () => _handleTap(index),
        builder: (context, states, child) {
          final focused = states.contains(WidgetState.focused);
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: focused ? Border.all(color: _focusRing, width: 2) : null,
            ),
            padding: EdgeInsets.symmetric(horizontal: horizontal),
            alignment: Alignment.center,
            child: child,
          );
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: TabBarGlyph(widget.glyphs[index], size: 16, color: ink),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                widget.labels[index],
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: _optionStyle.copyWith(color: ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
