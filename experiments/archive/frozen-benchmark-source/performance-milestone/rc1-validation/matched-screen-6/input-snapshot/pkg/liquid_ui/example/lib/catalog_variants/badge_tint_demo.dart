import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-badge-tint. The slider changes actual tint alpha
/// over a multicolor backdrop. Text remains crisp; speed is unsupported.
class BadgeTintDemo extends StatefulWidget {
  const BadgeTintDemo({super.key});

  @override
  State<BadgeTintDemo> createState() => _BadgeTintDemoState();
}

class _BadgeTintDemoState extends State<BadgeTintDemo> {
  double _tint = .6;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Positioned.fill(
              child: Row(
                children: [
                  for (final color in const [
                    Color(0xFF175D9C),
                    Color(0xFF9E234D),
                    Color(0xFF8A6400),
                    Color(0xFF176C4C),
                  ])
                    Expanded(child: ColoredBox(color: color)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LiquidBadge(
                    material: LiquidMaterial.tinted(
                      Colors.black.withValues(alpha: _tint),
                    ),
                    textColor: Colors.white,
                    largeSize: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    label: const Text('Sold out'),
                  ),
                  const SizedBox(height: 72),
                  const Text(
                    'Colour fields',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text(
                    'Tonight · Hall B',
                    style: TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      Text('Tint: ${(_tint * 100).round()}%'),
      Slider(
        value: _tint,
        min: .35,
        max: 1,
        onChanged: (value) => setState(() => _tint = value),
      ),
      const Text('Stationary text; no marquee speed control.'),
    ],
  );
}
