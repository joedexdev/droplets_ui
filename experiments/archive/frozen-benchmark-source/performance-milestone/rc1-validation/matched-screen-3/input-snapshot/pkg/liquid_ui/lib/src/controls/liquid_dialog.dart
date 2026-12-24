import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Native dialog layout and semantics with an optical background. The glass
/// is sized to the dialog's content, not to the route or its modal barrier.
class LiquidDialog extends Dialog {
  const LiquidDialog({
    super.key,
    super.child,
    super.shape,
    super.alignment,
    super.constraints,
    super.insetPadding,
    super.insetAnimationDuration,
    super.insetAnimationCurve,
    super.clipBehavior,
    super.elevation,
    super.shadowColor,
    this.material,
  }) : super(
         backgroundColor: Colors.transparent,
         surfaceTintColor: Colors.transparent,
       );

  final LiquidMaterial? material;

  @override
  Widget build(BuildContext context) => _glassDialog(context, this, material);
}

/// Native AlertDialog content layout, text scaling, overflow actions,
/// scrollability, route naming and alert-dialog semantics on glass.
class LiquidAlertDialog extends AlertDialog {
  const LiquidAlertDialog({
    super.key,
    super.icon,
    super.iconPadding,
    super.iconColor,
    super.title,
    super.titlePadding,
    super.titleTextStyle,
    super.content,
    super.contentPadding,
    super.contentTextStyle,
    super.actions,
    super.actionsPadding,
    super.actionsAlignment,
    super.actionsOverflowAlignment,
    super.actionsOverflowDirection,
    super.actionsOverflowButtonSpacing,
    super.buttonPadding,
    super.semanticLabel,
    super.insetPadding,
    super.clipBehavior,
    super.shape,
    super.alignment,
    super.constraints,
    super.scrollable,
    super.elevation,
    super.shadowColor,
    this.material,
  }) : super(
         backgroundColor: Colors.transparent,
         surfaceTintColor: Colors.transparent,
       );

  final LiquidMaterial? material;

  @override
  Widget build(BuildContext context) {
    final native = super.build(context);
    // The pinned material_ui AlertDialog builds a public Dialog containing
    // its complete native layout and semantics. Keep that subtree intact.
    // If a later SDK changes the structure, retain the native dialog rather
    // than adding a full-screen optical layer or duplicating its semantics.
    return native is Dialog ? _glassDialog(context, native, material) : native;
  }
}

Widget _glassDialog(
  BuildContext context,
  Dialog dialog,
  LiquidMaterial? material,
) {
  final shape =
      dialog.shape ??
      DialogTheme.of(context).shape ??
      RoundedRectangleBorder(
        borderRadius: BorderRadius.all(
          Radius.circular(Theme.of(context).useMaterial3 ? 28 : 4),
        ),
      );
  return Dialog(
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: dialog.elevation,
    shadowColor: dialog.shadowColor,
    insetAnimationDuration: dialog.insetAnimationDuration,
    insetAnimationCurve: dialog.insetAnimationCurve,
    insetPadding: dialog.insetPadding,
    clipBehavior: dialog.clipBehavior,
    shape: shape,
    alignment: dialog.alignment,
    constraints: dialog.constraints,
    semanticsRole: dialog.semanticsRole,
    child: LiquidControlSurface(
      shape: shape,
      material: material,
      child: dialog.child ?? const SizedBox.shrink(),
    ),
  );
}

/// Pushes the native typed dialog route. InheritedTheme.capture in showDialog
/// also captures LiquidTheme. Use `Navigator.pop<T>(context, result)` to return
/// a typed result; no secondary route or nested Navigator is introduced.
Future<T?> showLiquidDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color? barrierColor,
  String? barrierLabel,
  bool useSafeArea = true,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  TraversalEdgeBehavior? traversalEdgeBehavior,
  bool fullscreenDialog = false,
  bool? requestFocus,
  AnimationStyle? animationStyle,
}) => showDialog<T>(
  context: context,
  builder: builder,
  barrierDismissible: barrierDismissible,
  barrierColor: barrierColor,
  barrierLabel: barrierLabel,
  useSafeArea: useSafeArea,
  useRootNavigator: useRootNavigator,
  routeSettings: routeSettings,
  anchorPoint: anchorPoint,
  traversalEdgeBehavior: traversalEdgeBehavior,
  fullscreenDialog: fullscreenDialog,
  requestFocus: requestFocus,
  animationStyle:
      animationStyle ??
      (MediaQuery.maybeOf(context)?.disableAnimations == true
          ? AnimationStyle.noAnimation
          : null),
);
