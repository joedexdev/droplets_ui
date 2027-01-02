import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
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

class _VerticalTabTrackState extends TabDemoTrackState<_VerticalTabTrack> {
  @override
  Axis get trackAxis => Axis.vertical;
  @override
  double get trackWidth => widget.trackWidth;
  @override
  double get trackHeight =>
      2 * trackPad +
      widget.values.length * widget.itemHeight +
      (widget.values.length - 1) * trackGap;
  @override
  int get tabCount => widget.values.length;
  @override
  double get crossAxisCenter => widget.trackWidth / 2;
  @override
  int selectedIndexInWidget() => widget.values.indexOf(widget.selected);
  @override
  String valueAt(int index) => widget.values[index];
  @override
  String focusDebugLabel(int index) => 'Tool ${widget.labels[index]}';
  @override
  void notifyChanged(int index) => widget.onChanged(valueAt(index));
  @override
  double startOf(int index) =>
      trackPad + index * (widget.itemHeight + trackGap);
  @override
  double itemMainExtent(int index) => widget.itemHeight;
  @override
  double itemCrossExtent(int index) => widget.itemWidth;

  @override
  void onWidgetUpdated(_VerticalTabTrack oldWidget) {
    if (oldWidget.values.length != widget.values.length) {
      rebuildFocusNodes();
    }
  }

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final ink = tabBarInkColor(brightness);
    return buildTrack(
      context: context,
      semanticLabel: widget.semanticLabel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      shadows: tabBarShadow(brightness, floating: false),
      trackRadius: 24,
      items: Column(
        spacing: trackGap,
        children: [
          for (var i = 0; i < widget.values.length; i++)
            SizedBox(
              width: widget.itemWidth,
              height: widget.itemHeight,
              child: _item(i, ink),
            ),
        ],
      ),
    );
  }

  Widget _item(int index, Color ink) {
    final selected = index == selectedIndex;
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
      onTap: () => handleTap(index),
      excludeSemantics: true,
      child: DropletActionTarget.builder(
        focusNode: focusNodes[index],
        selected: selected,
        onPressed: () => handleTap(index),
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
