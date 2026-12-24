import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class PressDemo extends StatefulWidget {
  const PressDemo({super.key});

  @override
  State<PressDemo> createState() => _PressDemoState();
}

class _PressDemoState extends State<PressDemo> {
  int _presses = 0;

  void _press() => setState(() => _presses++);

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          LiquidButton(
            onPressed: _press,
            material: .clear,
            child: const Text('Clear'),
          ),
          LiquidButton(
            onPressed: _press,
            material: .frosted,
            child: const Text('Frosted'),
          ),
          LiquidButton(
            onPressed: _press,
            material: const .tinted(Color(0xA02F746D)),
            child: const Text('Tinted'),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Semantics(
        liveRegion: true,
        child: Text('Released $_presses ${_presses == 1 ? 'time' : 'times'}'),
      ),
    ],
  );
}
