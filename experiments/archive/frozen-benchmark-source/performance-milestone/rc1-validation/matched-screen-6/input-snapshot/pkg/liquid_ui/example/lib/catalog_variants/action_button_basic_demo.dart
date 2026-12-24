import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-action-button-basic. Local async deployment only;
/// the button's separate optical bodies do not implement SDF merge or Sweep.
class ActionButtonBasicDemo extends StatefulWidget {
  const ActionButtonBasicDemo({super.key});

  @override
  State<ActionButtonBasicDemo> createState() => _ActionButtonBasicDemoState();
}

class _ActionButtonBasicDemoState extends State<ActionButtonBasicDemo> {
  int _run = 0;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      LiquidActionButton(
        resetKey: _run,
        material: const LiquidMaterial.tinted(Color(0xEF174EA6)),
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? Colors.white70
                : Colors.white,
          ),
        ),
        pending: const Text('Deploying'),
        success: const Text('Deployed'),
        onPressed: () =>
            Future<void>.delayed(const Duration(milliseconds: 1400)),
        child: const Text('Deploy to production'),
      ),
      const SizedBox(height: 12),
      TextButton.icon(
        onPressed: () => setState(() => _run++),
        icon: const Icon(Icons.refresh),
        label: const Text('Start over'),
      ),
      const Text('Simulated deployment; no network or page sweep.'),
    ],
  );
}
