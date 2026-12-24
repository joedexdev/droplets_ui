import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// A liquid-backed native PopupMenuButton. The native menu route preserves
/// typed item selection, cancellation, focus, viewport placement and
/// Navigator ownership. Only the trigger is optical: arbitrary native
/// PopupMenuEntry children are not a shared captured overlay.
class LiquidPopupMenuButton<T> extends StatelessWidget {
  const LiquidPopupMenuButton({
    super.key,
    required this.itemBuilder,
    this.initialValue,
    this.onOpened,
    this.onSelected,
    this.onCanceled,
    this.tooltip,
    this.elevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.padding = const EdgeInsets.all(8),
    this.menuPadding,
    this.child,
    this.icon,
    this.iconSize,
    this.offset = Offset.zero,
    this.enabled = true,
    this.shape,
    this.color,
    this.iconColor,
    this.enableFeedback,
    this.constraints,
    this.position,
    this.clipBehavior = Clip.none,
    this.useRootNavigator = false,
    this.popUpAnimationStyle,
    this.routeSettings,
    this.style,
    this.requestFocus,
    this.material,
    this.triggerShape = const StadiumBorder(),
  }) : assert(child == null || icon == null);

  final PopupMenuItemBuilder<T> itemBuilder;
  final T? initialValue;
  final VoidCallback? onOpened, onCanceled;
  final PopupMenuItemSelected<T>? onSelected;
  final String? tooltip;
  final double? elevation, iconSize;
  final Color? shadowColor, surfaceTintColor, color, iconColor;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? menuPadding;
  final Widget? child, icon;
  final Offset offset;
  final bool enabled, useRootNavigator;
  final ShapeBorder? shape;
  final bool? enableFeedback, requestFocus;
  final BoxConstraints? constraints;
  final PopupMenuPosition? position;
  final Clip clipBehavior;
  final AnimationStyle? popUpAnimationStyle;
  final RouteSettings? routeSettings;
  final ButtonStyle? style;
  final LiquidMaterial? material;
  final ShapeBorder triggerShape;

  @override
  Widget build(BuildContext context) => LiquidControlSurface(
    material: material,
    shape: triggerShape,
    child: PopupMenuButton<T>(
      itemBuilder: itemBuilder,
      initialValue: initialValue,
      onOpened: onOpened,
      onSelected: onSelected,
      onCanceled: onCanceled,
      tooltip: tooltip,
      elevation: elevation,
      shadowColor: shadowColor,
      surfaceTintColor: surfaceTintColor,
      padding: padding,
      menuPadding: menuPadding,
      icon: icon,
      iconSize: iconSize,
      offset: offset,
      enabled: enabled,
      shape: shape,
      color: color,
      iconColor: iconColor,
      enableFeedback: enableFeedback,
      constraints: constraints,
      position: position,
      clipBehavior: clipBehavior,
      useRootNavigator: useRootNavigator,
      popUpAnimationStyle:
          popUpAnimationStyle ??
          ((MediaQuery.maybeOf(context)?.disableAnimations ?? false)
              ? AnimationStyle.noAnimation
              : null),
      routeSettings: routeSettings,
      style: style,
      requestFocus: requestFocus,
      child: child,
    ),
  );
}
