import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-corners. Native ButtonStyle shapes drive
/// the actual glass surface; no separate drawn mock button.
class ButtonCornersDemo extends StatefulWidget {
  const ButtonCornersDemo({super.key});

  @override
  State<ButtonCornersDemo> createState() => _ButtonCornersDemoState();
}

class _ButtonCornersDemoState extends State<ButtonCornersDemo> {
  String _last = 'Choose an action';

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(108, 64)),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      foregroundColor: WidgetStatePropertyAll(ink),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(child: CustomPaint(painter: _Rules(ink))),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 12,
                children: [
                  LiquidButton.icon(
                    onPressed: () => setState(() => _last = 'Project created'),
                    style: style,
                    material: LiquidMaterial(
                      tint: Theme.of(context).colorScheme.surface
                          .withValues(alpha: .3),
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('New project'),
                  ),
                  LiquidButton(
                    onPressed: () => setState(() => _last = 'Project opened'),
                    style: style.copyWith(
                      foregroundColor: const WidgetStatePropertyAll(
                        Colors.white,
                      ),
                    ),
                    material: const LiquidMaterial.tinted(Color(0xF0222730)),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          ],
        ),
        Semantics(liveRegion: true, child: Text(_last)),
      ],
    );
  }
}

class _Rules extends CustomPainter {
  const _Rules(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 1
      ..color = color.withValues(alpha: .22);
    for (var y = 0.0; y < size.height; y += 9) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_Rules oldDelegate) => color != oldDelegate.color;
}
