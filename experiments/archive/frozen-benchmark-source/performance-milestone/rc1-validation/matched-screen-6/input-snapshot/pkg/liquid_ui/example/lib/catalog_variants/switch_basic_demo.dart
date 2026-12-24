import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: switch. Controlled preference; real switch spring and
/// native keyboard/gesture semantics, but held-knob refraction is unverified.
class SwitchBasicDemo extends StatefulWidget {
  const SwitchBasicDemo({super.key});

  @override
  State<SwitchBasicDemo> createState() => _SwitchBasicDemoState();
}

class _SwitchBasicDemoState extends State<SwitchBasicDemo> {
  bool _enabled = true;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 280,
    child: Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Notifications'),
              Text(_enabled ? 'Banners and sounds' : 'Muted'),
            ],
          ),
        ),
        LiquidSwitch(
          semanticLabel: 'Sample notifications',
          value: _enabled,
          onChanged: (value) => setState(() => _enabled = value),
        ),
      ],
    ),
  );
}
