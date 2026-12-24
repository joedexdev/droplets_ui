import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_icon.dart';

import 'badge_demo_support.dart';

/// Pinned glass-badge-dock with native local selection.
class BadgeDockDemo extends StatefulWidget {
  const BadgeDockDemo({super.key});
  @override
  State<BadgeDockDemo> createState() => _BadgeDockDemoState();
}

class _BadgeDockDemoState extends State<BadgeDockDemo> {
  String _active = 'Home';
  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final surface = dark ? const Color(0xFF262626) : CatalogAppearance.white;
    final active = dark ? CatalogAppearance.white : const Color(0xFF171717);
    final ink = dark ? const Color(0xFF171717) : CatalogAppearance.white;
    return Semantics(
      label: 'Selected: $_active',
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(40),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final (label, icon) in const [
                ('Home', CatalogIcons.home_outlined),
                ('Search', CatalogIcons.search),
                ('Library', CatalogIcons.library_books_outlined),
                ('Store', CatalogIcons.shopping_bag_outlined),
              ])
                BadgeDemoHover(
                  builder: (context, hovered) => Stack(
                    clipBehavior: Clip.none,
                    children: [
                      SizedBox.square(
                        dimension: 56,
                        child: LiquidTooltip(
                          label: label,
                          child: LiquidActionTarget(
                            selected: _active == label,
                            style: LiquidButtonStyle(
                              shape: const WidgetStatePropertyAll(
                                CircleBorder(),
                              ),
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.zero,
                              ),
                              backgroundColor: WidgetStatePropertyAll(
                                _active == label
                                    ? active
                                    : CatalogAppearance.transparent,
                              ),
                              foregroundColor: WidgetStatePropertyAll(
                                _active == label
                                    ? ink
                                    : (dark
                                          ? const Color(0xFFA3A3A3)
                                          : const Color(0xFF737373)),
                              ),
                            ),
                            onPressed: () => setState(() {
                              _active = label;
                            }),
                            child: ReferenceIcon(icon, size: 24),
                          ),
                        ),
                      ),
                      if (label == 'Store')
                        Positioned(
                          top: -12,
                          left: 32,
                          child: LiquidBadge.marquee(
                            text: 'New',
                            backgroundColor: const Color(0xFFF97316),
                            dotColor: const Color(0xFFFFF7ED),
                            backdropColor: surface,
                            hovered: hovered,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
