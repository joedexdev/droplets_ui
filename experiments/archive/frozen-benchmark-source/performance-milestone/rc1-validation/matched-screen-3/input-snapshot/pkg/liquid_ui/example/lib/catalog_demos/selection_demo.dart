import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class SelectionDemo extends StatefulWidget {
  const SelectionDemo({super.key});

  @override
  State<SelectionDemo> createState() => _SelectionDemoState();
}

class _SelectionDemoState extends State<SelectionDemo> {
  String _selected = 'Week';

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 320),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidSlidingSegmentedControl<String>(
          groupValue: _selected,
          material: .clear,
          semanticLabel: 'Time period',
          children: const {
            'Day': Text('Day'),
            'Week': Text('Week'),
            'Month': Text('Month'),
          },
          onValueChanged: (value) {
            if (value != null) setState(() => _selected = value);
          },
        ),
        const SizedBox(height: 16),
        Text('Selected period: $_selected'),
      ],
    ),
  );
}
