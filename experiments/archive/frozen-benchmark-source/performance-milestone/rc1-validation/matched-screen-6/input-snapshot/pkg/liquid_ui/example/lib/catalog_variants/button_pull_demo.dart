import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-pull. This is a diagnostic comparison of
/// the supported press/hover spring, not an imitation of pointer-following
/// pull or a demonstration of body merging.
class ButtonPullDemo extends StatefulWidget {
  const ButtonPullDemo({super.key});

  @override
  State<ButtonPullDemo> createState() => _ButtonPullDemoState();
}

class _ButtonPullDemoState extends State<ButtonPullDemo> {
  int _count = 0;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _Ruler(Theme.of(context).colorScheme.onSurface),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                LiquidIconButton(
                  tooltip: 'Add',
                  onPressed: () => setState(() => _count++),
                  icon: const Icon(Icons.add),
                  material: .clear,
                ),
                LiquidButton(
                  onPressed: () => setState(() => _count++),
                  motion: LiquidMotion.elastic,
                  child: const Text('Hold'),
                ),
                LiquidButton(
                  onPressed: () => setState(() => _count++),
                  motion: LiquidMotion.none,
                  child: const Text('Still'),
                ),
              ],
            ),
          ),
        ],
      ),
      Text('Released actions: $_count'),
      const Text('Press motion only. Pointer pull is not implemented.'),
    ],
  );
}

class _Ruler extends CustomPainter {
  const _Ruler(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 1
      ..color = color.withValues(alpha: .22);
    for (var i = 0; i * 8.0 < size.width; i++) {
      final height = i % 5 == 0 ? 36.0 : 14.0;
      final x = i * 8.0;
      canvas.drawLine(
        Offset(x, size.height / 2 - height),
        Offset(x, size.height / 2 + height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Ruler oldDelegate) => color != oldDelegate.color;
}
