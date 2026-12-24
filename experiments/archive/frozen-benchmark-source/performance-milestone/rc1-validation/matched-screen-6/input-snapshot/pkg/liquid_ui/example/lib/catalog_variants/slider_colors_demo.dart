import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: range-slider-colors (single value). Actual native
/// controlled track colors, not a thumb-local optical lens.
class SliderColorsDemo extends StatefulWidget {
  const SliderColorsDemo({super.key});

  @override
  State<SliderColorsDemo> createState() => _SliderColorsDemoState();
}

class _SliderColorsDemoState extends State<SliderColorsDemo> {
  static const _colors = {
    'Blue': Color(0xFF1769C5),
    'Green': Color(0xFF168347),
    'Orange': Color(0xFFB45F00),
    'Pink': Color(0xFFD02D66),
  };

  final _values = {'Blue': 30.0, 'Green': 45.0, 'Orange': 60.0, 'Pink': 75.0};

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 320),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in _colors.entries) ...[
          Text('${entry.key}: ${_values[entry.key]!.round()}%'),
          LiquidSlider(
            activeColor: entry.value,
            value: _values[entry.key]!,
            max: 100,
            semanticFormatterCallback: (value) =>
                '${entry.key} ${value.round()} percent',
            onChanged: (value) => setState(() => _values[entry.key] = value),
          ),
          const SizedBox(height: 6),
        ],
      ],
    ),
  );
}
