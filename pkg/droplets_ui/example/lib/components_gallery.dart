import 'package:flutter/services.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'catalog_appearance.dart';
import 'catalog_icons.dart';
import 'catalog_page.dart';
import 'destination_row.dart';

const _material = DropletMaterial(tint: Color(0x503A6572), blurSigma: 5);
const _panel = DropletMaterial(tint: Color(0xAA223749), blurSigma: 8);
const _destinations = [
  'Dahab',
  'Nuweiba',
  'Saint Catherine',
  'Sharm El Sheikh',
];

/// The navigator belongs to this gallery tab, so search and popup routes
/// exercise the same local Navigator ownership as an ordinary app.
class ComponentsGallery extends StatelessWidget {
  const ComponentsGallery({super.key});

  @override
  Widget build(BuildContext context) => Navigator(
    onGenerateRoute: (settings) => catalogPageRoute<void>(
      settings: settings,
      builder: (context) => const _Workspace(),
    ),
  );
}

class _Workspace extends StatefulWidget {
  const _Workspace();

  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  final _search = DropletSearchController();
  final _menu = MenuController();
  final _menuFocus = FocusNode();
  final _popover = MenuController();
  final _popoverFocus = FocusNode();
  final _expansion = ExpansibleController();
  final _regionText = TextEditingController();
  String _region = 'All destinations';
  String _sort = 'Recommended';
  String? _selection;
  bool _bookmarked = false;
  bool _showDetails = false;
  int _reset = 0;

  @override
  void dispose() {
    _search.dispose();
    _menuFocus.dispose();
    _popoverFocus.dispose();
    _expansion.dispose();
    _regionText.dispose();
    super.dispose();
  }

  void _choose(String destination) {
    _search.closeView(destination);
    setState(() {
      _selection = destination;
      _reset++;
    });
  }

  void _clear() {
    setState(() {
      _selection = null;
      _region = 'All destinations';
      _sort = 'Recommended';
      _bookmarked = false;
      _search.clear();
      _regionText.text = _region;
    });
  }

  Future<void> _copySummary() async {
    await Clipboard.setData(
      ClipboardData(
        text: [
          'Destination: ${_selection ?? 'Not selected'}',
          'Region: $_region',
          'Sort: $_sort',
          'Bookmarked only: $_bookmarked',
        ].join('\n'),
      ),
    );
    if (!mounted) return;
    const DropletToast(
      title: Text('Summary copied'),
      description: Text('Your journey details are ready to share.'),
      icon: Icon(CatalogIcons.check_circle_outline),
    ).show(context);
  }

  void _changeSort(String value) {
    setState(() {
      _sort = value;
      _reset++;
    });
  }

