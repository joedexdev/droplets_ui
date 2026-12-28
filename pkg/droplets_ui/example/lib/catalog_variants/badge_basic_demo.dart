import '../catalog_text.dart';
import '../catalog_appearance.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import 'badge_demo_support.dart';

/// Activate the card to toggle the read state without shifting the badge.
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
      constraints: const BoxConstraints(maxWidth: 320),
      child: DropletActionTarget(
        onPressed: () => setState(() => _unread = !_unread),
        child: Semantics(
          label: _unread ? 'Mark as read' : 'Mark as unread',
          value:
              '$month. Sliders, switches and checkboxes, now in liquid glass.',
          excludeSemantics: true,
          child: BadgeDemoHover(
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
                    padding: const EdgeInsets.all(25),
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
                            height: 1.625,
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
                    child: DropletBadge.marquee(
                      text: 'New',
                      backgroundColor: const Color(0xFFEA580C),
                      backdropColor: colors.surface,
                      hovered: hovered,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
