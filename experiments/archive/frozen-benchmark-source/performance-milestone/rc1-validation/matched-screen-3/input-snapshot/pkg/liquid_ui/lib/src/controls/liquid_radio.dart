import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// A glass-backed radio registered with the ancestor Flutter `RadioGroup<T>`.
/// The group owns selection, keyboard traversal and change notification.
/// No local groupValue/onChanged state is maintained.
class LiquidRadio<T> extends StatelessWidget {
  const LiquidRadio({
    super.key,
    required this.value,
    this.enabled,
    this.toggleable = false,
    this.activeColor,
    this.fillColor,
    this.focusNode,
    this.autofocus = false,
    this.semanticLabel,
    this.material,
  });

  final T value;
  final bool? enabled;
  final bool toggleable, autofocus;
  final Color? activeColor;
  final WidgetStateProperty<Color?>? fillColor;
  final FocusNode? focusNode;
  final String? semanticLabel;
  final LiquidMaterial? material;

  @override
  Widget build(BuildContext context) {
    final radio = Radio<T>(
      value: value,
      enabled: enabled,
      toggleable: toggleable,
      activeColor: activeColor,
      fillColor: fillColor,
      focusNode: focusNode,
      autofocus: autofocus,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
    );
    return LiquidControlSurface(
      material: material,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(24)),
      ),
      child: semanticLabel == null
          ? radio
          : MergeSemantics(
              child: Semantics(label: semanticLabel, child: radio),
            ),
    );
  }
}
