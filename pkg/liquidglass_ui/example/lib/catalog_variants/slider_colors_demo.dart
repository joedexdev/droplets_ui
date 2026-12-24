import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_controls.dart';

class SliderColorsDemo extends StatefulWidget {
  const SliderColorsDemo({super.key});

  @override
  State<SliderColorsDemo> createState() => _SliderColorsDemoState();
}

class _SliderColorsDemoState extends State<SliderColorsDemo> {
  final _values = {'Blue': 30.0, 'Green': 45.0, 'Orange': 60.0, 'Pink': 75.0};

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 384,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final entry in controlColors.entries) ...[
          if (entry.key != controlColors.keys.first) const SizedBox(height: 25),
          SliderCaption(entry.key, _values[entry.key]!),
          MergeSemantics(
            key: ValueKey('color-slider-${entry.key}'),
            child: Semantics(
              label: entry.key,
              child: LiquidSlider(
                activeColor: entry.value,
                value: _values[entry.key]!,
                max: 100,
                semanticFormatterCallback: (v) =>
                    '${entry.key} ${v.round()} percent',
                onChanged: (v) => setState(() => _values[entry.key] = v),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
