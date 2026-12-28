import '../catalog_icons.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned glass-search-basic: layered native search with delayed file results.
/// Real layer droplets and inline results over a captured scene.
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
  String? _opened;

  List<DropletSearchItem> _group(String name, IconData icon) => [
    for (final item in _items.where((item) => item.group == name))
      DropletSearchItem(
        value: item.label,
        label: item.label,
        description: item.description.isEmpty ? null : item.description,
        keywords: item.keywords.split(' '),
        icon: Icon(icon),
      ),
  ];

  late final _layers = <DropletSearchLayer>[
    DropletSearchLayer(
      value: 'Apps',
      label: 'Apps',
      icon: const Icon(CatalogIcons.apps),
      items: _group('Apps', CatalogIcons.apps),
    ),
    DropletSearchLayer(
      value: 'Files',
      label: 'Files',
      icon: const Icon(CatalogIcons.folder_outlined),
      search: (query, cancellation) async {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (cancellation.isCancelled) return [];
        return _group('Files', CatalogIcons.description_outlined)
            .where(
              (item) => item.label.toLowerCase().contains(query.toLowerCase()),
            )
            .toList();
      },
    ),
    DropletSearchLayer(
      value: 'People',
      label: 'People',
      icon: const Icon(CatalogIcons.people_outline),
      items: _group('People', CatalogIcons.person_outline),
    ),
    DropletSearchLayer(
      value: 'Actions',
      label: 'Actions',
      icon: const Icon(CatalogIcons.bolt),
      items: _group('Actions', CatalogIcons.bolt),
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ReferenceButtonStage(
    height: 480,
    child: Padding(
      padding: const EdgeInsets.only(top: 216),
      child: Align(
        alignment: Alignment.topCenter,
        child: DropletSearchBar.layered(
          layers: _layers,
          controller: _controller,
          constraints: const BoxConstraints(maxWidth: 448),
          hintText: _opened == null
              ? 'Search'
              : 'Opened $_opened. Search again',
          limit: 3,
          maxResultsHeight: 216,
          onAction: (item, layer) async {
            if (mounted) setState(() => _opened = item.label);
          },
        ),
      ),
    ),
  );
}
