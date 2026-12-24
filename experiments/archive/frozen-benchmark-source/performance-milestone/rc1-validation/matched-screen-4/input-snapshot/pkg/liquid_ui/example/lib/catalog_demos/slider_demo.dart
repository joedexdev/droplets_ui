import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class SliderDemo extends StatefulWidget {
  const SliderDemo({super.key});
  @override
  State<SliderDemo> createState() => _SliderDemoState();
}

class _SliderDemoState extends State<SliderDemo> {
  double value = 40;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 300),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Icon(Icons.light_mode_outlined),
            const SizedBox(width: 8),
            const Expanded(child: Text('Brightness')),
            Text('${value.round()}%'),
          ],
        ),
        const SizedBox(height: 12),
        LiquidSlider(
          value: value,
          max: 100,
          onChanged: (v) => setState(() => value = v),
          semanticFormatterCallback: (v) => '${v.round()} percent',
        ),
      ],
    ),
  );
}
