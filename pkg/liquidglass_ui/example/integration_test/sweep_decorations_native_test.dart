import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_sweep_decorations.dart';

const _w = 320.0, _h = 240.0;
const _flat = Color(0xFF20242A);
const _colors = [
  Color.from(alpha: 1, red: .3, green: .02, blue: .1),
  Color.from(alpha: 1, red: .05, green: .9, blue: .2),
  Color.from(alpha: 1, red: .05, green: .3, blue: .95),
  Color.from(alpha: 1, red: .98, green: .9, blue: .1),
];

Future<ui.Image> _source(double dpr) async {
  final recorder = ui.PictureRecorder();
  final w = (_w * dpr).round(), h = (_h * dpr).round();
  ui.Canvas(recorder).drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = _flat,
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(w, h);
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _capture(
  WidgetTester tester,
  GlobalKey key,
  double dpr,
) async => (await tester.runAsync(() async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: dpr);
  try {
    expect(image.width, (_w * dpr).round());
    expect(image.height, (_h * dpr).round());
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return Uint8List.fromList(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } finally {
    image.dispose();
  }
}))!;

List<int> _pixel(Uint8List bytes, int x, int y, double dpr) {
  final i = (y * (_w * dpr).round() + x) * 4;
  expect(bytes[i + 3], 255);
  return bytes.sublist(i, i + 3);
}

void _expectRgb(
  List<int> actual,
  List<num> expected, {
  double tolerance = 5,
  required String reason,
}) {
  for (var c = 0; c < 3; c++) {
    expect(
      actual[c],
      closeTo(expected[c], tolerance),
      reason: '$reason channel $c (actual $actual vs $expected)',
    );
  }
}

