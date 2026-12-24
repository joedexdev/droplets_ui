import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Glass-backed native SearchBar. Retains its editing controller, focus,
/// keyboard, leading/trailing actions and state overlays. This is a search
/// input, not a suggestion route; use SearchAnchor for suggestions.
class LiquidSearchBar extends StatelessWidget {
  const LiquidSearchBar({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.leading,
    this.trailing,
    this.onTap,
    this.onTapOutside,
    this.onChanged,
    this.onSubmitted,
    this.constraints,
    this.overlayColor,
    this.side,
    this.shape = const StadiumBorder(),
    this.padding,
    this.textStyle,
    this.hintStyle,
    this.textCapitalization,
    this.enabled = true,
    this.autoFocus = false,
    this.textInputAction,
    this.keyboardType,
    this.scrollPadding = const EdgeInsets.all(20),
    this.readOnly = false,
    this.material,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final Widget? leading;
  final Iterable<Widget>? trailing;
  final VoidCallback? onTap;
  final TapRegionCallback? onTapOutside;
  final ValueChanged<String>? onChanged, onSubmitted;
  final BoxConstraints? constraints;
  final WidgetStateProperty<Color?>? overlayColor;
  final WidgetStateProperty<BorderSide?>? side;
  final OutlinedBorder shape;
  final WidgetStateProperty<EdgeInsetsGeometry?>? padding;
  final WidgetStateProperty<TextStyle?>? textStyle, hintStyle;
  final TextCapitalization? textCapitalization;
  final bool enabled, autoFocus, readOnly;
  final TextInputAction? textInputAction;
  final TextInputType? keyboardType;
  final EdgeInsets scrollPadding;
  final LiquidMaterial? material;

  @override
  Widget build(BuildContext context) => LiquidControlSurface(
    material: material,
    shape: shape,
    child: SearchBar(
      controller: controller,
      focusNode: focusNode,
      hintText: hintText,
      leading: leading,
      trailing: trailing,
      onTap: onTap,
      onTapOutside: onTapOutside,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      constraints: constraints,
      overlayColor: overlayColor,
      side: side,
      shape: WidgetStatePropertyAll(shape),
      padding: padding,
      textStyle: textStyle,
      hintStyle: hintStyle,
      textCapitalization: textCapitalization,
      enabled: enabled,
      autoFocus: autoFocus,
      textInputAction: textInputAction,
      keyboardType: keyboardType,
      scrollPadding: scrollPadding,
      readOnly: readOnly,
      backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      elevation: const WidgetStatePropertyAll(0),
    ),
  );
}
