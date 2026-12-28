import '../catalog_appearance.dart';

import 'package:flutter/widgets.dart';

const controlColors = {
  'Blue': Color(0xFF3291FF),
  'Green': Color(0xFF34C759),
  'Orange': Color(0xFFFF9500),
  'Pink': Color(0xFFFF2D55),
};

const controlLabelStyle = TextStyle(
  fontSize: 13,
  height: 1.5,
  fontWeight: FontWeight.w500,
  letterSpacing: 0,
);

/// Keep the native 48px target. Checkbox already supplies 13px on each side.
class ControlRow extends StatelessWidget {
  const ControlRow(
    this.control,
    this.label, {
    super.key,
    this.description,
    this.gap = 0,
  });

  final Widget control;
  final String label;
  final String? description;
  final double gap;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      control,
      SizedBox(width: gap),
      Flexible(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: controlLabelStyle),
            if (description != null)
              Text(
                description!,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: CatalogAppearance.of(context).secondaryInk,
                ),
              ),
          ],
        ),
      ),
      // Balance the checkbox hit padding so the visible row stays centered.
      if (gap == 0) const SizedBox(width: 12),
    ],
  );
}

class SliderCaption extends StatelessWidget {
  const SliderCaption(this.label, this.value, {super.key});
  final String label;
  final double value;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: ${value.round()}%',
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: controlLabelStyle)),
          Text(
            '${value.round()}',
            style: controlLabelStyle.copyWith(
              color: CatalogAppearance.of(context).secondaryInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    ),
  );
}
