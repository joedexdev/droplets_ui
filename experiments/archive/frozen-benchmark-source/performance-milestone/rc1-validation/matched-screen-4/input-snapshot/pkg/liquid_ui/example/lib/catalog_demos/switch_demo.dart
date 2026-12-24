import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class SwitchDemo extends StatefulWidget {
  const SwitchDemo({super.key});
  @override
  State<SwitchDemo> createState() => _SwitchDemoState();
}

class _SwitchDemoState extends State<SwitchDemo> {
  bool enabled = true;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 280),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Notifications'),
              Text(
                enabled ? 'Banners and sounds' : 'Muted',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        LiquidSwitch(
          value: enabled,
          onChanged: (v) => setState(() => enabled = v),
          semanticLabel: 'Notifications',
        ),
      ],
    ),
  );
}
