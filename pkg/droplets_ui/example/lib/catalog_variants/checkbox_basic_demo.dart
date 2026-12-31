import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_controls.dart';
import 'checkbox_demo_layout.dart';

class CheckboxBasicDemo extends StatefulWidget {
  const CheckboxBasicDemo({super.key});

  @override
  State<CheckboxBasicDemo> createState() => _CheckboxBasicDemoState();
}

class _CheckboxBasicDemoState extends State<CheckboxBasicDemo> {
  bool _remember = true;
  bool _circle = false;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: 'Selected: ${(_remember ? 1 : 0) + (_circle ? 1 : 0)}',
    child: CheckboxDemoColumn(
      gap: 16, // Checkbox.tsx demo: flex flex-col gap-4.
      children: [
        ControlRow(
          DropletCheckbox(
            value: _remember,
            semanticLabel: 'Remember this device',
            onChanged: (value) => setState(() => _remember = value!),
          ),
          'Remember this device',
          onLabelTap: () => setState(() => _remember = !_remember),
        ),
        ControlRow(
          DropletCheckbox(
            value: _circle,
            shape: const CircleBorder(),
            semanticLabel: 'Circle',
            onChanged: (value) => setState(() => _circle = value!),
          ),
          'Circle',
          onLabelTap: () => setState(() => _circle = !_circle),
        ),
      ],
    ),
  );
}
