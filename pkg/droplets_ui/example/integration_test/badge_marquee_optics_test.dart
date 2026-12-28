import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

const _width = 64.0, _height = 22.0, _ratio = 2.0;
const _background = Color(0xFF121212);
const _anchor = ValueKey('badge-marquee-anchor');

class _Pixels {
  const _Pixels(this.width, this.height, this.bytes);
  final int width, height;
  final Uint8List bytes;
  static Future<_Pixels> read(ui.Image image) async {
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return _Pixels(
      image.width,
      image.height,
      Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      ),
    );
  }

  bool red(int x, int y) {
    final i = (y * width + x) * 4;
    return bytes[i] > bytes[i + 1] + 60 &&
        bytes[i] > bytes[i + 2] + 60 &&
        bytes[i] > 100;
  }

  int get redCount {
    var count = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (red(x, y)) count++;
      }
    }
    return count;
  }
}

Finder get _lens => find.byType(DropletSurface);

bool _hasShader() =>
    _lens.evaluate().length == 1 &&
    find
            .descendant(
              of: _lens,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is CustomPaint &&
                    w.painter.runtimeType.toString() == '_ExplicitPainter',
              ),
            )
            .evaluate()
            .length ==
        1;

DropletSurface _surface(WidgetTester tester) =>
    tester.widget<DropletSurface>(_lens);
DropletImageSource _source(WidgetTester tester) {
  final surface = _surface(tester);
  expect(surface.renderer, DropletRenderMode.explicit);
  final source = surface.source!;
  expect(source.isValid, isTrue);
  expect(source.image.width * source.image.height, lessThanOrEqualTo(262144));
  expect(
    math.max(source.image.width, source.image.height),
    lessThanOrEqualTo(2048),
  );
  expect(source.region.width / _width, closeTo(_ratio, .02));
  expect(source.region.height / _height, closeTo(_ratio, .02));
  return source;
}

Future<void> _untilShader(WidgetTester tester) async {
  final timer = Stopwatch()..start();
  for (var i = 0; i < 600; i++) {
    expect(tester.takeException(), isNull);
    if (_hasShader()) return;
    if (timer.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(const Duration(milliseconds: 17));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail('Actual explicit shader required; a flat/blurred fallback cannot pass');
}

Future<_Pixels> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: _ratio);
      try {
        return await _Pixels.read(image);
      } finally {
        image.dispose();
      }
    }))!;
