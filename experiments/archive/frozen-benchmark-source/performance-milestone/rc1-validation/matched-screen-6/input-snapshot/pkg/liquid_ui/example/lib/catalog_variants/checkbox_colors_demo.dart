import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: checkbox-colors. Four native checked colors and
/// caller-owned state; actual foreground marks stay crisp.
class CheckboxColorsDemo extends StatefulWidget {
  const CheckboxColorsDemo({super.key});

  @override
  State<CheckboxColorsDemo> createState() => _CheckboxColorsDemoState();
}

class _CheckboxColorsDemoState extends State<CheckboxColorsDemo> {
  static const _colors = {
    'Blue': Color(0xFF1769C5),
    'Green': Color(0xFF168347),
    'Orange': Color(0xFFB45F00),
    'Pink': Color(0xFFD02D66),
  };

  final _checked = <String>{};

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 260,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final entry in _colors.entries)
          Row(
            children: [
              LiquidCheckbox(
                value: _checked.contains(entry.key),
                activeColor: entry.value,
                checkColor: Colors.white,
                semanticLabel: entry.key,
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _checked.add(entry.key);
                  } else {
                    _checked.remove(entry.key);
                  }
                }),
              ),
              Expanded(child: Text(entry.key)),
            ],
          ),
        Text('${_checked.length} checked'),
      ],
    ),
  );
}
