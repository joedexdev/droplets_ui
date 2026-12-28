import '../catalog_appearance.dart';
import '../catalog_icons.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

import '../catalog_demos/reference_button_icon.dart';

/// Pinned static home-screen widgets. One wallpaper capture serves all cards.
class CardWidgetsDemo extends StatelessWidget {
  const CardWidgetsDemo({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = CatalogAppearance.of(context).isDark;
    final ink = dark ? CatalogAppearance.white : const Color(0xff171717);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final compact = MediaQuery.sizeOf(context).width < 640;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(0.0, 672.0);
        final gap = compact ? 12.0 : 20.0;
        final available = (width - (compact ? 24 : 40)).clamp(
          0.0,
          compact ? 316.0 : 372.0,
        );
        final paired = available >= 250 && scale <= 1.25;
        final tile = paired ? (available - gap) / 2 : available;
        // Narrow tiles still need room for the ring and the text's font metrics.
        final double tileHeight = paired
            ? math.max(tile, (compact ? 134.0 : 168.0) * scale)
            : 184.0 * math.max(1.0, scale);
        final musicHeight = (compact ? 132.0 : 146.0) * math.max(1.0, scale);
        final height =
            tileHeight * (paired ? 1 : 2) +
            gap * (paired ? 1 : 2) +
            musicHeight;
        final padding = compact ? 40.0 : 64.0;
        Widget text(
          String value,
          double size, {
          double line = 1.5,
          double opacity = 1,
          double spacing = 0,
          FontWeight weight = FontWeight.w600,
          Color? color,
        }) => Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Geist',
            fontSize: size,
            height: line,
            fontWeight: weight,
            letterSpacing: spacing,
            color: color ?? ink.withValues(alpha: opacity),
          ),
        );
        Widget card(Widget child, {bool music = false}) => DropletCard(
          material: DropletMaterial.frostedFor(
            DropletTheme.brightnessOf(context),
          ),
          shadows: false,
          child: Padding(
            padding: EdgeInsets.all(
              music ? (compact ? 14 : 20) : (compact ? 12 : 16),
            ),
            child: child,
          ),
        );
        Widget bar(double value, Color color) => SizedBox(
          height: 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: ColoredBox(
              color: ink.withValues(alpha: .15),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: value,
                  heightFactor: 1,
                  child: ColoredBox(color: color),
                ),
              ),
            ),
          ),
        );
        final activity = SizedBox(
          width: tile,
          height: tileHeight,
          child: card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Semantics(
                  label: 'Move: 70%',
                  image: true,
                  child: SizedBox.square(
                    dimension: compact ? 48 : 72,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Positioned.fill(
                          child: CustomPaint(painter: _Ring()),
                        ),
                        ReferenceIcon(
                          CatalogIcons.local_fire_department,
                          filled: true,
                          color: const Color(0xffff375f),
                          size: compact ? 16 : 20,
                        ),
                      ],
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: '420',
                        children: [
                          TextSpan(
                            text: '/600',
                            style: TextStyle(color: ink.withValues(alpha: .5)),
                          ),
                        ],
                      ),
                      style: TextStyle(
                        fontSize: compact ? 20 : 26,
                        height: 1,
                        fontWeight: FontWeight.w600,
                        letterSpacing: (compact ? 20 : 26) * -.03,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    text(
                      'MOVE · KCAL',
                      compact ? 10 : 11,
                      spacing: .55,
                      color: const Color(0xffff375f),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
        final batteries = SizedBox(
          width: tile,
          height: tileHeight,
          child: card(
            Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final (name, level, icon) in const [
                  ('Phone', .82, CatalogIcons.smartphone),
                  ('Earbuds', .64, CatalogIcons.headphones),
                  ('Watch', .18, CatalogIcons.watch),
                ])
                  Column(
                    children: [
                      Row(
                        children: [
                          ReferenceIcon(icon, size: 14),
                          SizedBox(width: compact ? 4 : 6),
                          Expanded(
                            child: text(name, compact ? 11 : 12, line: 1),
                          ),
                          text(
                            '${(level * 100).round()}%',
                            compact ? 11 : 12,
                            line: 1,
                            opacity: .6,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      bar(
                        level,
                        level > .2
                            ? const Color(0xff30d158)
                            : const Color(0xffff375f),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
        final music = SizedBox(
          width: available,
          height: musicHeight,
          child: card(
            Row(
              children: [
                if (available >= 235 && scale <= 1.25) ...[
                  SizedBox.square(
                    dimension: compact ? 72 : 104,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: const CustomPaint(painter: _Cover()),
                    ),
                  ),
                  SizedBox(width: compact ? 14 : 20),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      text('NOW PLAYING', 11, spacing: .55, opacity: .6),
                      const SizedBox(height: 4),
                      text('Slow Liquid', 17, line: 1.25, spacing: -.17),
                      text(
                        'Glasswork',
                        13,
                        opacity: .6,
                        weight: FontWeight.w500,
                      ),
                      const SizedBox(height: 12),
                      bar(.38, ink),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          text(
                            '1:12',
                            11,
                            opacity: .6,
                            weight: FontWeight.w500,
                          ),
                          text(
                            '-2:04',
                            11,
                            opacity: .6,
                            weight: FontWeight.w500,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            music: true,
          ),
        );
        return SizedBox(
          width: width,
          height: height + padding * 2,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: DropletScene(
              maxPixels: 1200000,
              background: const CustomPaint(
                painter: _Wallpaper(),
                child: SizedBox.expand(),
              ),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: ink),
                child: IconTheme.merge(
                  data: IconThemeData(color: ink),
                  child: Center(
                    child: SizedBox(
                      width: available,
                      height: height,
                      child: Column(
                        children: [
                          if (paired)
                            Row(
                              children: [
                                activity,
                                SizedBox(width: gap),
                                batteries,
                              ],
                            )
                          else ...[
                            activity,
                            SizedBox(height: gap),
                            batteries,
                          ],
                          SizedBox(height: gap),
                          music,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Wallpaper extends CustomPainter {
  const _Wallpaper();
  @override
  void paint(Canvas canvas, Size size) {
    // CSS 155deg uses physical coordinates and the projected box length.
    // Alignment endpoints distort both the angle and stops on a non-square box.
    final direction = Offset(
      math.sin(155 * math.pi / 180),
      -math.cos(155 * math.pi / 180),
    );
    final reach =
        direction.dx.abs() * size.width + direction.dy.abs() * size.height;
    final center = size.center(Offset.zero);
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        center - direction * reach / 2,
        center + direction * reach / 2,
        const [
          Color(0xff0a84ff),
          Color(0xff0a84ff),
          Color(0xff5e5ce6),
          Color(0xff5e5ce6),
          Color(0xffbf5af2),
          Color(0xffbf5af2),
          Color(0xffff375f),
          Color(0xffff375f),
          Color(0xffff9f0a),
          Color(0xffff9f0a),
        ],
        const [0, .24, .24, .46, .46, .66, .66, .84, .84, 1],
      );
    canvas.drawRect(Offset.zero & size, paint);
    paint.shader = null;
    canvas.drawCircle(
      Offset(size.width * .08 + 80, 40),
      80,
      paint..color = const Color(0xffffd60a),
    );
    canvas.drawCircle(
      Offset(size.width * .94 - 112, size.height * .38 + 112),
      112,
      paint..color = const Color(0xff30d158),
    );
    canvas.drawCircle(
      Offset(size.width * .22 + 96, size.height - 32),
      96,
      paint..color = CatalogAppearance.white,
    );
  }

  @override
  bool shouldRepaint(_Wallpaper old) => false;
}

class _Ring extends CustomPainter {
  const _Ring();
  @override
  void paint(Canvas canvas, Size size) {
    const color = Color(0xffff375f);
    final rect = (Offset.zero & size).deflate(4.25);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.5;
    canvas.drawOval(rect, paint..color = color.withValues(alpha: .22));
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * .7,
      false,
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_Ring old) => false;
}

class _Cover extends CustomPainter {
  const _Cover();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xffff375f), Color(0xff5e5ce6)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, paint);
    canvas.drawCircle(
      Offset(size.width * .3, size.height * .3),
      size.width * .22,
      paint
        ..shader = null
        ..color = const Color(0xffffd60a),
    );
  }

  @override
  bool shouldRepaint(_Cover old) => false;
}
