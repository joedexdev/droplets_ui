import '../catalog_appearance.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import 'badge_demo_support.dart';

/// Pinned glass-badge-colors: each tile drives only its own marquee.
class BadgeColorsDemo extends StatelessWidget {
  const BadgeColorsDemo({super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 28,
    runSpacing: 20,
    children: [
      for (final (name, label, tile, tint, ink, dot) in const [
        (
          'Notes',
          'Beta',
          Color(0xFFFFD60A),
          Color(0xFF171717),
          CatalogAppearance.white,
          Color(0xFFFFD60A),
        ),
        (
          'Radio',
          'Live',
          Color(0xFFFF375F),
          CatalogAppearance.white,
          Color(0xFF171717),
          Color(0xFFFF375F),
        ),
        (
          'Studio',
          'Pro',
          Color(0xFF0A84FF),
          Color(0xFFFBBF24),
          Color(0xFF171717),
          CatalogAppearance.white,
        ),
      ])
        Padding(
          padding: const EdgeInsets.only(top: 8, right: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BadgeDemoHover(
                builder: (context, hovered) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        color: tile,
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                    Positioned(
                      top: -8,
                      right: -12,
                      child: LiquidBadge.marquee(
                        text: label,
                        backgroundColor: tint,
                        textColor: ink,
                        dotColor: dot,
                        backdropColor: tile,
                        hovered: hovered,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                name,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
