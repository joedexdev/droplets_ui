import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_icons.dart';

import 'reference_button_stage.dart';
import 'reference_button_icon.dart';

/// The two pinned action menus differ only in their trigger and placement.
class ReferenceDropdownMenu extends StatefulWidget {
  const ReferenceDropdownMenu({super.key, required this.stretch});
  final bool stretch;

  @override
  State<ReferenceDropdownMenu> createState() => _ReferenceDropdownMenuState();
}

class _ReferenceDropdownMenuState extends State<ReferenceDropdownMenu> {
  String _last = 'No action selected';

  @override
  Widget build(BuildContext context) {
    final label = widget.stretch ? 'Actions' : 'Options';
    final destructive = LiquidTheme.brightnessOf(context) == Brightness.dark
        ? const Color(0xFFFF6467)
        : const Color(0xFFE7000B);
    return SizedBox(
      width: 576,
      child: Stack(
        children: [
          ReferenceButtonStage(
            // Reserve the full drop below the centered anchor inside the local Navigator.
            height: widget.stretch ? 464 : 384,
            rows: 7,
            isolatedPopupRoutes: true,
            child: Center(
              child: LiquidPopupMenuButton<String>(
                tooltip: '',
                position: widget.stretch
                    ? LiquidPopupMenuPosition.under
                    : LiquidPopupMenuPosition.over,
                constraints: const BoxConstraints.tightFor(width: 176),
                // Pinned over=center uses the measured anchor/panel, not guessed
                // pixel offsets. The stretch variant has a 12 px separation.
                alignment: Alignment.center,
                offset: Offset(0, widget.stretch ? 12 : 0),
                onSelected: (value) =>
                    setState(() => _last = 'Selected: $value'),
                itemBuilder: (_) => [
                  for (final (name, icon, color) in [
                    ('Rename', CatalogIcons.edit_outlined, null),
                    ('Duplicate', CatalogIcons.copy_outlined, null),
                    ('Share', CatalogIcons.share_outlined, null),
                    ('Delete', CatalogIcons.delete_outline, destructive),
                  ]) ...[
                    if (color != null) const LiquidPopupMenuDivider(height: 9),
                    LiquidPopupMenuItem(
                      value: name,
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ReferenceIcon(icon, size: 16, color: color),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              name,
                              style: TextStyle(
                                fontFamily: 'Geist',
                                letterSpacing: 0,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontFamily: 'Geist',
                          letterSpacing: 0,
                          fontSize: 15,
                          height: 1.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Opacity(
                        opacity: .6,
                        child: const ReferenceIcon(
                          CatalogIcons.expand_more,
                          size: 16,
                        ),
                      ),
                    ],
                  ),
                ),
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
