import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_page_optics.dart'
    show PageWaveSample, pageMaxSourcePixels;

const _width = 320.0, _height = 240.0;
const _band = Color(0xCC60B8FF);

Future<ui.Image> _pattern(double ratio, bool old) async {
  final w = (_width * ratio).round(), h = (_height * ratio).round();
  final bytes = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      bytes[i] = (old ? 25 : 105) + x * 90 ~/ w + y * 25 ~/ h;
      bytes[i + 1] = (old ? 108 : 24) + y * 100 ~/ h + x * 23 ~/ w;
      bytes[i + 2] = 36 + (x ~/ 13 + y ~/ 17) % 2 * 108 + (old ? 0 : 45);
      bytes[i + 3] = 255;
    }
  }
  final result = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    bytes,
    w,
    h,
    ui.PixelFormat.rgba8888,
    result.complete,
  );
  return result.future;
}

Future<Uint8List> _bytes(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

class _Pixels {
  _Pixels(this.width, this.height, this.bytes);
  final int width, height;
  final Uint8List bytes;

  static Future<_Pixels> from(ui.Image image) async =>
      _Pixels(image.width, image.height, await _bytes(image));

  // Independent bilinear clamp sampler. UV is normalized to the complete
  // image, including the differently sized preblurred copies.
  double tap(PagePoint uv, int channel) {
    final x = (uv.x * width - .5).clamp(0.0, width - 1.0);
    final y = (uv.y * height - .5).clamp(0.0, height - 1.0);
    final x0 = x.floor(), y0 = y.floor(), fx = x - x0, fy = y - y0;
    final x1 = math.min(x0 + 1, width - 1), y1 = math.min(y0 + 1, height - 1);
    double at(int a, int b) => bytes[(b * width + a) * 4 + channel].toDouble();
    return (at(x0, y0) * (1 - fx) + at(x1, y0) * fx) * (1 - fy) +
        (at(x0, y1) * (1 - fx) + at(x1, y1) * fx) * fy;
  }
}

class _Copies {
  _Copies(this.sharp, this.near, this.far);
  final _Pixels sharp, near, far;

  static Future<_Copies> from(PageSweepImageSet set) async => _Copies(
    await _Pixels.from(set.sharp),
    await _Pixels.from(set.near),
    await _Pixels.from(set.far),
  );

  double read(PagePoint uv, int channel, double nearMix, double farMix) {
    final a = sharp.tap(uv, channel), b = near.tap(uv, channel);
    final c = far.tap(uv, channel);
    return (a * (1 - nearMix) + b * nearMix) * (1 - farMix) + c * farMix;
  }
}

// Independent ray casting of the upstream polygon cut (not the Flutter
// clip path itself). The shader field uses the bent SDF, unlike this cut.
bool _oldAt(PageWaveField field, PageWaveFront front, PagePoint p) {
  final radius = front.radius - 60;
  if (radius <= 0) return true;
  final cs = math.cos(front.tilt), sn = math.sin(front.tilt);
  PagePoint vertex(int i) {
    final theta = i * 2 * math.pi / 56;
    final x =
        ((math.cos(theta) >= 0 ? front.spine : -front.spine) +
            radius * math.cos(theta)) /
        front.squash;
    final y = radius * math.sin(theta);
    final lx = (front.origin.x + cs * x - sn * y) * field.scale;
    final ly = (front.origin.y + sn * x + cs * y) * field.scale;
    return (
      x: field.flipX ? field.width - lx : lx,
      y: field.flipY ? field.height - ly : ly,
    );
  }

  var inside = false;
  var a = vertex(0);
  for (var i = 1; i <= 56; i++) {
    final b = vertex(i);
    if ((a.y > p.y) != (b.y > p.y) &&
        p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x) {
      inside = !inside;
    }
    a = b;
  }
  return !inside;
}

const _spectrum = [
  [.571, 0.0, 0.0],
  [.343, .206, 0.0],
  [.086, .588, .086],
  [0.0, .206, .343],
  [0.0, 0.0, .571],
];

List<double> _lens(
  _Copies copies,
  PageWaveField field,
  PageWaveSample s,
  PageOpticalSource source,
) {
  double tap(double t, int c) => copies.read(
    field.sampleUv(source, (
      x: s.source.x + s.split.x * t,
      y: s.source.y + s.split.y * t,
    )),
    c,
    s.nearMix,
    s.farMix,
  );
  final splitSq =
      (s.split.x * s.split.x + s.split.y * s.split.y) /
      (field.scale * field.scale);
  final alpha = tap(0, 3);
  return [
    for (var c = 0; c < 3; c++)
      if (splitSq < .0625)
        tap(0, c)
      else
        (List.generate(
          5,
          (i) => tap(i / 2 - 1, c) * _spectrum[i][c],
        ).fold(0.0, (a, b) => a + b)).clamp(0.0, alpha),
    alpha,
  ];
}

void _verify({
  required Uint8List actual,
  required Uint8List newBaseline,
  required Uint8List oldBaseline,
  required _Copies old,
  required _Copies next,
  required PageWaveField field,
  required Duration elapsed,
  required double ratio,
  required bool two,
  required Color band,
}) {
  final front = field.at(elapsed);
  final w = (_width * ratio).round(), h = (_height * ratio).round();
  final src = PageOpticalSource(
    identity: Object(),
    logicalWidth: _width,
    logicalHeight: _height,
    pixelWidth: w,
    pixelHeight: h,
  );
  final errors = <double>[];
  var affected = 0, exterior = 0, oldExterior = 0, newExterior = 0;
  // Distortion evidence is separate from page change and band color.
  var lensChanged = 0;
  for (var y = 2; y < h - 2; y += 3) {
    for (var x = 2; x < w - 2; x += 3) {
      final p = (x: (x + .5) / ratio, y: (y + .5) / ratio);
      final useOld = two && _oldAt(field, front, p);
      if (two &&
          [
            (x: p.x - 1, y: p.y),
            (x: p.x + 1, y: p.y),
            (x: p.x, y: p.y - 1),
            (x: p.x, y: p.y + 1),
          ].any((q) => _oldAt(field, front, q) != useOld)) {
        continue; // analytic interior/exterior, not antialiased cut edges
      }
      final i = (y * w + x) * 4;
      final baseline = useOld ? oldBaseline : newBaseline;
      final s = field.sample(
        p,
        front,
        twoSources: two,
        release: two ? 60 + field.swell + 12 : 0,
      );
      final a = s.bandAlpha * band.a;
      if (s.ownership == 0 && a == 0) {
        for (var c = 0; c < 4; c++) {
          expect(
            actual[i + c],
            baseline[i + c],
            reason: 'unchanged exterior $x,$y',
          );
        }
        exterior++;
        if (useOld) {
          oldExterior++;
        } else {
          newExterior++;
        }
        continue;
      }
      final n = _lens(next, field, s, src);
      final o = two ? _lens(old, field, s, src) : n;
      final optical = [
        for (var c = 0; c < 4; c++)
          (two ? n[c] * (1 - s.oldCover) + o[c] * s.oldCover : n[c]) *
              s.ownership,
      ];
      final rgb = [band.r, band.g, band.b];
      final alpha = (optical[3] / 255) * (1 - a) + a;
      for (var c = 0; c < 3; c++) {
        final expected =
            optical[c] * (1 - a) +
            rgb[c] * 255 * a +
            baseline[i + c] * (1 - alpha);
        errors.add((actual[i + c] - expected).abs());
        if ((actual[i + c] - baseline[i + c]).abs() > 4) affected++;
        if (!two &&
            band.a == 0 &&
            (actual[i + c] - newBaseline[i + c]).abs() > 4) {
          lensChanged++;
        }
      }
      expect(actual[i + 3], 255);
    }
  }
  expect(errors, isNotEmpty);
  errors.sort();
  final mae = errors.reduce((a, b) => a + b) / errors.length;
  final p95 = errors[(errors.length * .95).ceil() - 1];
  debugPrint(
    'PAGE_SWEEP ${field.from.name} dpr=$ratio two=$two '
    'ms=${elapsed.inMilliseconds} mae=$mae p95=$p95 affected=$affected '
    'exterior=$exterior old=$oldExterior new=$newExterior lensChanged=$lensChanged',
  );
  expect(affected, greaterThan(20));
  expect(mae, lessThanOrEqualTo(3));
  expect(p95, lessThanOrEqualTo(8));
  if (!two && band.a == 0) {
    expect(lensChanged, greaterThan(20));
    if (field.ring) expect(exterior, greaterThan(0));
  }
}

class _Background extends CustomPainter {
  _Background(this.image);
  final ui.Image image;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.low,
  );
  @override
  bool shouldRepaint(_Background oldDelegate) => image != oldDelegate.image;
}

