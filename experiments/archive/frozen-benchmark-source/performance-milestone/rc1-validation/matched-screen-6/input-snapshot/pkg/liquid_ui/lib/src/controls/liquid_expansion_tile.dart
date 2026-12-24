import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_control_surface.dart';

/// Native expandable content with one optical surface following its layout.
/// ExpansionTile owns controller state, page storage, semantics and animation;
/// it does not create a separate optical layer per child.
class LiquidExpansionTile extends StatelessWidget {
  const LiquidExpansionTile({
    super.key,
    required this.title,
    this.children = const [],
    this.leading,
    this.subtitle,
    this.trailing,
    this.showTrailingIcon = true,
    this.onExpansionChanged,
    this.initiallyExpanded = false,
    this.maintainState = false,
    this.tilePadding,
    this.childrenPadding,
    this.expandedAlignment,
    this.expandedCrossAxisAlignment,
    this.controller,
    this.enabled = true,
    this.controlAffinity,
    this.expansionAnimationStyle,
    this.material,
    this.motion,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
  });

  final Widget title;
  final List<Widget> children;
  final Widget? leading, subtitle, trailing;
  final bool showTrailingIcon, initiallyExpanded, maintainState, enabled;
  final ValueChanged<bool>? onExpansionChanged;
  final EdgeInsetsGeometry? tilePadding, childrenPadding;
  final AlignmentGeometry? expandedAlignment;
  final CrossAxisAlignment? expandedCrossAxisAlignment;
  final ExpansibleController? controller;
  final ListTileControlAffinity? controlAffinity;
  final AnimationStyle? expansionAnimationStyle;
  final LiquidMaterial? material;
  final LiquidMotion? motion;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) {
    final reduced =
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false) ||
        !(motion ?? LiquidTheme.of(context).motion).enabled;
    return LiquidControlSurface(
      material: material,
      shape: shape,
      child: ExpansionTile(
        title: title,
        leading: leading,
        subtitle: subtitle,
        trailing: trailing,
        showTrailingIcon: showTrailingIcon,
        onExpansionChanged: onExpansionChanged,
        initiallyExpanded: initiallyExpanded,
        maintainState: maintainState,
        tilePadding: tilePadding,
        childrenPadding: childrenPadding,
        expandedAlignment: expandedAlignment,
        expandedCrossAxisAlignment: expandedCrossAxisAlignment,
        controller: controller,
        enabled: enabled,
        controlAffinity: controlAffinity,
        expansionAnimationStyle: reduced
            ? AnimationStyle.noAnimation
            : expansionAnimationStyle,
        backgroundColor: Colors.transparent,
        collapsedBackgroundColor: Colors.transparent,
        shape: shape,
        collapsedShape: shape,
        clipBehavior: Clip.antiAlias,
        children: children,
      ),
    );
  }
}
