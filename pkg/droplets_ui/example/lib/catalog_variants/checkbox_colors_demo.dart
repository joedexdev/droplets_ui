import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_controls.dart';
import 'checkbox_demo_layout.dart';

class CheckboxColorsDemo extends StatefulWidget {
  const CheckboxColorsDemo({super.key});

  @override
  State<CheckboxColorsDemo> createState() => _CheckboxColorsDemoState();
}

class _CheckboxColorsDemoState extends State<CheckboxColorsDemo> {
  final _checked = controlColors.keys.toSet();

  void _toggle(String name) => setState(() {
    if (!_checked.remove(name)) _checked.add(name);
  });

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: '${_checked.length} checked',
    child: CheckboxDemoColumn(
      gap: 20, // Checkbox.tsx demo: flex flex-col gap-5.
      children: [
        for (final entry in controlColors.entries)
          ControlRow(
            DropletCheckbox(
              semanticLabel: entry.key,
              activeColor: entry.value,
              value: _checked.contains(entry.key),
              onChanged: (_) => _toggle(entry.key),
            ),
            entry.key,
            onLabelTap: () => _toggle(entry.key),
          ),
      ],
    ),
  );
}
