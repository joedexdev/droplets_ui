import '../catalog_appearance.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import 'badge_demo_support.dart';

/// Pinned glass-badge-palette: six independent cell-hover marquees.
class BadgePaletteDemo extends StatelessWidget {
  const BadgePaletteDemo({super.key});
  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final surface = dark ? const Color(0xFF262626) : CatalogAppearance.white;
    final swatches = [
      (
        'Open',
        const Color(0xFF059669),
        CatalogAppearance.white,
        const Color(0xFFA7F3D0),
        'bg-emerald-600',
      ),
      (
        'Sale',
        const Color(0xFFE11D48),
        CatalogAppearance.white,
        const Color(0xFFFECDD3),
        'bg-rose-600',
      ),
      (
        'Soon',
        const Color(0xFFFBBF24),
        const Color(0xFF171717),
        const Color(0xFF78350F),
        'bg-amber-400',
      ),
      (
        'Beta',
        const Color(0xFF0EA5E9),
        CatalogAppearance.white,
        const Color(0xFFE0F2FE),
        'bg-sky-500',
      ),
      (
        'Pro',
        const Color(0xFF7C3AED),
        CatalogAppearance.white,
        const Color(0xFFDDD6FE),
        'bg-violet-600',
      ),
      (
        'New',
        dark ? CatalogAppearance.white : const Color(0xFF171717),
        dark ? const Color(0xFF171717) : CatalogAppearance.white,
        const Color(0xFFF97316),
        'bg-neutral-900',
      ),
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 448),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 308 ? 3 : 2;
          final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
          return Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, tint, ink, dot, code) in swatches)
                SizedBox(
                  width: width,
                  child: BadgeDemoHover(
                    builder: (context, hovered) => DecoratedBox(
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          vertical: 28,
                          horizontal: width >= 132 ? 16 : 6,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LiquidBadge.marquee(
                              text: label,
                              backgroundColor: tint,
                              textColor: ink,
                              dotColor: dot,
                              backdropColor: surface,
                              hovered: hovered,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              code,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 16 / 12,
                                fontFamily: 'Geist Mono',
                                color: dark
                                    ? const Color(0xFFA3A3A3)
                                    : const Color(0xFF525252),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
