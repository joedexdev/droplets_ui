import 'package:flutter/widgets.dart';
import 'package:droplets_ui/widgets.dart';

/// A toggle in the example's settings, independent of a Material Chip theme.
class CatalogChoice extends StatelessWidget {
  const CatalogChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.showCheckmark = true,
  });
  final Widget label;
  final bool selected, showCheckmark;
  final ValueChanged<bool>? onSelected;
  @override
  Widget build(BuildContext context) {
    final colors = DropletPalette.of(context);
    return DropletActionTarget(
      selected: selected,
      onPressed: onSelected == null ? null : () => onSelected!(!selected),
      style: DropletButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(36, 36)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 9),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: colors.outlineVariant)),
        backgroundColor: WidgetStatePropertyAll(
          selected ? colors.secondaryContainer : colors.surface,
        ),
        foregroundColor: WidgetStatePropertyAll(
          selected ? colors.onSecondaryContainer : colors.onSurface,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selected && showCheckmark) ...[
            const DropletSymbol(DropletGlyph.check, size: 14),
            const SizedBox(width: 4),
          ],
          label,
        ],
      ),
    );
  }
}
