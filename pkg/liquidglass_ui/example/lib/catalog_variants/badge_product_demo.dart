import '../catalog_appearance.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import 'badge_demo_support.dart';

/// Pinned product badge with a bounded sample of the actual rounded cover
/// and surrounding palette. No external image or purchase.
class BadgeProductDemo extends StatelessWidget {
  const BadgeProductDemo({super.key});
  @override
  Widget build(BuildContext context) {
    final page = CatalogAppearance.of(context).surface;
    const coverColor = Color(0xFFFFD60A);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final coverHeight = width * 3 / 4;
          final cover = Rect.fromLTWH(54 - width, 10, width, coverHeight);
          return BadgeDemoHover(
            builder: (context, hovered) => Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      height: coverHeight,
                      decoration: BoxDecoration(
                        color: coverColor,
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Container(
                            width: 160,
                            height: 160,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF171717),
                            ),
                            child: Center(
                              child: Container(
                                width: 56,
                                height: 56,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFFFF375F),
                                ),
                                child: const Center(
                                  child: SizedBox.square(
                                    dimension: 8,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: coverColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 16,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Night Drive LP',
                            style: TextStyle(
                              fontSize: 17,
                              height: 1.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: r'$26',
                                  style: TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                TextSpan(
                                  text: r'  $18',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            style: TextStyle(fontSize: 15, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Positioned(
                  top: -10,
                  right: -10,
                  child: BadgeDemoBackdrop(
                    sampleKey: (width, page),
                    badgeSize: const Size(64, 22),
                    paint: (canvas) {
                      canvas.drawColor(page, BlendMode.src);
                      canvas.drawRRect(
                        RRect.fromRectAndRadius(
                          cover,
                          const Radius.circular(28),
                        ),
                        Paint()..color = coverColor,
                      );
                    },
                    builder: (source) => LiquidBadge.marquee(
                      text: 'Sale',
                      backgroundColor: const Color(0xFFE11D48),
                      dotColor: coverColor,
                      backdropColor: page,
                      backdrop: source,
                      hovered: hovered,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
