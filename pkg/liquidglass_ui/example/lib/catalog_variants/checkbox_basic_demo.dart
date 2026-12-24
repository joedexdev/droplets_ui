import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_controls.dart';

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
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ControlRow(
          LiquidCheckbox(
            value: _remember,
            semanticLabel: 'Remember this device',
            onChanged: (value) => setState(() => _remember = value!),
          ),
          'Remember this device',
        ),
        ControlRow(
          LiquidCheckbox(
            value: _circle,
            shape: const CircleBorder(),
            semanticLabel: 'Circle',
            onChanged: (value) => setState(() => _circle = value!),
          ),
          'Circle',
        ),
      ],
    ),
  );
}
