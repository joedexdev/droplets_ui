import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-scrim. Actual flat color and scrim paint
/// beneath the controls; local actions do not book travel or play a film.
class ButtonScrimDemo extends StatefulWidget {
  const ButtonScrimDemo({super.key});

  @override
  State<ButtonScrimDemo> createState() => _ButtonScrimDemoState();
}

class _ButtonScrimDemoState extends State<ButtonScrimDemo> {
  String _status = 'Choose a preview';

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: Color(0xFF101936))),
        Positioned.fill(child: CustomPaint(painter: _Scene())),
        const Positioned.fill(child: ColoredBox(color: Color(0x59000000))),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'NORTH · WINTER',
                style: TextStyle(color: Colors.white70, letterSpacing: 2),
              ),
              const SizedBox(height: 12),
              const Text(
                'Chase the northern lights',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  LiquidButton(
                    material: const LiquidMaterial(tint: Color(0x59FFFFFF)),
                    style: const ButtonStyle(
                      foregroundColor: WidgetStatePropertyAll(Colors.white),
                    ),
                    onPressed: () =>
                        setState(() => _status = 'Trip preview selected'),
                    child: const Text('Plan trip'),
                  ),
                  LiquidButton.icon(
                    material: const LiquidMaterial(tint: Color(0x26FFFFFF)),
                    style: const ButtonStyle(
                      foregroundColor: WidgetStatePropertyAll(Colors.white),
                    ),
                    onPressed: () =>
                        setState(() => _status = 'Film preview selected'),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Film'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _status,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Scene extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final radius = size.shortestSide * .72;
    for (final (x, y, color) in [
      (.05, .05, const Color(0xFF07889D)),
      (.95, .08, const Color(0xFF8A4CB0)),
      (.9, .95, const Color(0xFFB73373)),
      (.15, .95, const Color(0xFF244BA0)),
    ]) {
      canvas.drawCircle(
        Offset(size.width * x, size.height * y),
        radius,
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_Scene oldDelegate) => false;
}
