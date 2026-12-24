import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Controlled native segmented selection with a shared glass backing.
/// Supports single, multiple and empty selection; each ButtonSegment retains
/// its enabled state, tooltip and native keyboard/semantics behavior.
class LiquidSegmentedButton<T> extends StatelessWidget {
  const LiquidSegmentedButton({
    super.key,
    required this.segments,
    required this.selected,
    this.onSelectionChanged,
    this.multiSelectionEnabled = false,
    this.emptySelectionAllowed = false,
    this.expandedInsets,
    this.style,
    this.showSelectedIcon = true,
    this.selectedIcon,
    this.direction = Axis.horizontal,
    this.material,
  });

  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;
  final bool multiSelectionEnabled, emptySelectionAllowed, showSelectedIcon;
  final EdgeInsets? expandedInsets;
  final ButtonStyle? style;
  final Widget? selectedIcon;
  final Axis direction;
  final LiquidMaterial? material;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final defaults = ButtonStyle(
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? colors.secondaryContainer.withValues(
                alpha: states.contains(WidgetState.disabled) ? 0.4 : 0.85,
              )
            : Colors.transparent,
      ),
    );
    final resolved = (style ?? const ButtonStyle())
        .merge(SegmentedButtonTheme.of(context).style)
        .merge(defaults);
    return LiquidControlSurface(
      material: material,
      shape:
          resolved.shape?.resolve(const <WidgetState>{}) ??
          const StadiumBorder(),
      child: SegmentedButton<T>(
        segments: segments,
        selected: selected,
        onSelectionChanged: onSelectionChanged,
        multiSelectionEnabled: multiSelectionEnabled,
        emptySelectionAllowed: emptySelectionAllowed,
        expandedInsets: expandedInsets,
        style: resolved,
        showSelectedIcon: showSelectedIcon,
        selectedIcon: selectedIcon,
        direction: direction,
      ),
    );
  }
}
