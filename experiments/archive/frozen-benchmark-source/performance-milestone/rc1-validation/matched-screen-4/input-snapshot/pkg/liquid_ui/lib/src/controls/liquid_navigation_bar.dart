import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Controlled native Material navigation destinations on a glass backing.
/// Native NavigationBar retains its bottom safe area, tooltips, focus,
/// disabled destinations and selected indicator animation.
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

  final List<Widget> destinations;
  final int selectedIndex;
  final ValueChanged<int>? onDestinationSelected;
  final Duration? animationDuration;
  final double? height;
  final NavigationDestinationLabelBehavior? labelBehavior;
  final Color? indicatorColor;
  final ShapeBorder? indicatorShape;
  final WidgetStateProperty<Color?>? overlayColor;
  final WidgetStateProperty<TextStyle?>? labelTextStyle;
  final EdgeInsetsGeometry? labelPadding;
  final bool maintainBottomViewPadding;
  final LiquidMaterial? material;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) => LiquidControlSurface(
    material: material,
    shape: shape,
    child: NavigationBar(
      destinations: destinations,
      selectedIndex: selectedIndex,
      onDestinationSelected: onDestinationSelected,
      animationDuration: animationDuration,
      height: height,
      labelBehavior: labelBehavior,
      indicatorColor: indicatorColor,
      indicatorShape: indicatorShape,
      overlayColor: overlayColor,
      labelTextStyle: labelTextStyle,
      labelPadding: labelPadding,
      maintainBottomViewPadding: maintainBottomViewPadding,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
    ),
  );
}
