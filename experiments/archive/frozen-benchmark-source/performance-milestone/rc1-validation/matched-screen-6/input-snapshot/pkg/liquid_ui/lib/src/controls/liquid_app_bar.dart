import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// A real AppBar with a glass flexible-space background. Inherits native
/// preferred-size calculation (including themed toolbar height), navigation
/// affordances, status-bar handling, bottom widgets and title semantics.
///
/// To refract content scrolled behind the bar, use Scaffold.extendBodyBehindAppBar.
class LiquidAppBar extends AppBar {
  LiquidAppBar({
    super.key,
    super.leading,
    super.automaticallyImplyLeading,
    super.title,
    super.actions,
    super.automaticallyImplyActions,
    Widget? flexibleSpace,
    super.bottom,
    super.elevation = 0,
    super.scrolledUnderElevation = 0,
    super.shadowColor = Colors.transparent,
    super.foregroundColor,
    super.iconTheme,
    super.actionsIconTheme,
    super.primary,
    super.centerTitle,
    super.excludeHeaderSemantics,
    super.titleSpacing,
    super.toolbarOpacity,
    super.bottomOpacity,
    super.toolbarHeight,
    super.leadingWidth,
    super.toolbarTextStyle,
    super.titleTextStyle,
    super.systemOverlayStyle,
    super.actionsPadding,
    LiquidMaterial? material,
    ShapeBorder glassShape = const RoundedRectangleBorder(),
  }) : super(
         backgroundColor: Colors.transparent,
         surfaceTintColor: Colors.transparent,
         flexibleSpace: LiquidControlSurface(
           material: material,
           shape: glassShape,
           child: SizedBox.expand(child: flexibleSpace),
         ),
       );
}
