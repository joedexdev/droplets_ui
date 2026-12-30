import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

/// A field in an anchored panel filters cities by name or country.
///
/// Mirrors upstream `glass-select-search.tsx` / `glass-select.tsx` at
/// 64e81488d06060c6e5d3a4625a25d8fcf31afc0b: a 256x48 pill trigger, a
/// match-width 24px-radius panel 12px under it with 6px padding, a bare
/// 40px search row over a hairline divider, and a 288px-max scrollable list
/// of 40px rounded rows under 28px group headings.
class SelectSearchDemo extends StatefulWidget {
  const SelectSearchDemo({super.key});

  @override
  State<SelectSearchDemo> createState() => _CitySelector();
}

const Color _lightInk = Color(0xff171717);
const Color _darkInk = Color(0xffffffff);

const double _rowHeight = 40;
const double _groupHeight = 28;
const double _listMaxHeight = 288;

class _CitySelector extends State<SelectSearchDemo> {
  final _menu = MenuController();
  final _triggerFocus = FocusNode(debugLabel: 'City select trigger');
  String _city = 'İzmir';

  @override
  void dispose() {
    _triggerFocus.dispose();
    super.dispose();
  }

  void _open() {
    if (!_menu.isOpen) _menu.open();
  }

  void _toggle() => _menu.isOpen ? _menu.close() : _menu.open();

