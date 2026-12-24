import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Pinned example: glass-badge-palette. Six actual tint and label colors,
/// rendered as passive badges. Dot colors are ordinary foreground icons.
class BadgePaletteDemo extends StatelessWidget {
  const BadgePaletteDemo({super.key});

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (label, tint, ink, dot) in const [
        ('Open', Color(0xF0166848), Colors.white, Color(0xFFA7F3D0)),
        ('Sale', Color(0xF0A51D43), Colors.white, Color(0xFFFECDD3)),
        ('Soon', Color(0xF0F0BD54), Colors.black, Color(0xFF78350F)),
        ('Beta', Color(0xF0186090), Colors.white, Color(0xFFE0F2FE)),
        ('Pro', Color(0xF065409A), Colors.white, Color(0xFFDDD6FE)),
        ('New', Color(0xF0222530), Colors.white, Color(0xFFF97316)),
      ])
        SizedBox(
          width: 90,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 3),
              child: Center(
                child: LiquidBadge(
                  material: LiquidMaterial.tinted(tint),
                  textColor: ink,
                  largeSize: 24,
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, color: dot, size: 7),
                      const SizedBox(width: 4),
                      Text(label),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
