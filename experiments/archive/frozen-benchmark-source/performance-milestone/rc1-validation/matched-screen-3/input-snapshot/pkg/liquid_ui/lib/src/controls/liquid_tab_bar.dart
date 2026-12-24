import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Native controller-driven tabs with an animated pill indicator and optical
/// backing. Works with TabBarView and DefaultTabController as normal.
class LiquidTabBar extends StatelessWidget implements PreferredSizeWidget {
  const LiquidTabBar({
    super.key,
    required this.tabs,
    this.controller,
    this.isScrollable = false,
    this.padding,
    this.indicator,
    this.indicatorWeight = 2,
    this.indicatorPadding = EdgeInsets.zero,
    this.indicatorSize = TabBarIndicatorSize.tab,
    this.indicatorColor,
    this.labelColor,
    this.unselectedLabelColor,
    this.labelStyle,
    this.unselectedLabelStyle,
    this.labelPadding,
    this.onTap,
    this.tabAlignment,
    this.indicatorAnimation,
    this.material,
    this.shape = const StadiumBorder(),
  });

  final List<Widget> tabs;
  final TabController? controller;
  final bool isScrollable;
  final EdgeInsetsGeometry? padding, labelPadding;
  final Decoration? indicator;
  final double indicatorWeight;
  final EdgeInsetsGeometry indicatorPadding;
  final TabBarIndicatorSize indicatorSize;
  final Color? indicatorColor, labelColor, unselectedLabelColor;
  final TextStyle? labelStyle, unselectedLabelStyle;
  final ValueChanged<int>? onTap;
  final TabAlignment? tabAlignment;
  final TabIndicatorAnimation? indicatorAnimation;
  final LiquidMaterial? material;
  final ShapeBorder shape;

  @override
  Size get preferredSize =>
      TabBar(tabs: tabs, indicatorWeight: indicatorWeight).preferredSize;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tabTheme = TabBarTheme.of(context);
    return LiquidControlSurface(
      shape: shape,
      material: material,
      child: TabBar(
        tabs: tabs,
        controller: controller,
        isScrollable: isScrollable,
        padding: padding,
        indicator:
            indicator ??
            tabTheme.indicator ??
            BoxDecoration(
              color:
                  indicatorColor ??
                  tabTheme.indicatorColor ??
                  colors.secondaryContainer.withValues(alpha: 0.85),
              borderRadius: const BorderRadius.all(Radius.circular(100)),
            ),
        indicatorWeight: indicatorWeight,
        indicatorPadding: indicatorPadding,
        indicatorSize: indicatorSize,
        dividerColor: Colors.transparent,
        labelColor:
            labelColor ?? tabTheme.labelColor ?? colors.onSecondaryContainer,
        unselectedLabelColor: unselectedLabelColor,
        labelStyle: labelStyle,
        unselectedLabelStyle: unselectedLabelStyle,
        labelPadding: labelPadding,
        onTap: onTap,
        tabAlignment: tabAlignment,
        indicatorAnimation: indicatorAnimation,
        splashBorderRadius: const BorderRadius.all(Radius.circular(100)),
      ),
    );
  }
}
