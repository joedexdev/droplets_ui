import 'dart:math' as math;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'tab_bar_support.dart';

const _items = <DropletFloatingTabBarItem>[
  DropletFloatingTabBarItem(
    value: 'home',
    label: 'Home',
    glyph: TabBarGlyphIcon.home03,
  ),
  DropletFloatingTabBarItem(
    value: 'search',
    label: 'Search',
    glyph: TabBarGlyphIcon.search01,
  ),
  DropletFloatingTabBarItem(
    value: 'inbox',
    label: 'Inbox',
    glyph: TabBarGlyphIcon.mail01,
  ),
  DropletFloatingTabBarItem(
    value: 'profile',
    label: 'Profile',
    glyph: TabBarGlyphIcon.user,
  ),
];

/// Pinned example: glass-tab-bar-lens. Two independent bars hold the same
/// sections; the first lifts into a frosted lens and the second into the
/// kit's clear liquid lens.
class TabBarLensDemo extends StatefulWidget {
  const TabBarLensDemo({super.key});

  @override
  State<TabBarLensDemo> createState() => _TabBarLensDemoState();
}

class _TabBarLensDemoState extends State<TabBarLensDemo> {
  String _frosted = 'home';
  String _liquid = 'home';

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? math.min(576.0, constraints.maxWidth)
            : 576.0;
        return SizedBox(
          width: width,
          height: 2 * 56 + 2 * 62 + 56,
          child: DropletScene.painted(
            painter: TabBarStageBackdrop(brightness),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 56),
              child: Column(
                children: [
                  DropletFloatingTabBar(
                    items: _items,
                    selected: _frosted,
                    onChanged: (value) => setState(() => _frosted = value),
                    semanticLabel: 'Frosted lens',
                    lens: TabBarLensKind.frosted,
                  ),
                  const SizedBox(height: 56),
                  DropletFloatingTabBar(
                    items: _items,
                    selected: _liquid,
                    onChanged: (value) => setState(() => _liquid = value),
                    semanticLabel: 'Liquid lens',
                    lens: TabBarLensKind.liquid,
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
