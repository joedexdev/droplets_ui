import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_slide_membrane.dart';
import 'package:material_ui/material_ui.dart';

const _enabled = bool.fromEnvironment('LIQUID_SLIDE_MEMBRANE_NATIVE');
const _out = String.fromEnvironment('LIQUID_RESULT_DIR');
const _thumb = ValueKey('slide-confirm-thumb');

Future<Uint8List> _rgba(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Future<({Uint8List pixels, int width, int height})> _capture(
  WidgetTester tester,
  GlobalKey stage,
  String name,
) async {
  final boundary =
      stage.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = (await tester.runAsync(() => boundary.toImage(pixelRatio: 2)))!;
  try {
    final raw = (await tester.runAsync(() async {
      if (_out.isNotEmpty) {
        await Directory(_out).create(recursive: true);
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('$_out/$name.png').writeAsBytes(
          png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        );
      }
      return _rgba(image);
    }))!;
    return (pixels: raw, width: image.width, height: image.height);
  } finally {
    image.dispose();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final direction in TextDirection.values) {
    testWidgets('actual slide instruction refraction ($direction)', (
      tester,
    ) async {
      final stage = GlobalKey();
      var calls = 0;
      Future<void> confirm() async {
        calls++;
      }

      const marked = Text(
        'CONFIRM PAYMENT',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      );
      const unmarked = Text(
        'CONFIRM PAYMENT',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: Colors.transparent,
        ),
      );
      Widget host({DropletMaterial? material, bool hide = false}) =>
          MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(devicePixelRatio: 2),
                    child: RepaintBoundary(
                      key: stage,
                      child: ColoredBox(
                        color: const Color(0xFFDEDFE2),
                        child: SizedBox(
                          width: 400,
                          height: 160,
                          child: Center(
                            child: Directionality(
                              textDirection: direction,
                              child: SizedBox(
                                width: 320,
                                child: DropletSlideToConfirm(
                                  onConfirm: confirm,
                                  motion: DropletMotion.none,
                                  material: material,
                                  child: hide ? unmarked : marked,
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
            ),
          );
      final lens = find.byType(DropletSurface);
      DropletSurface surface() => tester.widget<DropletSurface>(lens);
      DropletImageSource source() => surface().source!;
      Future<void> requireShader() async {
        await tester.pumpAndSettle();
        expect(
          lens,
          findsOneWidget,
          reason: 'Must have captured the real instruction.',
        );
        await tester.runAsync(
          () => DropletSurface.precache(
            surface().material!,
            explicitSource: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(surface().renderer, DropletRenderMode.explicit);
        expect(source().isValid, isTrue);
        expect(
          source().image.width * source().image.height,
          lessThanOrEqualTo(262144),
        );
        expect(
          find.descendant(
            of: lens,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is CustomPaint &&
                  w.painter.runtimeType.toString() == '_ExplicitPainter',
            ),
          ),
          findsOneWidget,
          reason: 'Tint/image fallback cannot qualify.',
        );
      }

      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(find.text('CONFIRM PAYMENT'), findsOneWidget);
      final start = tester.getCenter(find.byKey(_thumb));
      final sign = direction == TextDirection.rtl ? -1.0 : 1.0;
      final gesture = await tester.startGesture(start);
      try {
        await gesture.moveBy(Offset(sign * 25, 0));
        await gesture.moveTo(start + Offset(sign * 264 * .58, 0));
        await requireShader();
        expect(calls, 0);
        final motion = tester
            .widget<SlideMembraneVisual>(find.byType(SlideMembraneVisual))
            .motion;
        expect(motion.progress, closeTo(.58, 1e-8));
        expect(motion.press, 1);
        final original = source();
        final originalWidth = original.image.width;
        final originalHeight = original.image.height;
        final originalBytes = (await tester.runAsync(
          () => _rgba(original.image),
        ))!;
        final originalMaterial = surface().material!;
        expect(originalMaterial.optics.refraction, greaterThan(0));
        final stageRect = tester.getRect(find.byKey(stage));
        final bounds = tester.getRect(lens).shift(-stageRect.topLeft);
        final name = direction.name;
        final bent = await _capture(tester, stage, '$name-bend-text');
        final noBend = originalMaterial.copyWith(
          optics: originalMaterial.optics.copyWith(
            refraction: 0,
            dispersion: 0,
            magnify: 0,
          ),
        );
        await tester.pumpWidget(host(material: noBend));
        await requireShader();
        expect(identical(source().image, original.image), isTrue);
        expect(source().region, original.region);
        final flat = await _capture(tester, stage, '$name-zero-bend-text');
        // Keep the same actual widget geometry, only erase its glyph ink.
        await tester.pumpWidget(host(material: noBend, hide: true));
        await requireShader();
        final blank = source();
        expect(blank.region, original.region);
        expect(blank.image.width, originalWidth);
        expect(blank.image.height, originalHeight);
        final blankBytes = (await tester.runAsync(() => _rgba(blank.image)))!;
        var changedSourcePixels = 0;
        for (
          var y = blank.region.top.floor();
          y < blank.region.bottom.ceil();
          y++
        ) {
          for (
            var x = blank.region.left.floor();
            x < blank.region.right.ceil();
            x++
          ) {
            final i = (y * blank.image.width + x) * 4;
            if ((originalBytes[i] - blankBytes[i]).abs() > 3 ||
                (originalBytes[i + 1] - blankBytes[i + 1]).abs() > 3 ||
                (originalBytes[i + 2] - blankBytes[i + 2]).abs() > 3) {
              changedSourcePixels++;
            }
          }
        }
        expect(
          changedSourcePixels,
          greaterThan(20),
          reason:
              'Actual instruction glyphs must appear in the sampled region.',
        );
        final flatBlank = await _capture(
          tester,
          stage,
          '$name-zero-bend-no-text',
        );
        await tester.pumpWidget(host(material: originalMaterial, hide: true));
        await requireShader();
        expect(identical(source().image, blank.image), isTrue);
        expect(source().region, blank.region);
        final bentBlank = await _capture(tester, stage, '$name-bend-no-text');
        var changedContribution = 0, exteriorMax = 0, sum = 0, count = 0;
        expect(bent.width, flat.width);
        expect(bent.height, flat.height);
        expect(bentBlank.width, bent.width);
        expect(flatBlank.height, bent.height);
        for (var y = 0; y < bent.height; y++) {
          for (var x = 0; x < bent.width; x++) {
            final point = Offset((x + .5) / 2, (y + .5) / 2);
            final i = (y * bent.width + x) * 4;
            var maxContribution = 0;
            for (var c = 0; c < 4; c++) {
              final a = (bent.pixels[i + c] - flat.pixels[i + c]).abs();
              final b = (bentBlank.pixels[i + c] - flatBlank.pixels[i + c])
                  .abs();
              if (!bounds.inflate(2).contains(point)) {
                if (a > exteriorMax) exteriorMax = a;
                if (b > exteriorMax) exteriorMax = b;
              } else if (c < 3 && bounds.deflate(2).contains(point)) {
                final d =
                    ((bent.pixels[i + c] - bentBlank.pixels[i + c]) -
                            (flat.pixels[i + c] - flatBlank.pixels[i + c]))
                        .abs();
                if (d > maxContribution) maxContribution = d;
                sum += a;
                count++;
              }
            }
            if (maxContribution > 3) changedContribution++;
          }
        }
        debugPrint(
          'SLIDE_INSTRUCTION $name sourceGlyphPixels=$changedSourcePixels '
          'changedOpticalContribution=$changedContribution '
          'interiorMae=${sum / count} exteriorMax=$exteriorMax',
        );
        expect(
          changedContribution,
          greaterThan(10),
          reason: 'Prove refraction of the glyph contribution, not just fill.',
        );
        expect(sum / count, greaterThan(.25));
        expect(exteriorMax, 0);
        expect(calls, 0);
      } finally {
        await gesture.cancel();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    }, skip: !_enabled);
  }

  testWidgets('native held membrane source and connected silhouette', (
    tester,
  ) async {
    final stage = GlobalKey();
    var calls = 0;
    Future<void> confirm() async {
      calls++;
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: stage,
              child: ColoredBox(
                color: const Color(0xFFDEDFE2),
                child: SizedBox(
                  width: 400,
                  height: 160,
                  child: Center(
                    child: SizedBox(
                      width: 320,
                      child: DropletSlideToConfirm(
                        onConfirm: confirm,
                        child: const Text('Slide to confirm'),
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
    await tester.pumpAndSettle();
    final start = tester.getCenter(find.byKey(_thumb));
    final gesture = await tester.startGesture(start);
    try {
      await gesture.moveBy(const Offset(25, 0));
      await gesture.moveTo(start + const Offset(180, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final visualFinder = find.byType(SlideMembraneVisual);
      final v = tester.widget<SlideMembraneVisual>(visualFinder);
      final g = SlideMembraneGeometry(tester.getSize(visualFinder), v.motion);
      expect(g.head - g.tail, greaterThan(2));
      expect(g.amplitude, greaterThan(0));
      final f = find.byType(DropletSurface);
      expect(f, findsOneWidget);
      final surface = tester.widget<DropletSurface>(f);
      await tester.runAsync(
        () => DropletSurface.precache(surface.material!, explicitSource: true),
      );
      // A zero-duration pump publishes the program without advancing the springs.
      await tester.pump();
      expect(
        find.descendant(
          of: f,
          matching: find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.painter.runtimeType.toString() == '_ExplicitPainter',
          ),
        ),
        findsOneWidget,
      );
      final actual = tester.widget<DropletSurface>(f).source!;
      expect(actual.isValid, isTrue);
      final rgba = (await tester.runAsync(() => _rgba(actual.image)))!;
      // In the connected fill before the trailing bridge, sample the
      // same visible blue as the painter; sample the actual sampler,
      // not an independently rendered expected illustration.
      final p = Offset(28 + g.tail * .5, g.size.height / 2);
      expect(g.fillPath.contains(p), isTrue);
      final sx = actual.region.width / g.lens.width;
      final sy = actual.region.height / g.lens.height;
      final x = (actual.region.left + (p.dx - g.lens.left) * sx).floor();
      final y = (actual.region.top + (p.dy - g.lens.top) * sy).floor();
      expect(x, inInclusiveRange(0, actual.image.width - 1));
      expect(y, inInclusiveRange(0, actual.image.height - 1));
      final i = (y * actual.image.width + x) * 4;
      expect(rgba[i + 2], greaterThan(rgba[i]));
      expect(rgba[i + 3], 255);
      await _capture(tester, stage, 'membrane-moving');
      expect(calls, 0);
    } finally {
      await gesture.cancel();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  }, skip: !_enabled);
}
