import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../theme/droplet_theme.dart';
import 'droplet_control_surface.dart';
import 'droplet_action_target.dart';
import 'droplet_control_action.dart';
import 'droplet_glyph.dart';

@immutable
class DropletButtonSegment<T> {
  const DropletButtonSegment({
    required this.value,
    this.label,
    this.icon,
    this.tooltip,
    this.enabled = true,
  }) : assert(label != null || icon != null);
  final T value;
  final Widget? label, icon;
  final String? tooltip;
  final bool enabled;
}

/// Controlled native segmented selection with a shared glass backing.
/// Supports single, multiple and empty selection; each DropletButtonSegment retains
/// its enabled state, tooltip and native keyboard/semantics behavior.
class DropletSegmentedButton<T> extends StatelessWidget {
  const DropletSegmentedButton({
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

  final List<DropletButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;
  final bool multiSelectionEnabled, emptySelectionAllowed, showSelectedIcon;
  final EdgeInsets? expandedInsets;
  final DropletButtonStyle? style;
  final Widget? selectedIcon;
  final Axis direction;
  final DropletMaterial? material;

  void _select(T value) {
    final values = {...selected};
    if (values.contains(value)) {
      if (!emptySelectionAllowed && values.length == 1) return;
      values.remove(value);
    } else {
      if (!multiSelectionEnabled) values.clear();
      values.add(value);
    }
    onSelectionChanged!(values);
  }

  @override
  Widget build(BuildContext context) {
    final palette = DropletPalette.of(context);
    final defaults = DropletButtonStyle(
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? palette.secondaryContainer.withValues(
                alpha: states.contains(WidgetState.disabled) ? .4 : .85,
              )
            : const Color(0x00000000),
      ),
      overlayColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.focused) ||
                states.contains(WidgetState.pressed)
            ? palette.onSurface.withValues(alpha: .12)
            : states.contains(WidgetState.hovered)
            ? palette.onSurface.withValues(alpha: .06)
            : null,
      ),
    );
    final resolved = (style ?? const DropletButtonStyle())
        .merge(DropletTheme.of(context).buttonStyle)
        .merge(defaults);
    Widget segment(DropletButtonSegment<T> item) {
      final active = selected.contains(item.value);
      final mark = active && showSelectedIcon
          ? selectedIcon ?? const DropletSymbol(DropletGlyph.check, size: 18)
          : item.icon;
      Widget target = Semantics(
        selected: active,
        inMutuallyExclusiveGroup: !multiSelectionEnabled,
        child: DropletActionTarget(
          selected: active,
          style: resolved,
          onPressed: item.enabled && onSelectionChanged != null
              ? () => _select(item.value)
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ?mark,
              if (mark != null && item.label != null) const SizedBox(width: 6),
              if (item.label != null) Flexible(child: item.label!),
            ],
          ),
        ),
      );
      if (item.tooltip != null) {
        target = DropletTooltip(label: item.tooltip!, child: target);
      }
      return KeyedSubtree(key: ValueKey<T>(item.value), child: target);
    }

    return DropletControlSurface(
      material: material,
      shape: resolved.shape?.resolve(const {}) ?? const StadiumBorder(),
      child: Padding(
        padding: expandedInsets ?? EdgeInsets.zero,
        child: Flex(
          direction: direction,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in segments)
              Flexible(
                fit: expandedInsets == null ? FlexFit.loose : FlexFit.tight,
                child: segment(item),
              ),
          ],
        ),
      ),
    );
  }
}