  Future<void> _showDestination() async {
    final selected = _selection;
    if (selected == null) return;
    await Navigator.of(context).push<void>(
      catalogPageRoute<void>(
        builder: (context) => CatalogPage(
          header: DropletAppBar(title: Text(selected), material: _panel),
          body: Stack(
            fit: StackFit.expand,
            children: [
              const CustomPaint(painter: _Backdrop()),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: DropletCard(
                    material: _panel,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(CatalogIcons.place_outlined, size: 44),
                          const SizedBox(height: 12),
                          Text(
                            selected,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w400,
                              height: 32 / 24,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text('Selected destination preview'),
                          const SizedBox(height: 16),
                          DropletButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Back to workspace'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CatalogPage(
    behindHeader: true,
    header: DropletAppBar(
      title: const Text('Components'),
      automaticallyImplyLeading: false,
      material: _panel,
      actions: [
        DropletPopupMenuButton<String>(
          key: const ValueKey('components-popup'),
          tooltip: 'Workspace options',
          material: _material,
          icon: const Icon(CatalogIcons.more_vert),
          itemBuilder: (context) => const [
            DropletPopupMenuItem(
              value: 'clear',
              child: Text('Clear workspace'),
            ),
            DropletPopupMenuItem(
              value: 'details',
              child: Text('Toggle details'),
            ),
          ],
          onSelected: (value) {
            if (value == 'clear') {
              _clear();
              setState(() => _reset++);
            } else {
              if (_expansion.isExpanded) {
                _expansion.collapse();
              } else {
                _expansion.expand();
              }
            }
          },
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: Stack(
      fit: StackFit.expand,
      children: [
        const CustomPaint(painter: _Backdrop()),
        SafeArea(
          child: SingleChildScrollView(
            key: const ValueKey('components-scroll'),
            padding: const EdgeInsets.fromLTRB(16, 72, 16, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'DROPLETS UI / NATIVE COMPOSITION',
                      style: TextStyle(
                        letterSpacing: 1.6,
                        fontSize: 12,
                        color: Color(0xFF9CE5DA),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Plan a journey',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w400,
                        height: 36 / 28,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Search, choose filters, and review a destination. '
                      'Native overlays and navigation, with shared optical surfaces.',
                    ),
                    const SizedBox(height: 18),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final left = _filters();
                        final right = _review();
                        if (constraints.maxWidth >= 780) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: left),
                              const SizedBox(width: 16),
                              Expanded(child: right),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [left, const SizedBox(height: 16), right],
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'The menu and popover use a shared optical panel. '
                      'Search opens a local Widgets route. Dropdown and popup '
                      'menus keep typed selection and keyboard focus.',
                      style: TextStyle(
                        color: CatalogAppearance.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _filters() => _Section(
    heading: 'Explore',
    caption: 'Search and filter',
    children: [
      DropletSearchAnchor.bar(
        key: const ValueKey('components-search'),
        searchController: _search,
        barHintText: 'Search all destinations',
        material: _material,
        suggestionsBuilder: (context, controller) => [
          for (final name in _destinations.where(
            (name) =>
                name.toLowerCase().contains(controller.text.toLowerCase()),
          ))
            DropletActionTarget(
              child: Row(
                children: [
                  const Icon(CatalogIcons.place_outlined),
                  const SizedBox(width: 12),
                  Text(name),
                ],
              ),
              onPressed: () => _choose(name),
            ),
        ],
      ),
      const SizedBox(height: 14),
      DropletDropdownMenu<String>(
        key: const ValueKey('components-region'),
        controller: _regionText,
        initialSelection: _region,
        expandedInsets: EdgeInsets.zero,
        selectOnly: true,
        label: const Text('Region'),
        material: _material,
        dropdownMenuEntries: const [
          DropletDropdownMenuEntry(
            value: 'All destinations',
            label: 'All destinations',
          ),
          DropletDropdownMenuEntry(value: 'Red Sea', label: 'Red Sea'),
          DropletDropdownMenuEntry(value: 'Mountains', label: 'Mountains'),
        ],
        onSelected: (value) {
          if (value != null) {
            setState(() {
              _region = value;
              _reset++;
            });
          }
        },
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 10,
        runSpacing: 8,
        children: [
          DropletMenuAnchor(
            controller: _menu,
            childFocusNode: _menuFocus,
            semanticLabel: 'Sorting options',
            material: _panel,
            alignmentOffset: const Offset(0, 8),
            menuChildren: [
              for (final sort in [
                'Recommended',
                'Alphabetical',
                'Recently added',
              ])
                DropletMenuItemButton(
                  leadingIcon: Icon(
                    sort == _sort ? CatalogIcons.check : CatalogIcons.sort,
                  ),
                  onPressed: () => _changeSort(sort),
                  child: Text(sort),
                ),
            ],
            builder: (context, controller, child) => DropletButton.icon(
              key: const ValueKey('components-sort'),
              focusNode: _menuFocus,
              material: _material,
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              icon: const Icon(CatalogIcons.sort),
              label: const Text('Sort'),
            ),
          ),
          DropletPopover(
            controller: _popover,
            childFocusNode: _popoverFocus,
            material: _panel,
            semanticLabel: 'About filters',
            alignmentOffset: const Offset(0, 8),
            constraints: const BoxConstraints(maxWidth: 260),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Filter guide',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    height: 24 / 16,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Use a region to narrow the destination list. '
                  'Sorting changes the order of the visible results. '
                  'Search can find any destination.',
                ),
                const SizedBox(height: 8),
                DropletTextButton(
                  onPressed: _popover.close,
                  child: const Text('Close guide'),
                ),
              ],
            ),
            builder: (context, controller, child) => DropletButton.icon(
              key: const ValueKey('components-popover'),
              focusNode: _popoverFocus,
              material: _material,
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              icon: const Icon(CatalogIcons.info_outline),
              label: const Text('Guide'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          DropletCheckbox(
            value: _bookmarked,
            material: _material,
            onChanged: (value) => setState(() {
              _bookmarked = value ?? false;
              _reset++;
            }),
          ),
          const SizedBox(width: 8),
          const Expanded(child: Text('Bookmarked only')),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          const Expanded(child: Text('Matching destinations')),
          DropletBadge.count(
            count: _visibleDestinations().length,
            material: _panel,
            textColor: CatalogAppearance.white,
            semanticsLabel: '${_visibleDestinations().length} destinations',
          ),
        ],
      ),
      const SizedBox(height: 8),
      DropletLinearProgressIndicator(
        key: const ValueKey('components-filter-coverage'),
        value: _visibleDestinations().length / _destinations.length,
        semanticsLabel: 'Fraction of destinations matching filters',
        minHeight: 6,
        material: _material,
        color: const Color(0xFF9CE5DA),
      ),
      const SizedBox(height: 8),
      for (final destination in _visibleDestinations())
        DestinationRow(
          leading: const Icon(CatalogIcons.place_outlined),
          title: Text(destination),
          trailing: Icon(
            _selection == destination
                ? CatalogIcons.check_circle
                : CatalogIcons.chevron_right,
          ),
          onTap: () => setState(() {
            _selection = destination;
            _reset++;
          }),
        ),
      if (_visibleDestinations().isEmpty)
        const Padding(
          padding: EdgeInsets.all(8),
          child: Text('No matching destinations'),
        ),
    ],
  );

  List<String> _visibleDestinations() {
    final result = _destinations.where((destination) {
      final mountains = destination == 'Saint Catherine';
      final bookmarked = destination == 'Dahab' || destination == 'Nuweiba';
      return (!_bookmarked || bookmarked) &&
          (_region == 'All destinations' ||
              (_region == 'Mountains' ? mountains : !mountains));
    }).toList();
    if (_sort == 'Alphabetical') result.sort();
    if (_sort == 'Recently added') return result.reversed.toList();
    return result;
  }

  Widget _review() => _Section(
    heading: 'Workspace',
    caption: 'Review and actions',
    children: [
      DropletExpansionTile(
        key: const PageStorageKey('components-details'),
        controller: _expansion,
        initiallyExpanded: false,
        maintainState: true,
        material: _material,
        title: const Text('Current filters'),
        subtitle: Text(_showDetails ? 'Details open' : 'Expand to review'),
        onExpansionChanged: (expanded) =>
            setState(() => _showDetails = expanded),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Selected region: $_region'),
          const SizedBox(height: 6),
          Text('Order: $_sort'),
          const SizedBox(height: 6),
          Text('Bookmarks: ${_bookmarked ? 'Only saved' : 'All'}'),
        ],
      ),
      const SizedBox(height: 16),
      Text(
        _selection ?? 'No destination selected',
        key: const ValueKey('components-selection'),
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w400,
          height: 28 / 22,
        ),
      ),
      const SizedBox(height: 10),
      DropletFilledButton.icon(
        onPressed: _selection == null ? null : _showDestination,
        // The surrounding panel is deliberately dark glass. Match foreground
        // to that material even when the live backdrop mapping degrades.
        material: _panel,
        style: DropletButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            final color = DropletPalette.of(context).onSurface;
            return states.contains(WidgetState.disabled)
                ? color.withValues(alpha: .38)
                : color;
          }),
        ),
        icon: const Icon(CatalogIcons.arrow_forward),
        label: const Text('Open destination'),
      ),
      const SizedBox(height: 12),
      DropletActionButton(
        resetKey: (_selection, _region, _sort, _bookmarked),
        resetAfter: const Duration(seconds: 2),
        material: _material,
        onPressed: _copySummary,
        contentBuilder: (context, state, child) => switch (state.phase) {
          DropletActionPhase.running => const Text('Copying…'),
          DropletActionPhase.completed => const Text('Copied'),
          DropletActionPhase.failed => const Text('Retry copy'),
          _ => child,
        },
        child: const Text('Copy summary'),
      ),
      const SizedBox(height: 16),
      DropletSlideToConfirm(
        resetKey: _reset,
        resetAfter: const Duration(seconds: 2),
        material: _material,
        onConfirm: () async => _clear(),
        contentBuilder: (context, state, child) => switch (state.phase) {
          DropletActionPhase.completed => const Text('Filters cleared'),
          _ => child,
        },
        child: const Text('Slide to clear filters'),
      ),
    ],
  );
}

class _Section extends StatelessWidget {
  const _Section({
    required this.heading,
    required this.caption,
    required this.children,
  });

  final String heading, caption;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DropletCard(
    material: _panel,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(caption, style: const TextStyle(color: Color(0xFF9CE5DA))),
          const SizedBox(height: 4),
          Text(
            heading,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w400,
              height: 32 / 24,
            ),
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );
}

class _Backdrop extends CustomPainter {
  const _Backdrop();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF12253D), Color(0xFF256B75), Color(0xFF151E36)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(bounds);
    canvas.drawRect(bounds, paint);
    paint.shader = null;
    for (var i = 0; i < 4; i++) {
      final y = size.height * (.12 + .22 * i);
      canvas.drawPath(
        Path()
          ..moveTo(-24, y)
          ..cubicTo(
            size.width * .25,
            y - 80,
            size.width * .75,
            y + 110,
            size.width + 24,
            y,
          ),
        paint
          ..color = [
            const Color(0xFF397A85),
            const Color(0xFF33629B),
            const Color(0xFFA87A59),
            const Color(0xFF3E7185),
          ][i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 54,
      );
    }
  }

  @override
  bool shouldRepaint(_Backdrop oldDelegate) => false;
}
