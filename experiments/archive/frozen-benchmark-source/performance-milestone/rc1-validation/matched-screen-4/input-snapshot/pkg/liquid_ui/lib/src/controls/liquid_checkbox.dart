import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Native boolean/tristate checkbox on a rounded glass backing. The native
/// checkbox retains its checked/mixed semantics and keyboard interaction.
class LiquidCheckbox extends StatelessWidget {
  const LiquidCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.tristate = false,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.activeColor,
    this.checkColor,
    this.fillColor,
    this.isError = false,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(5)),
    ),
    this.side,
    this.material,
  }) : assert(tristate || value != null);

  final bool? value;
  final ValueChanged<bool?>? onChanged;
  final bool tristate, autofocus, isError;
  final FocusNode? focusNode;
  final String? semanticLabel;
  final Color? activeColor, checkColor;
  final WidgetStateProperty<Color?>? fillColor;
  final OutlinedBorder shape;
  final BorderSide? side;
  final LiquidMaterial? material;

  @override
  Widget build(BuildContext context) => LiquidControlSurface(
    material: material,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
    child: Checkbox(
      value: value,
      onChanged: onChanged,
      tristate: tristate,
      focusNode: focusNode,
      autofocus: autofocus,
      semanticLabel: semanticLabel,
      activeColor: activeColor,
      checkColor: checkColor,
      fillColor: fillColor,
      isError: isError,
      shape: shape,
      side: side,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    ),
  );
}
