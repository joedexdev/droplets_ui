import '../catalog_text.dart';
import '../catalog_appearance.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import 'badge_demo_support.dart';

/// Pinned glass-badge-basic. Mark-as-read is a local catalog interaction.
class BadgeBasicDemo extends StatefulWidget {
  const BadgeBasicDemo({super.key});
  @override
  State<BadgeBasicDemo> createState() => _BadgeBasicDemoState();
}

class _BadgeBasicDemoState extends State<BadgeBasicDemo> {
  bool _unread = true;
  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    final month = const [
      'Ocak',
      'Şubat',
      'Mart',
      'Nisan',
      'Mayıs',
      'Haziran',
      'Temmuz',
      'Ağustos',
      'Eylül',
      'Ekim',
      'Kasım',
      'Aralık',
    ][DateTime.now().month - 1];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 330),
      child: Padding(
        padding: const EdgeInsets.only(top: 10, right: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            BadgeDemoHover(
              builder: (context, hovered) => Stack(
                clipBehavior: Clip.none,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: colors.foreground.withValues(alpha: .15),
                      ),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(month, style: CatalogType.headlineSmall),
                          const SizedBox(height: 8),
                          Text(
                            'Sliders, switches and checkboxes, now in liquid glass.',
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.secondaryInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_unread)
                    Positioned(
                      top: -10,
                      right: -10,
                      child: LiquidBadge.marquee(
                        text: 'New',
                        backgroundColor: const Color(0xFFEA580C),
                        backdropColor: colors.surface,
                        hovered: hovered,
                      ),
                    ),
                ],
              ),
            ),
            LiquidActionTarget(
              onPressed: () => setState(() => _unread = !_unread),
              child: Text(_unread ? 'Mark as read' : 'Mark as unread'),
            ),
          ],
        ),
      ),
    );
  }
}
