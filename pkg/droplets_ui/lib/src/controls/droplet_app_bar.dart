import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../theme/droplet_theme.dart';
import 'droplet_action_target.dart';
import 'droplet_control_surface.dart';
import 'droplet_glyph.dart';
import 'droplet_control_action.dart';

/// A glass navigation toolbar with optional bottom content.
class DropletAppBar extends StatelessWidget implements PreferredSizeWidget {
  const DropletAppBar({
    super.key,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.title,
    this.actions,
    this.flexibleSpace,
    this.bottom,
    this.foregroundColor,
    this.iconTheme,
    this.actionsIconTheme,
    this.primary = true,
    this.centerTitle = false,
    this.excludeHeaderSemantics = false,
    this.titleSpacing = 16,
    this.toolbarOpacity = 1,
    this.bottomOpacity = 1,
    this.toolbarHeight = 56,
    this.leadingWidth = 56,
    this.toolbarTextStyle,
    this.titleTextStyle,
    this.systemOverlayStyle,
    this.actionsPadding,
    this.material,
    this.glassShape = const RoundedRectangleBorder(),
    this.backLabel = 'Back',
  });
  final Widget? leading, title, flexibleSpace;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final bool automaticallyImplyLeading,
      primary,
      centerTitle,
      excludeHeaderSemantics;
  final double titleSpacing,
      toolbarOpacity,
      bottomOpacity,
      toolbarHeight,
      leadingWidth;
  final Color? foregroundColor;
  final IconThemeData? iconTheme, actionsIconTheme;
  final TextStyle? toolbarTextStyle, titleTextStyle;
  final SystemUiOverlayStyle? systemOverlayStyle;
  final EdgeInsetsGeometry? actionsPadding;
  final DropletMaterial? material;
  final ShapeBorder glassShape;
  final String backLabel;

  @override
  Size get preferredSize =>
      Size.fromHeight(toolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final colors = DropletPalette.of(context);
    final ink = foregroundColor ?? colors.onSurface;
    final icons = IconThemeData(color: ink, size: 24).merge(iconTheme);
    final route = ModalRoute.of(context);
    final start =
        leading ??
        (automaticallyImplyLeading && (route?.canPop ?? false)
            ? DropletTooltip(
                label: backLabel,
                child: DropletActionTarget(
                  onPressed: () => Navigator.maybePop(context),
                  child: DropletSymbol(
                    route is PageRoute && route.fullscreenDialog
                        ? DropletGlyph.close
                        : Directionality.of(context) == TextDirection.rtl
                        ? DropletGlyph.right
                        : DropletGlyph.left,
                    color: ink,
                  ),
                ),
              )
            : null);
    final bar = NavigationToolbar(
      centerMiddle: centerTitle,
      middleSpacing: titleSpacing,
      leading: start == null
          ? null
          : SizedBox(width: leadingWidth, child: start),
      middle: title == null
          ? null
          : Semantics(
              header: !excludeHeaderSemantics,
              namesRoute: !excludeHeaderSemantics,
              child: DefaultTextStyle(
                style: TextStyle(
                  color: ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ).merge(titleTextStyle),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                child: title!,
              ),
            ),
      trailing: actions == null || actions!.isEmpty
          ? null
          : Padding(
              padding: actionsPadding ?? EdgeInsets.zero,
              child: IconTheme(
                data: icons.merge(actionsIconTheme),
                child: Row(mainAxisSize: MainAxisSize.min, children: actions!),
              ),
            ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          systemOverlayStyle ??
          (colors.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark),
      child: Stack(
        children: [
          Positioned.fill(
            child: DropletControlSurface(
              material: material,
              shape: glassShape,
              child: SizedBox.expand(child: flexibleSpace),
            ),
          ),
          SafeArea(
            top: primary,
            bottom: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: toolbarHeight,
                  child: Opacity(
                    opacity: toolbarOpacity,
                    child: IconTheme(
                      data: icons,
                      child: DefaultTextStyle(
                        style: TextStyle(
                          color: ink,
                          fontSize: 14,
                        ).merge(toolbarTextStyle),
                        child: bar,
                      ),
                    ),
                  ),
                ),
                if (bottom != null)
                  Opacity(opacity: bottomOpacity, child: bottom),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
