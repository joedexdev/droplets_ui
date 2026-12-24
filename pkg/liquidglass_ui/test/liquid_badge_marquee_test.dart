import 'package:liquidglass_ui/src/controls/liquid_badge_position.dart';

import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/src/controls/liquid_badge.dart';
import 'package:liquidglass_ui/src/controls/liquid_badge_marquee.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('padded atlas contains every phase and bounded texture dimensions', () {
    final geometry = BadgeMarqueeGeometry(const Size(64, 22), 30, still: false);
    expect(geometry.period, 42);
    expect(geometry.padBottom, 26);
    expect(geometry.textureSize(atlas: true), const Size(118, 56));
    for (final phase in [0.0, .25, .999999, 1.0, 15.25]) {
      final region = geometry.region(phase, atlas: true);
      // Rect.width subtracts two fractional edges, so allow only IEEE-754
      // roundoff (far below a physical pixel), not an optical tolerance.
      expect(region.width, closeTo(64, 1e-12));
      expect(region.height, 22);
      expect(region.left, greaterThanOrEqualTo(6));
      expect(region.right, lessThan(118));
      expect(region.top, 8);
    }
    final wide = BadgeMarqueeGeometry(const Size(256, 64), 512, still: false);
    final pixels = BadgeMarqueeGeometry.pixels(
      wide.textureSize(atlas: true),
      4,
    );
    expect(
      pixels.width * pixels.height,
      lessThanOrEqualTo(BadgeMarqueeGeometry.maxPixels),
    );
    expect(
      pixels.longestSide,
      lessThanOrEqualTo(BadgeMarqueeGeometry.maxDimension),
    );
    final still = BadgeMarqueeGeometry(const Size(64, 22), 30, still: true);
    expect(still.region(.5, atlas: true), still.region(0, atlas: true));
    expect(still.textureSize(atlas: true), const Size(76, 56));
  });

  test('upstream hover recurrence and optical unit conversion', () {
    final motion = BadgeMarqueeMotion();
    motion.step(.25, .4, true);
    expect(motion.rate, closeTo(2, 1e-9));
    expect(motion.phase, closeTo(.2, 1e-9));
    motion.step(.25, .4, false);
    expect(motion.rate, closeTo(1.6, 1e-9));
    expect(motion.phase, closeTo(.36, 1e-9));
    for (var i = 0; i < 10000; i++) {
      motion.step(.016, .4, true);
    }
    expect(motion.rate, closeTo(3.5, 1e-9));
    expect(motion.phase, inInclusiveRange(0, 1));
    final material = BadgeMarqueeGeometry.material(22);
    expect(material.optics.thickness, closeTo(9.24, 1e-9));
    expect(
      material.optics.refraction * 44 * 22 / 120,
      closeTo(22 * .9 * 22 / 80, 1e-9),
    );
    expect(material.optics.magnify, .1);
    expect(material.optics.dispersion, .12);
    expect(material.tint.a, 0);
  });

  testWidgets(
    'real texture has repeated painted separators and still omits them',
    (tester) async {
      final result = await tester.runAsync(() async {
        final text = TextPainter(
          text: const TextSpan(
            text: 'New',
            style: TextStyle(fontSize: 12, color: Colors.white),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final images = <ui.Image>[];
        try {
          const size = Size(64, 22);
          final moving = BadgeMarqueeGeometry(size, text.width, still: false);
          final still = BadgeMarqueeGeometry(size, text.width, still: true);
          for (final geometry in [moving, still]) {
            images.add(
              rasterBadgeMarquee(
                geometry: geometry,
                text: text,
                base: Colors.blue,
                tint: Colors.transparent,
                dot: Colors.red,
                dpr: 1,
                atlas: true,
                phase: 0,
              ),
            );
          }
          final bytes = await images.first.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          final stillBytes = await images.last.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          bool redAt(int x, int y) {
            final offset = (y * images.first.width + x) * 4;
            return bytes!.getUint8(offset) > 230 &&
                bytes.getUint8(offset + 1) < 80 &&
                bytes.getUint8(offset + 2) < 80 &&
                bytes.getUint8(offset + 3) == 255;
          }

          var hasStillRed = false;
          for (
            var offset = 0;
            offset < stillBytes!.lengthInBytes;
            offset += 4
          ) {
            if (stillBytes.getUint8(offset) > 230 &&
                stillBytes.getUint8(offset + 1) < 80 &&
                stillBytes.getUint8(offset + 2) < 80) {
              hasStillRed = true;
              break;
            }
          }
          return (
            redAt(6, 20),
            redAt((6 + moving.period).round(), 20),
            hasStillRed,
          );
        } finally {
          for (final image in images) {
            image.dispose();
          }
          text.dispose();
        }
      });
      expect(result, (true, true, false));
    },
  );

  testWidgets('high contrast marquee remains passive and announces once', (
    tester,
  ) async {
    var taps = 0;
    final semantics = tester.ensureSemantics();
    Widget host(bool visible) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(highContrast: true),
        child: child!,
      ),
      home: Scaffold(
        body: Center(
          child: LiquidBadge.marquee(
            text: 'New',
            semanticsLabel: 'New release',
            alignment: Alignment.center,
            offset: const Offset(0, -8),
            isLabelVisible: visible,
            child: IconButton(
              onPressed: () => taps++,
              icon: const Icon(Icons.notifications),
            ),
          ),
        ),
      ),
    );
    try {
      await tester.pumpWidget(host(true));
      expect(find.bySemanticsLabel('New release'), findsOneWidget);
      expect(find.byType(LiquidBadgePosition), findsOneWidget);
      await tester.tap(find.byType(IconButton));
      expect(taps, 1);
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(false));
      expect(find.bySemanticsLabel('New release'), findsNothing);
      expect(find.byType(LiquidBadgePosition), findsNothing);
      await tester.tap(find.byType(IconButton));
      expect(taps, 2);
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });
}
