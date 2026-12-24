import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class RangeDemo extends StatefulWidget {
  const RangeDemo({super.key});

  @override
  State<RangeDemo> createState() => _RangeDemoState();
}

class _RangeDemoState extends State<RangeDemo> {
  RangeValues _values = const RangeValues(20, 70);

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 320),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${_values.start.round()} – ${_values.end.round()}'),
        const SizedBox(height: 12),
        LiquidRangeSlider(
          values: _values,
          min: 0,
          max: 100,
          divisions: 20,
          labels: RangeLabels(
            '${_values.start.round()}',
            '${_values.end.round()}',
          ),
          onChanged: (value) => setState(() => _values = value),
        ),
      ],
    ),
  );
}
