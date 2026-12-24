import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: range-slider (single value). The thumb is native and the
/// backing is optical; this does not refract the track through the thumb.
class SliderBasicDemo extends StatefulWidget {
  const SliderBasicDemo({super.key});

  @override
  State<SliderBasicDemo> createState() => _SliderBasicDemoState();
}

class _SliderBasicDemoState extends State<SliderBasicDemo> {
  double _value = 40;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 320),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Brightness: ${_value.round()}%'),
        Row(
          children: [
            const Icon(Icons.dark_mode_outlined, size: 20),
            Expanded(
              child: LiquidSlider(
                value: _value,
                max: 100,
                semanticFormatterCallback: (value) =>
                    'Brightness ${value.round()} percent',
                onChanged: (value) => setState(() => _value = value),
              ),
            ),
            const Icon(Icons.light_mode_outlined, size: 20),
          ],
        ),
        const Text('Local value; does not change device brightness.'),
      ],
    ),
  );
}
