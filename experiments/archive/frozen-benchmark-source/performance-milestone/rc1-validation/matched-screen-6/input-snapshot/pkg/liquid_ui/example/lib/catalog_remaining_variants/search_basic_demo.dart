import 'dart:async';

import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned glass-search-basic: layered native search with delayed file results.
/// Chips replace the upstream droplets and inline completion.
class SearchBasicDemo extends StatefulWidget {
  const SearchBasicDemo({super.key});
  @override
  State<SearchBasicDemo> createState() => _SearchBasicDemoState();
}

typedef _Item = ({
  String label,
  String group,
  String keywords,
  String description,
});

class _SearchBasicDemoState extends State<SearchBasicDemo> {
  static const _items = <_Item>[
    (label: 'Calendar', group: 'Apps', keywords: 'hijri', description: ''),
    (label: 'Maps', group: 'Apps', keywords: '', description: ''),
    (label: 'Notes', group: 'Apps', keywords: '', description: ''),
    (
      label: 'Prayer times',
      group: 'Apps',
      keywords: 'salah adhan',
      description: '',
    ),
    (label: 'Qibla', group: 'Apps', keywords: 'compass kaaba', description: ''),
    (label: 'Quran', group: 'Apps', keywords: 'mushaf', description: ''),
    (
      label: 'Bilal ibn Rabah',
      group: 'People',
      keywords: '',
      description: 'The first muezzin',
    ),
    (
      label: 'Muadh ibn Jabal',
      group: 'People',
      keywords: '',
      description: 'Teacher of Yemen',
    ),
    (
      label: 'Musab ibn Umayr',
      group: 'People',
      keywords: '',
      description: 'Envoy to Medina',
    ),
    (
      label: 'Umar ibn al-Khattab',
      group: 'People',
      keywords: '',
      description: 'Al-Faruq',
    ),
    (
      label: 'New note',
      group: 'Actions',
      keywords: 'create write',
      description: '',
    ),
    (
      label: 'Give sadaqah',
      group: 'Actions',
      keywords: 'charity donate',
      description: '',
    ),
    (
      label: 'Mute for prayer',
      group: 'Actions',
      keywords: 'silence quiet',
      description: '',
    ),
    (label: 'Night mode', group: 'Actions', keywords: 'dark', description: ''),
    (
      label: 'Friday khutbah notes.md',
      group: 'Files',
      keywords: '',
      description: 'Documents',
    ),
    (
      label: 'Hajj checklist.pdf',
      group: 'Files',
      keywords: '',
      description: 'Documents',
    ),
    (
      label: 'Nawawi forty hadith.pdf',
      group: 'Files',
      keywords: '',
      description: 'Documents',
    ),
    (
      label: 'Ramadan plan.md',
      group: 'Files',
      keywords: '',
      description: 'Documents',
    ),
    (
      label: 'Sirah reading list.md',
      group: 'Files',
      keywords: '',
      description: 'Documents',
    ),
    (
      label: 'Zakat sheet.xlsx',
      group: 'Files',
      keywords: '',
      description: 'Documents',
    ),
  ];
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _delay;
  String _layer = 'All';
  String? _opened;
  bool _active = false, _filesReady = false;

  void _search() {
    _delay?.cancel();
    setState(() {
      _active = true;
      _filesReady = false;
    });
    _delay = Timer(const Duration(milliseconds: 500), () {
      if (mounted) setState(() => _filesReady = true);
    });
  }

  Iterable<_Item> get _results {
    final query = _controller.text.trim().toLowerCase();
    return _items.where(
      (item) =>
          (_layer == 'All' || item.group == _layer) &&
          (item.group != 'Files' || _filesReady) &&
          '${item.label} ${item.keywords}'.toLowerCase().contains(query),
    );
  }

  void _choose(_Item item) {
    _delay?.cancel();
    _controller.clear();
    _focus.unfocus();
    setState(() {
      _opened = item.label;
      _active = false;
      _layer = 'All';
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 400),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidSearchBar(
          controller: _controller,
          focusNode: _focus,
          hintText: _opened == null
              ? 'Search'
              : 'Opened $_opened. Search again',
          leading: const Icon(Icons.search),
          onTap: _search,
          onChanged: (_) => _search(),
          onSubmitted: (_) {
            if (_results.isNotEmpty) _choose(_results.first);
          },
        ),
        if (_active) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            children: [
              for (final layer in ['All', 'Apps', 'Files', 'People', 'Actions'])
                ChoiceChip(
                  label: Text(layer),
                  selected: _layer == layer,
                  onSelected: (_) {
                    _layer = layer;
                    _search();
                  },
                ),
            ],
          ),
          if (!_filesReady && (_layer == 'All' || _layer == 'Files'))
            const LinearProgressIndicator(),
          for (final item in _results.take(3))
            ListTile(
              dense: true,
              title: Text(item.label),
              subtitle: Text(
                item.description.isEmpty ? item.group : item.description,
              ),
              onTap: () => _choose(item),
            ),
          if (_filesReady && _results.isEmpty) const Text('No results'),
        ],
        const Text(
          'Local search; delayed files, no droplet morph or inline completion.',
        ),
      ],
    ),
  );
}
