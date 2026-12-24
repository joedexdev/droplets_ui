import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_controls.dart';

class CheckboxColorsDemo extends StatefulWidget {
  const CheckboxColorsDemo({super.key});

  @override
  State<CheckboxColorsDemo> createState() => _CheckboxColorsDemoState();
}

class _CheckboxColorsDemoState extends State<CheckboxColorsDemo> {
  final _checked = controlColors.keys.toSet();

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: '${_checked.length} checked',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in controlColors.entries)
          ControlRow(
            LiquidCheckbox(
              semanticLabel: entry.key,
              activeColor: entry.value,
              value: _checked.contains(entry.key),
              onChanged: (value) => setState(() {
                if (value == true) {
                  _checked.add(entry.key);
                } else {
                  _checked.remove(entry.key);
                }
              }),
            ),
            entry.key,
          ),
      ],
    ),
  );
}