  @override
  Widget build(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final ink = dark ? _darkInk : _lightInk;
    return ReferenceButtonStage(
      height: 544,
      rows: 13,
      isolatedPopupRoutes: true,
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 256),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'City',
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 14,
                    height: 20 / 14,
                    leadingDistribution: TextLeadingDistribution.even,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 8),
                DropletPopover(
                  controller: _menu,
                  childFocusNode: _triggerFocus,
                  semanticLabel: 'Choose a city',
                  matchWidth: true,
                  cornerRadius: 24,
                  constraints: const BoxConstraints.tightFor(width: 256),
                  opening: DropletPopupOpening.stretch,
                  alignmentOffset: const Offset(0, 12),
                  padding: const EdgeInsets.all(6),
                  builder: (context, menu, child) => CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.arrowDown):
                          _open,
                      const SingleActivator(LogicalKeyboardKey.arrowUp): _open,
                      const SingleActivator(LogicalKeyboardKey.home): _open,
                      const SingleActivator(LogicalKeyboardKey.end): _open,
                    },
                    child: DropletButton(
                      key: const ValueKey('select-search-trigger'),
                      focusNode: _triggerFocus,
                      semanticLabel: 'City, $_city',
                      onPressed: _toggle,
                      style: DropletButtonStyle(
                        shape: const WidgetStatePropertyAll(StadiumBorder()),
                        minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
                        // CSS border-box: the 1px source border insets content
                        // by 1px on each side; Flutter's DecoratedBox does not.
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.only(left: 21, right: 17),
                        ),
                        textStyle: WidgetStatePropertyAll(
                          TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 15,
                            height: 1.5,
                            leadingDistribution: TextLeadingDistribution.even,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0,
                          ),
                        ),
                        foregroundColor: WidgetStatePropertyAll(ink),
                        backgroundColor: const WidgetStatePropertyAll(
                          Color(0x00000000),
                        ),
                        overlayColor: const WidgetStatePropertyAll(
                          Color(0x00000000),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              _city,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Opacity(
                            opacity: 0.6,
                            child: _StrokeGlyph(
                              _GlyphKind.chevron,
                              size: 16,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  content: _Results(
                    city: _city,
                    onClose: _menu.close,
                    select: (city) {
                      setState(() => _city = city);
                      _menu.close();
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Folds case and Latin diacritics the way UI SDK's `matchRanges` does for a
/// browser's language: `İ`/`I`/`ı` and `ü` find `i` and `u` (`izmir`,
/// `istanbul`, `turkiye`, `munich`), while text length stays one-to-one so
/// highlight ranges map back onto the original label.
String _fold(String value) {
  final out = StringBuffer();
  for (final rune in value.runes) {
    final char = String.fromCharCode(rune);
    final lower = char.toLowerCase();
    for (final unit in lower.runes) {
      final folded = switch (unit) {
        0x00df => 'ss',
        0x0130 || 0x0131 => 'i',
        0x00e0 ||
        0x00e1 ||
        0x00e2 ||
        0x00e3 ||
        0x00e4 ||
        0x00e5 ||
        0x0101 => 'a',
        0x00e7 || 0x0107 || 0x010d => 'c',
        0x00e8 || 0x00e9 || 0x00ea || 0x00eb || 0x0113 || 0x011b => 'e',
        0x011f => 'g',
        0x00ec || 0x00ed || 0x00ee || 0x00ef || 0x012b => 'i',
        0x0142 => 'l',
        0x00f1 || 0x0144 || 0x0148 => 'n',
        0x00f2 ||
        0x00f3 ||
        0x00f4 ||
        0x00f5 ||
        0x00f6 ||
        0x00f8 ||
        0x014d => 'o',
        0x015f || 0x015b || 0x0161 => 's',
        0x00f9 || 0x00fa || 0x00fb || 0x00fc || 0x016b || 0x016f => 'u',
        0x00fd || 0x00ff => 'y',
        0x017a || 0x017c || 0x017e => 'z',
        _ when unit >= 0x0300 && unit <= 0x036f => '',
        _ => String.fromCharCode(unit),
      };
      out.write(folded);
    }
  }
  return out.toString();
}

class _CityGroup {
  _CityGroup(this.name, this.cities)
    : foldedName = _fold(name),
      foldedCities = [for (final city in cities) (city, _fold(city))];
  final String name;
  final List<String> cities;
  final String foldedName;
  final List<(String, String)> foldedCities;
}

class _VisibleGroup {
  const _VisibleGroup(this.group, this.cities);
  final _CityGroup group;
  final List<String> cities;
}

class _Results extends StatefulWidget {
  const _Results({
    required this.city,
    required this.select,
    required this.onClose,
  });
  final String city;
  final ValueChanged<String> select;
  final VoidCallback onClose;

  @override
  State<_Results> createState() => _ResultsState();
}

class _ResultsState extends State<_Results>
    implements TextSelectionGestureDetectorBuilderDelegate {
  static final _groups = [
    _CityGroup('Türkiye', const ['Ankara', 'Antalya', 'İstanbul', 'İzmir']),
    _CityGroup('Germany', const ['Berlin', 'Hamburg', 'Munich']),
    _CityGroup('Spain', const ['Barcelona', 'Madrid', 'Seville']),
    _CityGroup('Japan', const ['Kyoto', 'Osaka', 'Tokyo']),
  ];
  static final Set<String> _allCities = {
    for (final group in _groups) ...group.cities,
  };

  final _controller = TextEditingController();
  final _focus = FocusNode(debugLabel: 'Search cities');
  final _scroll = ScrollController();
  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();
  @override
  bool get forcePressEnabled => false;
  @override
  bool get selectionEnabled => true;
  late final _gestures = _SearchGestures(this);

  String _query = '';
  late List<_VisibleGroup> _visible;
  late List<String> _flat;
  String? _highlighted;
  late final _highlights = {
    for (final city in _allCities) city: ValueNotifier(city == _highlighted),
  };

  void _setHighlight(String? city) {
    if (_highlighted == city) return;
    final previous = _highlighted;
    // Initialize before updating the selected value so each notifier starts
    // with the state currently painted by its row.
    final highlights = _highlights;
    _highlighted = city;
    if (previous != null) highlights[previous]!.value = false;
    if (city != null) highlights[city]!.value = true;
  }

  @override
  void initState() {
    super.initState();
    _visible = _filter('');
    _flat = _flatten(_visible);
    _highlighted = _flat.contains(widget.city)
        ? widget.city
        : (_flat.isEmpty ? null : _flat.first);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _revealHighlighted();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    for (final highlight in _highlights.values) {
      highlight.dispose();
    }
    super.dispose();
  }

  static List<_VisibleGroup> _filter(String foldedQuery) {
    if (foldedQuery.isEmpty) {
      return [for (final group in _groups) _VisibleGroup(group, group.cities)];
    }
    final result = <_VisibleGroup>[];
    for (final group in _groups) {
      if (group.foldedName.contains(foldedQuery)) {
        result.add(_VisibleGroup(group, group.cities));
        continue;
      }
      final cities = [
        for (final entry in group.foldedCities)
          if (entry.$2.contains(foldedQuery)) entry.$1,
      ];
      if (cities.isNotEmpty) result.add(_VisibleGroup(group, cities));
    }
    return result;
  }

  static List<String> _flatten(List<_VisibleGroup> visible) => [
    for (final group in visible) ...group.cities,
  ];

  void _onQueryChanged(String value) {
    final folded = _fold(value.trim());
    final visible = _filter(folded);
    final flat = _flatten(visible);
    setState(() {
      _query = value;
      _visible = visible;
      _flat = flat;
      _setHighlight(flat.isEmpty ? null : flat.first);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scroll.hasClients && _scroll.offset != 0) _scroll.jumpTo(0);
    });
  }

  void _moveHighlight(int delta) {
    if (_flat.isEmpty) return;
    final current = _highlighted == null ? -1 : _flat.indexOf(_highlighted!);
    final int next;
    if (current == -1) {
      next = delta > 0 ? 0 : _flat.length - 1;
    } else {
      next = (current + delta) % _flat.length;
    }
    if (next == current) return;
    _setHighlight(_flat[next]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _revealHighlighted();
    });
  }

  void _moveHighlightToEdge({required bool first}) {
    if (_flat.isEmpty) return;
    final target = first ? _flat.first : _flat.last;
    if (_highlighted == target) return;
    _setHighlight(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _revealHighlighted();
    });
  }

  int? _offsetOf(String city) {
    var offset = 0;
    for (final visible in _visible) {
      offset += _groupHeight.toInt();
      for (final item in visible.cities) {
        if (item == city) return offset;
        offset += _rowHeight.toInt();
      }
    }
    return null;
  }

  void _revealHighlighted() {
    final city = _highlighted;
    if (city == null || !_scroll.hasClients) return;
    final top = _offsetOf(city);
    if (top == null) return;
    final position = _scroll.position;
    final viewport = position.viewportDimension;
    final bottom = top + _rowHeight;
    var target = position.pixels;
    if (top < target) {
      target = top.toDouble();
    } else if (bottom > target + viewport) {
      target = bottom - viewport;
    }
    target = target.clamp(0.0, position.maxScrollExtent);
    if (target != position.pixels) {
      _scroll.jumpTo(target);
      // The first post-frame can run before the scrollable's viewport has its
      // settled extent; one more pass keeps the selected row fully visible.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _highlighted == city) _revealHighlighted();
      });
    }
  }

  void _highlight(String city) {
    if (_highlighted == city) return;
    _setHighlight(city);
  }

  void _chooseHighlighted() {
    final city = _highlighted;
    if (city != null && _allCities.contains(city)) widget.select(city);
  }

  @override
  Widget build(BuildContext context) {
    final dark = DropletTheme.brightnessOf(context) == Brightness.dark;
    final ink = dark ? _darkInk : _lightInk;
    final foldedQuery = _fold(_query.trim());
    final rowStyleBase = TextStyle(
      fontFamily: 'Geist',
      fontSize: 15,
      height: 1.5,
      leadingDistribution: TextLeadingDistribution.even,
      letterSpacing: 0,
      color: ink,
    );
    final searchStyle = rowStyleBase.copyWith(fontWeight: FontWeight.w500);
    final hintStyle = rowStyleBase.copyWith(
      fontWeight: FontWeight.w400,
      color: ink.withValues(alpha: 0.6),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
            _moveHighlight(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
            _moveHighlight(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown, meta: true): () =>
            _moveHighlightToEdge(first: false),
        const SingleActivator(LogicalKeyboardKey.arrowUp, meta: true): () =>
            _moveHighlightToEdge(first: true),
        const SingleActivator(LogicalKeyboardKey.pageDown): () =>
            _moveHighlightToEdge(first: false),
        const SingleActivator(LogicalKeyboardKey.pageUp): () =>
            _moveHighlightToEdge(first: true),
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.tab): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.tab, shift: true):
            widget.onClose,
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            key: const ValueKey('select-search-row'),
            height: _rowHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Opacity(
                    opacity: 0.6,
                    child: _StrokeGlyph(
                      _GlyphKind.search,
                      size: 16,
                      color: ink,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _gestures.buildGestureDetector(
                      behavior: HitTestBehavior.opaque,
                      child: Stack(
                        alignment: AlignmentDirectional.centerStart,
                        children: [
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _controller,
                            child: ExcludeSemantics(
                              child: Text(
                                'Search cities',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: hintStyle,
                              ),
                            ),
                            builder: (context, value, child) =>
                                value.text.isEmpty
                                ? child!
                                : const SizedBox.shrink(),
                          ),
                          Semantics(
                            label: 'Search cities',
                            enabled: true,
                            child: EditableText(
                              key: editableTextKey,
                              controller: _controller,
                              focusNode: _focus,
                              style: searchStyle,
                              cursorColor: ink,
                              backgroundCursorColor: ink.withValues(alpha: 0.4),
                              selectionColor: const Color(0xff3291ff)
                                  .withValues(alpha: 0.28),
                              rendererIgnoresPointer: true,
                              selectionControls:
                                  DropletSelectionControls.instance,
                              contextMenuBuilder: DropletSelectionControls.menu,
                              enableInteractiveSelection: true,
                              maxLines: 1,
                              autofocus: true,
                              enableSuggestions: false,
                              smartDashesType: SmartDashesType.disabled,
                              smartQuotesType: SmartQuotesType.disabled,
                              spellCheckConfiguration:
                                  const SpellCheckConfiguration.disabled(),
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.done,
                              onChanged: _onQueryChanged,
                              onSubmitted: (_) => _chooseHighlighted(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            key: const ValueKey('select-search-divider'),
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: SizedBox(
              height: 1,
              child: ColoredBox(color: ink.withValues(alpha: 0.1)),
            ),
          ),
          if (_visible.isEmpty)
            Padding(
              key: const ValueKey('select-search-empty'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: Text(
                'No city found',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: 14,
                  height: 20 / 14,
                  leadingDistribution: TextLeadingDistribution.even,
                  fontWeight: FontWeight.w400,
                  letterSpacing: 0,
                  color: ink.withValues(alpha: 0.6),
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: _listMaxHeight),
              child: ListView(
                key: const ValueKey('select-search-list'),
                controller: _scroll,
                primary: false,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                physics: const ClampingScrollPhysics(),
                children: [
                  for (final visible in _visible) ...[
                    SizedBox(
                      key: ValueKey('select-heading-${visible.group.name}'),
                      height: _groupHeight,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                        child: Text(
                          visible.group.name,
                          textAlign: TextAlign.start,
                          style: TextStyle(
                            fontFamily: 'Geist',
                            fontSize: 12,
                            height: 16 / 12,
                            leadingDistribution: TextLeadingDistribution.even,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0,
                            color: ink.withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                    ),
                    for (final city in visible.cities)
                      ValueListenableBuilder<bool>(
                        key: ValueKey('city-$city'),
                        valueListenable: _highlights[city]!,
                        builder: (context, highlighted, _) => _CityRow(
                          city: city,
                          selected: widget.city == city,
                          highlighted: highlighted,
                          query: foldedQuery,
                          labelFolded: visible.group.foldedCities
                              .firstWhere((entry) => entry.$1 == city)
                              .$2,
                          ink: ink,
                          dark: dark,
                          onHover: () => _highlight(city),
                          onPressed: () => widget.select(city),
                        ),
                      ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CityRow extends StatelessWidget {
  const _CityRow({
    required this.city,
    required this.selected,
    required this.highlighted,
    required this.query,
    required this.labelFolded,
    required this.ink,
    required this.dark,
    required this.onHover,
    required this.onPressed,
  });
  final String city;
  final bool selected, highlighted, dark;
  final String query, labelFolded;
  final Color ink;
  final VoidCallback onHover, onPressed;

  TextSpan _label() {
    final base = TextStyle(
      fontFamily: 'Geist',
      fontSize: 15,
      height: 1.5,
      leadingDistribution: TextLeadingDistribution.even,
      letterSpacing: 0,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
    );
    final trimmed = query.trim();
    final index = trimmed.isEmpty ? -1 : labelFolded.indexOf(trimmed);
    if (index == -1 || index + trimmed.length > city.length) {
      return TextSpan(
        text: city,
        style: base.copyWith(color: ink),
      );
    }
    final end = index + trimmed.length;
    return TextSpan(
      style: base,
      children: [
        if (index > 0)
          TextSpan(
            text: city.substring(0, index),
            style: TextStyle(color: ink.withValues(alpha: 0.6)),
          ),
        TextSpan(
          text: city.substring(index, end),
          style: TextStyle(color: ink),
        ),
        if (end < city.length)
          TextSpan(
            text: city.substring(end),
            style: TextStyle(color: ink.withValues(alpha: 0.6)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeFocus(
      child: Semantics(
        selected: selected,
        child: DropletActionTarget.builder(
          onPressed: onPressed,
          onHover: (hover) {
            if (hover) onHover();
          },
          selected: selected,
          builder: (context, states, child) => DecoratedBox(
            decoration: BoxDecoration(
              color: highlighted
                  ? (dark ? const Color(0x1fffffff) : const Color(0x14000000))
                  : const Color(0x00000000),
              borderRadius: BorderRadius.circular(16),
            ),
            child: child,
          ),
          child: SizedBox(
            height: _rowHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text.rich(_label(), maxLines: 1, softWrap: false),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 12),
                    _StrokeGlyph(_GlyphKind.check, size: 16, color: ink),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchGestures extends TextSelectionGestureDetectorBuilder {
  _SearchGestures(TextSelectionGestureDetectorBuilderDelegate delegate)
    : super(delegate: delegate);
}

enum _GlyphKind { chevron, search, check }

/// Exact upstream SVG paths at their source sizes: chevron/search stroke 2
/// over a 24 viewBox at 16px, check stroke 2.4 over 24 viewBox at 16px.
class _StrokeGlyph extends StatelessWidget {
  const _StrokeGlyph(this.kind, {required this.size, required this.color});
  final _GlyphKind kind;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _StrokeGlyphPainter(kind, color)),
  );
}

class _StrokeGlyphPainter extends CustomPainter {
  const _StrokeGlyphPainter(this.kind, this.color);
  final _GlyphKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = kind == _GlyphKind.check ? 2.4 : 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (kind) {
      case _GlyphKind.chevron:
        canvas.drawPath(
          Path()
            ..moveTo(6, 9)
            ..lineTo(12, 15)
            ..lineTo(18, 9),
          paint,
        );
      case _GlyphKind.search:
        canvas.drawCircle(const Offset(11, 11), 7, paint);
        canvas.drawPath(
          Path()
            ..moveTo(20, 20)
            ..lineTo(16, 16),
          paint,
        );
      case _GlyphKind.check:
        canvas.drawPath(
          Path()
            ..moveTo(5, 12.5)
            ..lineTo(9.5, 17)
            ..lineTo(19, 7.5),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(_StrokeGlyphPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}
