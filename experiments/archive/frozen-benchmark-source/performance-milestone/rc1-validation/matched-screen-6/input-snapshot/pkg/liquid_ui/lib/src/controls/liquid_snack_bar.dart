import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';
import '../theme/liquid_theme.dart';

/// Configuration for a glass snack bar backed by the native ScaffoldMessenger.
///
/// Use [show] or pass [toSnackBar]'s result to ScaffoldMessenger.showSnackBar.
/// The returned SnackBar owns the queue, route changes, swipe dismissal, live
/// region, timeout and closed reason. Glass covers the content and its actions,
/// but not the outer margin or the fixed bar's system safe area.
class LiquidSnackBar {
  const LiquidSnackBar({
    required this.content,
    this.material,
    this.backgroundColor,
    this.textColor,
    this.elevation,
    this.margin,
    this.padding,
    this.width,
    this.shape,
    this.hitTestBehavior,
    this.behavior,
    this.action,
    this.showCloseIcon,
    this.closeIconColor,
    this.duration = const Duration(seconds: 4),
    this.persist,
    this.onVisible,
    this.dismissDirection,
    this.clipBehavior = Clip.hardEdge,
  }) : assert(width == null || margin == null),
       assert(elevation == null || elevation >= 0);

  final Widget content;
  final LiquidMaterial? material;
  final Color? backgroundColor;
  final Color? textColor;
  final double? elevation;
  final EdgeInsetsGeometry? margin;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final ShapeBorder? shape;
  final HitTestBehavior? hitTestBehavior;
  final SnackBarBehavior? behavior;
  final SnackBarAction? action;
  final bool? showCloseIcon;
  final Color? closeIconColor;
  final Duration duration;
  final bool? persist;
  final VoidCallback? onVisible;
  final DismissDirection? dismissDirection;
  final Clip clipBehavior;

  /// Creates a native SnackBar with the optical content already configured.
  /// Resolve appearance at the calling context, including a route-local theme.
  SnackBar toSnackBar(BuildContext context) {
    final theme = Theme.of(context);
    final snackTheme = SnackBarTheme.of(context);
    final scheme = theme.colorScheme;
    final effectiveBehavior =
        behavior ?? snackTheme.behavior ?? SnackBarBehavior.floating;
    final floating = effectiveBehavior == SnackBarBehavior.floating;
    final effectiveShape =
        shape ??
        snackTheme.shape ??
        RoundedRectangleBorder(
          borderRadius: floating
              ? const BorderRadius.all(Radius.circular(22))
              : BorderRadius.zero,
        );
    final inherited = LiquidTheme.maybeOf(context)?.material;
    final base =
        material ??
        inherited ??
        LiquidMaterial.frosted.copyWith(
          tint: scheme.inverseSurface.withValues(alpha: 0.9),
        );
    // A highly transparent default is a poor backer for an announcement.
    // Respect explicit materials/colors; strengthen only inherited defaults.
    final tint =
        backgroundColor ??
        (material != null
            ? base.tint
            : snackTheme.backgroundColor ??
                  (base.tint.a < 0.9
                      ? base.tint.withValues(alpha: 0.9)
                      : base.tint));
    final effectiveMaterial = base.copyWith(tint: tint);
    final ink =
        textColor ??
        snackTheme.contentTextStyle?.color ??
        (ThemeData.estimateBrightnessForColor(tint) == Brightness.dark
            ? Colors.white
            : Colors.black);
    final nativeAction = action;
    final effectiveAction = nativeAction == null
        ? null
        : SnackBarAction(
            key: nativeAction.key,
            label: nativeAction.label,
            onPressed: nativeAction.onPressed,
            textColor:
                nativeAction.textColor ?? snackTheme.actionTextColor ?? ink,
            disabledTextColor: nativeAction.disabledTextColor,
            backgroundColor: nativeAction.backgroundColor,
            disabledBackgroundColor: nativeAction.disabledBackgroundColor,
          );
    return SnackBar(
      // Content owns the complete visible surface. Putting native actions in
      // this subtree makes their backgrounds part of the same optical plate.
      content: _LiquidSnackContent(
        material: effectiveMaterial,
        shape: effectiveShape,
        padding:
            padding ??
            EdgeInsets.symmetric(horizontal: floating ? 16 : 24, vertical: 12),
        ink: ink,
        action: effectiveAction,
        showCloseIcon: showCloseIcon ?? snackTheme.showCloseIcon ?? false,
        closeIconColor: closeIconColor ?? snackTheme.closeIconColor ?? ink,
        child: content,
      ),
      backgroundColor: Colors.transparent,
      padding: EdgeInsets.zero,
      elevation: elevation,
      margin: margin,
      width: width,
      shape: effectiveShape,
      hitTestBehavior: hitTestBehavior,
      behavior: effectiveBehavior,
      showCloseIcon: false,
      // The native action is inside content, so explicitly preserve native
      // persist-by-default behavior for actionable snack bars.
      persist: persist ?? action != null,
      duration: duration,
      onVisible: onVisible,
      dismissDirection: dismissDirection,
      clipBehavior: clipBehavior,
    );
  }

  /// Shows this notification using the nearest native messenger.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context, {
    AnimationStyle? animationStyle,
  }) => ScaffoldMessenger.of(context).showSnackBar(
    toSnackBar(context),
    snackBarAnimationStyle:
        animationStyle ??
        (MediaQuery.maybeOf(context)?.disableAnimations == true
            ? AnimationStyle.noAnimation
            : null),
  );
}

/// Functional convenience for the ordinary native ScaffoldMessenger workflow.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showLiquidSnackBar(
  BuildContext context,
  LiquidSnackBar snackBar, {
  AnimationStyle? animationStyle,
}) => snackBar.show(context, animationStyle: animationStyle);

class _LiquidSnackContent extends StatelessWidget {
  const _LiquidSnackContent({
    required this.material,
    required this.shape,
    required this.padding,
    required this.ink,
    required this.action,
    required this.showCloseIcon,
    required this.closeIconColor,
    required this.child,
  });

  final LiquidMaterial material;
  final ShapeBorder shape;
  final EdgeInsetsGeometry padding;
  final Color ink;
  final SnackBarAction? action;
  final bool showCloseIcon;
  final Color closeIconColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final controls = <Widget>[
      ?action,
      if (showCloseIcon)
        IconButton(
          icon: const Icon(Icons.close),
          color: closeIconColor,
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          onPressed: () =>
              ScaffoldMessenger.of(context)
                  .hideCurrentSnackBar(reason: SnackBarClosedReason.dismiss),
        ),
    ];
    return LiquidSurface(
      material: material,
      shape: shape,
      padding: padding,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink),
        child: IconTheme.merge(
          data: IconThemeData(color: ink),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              child,
              if (controls.isNotEmpty)
                // A separate wrapping action row keeps translated labels and
                // large text usable without measuring unbounded text.
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: controls,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
