import 'package:droplets_ui/droplets_ui.dart';
// The bounded adapter is intentionally internal until its native gate passes.
// ignore: implementation_imports
import 'package:droplets_ui/src/controls/droplet_optical_submenu.dart';
import 'package:flutter/widgets.dart';

import '../catalog_icons.dart';

import '../catalog_demos/reference_button_icon.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned example: glass-menu-basic. Native actions over a bounded captured grid.
class MenuBasicDemo extends StatefulWidget {
  const MenuBasicDemo({super.key});

  @override
  State<MenuBasicDemo> createState() => _MenuBasicDemoState();
}

class _MenuBasicDemoState extends State<MenuBasicDemo> {
  final _focus = FocusNode();
  String _last = 'No action selected';

  void _choose(String value) => setState(() => _last = 'Selected: $value');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final danger = DropletPalette.of(context).dark
        ? const Color(0xffff6467)
        : const Color(0xffe7000b);
    return SizedBox(
      width: 576,
      child: Stack(
        children: [
          ReferenceButtonStage(
            // The pinned demo reserves this inner composition (glass-menu-basic.tsx:30).
            height: 26 * 16,
            rows: 9,
            child: Center(
              child: DropletMenuAnchor(
                childFocusNode: _focus,
                style: const DropletMenuStyle(
                  alignment: Alignment.bottomCenter,
                  panelAlignment: Alignment.topCenter,
                  constraints: BoxConstraints(minWidth: 176),
                ),
                alignmentOffset: const Offset(0, 8),
                semanticLabel: 'File actions',
                builder: (context, menu, child) => DropletIconButton(
                  focusNode: _focus,
                  tooltip: 'More',
                  style: const DropletButtonStyle(
                    fixedSize: WidgetStatePropertyAll(Size.square(48)),
                    padding: WidgetStatePropertyAll(EdgeInsets.zero),
                  ),
                  icon: const ReferenceIcon(CatalogIcons.more_horiz),
                  onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                ),
                menuChildren: [
                  for (final (label, icon) in const [
                    ('Save to library', CatalogIcons.favorite_border),
                    ('Share', CatalogIcons.share_outlined),
                    ('Download', CatalogIcons.download_outlined),
                  ])
                    DropletMenuItemButton(
                      leadingIcon: ReferenceIcon(icon, size: 16),
                      onPressed: () => _choose(label),
                      child: Text(label),
                    ),
                  DropletOpticalSubmenu(
                    leadingIcon: const ReferenceIcon(
                      CatalogIcons.drive_file_move_outlined,
                      size: 16,
                    ),
                    menuChildren: [
                      for (final folder in [
                        'Favourites',
                        'Archive',
                        'New folder…',
                      ])
                        DropletMenuItemButton(
                          onPressed: () => _choose('Move to $folder'),
                          child: Text(folder),
                        ),
                    ],
                    child: const Text('Move to'),
                  ),
                  const DropletPopupMenuDivider(height: 9),
                  DropletMenuItemButton(
                    leadingIcon: ReferenceIcon(
                      CatalogIcons.delete_outline,
                      size: 16,
                      color: danger,
                    ),
                    onPressed: () => _choose('Delete'),
                    child: Text('Delete', style: TextStyle(color: danger)),
                  ),
                ],
              ),
            ),
          ),
          // Local action feedback remains accessible without adding a row
          // that the upstream preview does not have.
          if (_last != 'No action selected')
            Positioned(
              bottom: 8,
              left: 8,
              right: 8,
              child: Semantics(
                container: true,
                liveRegion: true,
                child: Text(_last, textAlign: TextAlign.center),
              ),
            ),
        ],
      ),
    );
  }
}
