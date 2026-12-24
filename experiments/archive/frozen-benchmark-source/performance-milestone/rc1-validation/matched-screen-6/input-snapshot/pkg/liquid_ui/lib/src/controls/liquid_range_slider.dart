import 'package:material_ui/material_ui.dart';

import '../foundation/liquid_material.dart';
import 'liquid_control_surface.dart';

/// Controlled two-thumb native range slider with a shared glass backing.
/// Native RangeSlider retains thumb arbitration, labels and accessibility.
class LiquidRangeSlider extends StatelessWidget {
  LiquidRangeSlider({
    super.key,
    required this.values,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.labels,
    this.onChangeStart,
    this.onChangeEnd,
    this.activeColor,
    this.inactiveColor,
    this.overlayColor,
    this.semanticFormatterCallback,
    this.padding,
    this.material,
  }) : assert(min <= max),
       assert(values.start <= values.end),
       assert(values.start >= min && values.end <= max),
       assert(divisions == null || divisions > 0);

  final RangeValues values;
  final ValueChanged<RangeValues>? onChanged, onChangeStart, onChangeEnd;
  final double min, max;
  final int? divisions;
  final RangeLabels? labels;
  final Color? activeColor, inactiveColor;
  final WidgetStateProperty<Color?>? overlayColor;
  final SemanticFormatterCallback? semanticFormatterCallback;
  final EdgeInsetsGeometry? padding;
  final LiquidMaterial? material;

  @override
  Widget build(BuildContext context) => LiquidControlSurface(
    material: material,
    child: RangeSlider(
      values: values,
      onChanged: onChanged,
      min: min,
      max: max,
      divisions: divisions,
      labels: labels,
      onChangeStart: onChangeStart,
      onChangeEnd: onChangeEnd,
      activeColor: activeColor,
      inactiveColor: inactiveColor,
      overlayColor: overlayColor,
      semanticFormatterCallback: semanticFormatterCallback,
      padding: padding,
    ),
  );
}