int? _handles(ui.Image image) => image.debugGetOpenHandleStackTraces()?.length;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'badge bends actual glyph pixels, reuses bounded atlas and releases leases',
    (tester) async {
      final stage = GlobalKey();
      var paused = false, reduced = false, visible = true;
      late StateSetter update;
      Widget host({Widget? control}) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    devicePixelRatio: _ratio,
                    textScaler: TextScaler.noScaling,
                    disableAnimations: reduced,
                  ),
                  child: TickerMode(
                    enabled: !paused,
                    child: RepaintBoundary(
                      key: stage,
                      child: ColoredBox(
                        color: _background,
                        child: SizedBox(
                          width: 280,
                          height: 128,
                          child:
                              control ??
                              Center(
                                child: DropletBadge.marquee(
                                  text: 'MMMM',
                                  backgroundColor: _background,
                                  backdropColor: _background,
                                  textColor: Colors.red,
                                  dotColor: Colors.green,
                                  tint: 1,
                                  alignment: Alignment.center,
                                  offset: const Offset(0, -8),
                                  isLabelVisible: visible,
                                  child: const ColoredBox(
                                    color: _background,
                                    child: SizedBox(
                                      key: _anchor,
                                      width: 140,
                                      height: 72,
                                    ),
                                  ),
                                ),
                              ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      ui.Image? movingWitness, stillWitness;
      TestGesture? mouse;
      try {
        await tester.pumpWidget(host());
        await _untilShader(tester);
        expect(tester.getSize(_lens), const Size(_width, _height));
        final atlas = _source(tester).image;
        final retained = atlas.clone();
        movingWitness = retained;
        final movingHandles = _handles(retained);
        if (movingHandles != null) {
          expect(movingHandles, greaterThanOrEqualTo(3));
        }
        final initial = _source(tester).region;
        final period = atlas.width - (_width + 12) * initial.width / _width;
        expect(period, greaterThan(0));

        // Full sample intervals must reuse the same live atlas and handle count.
        Future<double> advance(int frames) async {
          final start = _source(tester).region.left;
          for (var i = 0; i < frames; i++) {
            await tester.pump(const Duration(milliseconds: 17));
            final source = _source(tester);
            expect(
              identical(source.image, atlas),
              isTrue,
              reason: 'uniform underlay uses one persistent glyph atlas',
            );
            if (movingHandles != null) {
              expect(_handles(retained), movingHandles);
            }
          }
          return (_source(tester).region.left - start) % period;
        }

        final restTravel = await advance(16);
        expect(restTravel, greaterThan(period * .05));
        mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
        // Parent hover, away from the badge itself.
        final anchorPoint =
            tester.getTopLeft(find.byKey(_anchor)) + const Offset(8, 8);
        await mouse.addPointer(location: anchorPoint - const Offset(90, 0));
        await mouse.moveTo(anchorPoint);
        await advance(40);
        final hoverTravel = await advance(16);
        expect(hoverTravel, greaterThan(restTravel * 1.5));
        await mouse.removePointer();
        mouse = null;

        // Freeze phase without replacing the moving atlas.
        update(() => paused = true);
        await tester.pump();
        final frozen = _source(tester);
        await tester.pump(const Duration(milliseconds: 250));
        expect(_source(tester).region, frozen.region);
        expect(identical(_source(tester).image, atlas), isTrue);
        final material = _surface(tester).material!;
        expect(material.optics.refraction, greaterThan(0));
        expect(material.optics.magnify, greaterThan(0));
        final lensRect = tester
            .getRect(_lens)
            .shift(-tester.getTopLeft(find.byKey(stage)));
        final sourcePixels = (await tester.runAsync(
          () => _Pixels.read(retained),
        ))!;
        expect(
          sourcePixels.redCount,
          greaterThan(80),
          reason: 'actual glyphs in source',
        );
        final bent = await _capture(tester, stage);

        // Reduced motion swaps to the centered label image and releases old leases.
        update(() {
          reduced = true;
          paused = false;
        });
        await tester.pump();
        await _untilShader(tester);
        final still = _source(tester);
        expect(identical(still.image, atlas), isFalse);
        expect(still.image.width, lessThan(retained.width));
        expect(still.region.left, closeTo(6 * _ratio, .02));
        expect(still.region.top, closeTo(8 * _ratio, .02));
        final centered = still.image.clone();
        stillWitness = centered;
        final stillHandles = _handles(centered);
        await tester.pump(const Duration(milliseconds: 500));
        expect(identical(_source(tester).image, still.image), isTrue);
        expect(_source(tester).region, still.region);
        if (movingHandles != null) expect(_handles(retained), 1);
        if (stillHandles != null) expect(_handles(centered), stillHandles);

        update(() => visible = false);
        await tester.pump();
        expect(_lens, findsNothing);
        if (stillHandles != null) expect(_handles(centered), 1);

        // Same actual atlas, same phase, same geometry, lighting and blur.
        // Only optical displacement/magnification/dispersion are disabled.
        final noBend = material.copyWith(
          optics: material.optics.copyWith(
            refraction: 0,
            magnify: 0,
            dispersion: 0,
          ),
        );
        await tester.pumpWidget(
          host(
            control: Stack(
              children: [
                Positioned.fromRect(
                  rect: lensRect,
                  child: DropletSurface(
                    renderer: DropletRenderMode.explicit,
                    material: noBend,
                    source: DropletImageSource(retained, rect: frozen.region),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        );
        await _untilShader(tester);
        final flat = await _capture(tester, stage);
        expect(flat.width, bent.width);
        expect(flat.height, bent.height);
        final inner = RRect.fromRectAndRadius(
          lensRect.deflate(1.5),
          const Radius.circular(_height / 2 - 1.5),
        );
        var changed = 0, bentInk = 0, flatInk = 0;
        for (var y = 0; y < bent.height; y++) {
          for (var x = 0; x < bent.width; x++) {
            final point = Offset((x + .5) / _ratio, (y + .5) / _ratio);
            if (!inner.contains(point)) continue;
            final a = bent.red(x, y), b = flat.red(x, y);
            if (a) bentInk++;
            if (b) flatInk++;
            if (a != b) changed++;
          }
        }
        debugPrint(
          'BADGE_MARQUEE_OPTICS source=${sourcePixels.redCount} '
          'bent=$bentInk zeroBend=$flatInk changed=$changed rest=$restTravel hover=$hoverTravel',
        );
        expect(bentInk, greaterThan(50));
        expect(flatInk, greaterThan(50));
        expect(
          changed,
          greaterThan(15),
          reason: 'colored glyph footprint must move',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        if (movingHandles != null) expect(_handles(retained), 1);
      } finally {
        await mouse?.removePointer();
        await tester.pumpWidget(const SizedBox.shrink());
        movingWitness?.dispose();
        stillWitness?.dispose();
      }
    },
  );
}
