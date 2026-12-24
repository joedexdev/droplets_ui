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
    show pageGatherBlurOffsets;

const _size = Size(320, 240);
final _field = PageGatherField(
  viewportWidth: 320,
  viewportHeight: 240,
  origin: (x: 160, y: 120),
  span: 120,
  above: 40,
  keep: (left: 140, top: 100, width: 40, height: 40),
  keepRadius: 8,
);

final _lean = PageGatherFrame(gather: 1.4, haze: .8);
final _ripple = PageGatherFrame(gather: .5, haze: .7, front: 70, ring: 1.5);

/// Full image includes deliberately different surroundings outside the
/// selected viewport region; leaking into them must fail the pixel oracle.
Future<({ui.Image image, Uint8List bytes})> _source(
  double ratio,
  int phase,
) async {
  final w = (352 * ratio).round(), h = (264 * ratio).round();
  final bytes = Uint8List(w * h * 4);
  final left = (16 * ratio).round(), top = (12 * ratio).round();
  final right = (336 * ratio).round(), bottom = (252 * ratio).round();
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      if (x < left || x >= right || y < top || y >= bottom) {
        bytes[i] = 255;
        bytes[i + 1] = 0;
        bytes[i + 2] = 255;
      } else {
        // Smooth gradients and asymmetric stripes make both source axes
        // and chromatic split measurable without a synthetic app state.
        bytes[i] = (34 + x * 150 ~/ w + y * 39 ~/ h + phase) % 256;
        bytes[i + 1] = (26 + y * 160 ~/ h + x * 31 ~/ w + phase * 2) % 256;
        bytes[i + 2] = (55 + (x ~/ 11 + y ~/ 17) % 2 * 92 + phase) % 256;
      }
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
  return (image: await result.future, bytes: bytes);
}

Rect _region(double ratio) =>
    Rect.fromLTWH(16 * ratio, 12 * ratio, 320 * ratio, 240 * ratio);

class _PagePainter extends CustomPainter {
  const _PagePainter(this.image, this.region);
  final ui.Image image;
  final Rect region;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    image,
    region,
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.low,
  );

  @override
  bool shouldRepaint(_PagePainter oldDelegate) =>
      image != oldDelegate.image || region != oldDelegate.region;
}

Future<Uint8List> _capture(
  WidgetTester tester,
  GlobalKey key,
  double ratio,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: ratio);
    try {
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  }))!;
}

/// Independent bilinear tap in source-image pixel coordinates. The crop is
/// aligned to source texels in this fixture, including at DPR 1.5.
double _tap(Uint8List source, int width, double ratio, PagePoint p, int c) {
  final region = _region(ratio), crop = _field.bounds!;
  final x =
      (region.left + p.x * ratio).clamp(
        region.left + crop.left * ratio + .5,
        region.left + (crop.left + crop.width) * ratio - .5,
      ) -
      .5;
  final y =
      (region.top + p.y * ratio).clamp(
        region.top + crop.top * ratio + .5,
        region.top + (crop.top + crop.height) * ratio - .5,
      ) -
      .5;
  final x0 = x.floor(), y0 = y.floor(), fx = x - x0, fy = y - y0;
  double at(int xx, int yy) => source[(yy * width + xx) * 4 + c].toDouble();
  return (at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx) * (1 - fy) +
      (at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx) * fy;
}

