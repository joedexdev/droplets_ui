import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../catalog_demos/reference_button_icon.dart';

/// The pinned live-card composition. Both cards sample the same moving rows.
/// Only the visible stage drives animation; reduced motion freezes the rows.
class CardBasicDemo extends StatefulWidget {
  const CardBasicDemo({super.key});

  @override
  State<CardBasicDemo> createState() => _CardBasicDemoState();
}

class _CardBasicDemoState extends State<CardBasicDemo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock;
  late final DateTime _today;
  @override
  void initState() {
    super.initState();
    _today = DateTime.now();
    // LCM of the two pinned 40/48s marquee periods.
    _clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 240),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active =
        TickerMode.valuesOf(context).enabled &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) &&
        !(MediaQuery.maybeAccessibleNavigationOf(context) ?? false);
    if (active && !_clock.isAnimating) {
      _clock.repeat();
    } else if (!active && _clock.isAnimating) {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = CatalogAppearance.of(context);
    final stage = appearance.isDark
        ? const Color(0xFF121315)
        : const Color(0xFFECECEE);
    final locale = Localizations.localeOf(context).toString();
    final weekday = DateFormat.EEEE(
      DateFormat.localeExists(locale) ? locale : 'en_US',
    ).format(_today);
    return LayoutBuilder(
      builder: (context, constraints) {
        // The pinned data-bleed demo is w-full, with no max-width. Share
        // the same full-width rows that the viewer sees, including the fade.
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 452.0;
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final two = width >= 452 * scale;
        final height = 112 + 176 * scale.clamp(1.0, 2.0);
        return SizedBox(
          width: width,
          height: height,
          child: DropletScene.painted(
            maxPixels: 1200000,
            painter: _Bands(_clock, stage),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 176.0.clamp(0.0, width),
                    height: height - 112,
                    child: DropletCard(
                      material: DropletMaterial.frostedFor(
                        DropletTheme.brightnessOf(context),
                      ),
                      shadows: false,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Istanbul',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(width: 4),
                                    ReferenceIcon(
                                      CatalogIcons.near_me,
                                      filled: true,
                                      size: 10,
                                    ),
                                  ],
                                ),
                                const Text(
                                  '16°',
                                  style: TextStyle(
                                    fontSize: 44,
                                    height: 1,
                                    fontWeight: FontWeight.w300,
                                    letterSpacing: -1.76,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const ReferenceIcon(
                                  CatalogIcons.cloud,
                                  filled: true,
                                  size: 16,
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Cloudy',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.375,
                                    letterSpacing: 0,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'H:19° L:15°',
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.375,
                                    letterSpacing: 0,
                                    fontWeight: FontWeight.w600,
                                    color: appearance.foreground.withValues(
                                      alpha: .6,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (two) ...[
                    const SizedBox(width: 20),
                    SizedBox(
                      width: 256,
                      height: height - 112,
                      child: DropletCard(
                        material: DropletMaterial.frostedFor(
                          DropletTheme.brightnessOf(context),
                        ),
                        shadows: false,
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.start,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Text(
                                      weekday,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${_today.day}',
                                    style: const TextStyle(
                                      fontSize: 34,
                                      height: 1,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: -1.7,
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              for (final (title, note, color) in const [
                                (
                                  'Design review',
                                  '10:00 · Studio',
                                  Color(0xFF0A84FF),
                                ),
                                (
                                  'Team standup',
                                  '14:30 · Room 4',
                                  Color(0xFFFF6B3D),
                                ),
                              ]) ...[
                                if (title == "Team standup")
                                  const SizedBox(height: 8),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 4,
                                      height: 32.75 * scale,
                                      decoration: BoxDecoration(
                                        color: color,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Flexible(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              height: 1.25,
                                              letterSpacing: 0,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            note,
                                            style: TextStyle(
                                              fontSize: 11,
                                              height: 1.5,
                                              fontWeight: FontWeight.w500,
                                              letterSpacing: 0,
                                              color: appearance.foreground
                                                  .withValues(alpha: .6),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Bands extends CustomPainter {
  _Bands(this.clock, this.background) : super(repaint: clock);
  final Animation<double> clock;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // The source can share a recording canvas with adjacent stage chrome.
    // Limit its opaque fill and marquee to the actual source bounds.
    canvas.save();
    canvas.clipRect(Offset.zero & size, doAntiAlias: false);
    canvas.drawColor(background, BlendMode.src);
    const colors = [
      Color(0xFF0A84FF),
      Color(0xFFFF6B3D),
      Color(0xFF30D158),
      Color(0xFFFF375F),
      Color(0xFFFFD60A),
      Color(0xFFBF5AF2),
    ];
    final paint = Paint();
    final seconds = clock.value * 240;
    canvas.saveLayer(Offset.zero & size, Paint());
    for (var row = 0; row < 2; row++) {
      final shift = (1296 * seconds / (row == 0 ? -40 : 48)) % 648;
      final y = size.height / 2 - 54 + row * 60;
      for (var i = -6; i * 108 < size.width + 108; i++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(i * 108.0 + shift, y, 96, 48),
            const Radius.circular(24),
          ),
          paint..color = colors[(i + row * 3) % colors.length],
        );
      }
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = const LinearGradient(
          colors: [
            CatalogAppearance.transparent,
            CatalogAppearance.white,
            CatalogAppearance.white,
            CatalogAppearance.transparent,
          ],
          stops: [0, .1, .9, 1],
        ).createShader(Offset.zero & size),
    );
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Bands oldDelegate) =>
      clock != oldDelegate.clock || background != oldDelegate.background;
}
