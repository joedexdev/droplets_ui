import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-tabs-basic. Controlled selection and a real traveling
/// lens. The number and foreground labels are crisp, not refracted.
class TabsBasicDemo extends StatefulWidget {
  const TabsBasicDemo({super.key});

  @override
  State<TabsBasicDemo> createState() => _TabsBasicDemoState();
}

class _TabsBasicDemoState extends State<TabsBasicDemo> {
  static const _distance = {
    'Day': '8.4',
    'Week': '52.1',
    'Month': '214',
    'Year': '2480',
  };
  String _selected = 'Week';

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 340),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${_distance[_selected]} km',
          style: Theme.of(context).textTheme.displaySmall,
        ),
        Text('Distance this ${_selected.toLowerCase()}'),
        const SizedBox(height: 12),
        LiquidSlidingSegmentedControl<String>(
          semanticLabel: 'Distance period',
          groupValue: _selected,
          material: .clear,
          children: {
            for (final period in _distance.keys)
              period: Text(period, textAlign: TextAlign.center),
          },
          onValueChanged: (value) {
            if (value != null) setState(() => _selected = value);
          },
        ),
        const Text('Illustrative distance data.'),
      ],
    ),
  );
}
