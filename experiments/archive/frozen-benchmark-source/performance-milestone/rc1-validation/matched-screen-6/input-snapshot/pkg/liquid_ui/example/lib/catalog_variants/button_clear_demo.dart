import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-clear. The grid is a real painted backdrop;
/// exact upstream rim lighting and pointer pull remain unverified.
class ButtonClearDemo extends StatefulWidget {
  const ButtonClearDemo({super.key});

  @override
  State<ButtonClearDemo> createState() => _ButtonClearDemoState();
}

class _ButtonClearDemoState extends State<ButtonClearDemo> {
  bool _playing = false;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 320,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 144,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _Grid(Theme.of(context).colorScheme.onSurface),
              ),
              Center(
                child: LiquidButton.icon(
                  onPressed: () => setState(() => _playing = !_playing),
                  material: const LiquidMaterial(tint: Colors.transparent),
                  style: const ButtonStyle(
                    minimumSize: WidgetStatePropertyAll(Size(112, 64)),
                  ),
                  icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                  label: Text(_playing ? 'Pause' : 'Play'),
                ),
              ),
            ],
          ),
        ),
        Text(_playing ? 'Preview playing' : 'Preview paused'),
        const Text('Local playback state only; no media stream.'),
      ],
    ),
  );
}

class _Grid extends CustomPainter {
  const _Grid(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: .24)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 16) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y < size.height; y += 16) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => color != oldDelegate.color;
}
