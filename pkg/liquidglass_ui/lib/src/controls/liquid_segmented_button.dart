import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import '../theme/liquid_theme.dart';
import 'liquid_control_surface.dart';
import 'liquid_action_target.dart';
import 'liquid_control_action.dart';
import 'liquid_glyph.dart';

@immutable
class LiquidButtonSegment<T> {
  const LiquidButtonSegment({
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
/// Supports single, multiple and empty selection; each LiquidButtonSegment retains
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

  final List<LiquidButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>>? onSelectionChanged;
  final bool multiSelectionEnabled, emptySelectionAllowed, showSelectedIcon;
  final EdgeInsets? expandedInsets;
  final LiquidButtonStyle? style;
  final Widget? selectedIcon;
  final Axis direction;
  final LiquidMaterial? material;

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
    final palette = LiquidPalette.of(context);
    final defaults = LiquidButtonStyle(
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
    final resolved = (style ?? const LiquidButtonStyle())
        .merge(LiquidTheme.of(context).buttonStyle)
        .merge(defaults);
    Widget segment(LiquidButtonSegment<T> item) {
      final active = selected.contains(item.value);
      final mark = active && showSelectedIcon
          ? selectedIcon ?? const LiquidSymbol(LiquidGlyph.check, size: 18)
          : item.icon;
      Widget target = Semantics(
        selected: active,
        inMutuallyExclusiveGroup: !multiSelectionEnabled,
        child: LiquidActionTarget(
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
        target = LiquidTooltip(label: item.tooltip!, child: target);
      }
      return KeyedSubtree(key: ValueKey<T>(item.value), child: target);
    }

    return LiquidControlSurface(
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
