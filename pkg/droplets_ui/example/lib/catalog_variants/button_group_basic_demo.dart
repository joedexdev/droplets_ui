import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_icons.dart';

import '../catalog_demos/reference_button_icon.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned message toolbar. Independent leaf bodies share a real captured
/// grid; Archive and Report show their words when the container has room.
class ButtonGroupBasicDemo extends StatefulWidget {
  const ButtonGroupBasicDemo({super.key});

  @override
  State<ButtonGroupBasicDemo> createState() => _ButtonGroupBasicDemoState();
}

class _ButtonGroupBasicDemoState extends State<ButtonGroupBasicDemo> {
  String? _last;
  final _moreFocus = FocusNode(debugLabel: 'Message toolbar More');

  @override
  void dispose() {
    _moreFocus.dispose();
    super.dispose();
  }

  void _choose(String action) => setState(() => _last = action);

  DropletButtonStyle _itemStyle(Color color, {bool more = false}) =>
      DropletButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? color.withValues(alpha: .4)
              : color,
        ),
        minimumSize: WidgetStatePropertyAll(Size(more ? 44 : 32, 32)),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: more ? 0 : 14),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(
            fontFamily: 'Geist',
            fontSize: 14,
            letterSpacing: 0,
            fontWeight: FontWeight.w600,
          ),
        ),
        iconSize: const WidgetStatePropertyAll(16),
      );

  Widget _messageItem(String label, IconData icon, bool showWord) =>
      DropletButtonGroupItem(
        onPressed: () => _choose(label == 'Archive' ? 'Archived' : 'Reported'),
        semanticLabel: label,
        reveal: showWord ? null : label,
        style: _itemStyle(DropletPalette.of(context).onSurface),
        child: showWord
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ReferenceIcon(icon),
                  const SizedBox(width: 8),
                  Text(label),
                ],
              )
            : ReferenceIcon(icon),
      );

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      ReferenceButtonStage(
        // The message toolbar occupies an h-72 composition upstream.
        height: 18 * 16,
        isolatedPopupRoutes: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showWords =
                constraints.maxWidth >= 440 &&
                MediaQuery.textScalerOf(context).scale(14) <= 16;
            final bodies = <Widget>[
              DropletButtonGroup(
                semanticLabel: 'Back action',
                material: DropletMaterial.frostedFor(
                  DropletTheme.brightnessOf(context),
                ),
                children: [
                  DropletButtonGroupItem(
                    onPressed: () => _choose('Back'),
                    reveal: 'Back',
                    style: _itemStyle(DropletPalette.of(context).onSurface),
                    child: const ReferenceIcon(CatalogIcons.arrow_back),
                  ),
                ],
              ),
              DropletButtonGroup(
                semanticLabel: 'Message actions',
                material: DropletMaterial.frostedFor(
                  DropletTheme.brightnessOf(context),
                ),
                children: [
                  _messageItem(
                    'Archive',
                    CatalogIcons.archive_outlined,
                    showWords,
                  ),
                  _messageItem('Report', CatalogIcons.flag_outlined, showWords),
                ],
              ),
              DropletButtonGroup(
                semanticLabel: 'Snooze action',
                material: DropletMaterial.frostedFor(
                  DropletTheme.brightnessOf(context),
                ),
                children: [
                  DropletButtonGroupItem(
                    onPressed: () => _choose('Snoozed'),
                    reveal: 'Snooze',
                    style: _itemStyle(DropletPalette.of(context).onSurface),
                    child: const ReferenceIcon(CatalogIcons.schedule),
                  ),
                ],
              ),
            ];
            return Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                // A single roving toolbar when its bodies fit. A narrow
                // preview keeps each leaf accessible rather than overflowing.
                if (showWords)
                  DropletButtonGroup(semanticLabel: 'Message', children: bodies)
                else
                  ...bodies,
                DropletPopupMenuButton<String>(
                  // The reference More trigger is a group item. Use the
                  // native group-item bridge, including its focus handoff
                  // to the real menu route in this preview's Navigator.
                  groupBuilder: (context, open, material) => DropletButtonGroup(
                    semanticLabel: 'More action group',
                    material: DropletMaterial.frostedFor(
                      DropletTheme.brightnessOf(context),
                    ),
                    children: [
                      DropletButtonGroupItem(
                        focusNode: _moreFocus,
                        semanticLabel: 'More message actions',
                        style: _itemStyle(
                          DropletPalette.of(context).onSurface,
                          more: true,
                        ),
                        onPressed: open == null
                            ? null
                            : () {
                                _moreFocus.requestFocus();
                                open();
                              },
                        child: const DropletTooltip(
                          label: 'More message actions',
                          announce: false,
                          child: ReferenceIcon(CatalogIcons.more_horiz),
                        ),
                      ),
                    ],
                  ),
                  position: DropletPopupMenuPosition.over,
                  onSelected: _choose,
                  itemBuilder: (_) => const [
                    DropletPopupMenuItem(
                      value: 'Marked read',
                      child: Text('Mark as read'),
                    ),
                    DropletPopupMenuItem(
                      value: 'Label added',
                      child: Text('Add label'),
                    ),
                    DropletPopupMenuItem(
                      value: 'Muted',
                      child: Text('Mute thread'),
                    ),
                    DropletPopupMenuDivider(),
                    DropletPopupMenuItem(
                      value: 'Deleted sample',
                      child: Text('Delete'),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
      if (_last != null)
        Positioned(
          bottom: 8,
          left: 8,
          right: 8,
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Text(_last!, textAlign: TextAlign.center),
          ),
        ),
    ],
  );
}
