import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class SweepDemo extends StatefulWidget {
  const SweepDemo({super.key});

  @override
  State<SweepDemo> createState() => _SweepDemoState();
}

class _SweepDemoState extends State<SweepDemo>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          width: 260,
          height: 130,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Center(child: Text('Your next journey')),
              ),
              LiquidSweepTransition(
                animation: controller,
                from: .left,
                child: const ColoredBox(
                  color: Color(0xFF245A57),
                  child: Center(
                    child: Text(
                      'Ready to go',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      LiquidButton(
        onPressed: () {
          if (controller.status == AnimationStatus.completed ||
              controller.status == AnimationStatus.forward) {
            controller.reverse();
          } else {
            controller.forward();
          }
        },
        child: const Text('Sweep / reverse'),
      ),
    ],
  );
}
