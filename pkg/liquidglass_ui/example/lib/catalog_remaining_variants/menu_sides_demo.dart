import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_icons.dart';

import '../catalog_demos/reference_button_stage.dart';
import '../catalog_demos/reference_button_icon.dart';

/// Pinned example: glass-menu-sides. Native actions over a bounded captured grid.
class MenuSidesDemo extends StatefulWidget {
  const MenuSidesDemo({super.key});

  @override
  State<MenuSidesDemo> createState() => _MenuSidesDemoState();
}

class _MenuSidesDemoState extends State<MenuSidesDemo> {
  String _last = 'No action selected';

  Widget _anchor(AxisDirection side, String label) {
    // CSS sideOffset=8 / align=center, and SURFACE min-w-44, p-1.5.
    // Anchor to the final measured panel, not an estimate of its text size.
    final (anchor, panel, gap, turns) = switch (side) {
      AxisDirection.up => (
        Alignment.topCenter,
        Alignment.bottomCenter,
        const Offset(0, -8),
        3,
      ),
      AxisDirection.left => (
        Alignment.centerLeft,
        Alignment.centerRight,
        const Offset(-8, 0),
        2,
      ),
      AxisDirection.right => (
        Alignment.centerRight,
        Alignment.centerLeft,
        const Offset(8, 0),
        0,
      ),
      AxisDirection.down => (
        Alignment.bottomCenter,
        Alignment.topCenter,
        const Offset(0, 8),
        1,
      ),
    };
    return SizedBox(
      width: 48,
      height: 48,
      child: LiquidMenuAnchor(
        semanticLabel: label,
        style: LiquidMenuStyle(
          alignment: anchor,
          panelAlignment: panel,
          constraints: const BoxConstraints(minWidth: 176),
        ),
        alignmentOffset: gap,
        builder: (context, menu, child) => LiquidIconButton(
          tooltip: label,
          // Upstream uses w-12 px-0 here, not the stage's text-button padding.
          style: const LiquidButtonStyle(
            padding: WidgetStatePropertyAll(EdgeInsets.zero),
          ),
          // These labels describe a physical side, even in an RTL host.
          icon: RotatedBox(
            quarterTurns: turns,
            child: const Directionality(
              textDirection: TextDirection.ltr,
              child: ReferenceIcon(CatalogIcons.arrow_forward, size: 16),
            ),
          ),
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        ),
        menuChildren: [
          for (final action in ['Rename', 'Duplicate', 'Archive'])
            LiquidMenuItemButton(
              onPressed: () => setState(() => _last = '${side.name}: $action'),
              child: Text(action),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 576,
      child: Stack(
        children: [
          ReferenceButtonStage(
            // The pinned demo reserves this inner composition (glass-menu-sides.tsx:26).
            height: 34 * 16,
            rows: 11,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _anchor(AxisDirection.up, 'Open above'),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _anchor(AxisDirection.left, 'Open to the left'),
                      const SizedBox(width: 64),
                      _anchor(AxisDirection.right, 'Open to the right'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _anchor(AxisDirection.down, 'Open below'),
                ],
              ),
            ),
          ),
          // Local action feedback remains accessible without adding a row
          // that the upstream preview does not have.
          Positioned(
            bottom: 0,
            left: 0,
            child: Semantics(
              container: true,
              liveRegion: true,
              label: _last,
              child: const SizedBox.square(dimension: 1),
            ),
          ),
        ],
      ),
    );
  }
}