/// Flat opaque inputs make the lens's sampled color independent of the
/// prepared blur textures. Hence this oracle cannot pass by substituting
/// the captured source pixels for the real decoration shader.
List<double> _expected({
  required SweepDecorationFrame frame,
  required SweepPalette palette,
  required List<SweepDot> dots,
  required PagePoint point,
  required double dpr,
}) {
  final sample = frame.sample(point, palette);
  // The independent golden witnesses below validate the CPU field itself.
  // Dither is bounded (<=1/255) and intentionally omitted here so raster
  // sample precision is not mistaken for a mismatch in palette or geometry.
  final alpha = sample.alpha <= .0005 ? 0.0 : sample.alpha;
  var rgb = [
    32 * (1 - alpha) + 255 * sample.rgb.r * alpha,
    36 * (1 - alpha) + 255 * sample.rgb.g * alpha,
    42 * (1 - alpha) + 255 * sample.rgb.b * alpha,
  ];
  for (final dot in dots) {
    final dx = point.x - dot.x, dy = point.y - dot.y;
    final coverage =
        (dot.size * dpr / 2 - math.sqrt(dx * dx + dy * dy) * dpr + .5).clamp(
          0.0,
          1.0,
        );
    final a = coverage * dot.alpha;
    rgb = [for (final c in rgb) c * (1 - a) + 255 * a];
  }
  return rgb;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'reference palette/rim/hair/particles render actual independent pixel witnesses',
    (tester) async {
      await tester.runAsync(LiquidSweepSurface.precache);
      final identityFailures = <String>[];
      // The two 1x cases have golden pixels generated from the pinned TS
      // model + renderer equations. The mirrored 2x case tests physical
      // dot coverage and coordinate mapping against the CPU oracle.
      for (final (from, dpr) in [
        (PageWaveFrom.bottom, 1.0),
        (PageWaveFrom.top, 2.0),
        (PageWaveFrom.center, 1.0),
      ]) {
        final field = PageWaveField(
          width: _w,
          height: _h,
          origin: (x: 160, y: 120),
          from: from,
        );
        final source = (await tester.runAsync(() => _source(dpr)))!;
        final stage = GlobalKey(), live = GlobalKey();
        PageSweepTextures? lease;
        try {
          lease = (await tester.runAsync<PageSweepTextures?>(
            () => PageSweepTextures.prepare(
              field: field,
              oldPage: source,
              newPage: source,
              cancellation: PageSweepPreparation(),
            ),
          ))!;
          final prepared = lease;
          Future<Uint8List> show(
            Duration? time, {
            bool reduced = false,
            bool release = false,
            Color? band,
            bool kit = false,
          }) async {
            await tester.pumpWidget(
              Directionality(
                textDirection: TextDirection.ltr,
                child: MediaQuery(
                  data: MediaQueryData(
                    devicePixelRatio: dpr,
                    disableAnimations: reduced,
                  ),
                  child: LiquidTheme(
                    data: const LiquidThemeData(),
                    child: Center(
                      child: RepaintBoundary(
                        key: stage,
                        child: LiquidSweepSurface(
                          field: field,
                          textures: prepared,
                          elapsed: time,
                          releaseOld: release,
                          bandColor: band,
                          referencePalette: true,
                          palette: kit ? null : _colors,
                          child: ColoredBox(key: live, color: _flat),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            return _capture(tester, stage, dpr);
          }

          final baseline = await show(null);
          final element = live.currentContext;
          expect(_pixel(baseline, 0, 0, dpr), [32, 36, 42]);
          expect(listEquals(await show(Duration.zero), baseline), isTrue);
          const early = Duration(milliseconds: 260);
          final image = await show(early);
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is CustomPaint &&
                  w.painter.runtimeType.toString() == '_SweepPainter',
            ),
            findsOneWidget,
          );
          final palette = SweepPalette.fromColors(_colors);
          final frame = SweepDecorationFrame(field, field.at(early));
          final dots = SweepParticles(field).at(frame.front).toList();
          expect(listEquals(image, baseline), isFalse);

          // Verify an independently generated reference pixel set, including
          // two chromatic positions in the SAME frame and a particle witness.
          if (from == PageWaveFrom.bottom) {
            _expectRgb(_pixel(image, 40, 17, dpr), [
              82,
              95,
              29,
            ], reason: 'spatial crest A');
            _expectRgb(_pixel(image, 52, 152, dpr), [
              46,
              27,
              40,
            ], reason: 'spatial crest B');
            _expectRgb(_pixel(image, 221, 239, dpr), [
              203,
              192,
              192,
            ], reason: 'rim + hair');
            _expectRgb(
              _pixel(image, 84, 40, dpr),
              [228, 228, 203],
              tolerance: 8,
              reason: 'visible particle',
            );
            final a = _pixel(image, 40, 17, dpr),
                b = _pixel(image, 52, 152, dpr);
            expect((a[1] - b[1]).abs(), greaterThan(50));
          } else if (from == PageWaveFrom.center) {
            _expectRgb(_pixel(image, 88, 17, dpr), [
              82,
              73,
              31,
            ], reason: 'ring hue A');
            _expectRgb(_pixel(image, 56, 114, dpr), [
              102,
              110,
              124,
            ], reason: 'ring hue B');
            _expectRgb(
              _pixel(image, 150, 200, dpr),
              [198, 199, 196],
              tolerance: 8,
              reason: 'ring particle',
            );
          }

          // Sparse, fixed pixel lattice across the actual complete surface;
          // independent CPU oracle accounts for hair and dots as well as band.
          // Include physical edge row/column explicitly, not only interiors.
          final errors = <double>[];
          var particlePixels = 0, bandPixels = 0, edgePixels = 0;
          final width = (_w * dpr).round(), height = (_h * dpr).round();
          final xs = [0, for (var x = 9; x < width - 1; x += 11) x, width - 1];
          final ys = [
            0,
            for (var y = 7; y < height - 1; y += 13) y,
            height - 1,
          ];
          for (final y in ys) {
            for (final x in xs) {
              final p = (x: (x + .5) / dpr, y: (y + .5) / dpr);
              final expected = _expected(
                frame: frame,
                palette: palette,
                dots: dots,
                point: p,
                dpr: dpr,
              );
              final actual = _pixel(image, x, y, dpr);
              final sample = frame.sample(p, palette);
              if (sample.band > .15) bandPixels++;
              if (sample.rim + sample.hair > .15) edgePixels++;
              for (var c = 0; c < 3; c++) {
                errors.add((actual[c] - expected[c]).abs());
              }
            }
          }
          // Evaluate actual center-adjacent physical pixels of each visible
          // dot, independently of the regular lattice.
          for (final dot in dots) {
            final x = (dot.x * dpr).floor(), y = (dot.y * dpr).floor();
            if (x < 0 || y < 0 || x >= width || y >= height) continue;
            final p = (x: (x + .5) / dpr, y: (y + .5) / dpr);
            final dx = p.x - dot.x, dy = p.y - dot.y;
            final cov =
                (dot.size * dpr / 2 - math.sqrt(dx * dx + dy * dy) * dpr + .5)
                    .clamp(0.0, 1.0);
            if (cov * dot.alpha < .2) continue;
            final expected = _expected(
              frame: frame,
              palette: palette,
              dots: dots,
              point: p,
              dpr: dpr,
            );
            _expectRgb(
              _pixel(image, x, y, dpr),
              expected,
              tolerance: 9,
              reason: '$from particle center ($x,$y)',
            );
            particlePixels++;
          }
          expect(particlePixels, greaterThan(3));
          expect(bandPixels, greaterThan(10));
          final earlyEdgePixels = edgePixels;
          errors.sort();
          expect(
            errors[(errors.length * .95).floor()],
            lessThanOrEqualTo(5),
            reason: '$from field p95',
          );

          // Legacy explicit transparent override still yields an entirely
          // flat picture with no reference rim or particles.
          final legacy = await show(early, band: const Color(0x00000000));
          if (!listEquals(legacy, baseline)) {
            final delta = <int, int>{};
            for (var i = 0; i < legacy.length; i++) {
              final d = legacy[i] - baseline[i];
              if (d != 0) delta[d] = (delta[d] ?? 0) + 1;
            }
            debugPrint('SWEEP_LEGACY $from dpr=$dpr difference=$delta');
            identityFailures.add('$from at DPR $dpr: $delta');
            for (final image in [
              prepared.newPage.sharp,
              prepared.newPage.near,
              prepared.newPage.far,
            ]) {
              final data = (await tester.runAsync(
                () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
              ))!;
              final bytes = data.buffer.asUint8List(
                data.offsetInBytes,
                data.lengthInBytes,
              );
              final colors = <int>{};
              for (var i = 0; i < bytes.length; i += 4) {
                colors.add(
                  bytes[i] << 24 |
                      bytes[i + 1] << 16 |
                      bytes[i + 2] << 8 |
                      bytes[i + 3],
                );
              }
              debugPrint(
                'SWEEP_LEGACY source ${image.width}x${image.height} colors=${colors.take(16).map((c) => c.toRadixString(16)).toList()} count=${colors.length}',
              );
            }
          }
          final kit = await show(early, kit: true);
          expect(listEquals(kit, image), isFalse);
          expect(listEquals(kit, baseline), isFalse);

          final lateTime = Duration(
            milliseconds: from == PageWaveFrom.center ? 1900 : 1400,
          );
          final late = await show(lateTime, release: true);
          expect(field.at(lateTime).energy, 0);
          expect(field.at(lateTime).glow, 0);
          // The expanding radial wave need not reach a physical edge at
          // 260ms. Test the entire reached perimeter after the crest clears,
          // rather than requiring edge illumination before it arrives.
          final lateFrame = SweepDecorationFrame(field, field.at(lateTime));
          final lateDots = SweepParticles(field).at(lateFrame.front).toList();
          final edgeErrors = <double>[];
          for (var y = 0; y < height; y++) {
            for (var x = 0; x < width; x++) {
              if (x != 0 && x != width - 1 && y != 0 && y != height - 1) {
                continue;
              }
              final p = (x: (x + .5) / dpr, y: (y + .5) / dpr);
              final sample = lateFrame.sample(p, palette);
              if (sample.rim + sample.hair <= .15) continue;
              edgePixels++;
              final expected = _expected(
                frame: lateFrame,
                palette: palette,
                dots: lateDots,
                point: p,
                dpr: dpr,
              );
              final actual = _pixel(late, x, y, dpr);
              for (var c = 0; c < 3; c++) {
                edgeErrors.add((actual[c] - expected[c]).abs());
              }
            }
          }
          debugPrint(
            'SWEEP_DECOR $from dpr=$dpr band=$bandPixels dots=$particlePixels earlyEdge=$earlyEdgePixels lateEdge=${edgePixels - earlyEdgePixels}',
          );
          expect(edgePixels, greaterThan(3), reason: '$from reached edges');
          expect(edgeErrors, isNotEmpty, reason: '$from persistent edge');
          edgeErrors.sort();
          expect(
            edgeErrors[(edgeErrors.length * .95).floor()],
            lessThanOrEqualTo(5),
            reason: '$from late edge p95',
          );
          if (from == PageWaveFrom.bottom) {
            _expectRgb(_pixel(late, 0, 70, dpr), [
              162,
              192,
              167,
            ], reason: 'rim after crest gone');
            expect(_pixel(late, 160, 120, dpr), [32, 36, 42]);
          } else if (from == PageWaveFrom.center) {
            _expectRgb(_pixel(late, 24, 0, dpr), [
              143,
              147,
              155,
            ], reason: 'hair after rim fully cleared');
            // Particle persists after lens, rim, and hair at this interior point.
            final dotsOnly = await show(
              const Duration(milliseconds: 2300),
              release: true,
            );
            _expectRgb(
              _pixel(dotsOnly, 16, 19, dpr),
              [140, 142, 145],
              tolerance: 8,
              reason: 'late radial particle',
            );
          } else {
            expect(listEquals(late, baseline), isFalse);
          }
          expect(live.currentContext, same(element));
          expect(
            listEquals(await show(early, reduced: true), baseline),
            isTrue,
          );
          expect(
            listEquals(await show(const Duration(seconds: 4)), baseline),
            isTrue,
          );
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          lease?.dispose();
          source.dispose();
        }
      }
      // Retain the exact identity gate, but finish the independent later
      // rim/hair/dot probes before reporting a compositing failure.
      expect(
        identityFailures,
        isEmpty,
        reason: 'transparent legacy exact identity',
      );
    },
  );
}
