import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_slide_membrane.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart'
    show DropletSceneFrame;
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';
import 'package:material_ui/material_ui.dart';

const _stageSize = Size(360, 280);
const _matte = Color(0xFFECECEE);
const _orange = Color(0xFFFF6900);
const _track = Rect.fromLTWH(36.25, 140.5, 288, 96);
const _thumb = ValueKey('slide-confirm-thumb');

Future<Uint8List> _rgba(ui.Image image) async {
  final raw = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
  );
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        expect(image.width, _stageSize.width);
        expect(image.height, _stageSize.height);
        return await _rgba(image);
      } finally {
        image.dispose();
      }
    }))!;

Finder _shader(Finder lens) => find.descendant(
  of: lens,
  matching: find.byWidgetPredicate(
    (w) =>
        w is CustomPaint &&
        w.painter.runtimeType.toString() == '_ExplicitPainter',
  ),
);

Future<void> _until(
  WidgetTester tester,
  bool Function() ready,
  String reason,
) async {
  final timer = Stopwatch()..start();
  for (var i = 0; i < 600; i++) {
    expect(tester.takeException(), isNull);
    if (ready()) return;
    if (timer.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail(reason);
}

(int, int, int) _sourcePixel(
  DropletImageSource source,
  Uint8List raw,
  Rect lens,
  Offset point,
) {
  final sx = source.region.width / lens.width;
  final sy = source.region.height / lens.height;
  final x = (source.region.left + (point.dx - lens.left) * sx).floor();
  final y = (source.region.top + (point.dy - lens.top) * sy).floor();
  expect(x, inInclusiveRange(0, source.image.width - 1));
  expect(y, inInclusiveRange(0, source.image.height - 1));
  final i = (y * source.image.width + x) * 4;
  return (raw[i], raw[i + 1], raw[i + 2]);
}

({int changed, int maximum, double mean}) _compare(
  Uint8List a,
  Uint8List b,
  bool Function(Offset) mask,
) {
  var changed = 0, maximum = 0, sum = 0, count = 0;
  final width = _stageSize.width.toInt();
  for (var y = 0; y < _stageSize.height; y++) {
    for (var x = 0; x < width; x++) {
      if (!mask(Offset(x + .5, y + .5))) continue;
      final i = (y * width + x) * 4;
      var delta = 0;
      for (var c = 0; c < 3; c++) {
        delta = math.max(delta, (a[i + c] - b[i + c]).abs());
      }
      if (delta > 4) changed++;
      maximum = math.max(maximum, delta);
      sum += delta;
      count++;
    }
  }
  expect(count, greaterThan(0));
  return (changed: changed, maximum: maximum, mean: sum / count);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'XL bare thumb reflects the real orange neighbor over one retained capture',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(640, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final stage = GlobalKey();
      final controller = DropletSceneController();
      var confirms = 0, snoozes = 0;
      final lens = find.byType(DropletSurface);
      final visual = find.byType(SlideMembraneVisual);
      final background = ColoredBox(
        color: _matte,
        child: Stack(
          children: [
            Positioned(
              left: _track.left,
              top: _track.top - 108,
              width: _track.width,
              height: 96,
              child: TextButton(
                onPressed: () => snoozes++,
                style: TextButton.styleFrom(
                  backgroundColor: _orange,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                  padding: EdgeInsets.zero,
                ),
                child: const Text('Snooze'),
              ),
            ),
          ],
        ),
      );
      Widget app(Widget child) => MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: stage,
              child: SizedBox.fromSize(size: _stageSize, child: child),
            ),
          ),
        ),
      );
      Widget host() => app(
        DropletScene(
          controller: controller,
          pixelRatio: 1,
          maxPixels: 200000,
          background: background,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: _track,
                child: DropletSlideToConfirm(
                  height: 96,
                  fill: false,
                  mirror: true,
                  surfaceColor: _matte,
                  fillColor: const Color(0xFF171717),
                  onConfirm: () async {
                    confirms++;
                  },
                  icon: const Icon(Icons.stop_rounded, size: 36),
                  child: const Text('Slide to stop'),
                ),
              ),
            ],
          ),
        ),
      );
      DropletSceneFrame? frame() =>
          DropletSceneFrame.maybeOf(tester.element(visual))?.value;
      DropletSurface surface() => tester.widget<DropletSurface>(lens);
      ui.Image? retained;
      TestGesture? gesture;
      try {
        await tester.pumpWidget(host());
        await _until(
          tester,
          () => frame() != null,
          'Actual neighbor scene capture',
        );
        await tester.pumpAndSettle();
        final initial = frame()!;
        expect(controller.captureCount, 1);
        expect(tester.getSize(find.byType(DropletSlideToConfirm)), _track.size);
        expect(tester.getSize(find.byKey(_thumb)), const Size.square(88));
        // The cached resting track is sampled even at zero press. The
        // neighbor reflection must stay off until the actual drag.
        expect(lens, findsOneWidget);
        expect(surface().material!.optics.reflection, 0);
        expect(surface().material!.tint, const Color(0xFFFFFFFF));
        await tester.tap(find.text('Snooze'));
        await tester.pumpAndSettle();
        expect(
          snoozes,
          1,
          reason: 'The actual captured neighbor remains interactive.',
        );

        final start = tester.getCenter(find.byKey(_thumb));
        gesture = await tester.startGesture(start);
        await gesture.moveBy(const Offset(25, 0));
        await gesture.moveTo(start + const Offset(58, 0));
        await _until(
          tester,
          () =>
              lens.evaluate().length == 1 &&
              surface().material!.optics.reflection > .9 &&
              _shader(lens).evaluate().length == 1,
          'First held position must paint the captured neighbor',
        );
        await tester.pumpAndSettle();
        expect(frame(), same(initial));
        expect(controller.captureCount, 1);
        await gesture.moveTo(start + const Offset(96, 0));
        await _until(
          tester,
          () =>
              lens.evaluate().length == 1 &&
              surface().material!.optics.reflection > .9 &&
              _shader(lens).evaluate().length == 1,
          'Actual explicit edge reflection shader, not a tinted fallback',
        );
        await tester.pumpAndSettle();
        final motion = tester.widget<SlideMembraneVisual>(visual).motion;
        expect(motion.progress, closeTo(.5, .01));
        expect(motion.press, closeTo(1, .01));
        expect(confirms, 0);
        final g = SlideMembraneGeometry(tester.getSize(visual), motion);
        final actual = surface();
        final source = actual.source!;
        final material = actual.material!;
        expect(actual.renderer, DropletRenderMode.explicit);
        expect(_shader(lens), findsOneWidget);
        expect(
          DropletShaderPrograms.assetFor(material, explicit: true),
          'packages/droplets_ui/shaders/surface_edge_clear_reflection.frag',
        );
        expect(material.optics.reflectionReach, closeTo(48.4, 1e-6));
        expect(source.isValid, isTrue);
        expect(
          source.image.width * source.image.height,
          lessThanOrEqualTo(262144),
        );
        expect(frame(), same(initial));
        expect(controller.captureCount, 1);
        final raw = (await tester.runAsync(() => _rgba(source.image)))!;
        // A physical point 24px above the track is inside the actual Snooze.
        // The local padded sampler must contain its orange captured pixels.
        final orange = _sourcePixel(
          source,
          raw,
          g.lens,
          Offset(g.lens.center.dx, -24),
        );
        expect(orange.$1, greaterThan(230));
        expect(orange.$2, inInclusiveRange(80, 130));
        expect(orange.$3, lessThan(30));
        final bed = _sourcePixel(source, raw, g.lens, const Offset(48, 48));
        expect(
          (bed.$1 - bed.$3).abs(),
          lessThanOrEqualTo(4),
          reason: 'No success-colored or blue trailing fill on a bare track',
        );
        expect(bed.$1, greaterThan(200));
        var glyphPixels = 0;
        for (var y = 38; y < 58; y++) {
          for (var x = 110; x < 280; x++) {
            final p = _sourcePixel(
              source,
              raw,
              g.lens,
              Offset(x.toDouble(), y.toDouble()),
            );
            if (p.$1 < 190 && p.$2 < 190 && p.$3 < 190) glyphPixels++;
          }
        }
        expect(
          glyphPixels,
          greaterThan(20),
          reason: 'Bare travel still samples the actual instruction glyphs',
        );

        final bounds = tester
            .getRect(lens)
            .shift(-tester.getTopLeft(find.byKey(stage)));
        final painted = await _capture(tester, stage);
        retained = source.image.clone();
        final witness = DropletImageSource(retained, rect: source.region);
        final shape = actual.shape;
        final quality = actual.quality;
        await gesture.cancel();
        gesture = null;
        await tester.pumpAndSettle();
        expect(lens, findsOneWidget);
        expect(surface().material!.optics.reflection, 0);
        expect(confirms, 0);
        expect(controller.captureCount, 1);

        // Independent counterfactual draws the actual retained source in the
        // exact lens bounds. The actual slide must match this reflected oracle
        // in the upper rim (away from its ordinary foreground glyph), and the
        // otherwise identical no-reflection oracle must differ there.
        Widget oracle(DropletMaterial m) => app(
          ColoredBox(
            color: _matte,
            child: Stack(
              children: [
                Positioned.fromRect(
                  rect: bounds,
                  child: DropletSurface(
                    source: witness,
                    material: m,
                    shape: shape,
                    quality: quality,
                    renderer: DropletRenderMode.explicit,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        );
        await tester.pumpWidget(oracle(material));
        await _until(
          tester,
          () => _shader(lens).evaluate().length == 1,
          'Reflected explicit counterfactual',
        );
        await tester.pumpAndSettle();
        final reflected = await _capture(tester, stage);
        await tester.pumpWidget(
          oracle(
            material.copyWith(optics: material.optics.copyWith(reflection: 0)),
          ),
        );
        await _until(
          tester,
          () => _shader(lens).evaluate().length == 1,
          'Unreflected explicit counterfactual',
        );
        await tester.pumpAndSettle();
        final plain = await _capture(tester, stage);

        final radius = bounds.shortestSide / 2;
        bool upperRim(Offset p) {
          final d = p - bounds.center;
          return d.dy < -radius * .55 &&
              d.distance < radius - 3 &&
              d.distance > radius * .60;
        }

        final match = _compare(painted, reflected, upperRim);
        final reflection = _compare(reflected, plain, upperRim);
        var warmPixels = 0;
        final width = _stageSize.width.toInt();
        for (var y = 0; y < _stageSize.height; y++) {
          for (var x = 0; x < width; x++) {
            if (!upperRim(Offset(x + .5, y + .5))) continue;
            final i = (y * width + x) * 4;
            final warm =
                (reflected[i] - reflected[i + 2]) - (plain[i] - plain[i + 2]);
            if (warm > 8) warmPixels++;
          }
        }
        debugPrint(
          'SLIDE_XL_MIRROR orange=$orange bed=$bed '
          'glyphPixels=$glyphPixels actualVsOracle=$match '
          'reflectionOnly=$reflection warmPixels=$warmPixels',
        );
        expect(
          match.mean,
          lessThanOrEqualTo(3),
          reason: 'Real slide paints the same reflected source, not a decorative orange rim',
        );
        expect(reflection.changed, greaterThan(20));
        expect(reflection.maximum, greaterThan(8));
        expect(
          warmPixels,
          greaterThan(10),
          reason: 'The upper rim picks up the orange neighbor, not only generic light',
        );
        expect(
          _compare(
            reflected,
            plain,
            (p) => !bounds.inflate(2).contains(p),
          ).maximum,
          lessThanOrEqualTo(1),
        );
        expect(tester.takeException(), isNull);
      } finally {
        await gesture?.cancel();
        await tester.pumpWidget(const SizedBox.shrink());
        retained?.dispose();
        controller.dispose();
      }
    },
  );
}
