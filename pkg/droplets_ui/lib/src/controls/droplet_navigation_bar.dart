import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import 'droplet_control_surface.dart';

import '../theme/droplet_theme.dart';
import '../physics/droplet_accessible_motion.dart';
import 'droplet_action_target.dart';
import 'droplet_control_action.dart';

enum DropletDestinationLabels { alwaysShow, alwaysHide, onlyShowSelected }

@immutable
class DropletDestination {
  const DropletDestination({
    required this.icon,
    required this.label,
    this.selectedIcon,
    this.tooltip,
    this.enabled = true,
  });
  final Widget icon;
  final Widget? selectedIcon;
  final String label;
  final String? tooltip;
  final bool enabled;
}

/// Controlled destinations with a shared glass body and independent actions.
class DropletNavigationBar extends StatelessWidget {
  const DropletNavigationBar({
    super.key,
    required this.destinations,
    this.selectedIndex = 0,
    this.onDestinationSelected,
    this.animationDuration,
    this.height,
    this.labelBehavior,
    this.indicatorColor,
    this.indicatorShape,
    this.overlayColor,
    this.labelTextStyle,
    this.labelPadding,
    this.maintainBottomViewPadding = false,
    this.material,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
  }) : assert(destinations.length >= 2),
       assert(selectedIndex >= 0 && selectedIndex < destinations.length);

  final List<DropletDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int>? onDestinationSelected;
  final Duration? animationDuration;
  final double? height;
  final DropletDestinationLabels? labelBehavior;
  final Color? indicatorColor;
  final ShapeBorder? indicatorShape;
  final WidgetStateProperty<Color?>? overlayColor;
  final WidgetStateProperty<TextStyle?>? labelTextStyle;
  final EdgeInsetsGeometry? labelPadding;
  final bool maintainBottomViewPadding;
  final DropletMaterial? material;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) {
    final colors = DropletPalette.of(context);
    final reduced =
        dropletSystemReducedMotion(context) ||
        !DropletTheme.of(context).motion.enabled;
    final duration = reduced
        ? Duration.zero
        : animationDuration ?? const Duration(milliseconds: 220);
    Widget item(int i) {
      final destination = destinations[i];
      final active = selectedIndex == i;
      final enabled = destination.enabled && onDestinationSelected != null;
      final show =
          labelBehavior != DropletDestinationLabels.alwaysHide &&
          (active ||
              labelBehavior != DropletDestinationLabels.onlyShowSelected);
      final message = destination.tooltip ?? destination.label;
      final foreground = enabled
          ? colors.onSurface
          : colors.onSurface.withValues(alpha: .38);
      Widget action = DropletActionTarget(
        selected: active,
        style: DropletButtonStyle(
          overlayColor: overlayColor,
          textStyle:
              labelTextStyle ??
              const WidgetStatePropertyAll(TextStyle(fontSize: 12)),
          foregroundColor: WidgetStatePropertyAll(foreground),
        ),
        onPressed: enabled ? () => onDestinationSelected!(i) : null,
        child: Semantics(
          selected: active,
          label: destination.label,
          excludeSemantics: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: duration,
                curve: Curves.easeOutCubic,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 32),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: ShapeDecoration(
                  shape: indicatorShape ?? const StadiumBorder(),
                  color: active
                      ? indicatorColor ?? colors.primary.withValues(alpha: .17)
                      : colors.primary.withValues(alpha: 0),
                ),
                child: active
                    ? destination.selectedIcon ?? destination.icon
                    : destination.icon,
              ),
              AnimatedSize(
                duration: duration,
                child: show
                    ? Padding(
                        padding: labelPadding ?? const EdgeInsets.only(top: 4),
                        child: Text(
                          destination.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
      if (message.isNotEmpty) {
        action = DropletTooltip(label: message, announce: false, child: action);
      }
      return Expanded(child: action);
    }

    return DropletControlSurface(
      material: material,
      shape: shape,
      child: SafeArea(
        top: false,
        maintainBottomViewPadding: maintainBottomViewPadding,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height ?? 80),
          child: Row(
            children: [for (var i = 0; i < destinations.length; i++) item(i)],
          ),
        ),
      ),
    );
  }
}
