import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_icons.dart';

import '../catalog_demos/reference_button_icon.dart';

import '../catalog_demos/reference_button_stage.dart';

/// Pinned example: glass-dropdown-menu-group. Native actions over a bounded captured grid.
class DropdownMenuGroupDemo extends StatefulWidget {
  const DropdownMenuGroupDemo({super.key});

  @override
  State<DropdownMenuGroupDemo> createState() => _DropdownMenuGroupDemoState();
}

class _DropdownMenuGroupDemoState extends State<DropdownMenuGroupDemo> {
  String _last = 'Choose a message action';
  final _moreFocus = FocusNode(debugLabel: 'Message group More');

  @override
  void dispose() {
    _moreFocus.dispose();
    super.dispose();
  }

  void _choose(String value) => setState(() => _last = 'Selected: $value');

  DropletButtonStyle _itemStyle(
    bool compact, {
    bool wideIcon = false,
    Color? ink,
  }) => DropletButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(wideIcon ? 44 : 32, 32)),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(horizontal: compact ? 0 : 14),
    ),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
    ),
    iconSize: const WidgetStatePropertyAll(16),
    foregroundColor: ink == null ? null : WidgetStatePropertyAll(ink),
  );

  Widget _item(String label, IconData icon, bool compact, {Color? ink}) =>
      DropletButtonGroupItem(
        semanticLabel: label,
        onPressed: () => _choose(label),
        style: _itemStyle(compact, ink: ink),
        child: compact
            ? ReferenceIcon(icon)
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ReferenceIcon(icon),
                  const SizedBox(width: 6),
                  Text(label),
                ],
              ),
      );

  @override
  Widget build(BuildContext context) {
    final colors = DropletPalette.of(context);
    return SizedBox(
      width: 576,
      child: Stack(
        children: [
          ReferenceButtonStage(
            // The pinned demo reserves this inner composition (glass-dropdown-menu-group.tsx:33).
            height: 18 * 16,
            rows: 7,
            isolatedPopupRoutes: true,
            child: Center(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact =
                      constraints.maxWidth < 440 ||
                      MediaQuery.textScalerOf(context).scale(14) > 16;
                  return Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      DropletButtonGroup(
                        semanticLabel: 'Back action',
                        material: const DropletMaterial.tinted(
                          Color(0xff171717),
                        ),
                        children: [
                          DropletButtonGroupItem(
                            semanticLabel: 'Back',
                            style: _itemStyle(true, wideIcon: true),
                            onPressed: () => _choose('Back'),
                            child: const ReferenceIcon(
                              CatalogIcons.arrow_back,
                              color: Color(0xffffffff),
                            ),
                          ),
                        ],
                      ),
                      DropletButtonGroup(
                        semanticLabel: 'Message actions',
                        material: const DropletMaterial.tinted(
                          Color(0xffffffff),
                        ),
                        children: [
                          _item(
                            'Archive',
                            CatalogIcons.archive_outlined,
                            compact,
                            ink: Color(0xff000000),
                          ),
                          _item(
                            'Report',
                            CatalogIcons.flag_outlined,
                            compact,
                            ink: Color(0xff000000),
                          ),
                        ],
                      ),
                      DropletButtonGroup(
                        semanticLabel: 'Snooze action',
                        material: .clear,
                        children: [
                          _item('Snooze', CatalogIcons.schedule, compact),
                        ],
                      ),
                      DropletPopupMenuButton<String>(
                        material: DropletMaterial.frosted.copyWith(
                          tint: colors.surfaceContainerHigh.withValues(
                            alpha: .72,
                          ),
                        ),
                        groupBuilder: (context, open, material) =>
                            DropletButtonGroup(
                              semanticLabel: 'More action group',
                              material: const DropletMaterial.tinted(
                                Color(0xffffffff),
                              ),
                              children: [
                                DropletButtonGroupItem(
                                  focusNode: _moreFocus,
                                  semanticLabel: 'More message actions',
                                  style: _itemStyle(
                                    true,
                                    wideIcon: true,
                                    ink: Color(0xff000000),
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
                                    child: ReferenceIcon(
                                      CatalogIcons.more_horiz,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        position: DropletPopupMenuPosition.over,
                        offset: const Offset(0, -76),
                        onSelected: _choose,
                        itemBuilder: (_) => [
                          for (final (label, icon) in const [
                            (
                              'Mark as read',
                              CatalogIcons.mark_email_read_outlined,
                            ),
                            ('Add label', CatalogIcons.label_outline),
                            (
                              'Mute thread',
                              CatalogIcons.notifications_off_outlined,
                            ),
                          ])
                            DropletPopupMenuItem(
                              value: label,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ReferenceIcon(icon),
                                  const SizedBox(width: 12),
                                  Text(label),
                                ],
                              ),
                            ),
                          const DropletPopupMenuDivider(),
                          DropletPopupMenuItem(
                            value: 'Delete',
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ReferenceIcon(
                                  CatalogIcons.delete_outline,
                                  color: colors.error,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  'Delete',
                                  style: TextStyle(color: colors.error),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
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
