import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

/// A field in an anchored panel filters cities by name or country.
class SelectSearchDemo extends StatefulWidget {
  const SelectSearchDemo({super.key});

  @override
  State<SelectSearchDemo> createState() => _CitySelector();
}

class _CitySelector extends State<SelectSearchDemo> {
  final _menu = MenuController();
  String _city = 'İzmir';

  @override
  Widget build(BuildContext context) => ReferenceButtonStage(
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
              const Text(
                'City',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8),
              DropletPopover(
                controller: _menu,
                semanticLabel: 'Choose a city',
                matchWidth: true,
                opening: DropletPopupOpening.stretch,
                alignmentOffset: const Offset(0, 12),
                padding: const EdgeInsets.all(6),
                builder: (context, menu, child) => DropletButton(
                  semanticLabel: 'City, $_city',
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                  style: DropletButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_city),
                      const DropletSymbol(DropletGlyph.down, size: 16),
                    ],
                  ),
                ),
                content: _Results(
                  city: _city,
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

class _Results extends StatefulWidget {
  const _Results({required this.city, required this.select});
  final String city;
  final ValueChanged<String> select;

  @override
  State<_Results> createState() => _ResultsState();
}

class _ResultsState extends State<_Results> {
  static const _cities = {
    'Türkiye': ['Ankara', 'Antalya', 'İstanbul', 'İzmir'],
    'Germany': ['Berlin', 'Hamburg', 'Munich'],
    'Spain': ['Barcelona', 'Madrid', 'Seville'],
    'Japan': ['Kyoto', 'Osaka', 'Tokyo'],
  };
  String query = '';
  String _normalize(String value) =>
      value.replaceAll('İ', 'i').toLowerCase().trim();

  @override
  Widget build(BuildContext context) {
    final filtered = {
      for (final group in _cities.entries)
        group.key: group.value
            .where((city) => _normalize('${group.key} $city').contains(query))
            .toList(),
    }..removeWhere((_, items) => items.isEmpty);
    final matches = filtered.values.expand((items) => items);
    return SizedBox(
      height: 288,
      child: Column(
        children: [
          DropletTextField(
            autofocus: true,
            decoration: const DropletInputDecoration(
              hintText: 'Search cities',
              leading: DropletSymbol(DropletGlyph.search),
            ),
            onChanged: (value) => setState(() => query = _normalize(value)),
            onSubmitted: (_) {
              if (matches.isNotEmpty) widget.select(matches.first);
            },
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(child: Text('No city found'))
                : ListView(
                    key: ValueKey(query),
                    primary: false,
                    padding: EdgeInsets.zero,
                    children: [
                      for (final group in filtered.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                          child: Text(
                            group.key,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        for (final city in group.value)
                          DropletActionTarget(
                            selected: widget.city == city,
                            onPressed: () => widget.select(city),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: Text(city)),
                                  if (widget.city == city)
                                    const DropletSymbol(
                                      DropletGlyph.check,
                                      size: 16,
                                    ),
                                ],
                              ),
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
