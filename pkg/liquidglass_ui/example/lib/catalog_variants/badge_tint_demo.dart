import '../catalog_appearance.dart';

import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

import 'badge_demo_support.dart';

/// Pinned tint demo: the source paints the same four stripes at their
/// actual badge-relative coordinates. The pinned example uses fixed .35 tint.
class BadgeTintDemo extends StatelessWidget {
  const BadgeTintDemo({super.key});
  static const _bands = [
    Color(0xFF0A84FF),
    Color(0xFFFF375F),
    Color(0xFFFFD60A),
    Color(0xFF30D158),
  ];
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 384),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final page = CatalogAppearance.of(context).surface;
        return SizedBox(
          width: width,
          child: BadgeDemoHover(
            builder: (context, hovered) => ClipRRect(
              borderRadius: BorderRadius.circular(32),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final band in _bands)
                          Expanded(child: ColoredBox(color: band)),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(28, 144, 28, 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Colour Fields',
                          style: TextStyle(
                            color: CatalogAppearance.white,
                            fontSize: 24,
                            height: 32 / 24,
                            letterSpacing: -0.6,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Tonight, 21:00 · Hall B',
                          style: TextStyle(
                            color: Color(0xCCFFFFFF),
                            fontSize: 15,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 20,
                    left: 20,
                    child: BadgeDemoBackdrop(
                      sampleKey: (width, page),
                      badgeSize: const Size(96, 22),
                      paint: (canvas) {
                        canvas.drawColor(page, BlendMode.src);
                        canvas.save();
                        canvas.clipRRect(
                          RRect.fromRectAndRadius(
                            Rect.fromLTWH(-20, -20, width, 231),
                            const Radius.circular(32),
                          ),
                        );
                        for (var i = 0; i < _bands.length; i++) {
                          canvas.drawRect(
                            Rect.fromLTWH(
                              width * i / 4 - 20,
                              -20,
                              width / 4,
                              231,
                            ),
                            Paint()..color = _bands[i],
                          );
                        }
                        canvas.restore();
                      },
                      builder: (source) => LiquidBadge.marquee(
                        text: 'Sold out',
                        width: 96,
                        backgroundColor: CatalogAppearance.black,
                        textColor: CatalogAppearance.white,
                        dotColor: const Color(0xFFFFD60A),
                        speed: .25,
                        tint: .35,
                        backdropColor: page,
                        backdrop: source,
                        hovered: hovered,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