void _verify(
  Uint8List actual,
  Uint8List baseline,
  Uint8List source,
  double ratio,
  PageGatherFrame frame,
) {
  final w = (_size.width * ratio).round(), h = (_size.height * ratio).round();
  final sw = (352 * ratio).round();
  expect(actual.length, w * h * 4);
  expect(baseline.length, actual.length);
  final errors = <double>[];
  var changed = 0, exterior = 0;
  final crop = _field.bounds!;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = (x: (x + .5) / ratio, y: (y + .5) / ratio);
      final i = (y * w + x) * 4;
      if (p.x < crop.left ||
          p.x >= crop.left + crop.width ||
          p.y < crop.top ||
          p.y >= crop.top + crop.height ||
          (p.x > 148 && p.x < 172 && p.y > 108 && p.y < 132)) {
        for (var c = 0; c < 4; c++) {
          expect(
            actual[i + c],
            baseline[i + c],
            reason: 'exterior/kept pixel $x,$y',
          );
        }
        exterior++;
        continue;
      }
      // Sample a bounded grid; exact zero-effect exterior checked above.
      if (x % 5 != 0 || y % 5 != 0) continue;
      final s = _field.sample(p, frame);
      final taps = pageGatherBlurOffsets(s.blur);
      final split = math.sqrt(s.split.x * s.split.x + s.split.y * s.split.y);
      for (var c = 0; c < 3; c++) {
        double filtered = 0;
        if (split > .3 && c != 1) {
          final sign = c == 0 ? 1 : -1;
          filtered = _tap(source, sw, ratio, (
            x: s.source.x + s.split.x * sign,
            y: s.source.y + s.split.y * sign,
          ), c);
        } else {
          for (final offset in taps) {
            filtered += _tap(source, sw, ratio, (
              x: s.source.x + offset.x,
              y: s.source.y + offset.y,
            ), c);
          }
          filtered /= taps.length;
        }
        final expected = baseline[i + c] * (1 - s.shown) + filtered * s.shown;
        errors.add((actual[i + c] - expected).abs());
        if ((actual[i + c] - baseline[i + c]).abs() > 3) changed++;
      }
      expect(actual[i + 3], 255);
    }
  }
  errors.sort();
  final mae = errors.reduce((a, b) => a + b) / errors.length;
  final p95 = errors[(errors.length * .95).ceil() - 1];
  debugPrint(
    'PAGE_GATHER dpr=$ratio ring=${frame.ring} '
    'MAE=$mae p95=$p95 changed=$changed exterior=$exterior',
  );
  expect(exterior, greaterThan(0));
  expect(
    changed,
    greaterThan(20),
    reason: 'identity/fallback is not a passing optical render',
  );
  expect(mae, lessThanOrEqualTo(3));
  expect(p95, lessThanOrEqualTo(8));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'explicit gather matches CPU field and bounded taps, preserves input and pixels outside',
    (tester) async {
      await tester.runAsync(LiquidGatherSurface.precache);
      for (final ratio in [1.0, 1.5]) {
        final first = (await tester.runAsync(() => _source(ratio, 0)))!;
        final second = (await tester.runAsync(() => _source(ratio, 17)))!;
        final key = GlobalKey(), childKey = GlobalKey();
        final focus = FocusNode();
        final retained = first.image.clone();
        var taps = 0, disposedFirst = false;
        Widget tree(
          PageGatherFrame? frame, {
          bool reduced = false,
          bool replacement = false,
          bool enabled = true,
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
                  child: LiquidGatherSurface(
                    field: _field,
                    frame: frame,
                    enabled: enabled,
                    source: LiquidImageSource(
                      replacement ? second.image : first.image,
                      rect: _region(ratio),
                    ),
                    child: Focus(
                      focusNode: focus,
                      child: GestureDetector(
                        key: childKey,
                        behavior: HitTestBehavior.opaque,
                        onTap: () => taps++,
                        child: CustomPaint(
                          painter: _PagePainter(
                            replacement ? second.image : retained,
                            _region(ratio),
                          ),
                          child: const SizedBox.expand(),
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
          PageGatherFrame? frame, {
          bool reduced = false,
          bool replacement = false,
          bool enabled = true,
        }) async {
          await tester.pumpWidget(
            tree(
              frame,
              reduced: reduced,
              replacement: replacement,
              enabled: enabled,
            ),
          );
          await tester.pumpAndSettle();
        }

        try {
          await show(null);
          focus.requestFocus();
          await tester.pump();
          final element = childKey.currentContext;
          final baseline = await _capture(tester, key, ratio);
          // The adapter's clone must remain valid after caller release.
          first.image.dispose();
          disposedFirst = true;
          for (final frame in [_lean, _ripple]) {
            await show(frame);
            _verify(
              await _capture(tester, key, ratio),
              baseline,
              first.bytes,
              ratio,
              frame,
            );
          }
          expect(childKey.currentContext, same(element));
          expect(focus.hasFocus, isTrue);
          await tester.tap(find.byKey(childKey));
          expect(taps, 1);
          await show(_ripple, reduced: true);
          expect(
            listEquals(await _capture(tester, key, ratio), baseline),
            isTrue,
          );
          await show(_ripple, enabled: false);
          expect(
            listEquals(await _capture(tester, key, ratio), baseline),
            isTrue,
          );
          await show(null, replacement: true);
          final newBaseline = await _capture(tester, key, ratio);
          expect(listEquals(newBaseline, baseline), isFalse);
          await show(_ripple, replacement: true);
          _verify(
            await _capture(tester, key, ratio),
            newBaseline,
            second.bytes,
            ratio,
            _ripple,
          );
          expect(childKey.currentContext, same(element));
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          focus.dispose();
          retained.dispose();
          if (!disposedFirst) first.image.dispose();
          second.image.dispose();
        }
      }
    },
  );
}
