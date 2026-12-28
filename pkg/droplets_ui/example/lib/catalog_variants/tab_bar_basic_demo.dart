import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_stage.dart';
import 'tab_bar_support.dart';

const _items = <DropletFloatingTabBarItem>[
  DropletFloatingTabBarItem(
    value: 'music',
    label: 'Music',
    glyph: TabBarGlyphIcon.musicNote03,
  ),
  DropletFloatingTabBarItem(
    value: 'library',
    label: 'Library',
    glyph: TabBarGlyphIcon.library,
  ),
  DropletFloatingTabBarItem(
    value: 'saved',
    label: 'Saved',
    glyph: TabBarGlyphIcon.favourite,
  ),
  DropletFloatingTabBarItem(
    value: 'profile',
    label: 'Profile',
    glyph: TabBarGlyphIcon.user,
  ),
];

/// Pinned example: glass-tab-bar-basic. A floating capsule bar over the
/// reference 13 × 7 grid, with an optical selection lens and pull stretch.
class TabBarBasicDemo extends StatefulWidget {
  const TabBarBasicDemo({super.key});

  @override
  State<TabBarBasicDemo> createState() => _TabBarBasicDemoState();
}

class _TabBarBasicDemoState extends State<TabBarBasicDemo> {
  String _selected = 'music';

  @override
  Widget build(BuildContext context) => ReferenceButtonStage(
    // The pinned composition is h-[22rem] on the page's faded 40 px grid.
    height: 22 * 16,
    child: DropletFloatingTabBar(
      items: _items,
      selected: _selected,
      onChanged: (value) => setState(() => _selected = value),
      semanticLabel: 'Music library',
    ),
  );
}
