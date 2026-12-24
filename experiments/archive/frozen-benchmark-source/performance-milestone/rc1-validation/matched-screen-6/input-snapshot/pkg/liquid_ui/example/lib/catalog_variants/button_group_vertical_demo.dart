import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-button-group-vertical. Real vertical action group
/// with disabled zoom bounds and a drawn local map. No location access.
class ButtonGroupVerticalDemo extends StatefulWidget {
  const ButtonGroupVerticalDemo({super.key});

  @override
  State<ButtonGroupVerticalDemo> createState() =>
      _ButtonGroupVerticalDemoState();
}

class _ButtonGroupVerticalDemoState extends State<ButtonGroupVerticalDemo> {
  int _zoom = 3;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 320,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 232,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(painter: _MapPainter(_zoom)),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: LiquidButtonGroup(
                      semanticLabel: 'Map zoom',
                      direction: Axis.vertical,
                      material: LiquidMaterial.clear,
                      children: [
                        LiquidButtonGroupItem(
                          semanticLabel: 'Zoom in',
                          onPressed: _zoom == 5
                              ? null
                              : () => setState(() => _zoom++),
                          child: const Icon(Icons.add),
                        ),
                        LiquidButtonGroupItem(
                          semanticLabel: 'Zoom out',
                          onPressed: _zoom == 1
                              ? null
                              : () => setState(() => _zoom--),
                          child: const Icon(Icons.remove),
                        ),
                        const LiquidButtonGroupSeparator(),
                        LiquidButtonGroupItem(
                          semanticLabel: 'Reset map zoom',
                          onPressed: () => setState(() => _zoom = 3),
                          child: const Icon(Icons.my_location),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Semantics(liveRegion: true, child: Text('Zoom $_zoom of 5')),
        const Text('Illustrative map; no GPS or network.'),
      ],
    ),
  );
}

class _MapPainter extends CustomPainter {
  const _MapPainter(this.zoom);
  final int zoom;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFFE2E0D8), BlendMode.src);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(.65 + zoom * .12);
    canvas.translate(-size.width / 2, -size.height / 2);
    final paint = Paint();
    canvas.drawRect(
      Rect.fromLTWH(size.width * .55, 0, size.width * .6, size.height * .38),
      paint..color = const Color(0xFF8CCAE4),
    );
    canvas.drawRect(
      Rect.fromLTWH(
        size.width * .22,
        size.height * .48,
        size.width * .5,
        size.height * .48,
      ),
      paint..color = const Color(0xFF94C8A3),
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(12.0 + i * 46, 24, 38, 52),
          const Radius.circular(6),
        ),
        paint..color = const Color(0xFFB7B6AD),
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * .44, size.width, 13),
      paint..color = Colors.white,
    );
    canvas.drawRect(Rect.fromLTWH(size.width * .74, 0, 12, size.height), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) => zoom != oldDelegate.zoom;
}
