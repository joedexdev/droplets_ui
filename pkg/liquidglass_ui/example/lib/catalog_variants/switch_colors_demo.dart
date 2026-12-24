import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_controls.dart';

class SwitchColorsDemo extends StatefulWidget {
  const SwitchColorsDemo({super.key});

  @override
  State<SwitchColorsDemo> createState() => _SwitchColorsDemoState();
}

class _SwitchColorsDemoState extends State<SwitchColorsDemo> {
  final _enabled = controlColors.keys.toSet();

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: '${_enabled.length} enabled',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in controlColors.entries)
          ControlRow(
            LiquidSwitch(
              semanticLabel: entry.key,
              activeColor: entry.value,
              value: _enabled.contains(entry.key),
              onChanged: (value) => setState(() {
                if (value == true) {
                  _enabled.add(entry.key);
                } else {
                  _enabled.remove(entry.key);
                }
              }),
            ),
            entry.key,
            gap: 12,
          ),
      ],
    ),
  );
}
