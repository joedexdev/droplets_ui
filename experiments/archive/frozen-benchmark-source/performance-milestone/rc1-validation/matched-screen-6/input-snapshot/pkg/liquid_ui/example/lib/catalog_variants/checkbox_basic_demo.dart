import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: checkbox. Native square and circular check shapes on
/// glass backing; not a refracted checkmark cap.
class CheckboxBasicDemo extends StatefulWidget {
  const CheckboxBasicDemo({super.key});

  @override
  State<CheckboxBasicDemo> createState() => _CheckboxBasicDemoState();
}

class _CheckboxBasicDemoState extends State<CheckboxBasicDemo> {
  bool _remember = true;
  bool _circle = false;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 280,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            LiquidCheckbox(
              value: _remember,
              semanticLabel: 'Remember this device',
              onChanged: (value) => setState(() => _remember = value!),
            ),
            const Expanded(child: Text('Remember this device')),
          ],
        ),
        Row(
          children: [
            LiquidCheckbox(
              value: _circle,
              shape: const CircleBorder(),
              semanticLabel: 'Circle',
              onChanged: (value) => setState(() => _circle = value!),
            ),
            const Expanded(child: Text('Circle')),
          ],
        ),
        Text('Selected: ${(_remember ? 1 : 0) + (_circle ? 1 : 0)}'),
        const Text('Local choices only.'),
      ],
    ),
  );
}