Future<Uint8List> _capture(
  WidgetTester tester,
  GlobalKey key,
  double ratio,
) async => (await tester.runAsync(() async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: ratio);
  try {
    return await _bytes(image);
  } finally {
    image.dispose();
  }
}))!;

int? _handles(ui.Image image) => image.debugGetOpenHandleStackTraces()?.length;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'bounded explicit wave matches CPU lens, cut and ownership; releases leases',
    (tester) async {
      await tester.runAsync(LiquidSweepSurface.precache);
      for (final (direction, ratio) in [
        (PageWaveFrom.right, 1.0),
        (PageWaveFrom.center, 1.5),
      ]) {
        final field = PageWaveField(
          width: _width,
          height: _height,
          origin: (x: 158, y: 121),
          from: direction,
        );
        final oldImage = (await tester.runAsync(() => _pattern(ratio, true)))!;
        final newImage = (await tester.runAsync(() => _pattern(ratio, false)))!;
        PageSweepTextures? lease;
        final key = GlobalKey(), childKey = GlobalKey();
        final focus = FocusNode();
        final semantics = tester.ensureSemantics();
        final blurWitnesses = <ui.Image>[];
        var taps = 0;
        try {
          lease = (await tester.runAsync<PageSweepTextures?>(
            () => PageSweepTextures.prepare(
              field: field,
              oldPage: oldImage,
              newPage: newImage,
              cancellation: PageSweepPreparation(),
            ),
          ))!;
          final prepared = lease;
          expect(
            prepared.trackedPixels,
            lessThanOrEqualTo(pageMaxSourcePixels),
          );
          final old = (await tester.runAsync(
            () => _Copies.from(prepared.oldPage!),
          ))!;
          final next = (await tester.runAsync(
            () => _Copies.from(prepared.newPage),
          ))!;
          // Real blur, not the sharp texture aliased under three sampler names.
          expect(
            prepared.newPage.near.isCloneOf(prepared.newPage.sharp),
            isFalse,
          );
          expect(
            prepared.newPage.far.isCloneOf(prepared.newPage.sharp),
            isFalse,
          );
          var blurDifference = 0.0;
          for (var i = 1; i < 20; i++) {
            final p = (x: i / 20, y: .52);
            blurDifference += (next.sharp.tap(p, 2) - next.far.tap(p, 2)).abs();
          }
          expect(blurDifference / 19, greaterThan(1));
          for (final image in [
            prepared.oldPage!.near,
            prepared.oldPage!.far,
            prepared.newPage.near,
            prepared.newPage.far,
          ]) {
            blurWitnesses.add(image.clone());
          }
          final beforeBlur = blurWitnesses.map(_handles).toList();
          void expectBlurHandles(List<int> deltas) {
            for (var i = 0; i < blurWitnesses.length; i++) {
              final before = beforeBlur[i];
              if (before != null) {
                expect(_handles(blurWitnesses[i]), before + deltas[i]);
              }
            }
          }

          final beforeOld = _handles(oldImage), beforeNew = _handles(newImage);
          Widget tree(
            Duration? elapsed, {
            bool release = false,
            bool reduced = false,
            bool enabled = true,
            Color band = _band,
          }) => Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(
                devicePixelRatio: ratio,
                disableAnimations: reduced,
              ),
              child: LiquidTheme(
                data: const LiquidThemeData(),
                child: Center(
                  child: RepaintBoundary(
                    key: key,
                    child: LiquidSweepSurface(
                      field: field,
                      textures: prepared,
                      elapsed: elapsed,
                      releaseOld: release,
                      enabled: enabled,
                      bandColor: band,
                      child: Focus(
                        focusNode: focus,
                        child: Semantics(
                          label: 'New page action',
                          child: GestureDetector(
                            key: childKey,
                            behavior: HitTestBehavior.opaque,
                            onTap: () => taps++,
                            child: CustomPaint(
                              painter: _Background(newImage),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          Future<void> show(
            Duration? elapsed, {
            bool release = false,
            bool reduced = false,
            bool enabled = true,
            Color band = _band,
          }) async {
            await tester.pumpWidget(
              tree(
                elapsed,
                release: release,
                reduced: reduced,
                enabled: enabled,
                band: band,
              ),
            );
            await tester.pumpAndSettle();
          }

          await show(null);
          focus.requestFocus();
          await tester.pump();
          final element = childKey.currentContext;
          final newBaseline = await _capture(tester, key, ratio);
          await show(Duration.zero);
          final oldBaseline = await _capture(tester, key, ratio);
          expect(listEquals(oldBaseline, newBaseline), isFalse);
          expect(listEquals(oldBaseline, old.sharp.bytes), isTrue);
          if (beforeOld != null) expect(_handles(oldImage), beforeOld + 1);
          if (beforeNew != null) expect(_handles(newImage), beforeNew + 1);
          expectBlurHandles([1, 1, 1, 1]);
          for (final ms in [120, 260]) {
            final elapsed = Duration(milliseconds: ms);
            await show(elapsed);
            _verify(
              actual: await _capture(tester, key, ratio),
              newBaseline: newBaseline,
              oldBaseline: oldBaseline,
              old: old,
              next: next,
              field: field,
              elapsed: elapsed,
              ratio: ratio,
              two: true,
              band: _band,
            );
          }
          // Same-page lens without the colored band proves actual distortion.
          const phase = Duration(milliseconds: 180);
          const transparent = Color(0x00000000);
          await show(phase, release: true, band: transparent);
          if (beforeOld != null) expect(_handles(oldImage), beforeOld);
          expectBlurHandles([0, 0, 1, 1]);
          _verify(
            actual: await _capture(tester, key, ratio),
            newBaseline: newBaseline,
            oldBaseline: oldBaseline,
            old: old,
            next: next,
            field: field,
            elapsed: phase,
            ratio: ratio,
            two: false,
            band: transparent,
          );
          // Rewind cannot resurrect a released page.
          await show(Duration.zero);
          expect(
            listEquals(await _capture(tester, key, ratio), newBaseline),
            isTrue,
          );
          // At 2.5 seconds the pinned energy/glow are zero, but the wave
          // duration has not yet ended. The actual shader must contribute
          // no pixel anywhere, rather than only hiding on completion.
          const flat = Duration(milliseconds: 2500);
          expect(field.at(flat).done, isFalse);
          expect(field.at(flat).energy, 0);
          await show(flat);
          expect(
            listEquals(await _capture(tester, key, ratio), newBaseline),
            isTrue,
          );
          expect(childKey.currentContext, same(element));
          expect(focus.hasFocus, isTrue);
          expect(find.bySemanticsLabel('New page action'), findsOneWidget);
          await tester.tap(find.byKey(childKey));
          expect(taps, 1);
          await show(phase, reduced: true);
          expect(
            listEquals(await _capture(tester, key, ratio), newBaseline),
            isTrue,
          );
          if (beforeNew != null) expect(_handles(newImage), beforeNew);
          expectBlurHandles([0, 0, 0, 0]);
          await show(phase);
          // Release the caller's prepared handles during active painting.
          prepared.dispose();
          final liveFrame = await _capture(tester, key, ratio);
          expect(listEquals(liveFrame, newBaseline), isFalse);
          await show(phase, enabled: false);
          expect(
            listEquals(await _capture(tester, key, ratio), newBaseline),
            isTrue,
          );
          if (beforeNew != null) expect(_handles(newImage), beforeNew - 1);
          expectBlurHandles([-1, -1, -1, -1]);
          await show(const Duration(seconds: 5));
          expect(
            listEquals(await _capture(tester, key, ratio), newBaseline),
            isTrue,
          );
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          lease?.dispose();
          for (final image in blurWitnesses) {
            image.dispose();
          }
          focus.dispose();
          semantics.dispose();
          oldImage.dispose();
          newImage.dispose();
        }
      }
    },
  );

  testWidgets(
    'preparation cancellation and budget rejection retain no source clones',
    (tester) async {
      final field = PageWaveField(
        width: _width,
        height: _height,
        origin: (x: 160, y: 120),
        from: .bottom,
      );
      final old = (await tester.runAsync(() => _pattern(1, true)))!;
      final next = (await tester.runAsync(() => _pattern(1, false)))!;
      try {
        final beforeOld = _handles(old), beforeNew = _handles(next);
        await tester.runAsync(() async {
          final token = PageSweepPreparation();
          final future = PageSweepTextures.prepare(
            field: field,
            newPage: next,
            oldPage: old,
            cancellation: token,
          );
          token.cancel();
          expect(await future, isNull);
          await expectLater(
            PageSweepTextures.prepare(
              field: field,
              newPage: next,
              oldPage: old,
              cancellation: PageSweepPreparation(),
              maxTrackedPixels: 1,
            ),
            throwsArgumentError,
          );
          await expectLater(
            PageSweepTextures.prepare(
              field: field,
              newPage: next,
              cancellation: token,
            ),
            throwsStateError,
          );
        });
        expect(_handles(old), beforeOld);
        expect(_handles(next), beforeNew);
        expect(tester.takeException(), isNull);
      } finally {
        old.dispose();
        next.dispose();
      }
    },
  );
}
