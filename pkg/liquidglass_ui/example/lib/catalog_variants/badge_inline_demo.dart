import '../catalog_appearance.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import 'badge_demo_support.dart';

/// Pinned glass-badge-inline; row hover accelerates the inline label.
class BadgeInlineDemo extends StatelessWidget {
  const BadgeInlineDemo({super.key});
  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    final surface = CatalogAppearance.of(context).isDark
        ? const Color(0xFF262626)
        : CatalogAppearance.white;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 448),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (name, price, note) in const [
            ('Starter', r'$0', 'One project, community support'),
            ('Team', r'$24', 'Unlimited projects, shared library'),
            ('Scale', r'$96', 'Audit log, SSO and priority support'),
          ])
            Padding(
              padding: EdgeInsets.only(bottom: name == 'Scale' ? 0 : 8),
              child: BadgeDemoHover(
                builder: (context, hovered) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 10,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      height: 1.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (name == 'Team')
                                    LiquidBadge.marquee(
                                      text: 'Popular',
                                      width: 72,
                                      backgroundColor: const Color(0xFF7C3AED),
                                      dotColor: const Color(0xFFC4B5FD),
                                      backdropColor: surface,
                                      hovered: hovered,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                note,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 20 / 14,
                                  color: colors.secondaryInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          price,
                          style: const TextStyle(
                            fontSize: 20,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
