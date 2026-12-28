import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

/// Pinned example: glass-tabs-icons. Change the actual block layout using
/// icon-and-label segments. Foreground widgets are not optically warped.
class TabsIconsDemo extends StatefulWidget {
  const TabsIconsDemo({super.key});

  @override
  State<TabsIconsDemo> createState() => _TabsIconsDemoState();
}

class _TabsIconsDemoState extends State<TabsIconsDemo> {
  String _layout = 'Grid';

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final columns = _layout == 'Grid' ? 3 : 1;
    final count = _layout == 'Grid'
        ? 6
        : _layout == 'List'
        ? 4
        : 2;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 288),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            liveRegion: true,
            label: 'Layout: $_layout · $count blocks',
            child: SizedBox(
              height: 120,
              child: Column(
                spacing: 8,
                children: [
                  for (var row = 0; row < count ~/ columns; row++)
                    Row(
                      spacing: 8,
                      children: [
                        for (var column = 0; column < columns; column++)
                          Expanded(
                            child: Container(
                              height: _layout == 'List' ? 24 : 56,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                color: dark
                                    ? CatalogAppearance.white10
                                    : const Color(0x1a000000),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 32),
          DropletSlidingSegmentedControl<String>(
            backgroundColor: dark
                ? const Color(0xff27282a)
                : const Color(0xfff5f5f6),
            semanticLabel: 'Layout',
            thumbColor: DropletTheme.brightnessOf(context) == Brightness.dark
                ? const Color(0xff404144)
                : const Color(0xffe3e3e4),
            material: .clear,
            groupValue: _layout,
            onValueChanged: (value) {
              if (value != null) setState(() => _layout = value);
            },
            children: {
              for (final (name, icon) in const [
                ('List', CatalogIcons.view_list),
                ('Grid', CatalogIcons.grid_view),
                ('Rows', CatalogIcons.table_rows),
              ])
                name: Row(
                  spacing: 8,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          name,
                          style: const TextStyle(
                            fontSize: 14,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            },
          ),
        ],
      ),
    );
  }
}
