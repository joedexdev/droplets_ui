import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_checkbox_cap.dart';
import 'package:material_ui/material_ui.dart';

const _enabled = bool.fromEnvironment('LIQUID_CHECKBOX_CAP_NATIVE');
const _out = String.fromEnvironment('LIQUID_RESULT_DIR');

Future<Uint8List> _rgba(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Future<({Uint8List pixels, int width, int height})> _shot(
  WidgetTester tester,
  GlobalKey key,
  String label,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = (await tester.runAsync(() => boundary.toImage(pixelRatio: 3)))!;
  try {
    final data = (await tester.runAsync(() async {
      if (_out.isNotEmpty) {
        await Directory(_out).create(recursive: true);
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('$_out/$label.png').writeAsBytes(
          png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        );
      }
      return _rgba(image);
    }))!;
    return (pixels: data, width: image.width, height: image.height);
  } finally {
    image.dispose();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final (name, shape, value) in [
    ('rounded-check', referenceCheckboxDefaultShape, true),
    ('circle-check', const CircleBorder(), true),
    ('rounded-mixed', referenceCheckboxDefaultShape, null),
  ]) {
    testWidgets('$name real optical mark source and counterfactual', (
      tester,
    ) async {
      final stage = GlobalKey();
      void change(bool? _) {}
      Widget host({DropletMaterial? material, Color mark = Colors.white}) =>
          MaterialApp(
            theme: ThemeData.light(),
            home: Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(devicePixelRatio: 3),
                    child: RepaintBoundary(
                      key: stage,
                      child: ColoredBox(
                        color: const Color(0xFFDEDFE2),
                        child: SizedBox.square(
                          dimension: 120,
                          child: Center(
                            child: DropletCheckbox(
                              value: value,
                              tristate: true,
                              onChanged: change,
                              shape: shape,
                              activeColor: const Color(0xFF3291FF),
                              checkColor: mark,
                              motion: DropletMotion.none,
                              material: material,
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
      ReferenceCheckboxCap cap() => tester.widget<ReferenceCheckboxCap>(
        find.byType(ReferenceCheckboxCap),
      );
      final lens = find.byType(DropletSurface);
      DropletImageSource source() =>
          tester.widget<DropletSurface>(lens).source!;

      Future<void> requireShader() async {
        await tester.runAsync(
          () => DropletSurface.precache(cap().material, explicitSource: true),
        );
        await tester.pumpAndSettle();
        expect(lens, findsOneWidget);
        expect(
          tester.widget<DropletSurface>(lens).renderer,
          DropletRenderMode.explicit,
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
          reason: 'Fallback tint/image does not satisfy this optical gate.',
        );
        expect(source().isValid, isTrue);
        expect(
          source().image.width * source().image.height,
          lessThanOrEqualTo(384 * 384),
        );
      }

      Future<void> sourceMark(Color expected) async {
        final src = source();
        final image = src.image;
        final raw = (await tester.runAsync(() => _rgba(image)))!;
        // Junction of the full check or center of the full mixed dash.
        final p = value == null
            ? Offset.zero
            : Offset(-.08 * cap().frame.box, .2 * cap().frame.box);
        final scale = image.width / (cap().frame.box * 4);
        final x = (image.width / 2 + p.dx * scale).floor();
        final y = (image.height / 2 + p.dy * scale).floor();
        final i = (y * image.width + x) * 4;
        final argb = expected.toARGB32();
        expect(raw.sublist(i, i + 4), [
          (argb >> 16) & 255,
          (argb >> 8) & 255,
          argb & 255,
          255,
        ], reason: 'Mark is drawn into the actual sampler image.');
      }

      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await requireShader();
      expect(cap().press, 0);
      expect(cap().material.optics.refraction, greaterThan(0));
      await sourceMark(Colors.white);
      await _shot(tester, stage, '$name-rest');
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(DropletCheckbox)),
      );
      try {
        await tester.pumpAndSettle();
        await requireShader();
        expect(cap().press, 1);
        expect(cap().capSize, closeTo(22 * 1.2 * 1.18, 1e-9));
        await sourceMark(Colors.white);
        final pressed = cap();
        final originalSource = source();
        final stageRect = tester.getRect(find.byKey(stage));
        final bounds = tester.getRect(lens).shift(-stageRect.topLeft);
        final optical = await _shot(tester, stage, '$name-bend-mark');
        final noBend = pressed.material.copyWith(
          optics: pressed.material.optics.copyWith(
            refraction: 0,
            dispersion: 0,
          ),
        );
        await tester.pumpWidget(host(material: noBend));
        await requireShader();
        expect(cap().capSize, pressed.capSize);
        expect(identical(source().image, originalSource.image), isTrue);
        expect(source().region, originalSource.region);
        final flat = await _shot(tester, stage, '$name-zero-bend-mark');
        // Difference of differences: remove the mark from BOTH renderings.
        // The resulting difference isolates changed mark contribution from
        // changed background/well bending. No overlay or fake tint can pass
        // just by bending the surrounding box.
        await tester.pumpWidget(
          host(material: noBend, mark: Colors.transparent),
        );
        await requireShader();
        await sourceMark(pressed.frame.accent);
        final flatNoMark = await _shot(
          tester,
          stage,
          '$name-zero-bend-no-mark',
        );
        final unmarkedSource = source();
        await tester.pumpWidget(
          host(material: pressed.material, mark: Colors.transparent),
        );
        await requireShader();
        expect(identical(source().image, unmarkedSource.image), isTrue);
        expect(source().region, unmarkedSource.region);
        final opticalNoMark = await _shot(tester, stage, '$name-bend-no-mark');

        expect(optical.width, flat.width);
        expect(optical.height, flat.height);
        expect(opticalNoMark.width, optical.width);
        expect(flatNoMark.height, optical.height);
        var changedMarkPixels = 0, changedInterior = 0, exteriorMax = 0;
        var sum = 0, count = 0;
        for (var y = 0; y < optical.height; y++) {
          for (var x = 0; x < optical.width; x++) {
            final p = Offset((x + .5) / 3, (y + .5) / 3);
            final i = (y * optical.width + x) * 4;
            var markDifference = 0;
            for (var c = 0; c < 3; c++) {
              final delta = (optical.pixels[i + c] - flat.pixels[i + c]).abs();
              final isolated =
                  ((optical.pixels[i + c] - opticalNoMark.pixels[i + c]) -
                          (flat.pixels[i + c] - flatNoMark.pixels[i + c]))
                      .abs();
              if (!bounds.inflate(2).contains(p)) {
                if (delta > exteriorMax) exteriorMax = delta;
                final unmarked =
                    (opticalNoMark.pixels[i + c] - flatNoMark.pixels[i + c])
                        .abs();
                if (unmarked > exteriorMax) exteriorMax = unmarked;
              } else if (bounds.deflate(1).contains(p)) {
                count++;
                sum += delta;
                if (delta > 4) changedInterior++;
                if (isolated > markDifference) markDifference = isolated;
              }
            }
            if (markDifference > 3) changedMarkPixels++;
          }
        }
        debugPrint(
          'CHECKBOX_CAP $name interiorMAE=${sum / count} '
          'changedChannels=$changedInterior markContributionPixels=$changedMarkPixels '
          'exteriorMax=$exteriorMax',
        );
        expect(changedInterior, greaterThan(30));
        expect(sum / count, greaterThan(.25));
        expect(
          changedMarkPixels,
          greaterThan(5),
          reason:
              'Require observed refraction of the mark contribution itself.',
        );
        expect(exteriorMax, 0);
      } finally {
        await gesture.cancel();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    }, skip: !_enabled);
  }
}
