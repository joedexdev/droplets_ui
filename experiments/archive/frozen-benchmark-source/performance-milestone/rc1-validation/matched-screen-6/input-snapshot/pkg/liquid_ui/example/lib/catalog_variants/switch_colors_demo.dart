import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: switch-colors. Four independent controlled switches.
/// Exact upstream knob optics are not yet accepted.
class SwitchColorsDemo extends StatefulWidget {
  const SwitchColorsDemo({super.key});

  @override
  State<SwitchColorsDemo> createState() => _SwitchColorsDemoState();
}

class _SwitchColorsDemoState extends State<SwitchColorsDemo> {
  static const _colors = {
    'Blue': Color(0xFF1769C5),
    'Green': Color(0xFF168347),
    'Orange': Color(0xFFB45F00),
    'Pink': Color(0xFFD02D66),
  };

  final _enabled = <String>{'Blue', 'Green', 'Orange', 'Pink'};

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 260,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final entry in _colors.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(child: Text(entry.key)),
                LiquidSwitch(
                  semanticLabel: entry.key,
                  activeColor: entry.value,
                  value: _enabled.contains(entry.key),
                  onChanged: (value) => setState(() {
                    if (value) {
                      _enabled.add(entry.key);
                    } else {
                      _enabled.remove(entry.key);
                    }
                  }),
                ),
              ],
            ),
          ),
        Text('${_enabled.length} enabled'),
      ],
    ),
  );
}
