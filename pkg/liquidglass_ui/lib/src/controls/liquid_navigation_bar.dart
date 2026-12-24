import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

import '../theme/liquid_theme.dart';
import '../physics/liquid_accessible_motion.dart';
import 'liquid_action_target.dart';
import 'liquid_control_action.dart';

enum LiquidDestinationLabels { alwaysShow, alwaysHide, onlyShowSelected }

@immutable
class LiquidDestination {
  const LiquidDestination({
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
class LiquidNavigationBar extends StatelessWidget {
  const LiquidNavigationBar({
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

  final List<LiquidDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int>? onDestinationSelected;
  final Duration? animationDuration;
  final double? height;
  final LiquidDestinationLabels? labelBehavior;
  final Color? indicatorColor;
  final ShapeBorder? indicatorShape;
  final WidgetStateProperty<Color?>? overlayColor;
  final WidgetStateProperty<TextStyle?>? labelTextStyle;
  final EdgeInsetsGeometry? labelPadding;
  final bool maintainBottomViewPadding;
  final LiquidMaterial? material;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) {
    final colors = LiquidPalette.of(context);
    final reduced =
        liquidSystemReducedMotion(context) ||
        !LiquidTheme.of(context).motion.enabled;
    final duration = reduced
        ? Duration.zero
        : animationDuration ?? const Duration(milliseconds: 220);
    Widget item(int i) {
      final destination = destinations[i];
      final active = selectedIndex == i;
      final enabled = destination.enabled && onDestinationSelected != null;
      final show =
          labelBehavior != LiquidDestinationLabels.alwaysHide &&
          (active || labelBehavior != LiquidDestinationLabels.onlyShowSelected);
      final message = destination.tooltip ?? destination.label;
      final foreground = enabled
          ? colors.onSurface
          : colors.onSurface.withValues(alpha: .38);
      Widget action = LiquidActionTarget(
        selected: active,
        style: LiquidButtonStyle(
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
        action = LiquidTooltip(label: message, announce: false, child: action);
      }
      return Expanded(child: action);
    }

    return LiquidControlSurface(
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
