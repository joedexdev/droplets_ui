import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-badge-colors. Each real badge is attached to a
/// colored tile. A dot alongside the label is ordinary crisp content.
class BadgeColorsDemo extends StatelessWidget {
  const BadgeColorsDemo({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 22,
    runSpacing: 16,
    children: [
      for (final (name, label, tile, tint, ink, dot, icon) in const [
        (
          'Notes',
          'Beta',
          Color(0xFFFFD60A),
          Color(0xF0232630),
          Colors.white,
          Color(0xFFFFD60A),
          Icons.notes,
        ),
        (
          'Radio',
          'Live',
          Color(0xFFFF375F),
          Color(0xF5FFFFFF),
          Colors.black,
          Color(0xFFBD2247),
          Icons.radio,
        ),
        (
          'Studio',
          'Pro',
          Color(0xFF0A84FF),
          Color(0xFFF4C35B),
          Colors.black,
          Color(0xFF744400),
          Icons.palette_outlined,
        ),
      ])
        Padding(
          padding: const EdgeInsets.only(top: 12, right: 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LiquidBadge(
                material: LiquidMaterial.tinted(tint),
                textColor: ink,
                largeSize: 24,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 7, color: dot),
                    const SizedBox(width: 4),
                    Text(label),
                  ],
                ),
                child: Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: tile,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(icon, color: Colors.black87, size: 32),
                ),
              ),
              const SizedBox(height: 8),
              Text(name),
            ],
          ),
        ),
    ],
  );
}
