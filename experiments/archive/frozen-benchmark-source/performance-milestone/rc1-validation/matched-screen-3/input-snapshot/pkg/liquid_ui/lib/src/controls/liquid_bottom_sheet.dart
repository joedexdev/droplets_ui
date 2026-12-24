import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Passive glass sheet content for a Scaffold or custom route. It does not
/// own drag gestures or an animation controller; the native modal route
/// created by showLiquidModalBottomSheet owns those behaviors.
class LiquidBottomSheet extends StatelessWidget {
  const LiquidBottomSheet({
    super.key,
    required this.child,
    this.material,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
  });

  final Widget child;
  final LiquidMaterial? material;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) =>
      LiquidControlSurface(shape: shape, material: material, child: child);
}

/// Pushes a native typed modal sheet route with glass-backed builder content.
/// The builder should return content, not another BottomSheet. Native
/// drag/dismissal, safe areas, focus, scroll control and captured themes are
/// retained. If enabled, the native drag handle is above the content glass.
///
/// For keyboard-aware scrolling, use isScrollControlled and account for
/// MediaQuery.viewInsetsOf(context).bottom in the builder, as with Flutter.
Future<T?> showLiquidModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  LiquidMaterial? material,
  String? barrierLabel,
  Color? barrierColor,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  bool isScrollControlled = false,
  double scrollControlDisabledMaxHeightRatio = 9 / 16,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
  AnimationController? transitionAnimationController,
  Offset? anchorPoint,
  AnimationStyle? sheetAnimationStyle,
  bool? requestFocus,
}) {
  final theme = Theme.of(context);
  final resolvedShape =
      shape ??
      theme.bottomSheetTheme.shape ??
      RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(theme.useMaterial3 ? 28 : 0),
        ),
      );
  return showModalBottomSheet<T>(
    context: context,
    builder: (context) => LiquidBottomSheet(
      material: material,
      shape: resolvedShape,
      child: builder(context),
    ),
    backgroundColor: Colors.transparent,
    barrierLabel: barrierLabel,
    barrierColor: barrierColor,
    elevation: elevation,
    shape: resolvedShape,
    clipBehavior: clipBehavior,
    constraints: constraints,
    isScrollControlled: isScrollControlled,
    scrollControlDisabledMaxHeightRatio: scrollControlDisabledMaxHeightRatio,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    routeSettings: routeSettings,
    transitionAnimationController: transitionAnimationController,
    anchorPoint: anchorPoint,
    sheetAnimationStyle:
        sheetAnimationStyle ??
        (MediaQuery.maybeOf(context)?.disableAnimations == true
            ? AnimationStyle.noAnimation
            : null),
    requestFocus: requestFocus,
  );
}
