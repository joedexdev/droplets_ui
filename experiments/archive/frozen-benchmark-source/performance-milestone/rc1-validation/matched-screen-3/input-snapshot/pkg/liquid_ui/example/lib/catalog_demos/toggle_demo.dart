import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class ToggleDemo extends StatefulWidget {
  const ToggleDemo({super.key});

  @override
  State<ToggleDemo> createState() => _ToggleDemoState();
}

class _ToggleDemoState extends State<ToggleDemo> {
  bool _enabled = true;
  bool? _checked;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          const Text('Notifications'),
          LiquidSwitch(
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
            semanticLabel: 'Notifications',
          ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          const Text('Select all'),
          LiquidCheckbox(
            tristate: true,
            value: _checked,
            onChanged: (value) => setState(() => _checked = value),
            semanticLabel: 'Select all',
          ),
        ],
      ),
    ],
  );
}
