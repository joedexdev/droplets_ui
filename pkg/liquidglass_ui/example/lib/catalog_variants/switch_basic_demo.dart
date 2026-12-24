import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_controls.dart';

class SwitchBasicDemo extends StatefulWidget {
  const SwitchBasicDemo({super.key});

  @override
  State<SwitchBasicDemo> createState() => _SwitchBasicDemoState();
}

class _SwitchBasicDemoState extends State<SwitchBasicDemo> {
  bool _enabled = true;

  @override
  Widget build(BuildContext context) => ControlRow(
    LiquidSwitch(
      semanticLabel: 'Sample notifications',
      value: _enabled,
      onChanged: (value) => setState(() => _enabled = value),
    ),
    'Notifications',
    description: _enabled ? 'Banners and sounds' : 'Muted',
    gap: 12,
  );
}
