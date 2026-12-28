import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';

const _white = Color(0xFFFFFFFF);
const _ink = Color(0xFF171717);

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + .05) / (lo + .05);
}

Future<ui.Image> _flatImage(WidgetTester tester, Color color) async {
  final result = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
        .drawRect(const Rect.fromLTWH(0, 0, 240, 120), Paint()..color = color);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(240, 120);
    } finally {
      picture.dispose();
    }
  });
  return result!;
}

/// Renders [material] over a flat explicit backdrop and returns the body-centre
/// RGBA pixel. Explicit sources use the 1-read prefiltered frost program.
Future<Color> _centerPixel(
  WidgetTester tester,
  DropletMaterial material,
  Color backdrop,
) async {
  await tester.runAsync(
    () => DropletSurface.precache(material, explicitSource: true),
  );
  final image = await _flatImage(tester, backdrop);
  final key = GlobalKey();
  const size = Size(160, 56);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.fromSize(
              size: size,
              child: DropletSurface(
                source: DropletImageSource(
                  image,
                  rect: const Rect.fromLTWH(0, 0, 240, 120),
                ),
                material: material,
                quality: DropletQuality.reference,
                renderer: .explicit,
                shape: const StadiumBorder(),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final rendered = await boundary.toImage(pixelRatio: 1);
    try {
      final data = (await rendered.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return List<int>.from(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      rendered.dispose();
    }
  });
  image.dispose();
  final i = ((size.height ~/ 2) * size.width.toInt() + size.width ~/ 2) * 4;
  final color = Color.fromARGB(
    bytes![i + 3],
    bytes[i],
    bytes[i + 1],
    bytes[i + 2],
  );
  await tester.pumpWidget(const SizedBox());
  return color;
}

Widget _host(
  Widget child, {
  bool highContrast = false,
  Brightness brightness = Brightness.light,
}) => MediaQuery(
  data: MediaQueryData(
    size: const Size(400, 300),
    devicePixelRatio: 1,
    highContrast: highContrast,
  ),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: DropletBrightness(
      brightness: brightness,
      child: Center(child: child),
    ),
  ),
);

void main() {
  test('presets carry the calibrated upstream face values', () {
    expect(DropletMaterial.clear.tint, const Color(0x1FFFFFFF));
    expect(DropletMaterial.clear.blurSigma, 0);

    const frosted = DropletMaterial.frosted;
    expect(frosted.tint, const Color(0x80FFFFFF));
    expect(frosted.blurSigma, 10);
    expect(frosted.optics.saturation, 1.8);
    expect(frosted.optics.light, 1.0);
    expect(frosted.optics.bendMode, DropletBendMode.edge);
    expect(frosted.optics.reflection, 0);
    expect(frosted.optics.pressLight, isNull);

    const hybrid = DropletMaterial.hybrid;
    expect(hybrid.tint, frosted.tint);
    expect(hybrid.blurSigma, frosted.blurSigma);
    expect(hybrid.optics.saturation, frosted.optics.saturation);
    expect(hybrid.optics.light, 1.5);
    expect(hybrid.optics.bendMode, DropletBendMode.edge);
    expect(hybrid.optics.reflection, 0);
    expect(hybrid.optics.pressLight, isNull);

    const dark = DropletMaterial.hybridDark;
    expect(dark.tint, const Color(0xA3282828));
    expect(dark.blurSigma, 10);
    expect(dark.optics.saturation, 2.6);
    expect(dark.optics.light, 1.0);
    expect(dark.optics.bendMode, DropletBendMode.edge);
    expect(dark.optics.reflection, 0);
    expect(dark.optics.pressLight, isNull);
    expect(DropletMaterial.hybridFor(Brightness.light), hybrid);
    expect(DropletMaterial.hybridFor(Brightness.dark), dark);

    const frostedDark = DropletMaterial.frostedDark;
    expect(frostedDark, isNot(dark));
    expect(frostedDark.tint, const Color(0x94464646));
    expect(frostedDark.blurSigma, 10);
    expect(frostedDark.optics.saturation, 2.3);
    expect(frostedDark.optics.light, 1.0);
    expect(frostedDark.optics.bendMode, DropletBendMode.edge);
    expect(frostedDark.optics.reflection, 0);
    expect(frostedDark.optics.pressLight, isNull);
    expect(DropletMaterial.frostedFor(Brightness.light), frosted);
    expect(DropletMaterial.frostedFor(Brightness.dark), frostedDark);

    // Preserve the control-side transparent/opaque tint thresholds.
    expect(frosted.tint.a, greaterThan(0.35));
    expect(frosted.tint.a, lessThan(0.70));
    expect(frostedDark.tint.a, greaterThan(0.35));
    expect(frostedDark.tint.a, lessThan(0.70));
    expect(frostedDark.tint.a, greaterThan(frosted.tint.a));
    expect(dark.tint.a, greaterThan(frostedDark.tint.a));
    expect(dark.tint.a, lessThan(0.70));
  });

  test('presets keep the prefiltered edge-frost programs', () {
    for (final material in [
      DropletMaterial.frosted,
      DropletMaterial.frostedDark,
      DropletMaterial.hybrid,
      DropletMaterial.hybridDark,
    ]) {
      expect(
        DropletShaderPrograms.canPrefilter(material, explicit: true),
        isTrue,
      );
      expect(
        DropletShaderPrograms.assetFor(material, explicit: true),
        endsWith('surface_edge_frost.frag'),
      );
      expect(
        DropletShaderPrograms.assetFor(
          material,
          explicit: true,
          prefiltered: true,
        ),
        endsWith('surface_edge_frost_prefiltered.frag'),
      );
      expect(
        DropletShaderPrograms.assetFor(material, explicit: false),
        endsWith('surface_edge_frost_live.frag'),
      );
    }
  });

  test('dark and light hybrid tints keep 4.5:1 text contrast', () {
    const dark = DropletMaterial.hybridDark;
    final overWhite = Color.alphaBlend(dark.tint, _white);
    expect(_contrast(_white, overWhite), greaterThanOrEqualTo(4.5));
    final overBright = Color.alphaBlend(dark.tint, const Color(0xFFFFE082));
    expect(_contrast(_white, overBright), greaterThanOrEqualTo(4.5));

    for (final material in [DropletMaterial.frosted, DropletMaterial.hybrid]) {
      final lightOverWhite = Color.alphaBlend(material.tint, _white);
      expect(_contrast(_ink, lightOverWhite), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('rendered presets match the upstream body tone anchors', (
    tester,
  ) async {
    const frosted = DropletMaterial.frosted;
    const hybrid = DropletMaterial.hybrid;
    const dark = DropletMaterial.hybridDark;
    const black = Color(0xFF000000);
    const mid = Color(0xFF808080);

    // Light faces: 128/255 black point (upstream lift), milky mid tones.
    final frostedBlack = await _centerPixel(tester, frosted, black);
    final hybridBlack = await _centerPixel(tester, hybrid, black);
    final frostedMid = await _centerPixel(tester, frosted, mid);
    final frostedWhite = await _centerPixel(tester, frosted, _white);
    expect(frostedBlack.r * 255, closeTo(128, 2));
    expect(hybridBlack.r * 255, closeTo(128, 2));
    expect(frostedMid.r * 255, closeTo(186, 3));
    expect(frostedWhite.r * 255, closeTo(243, 3));
    expect(_contrast(_ink, frostedWhite), greaterThanOrEqualTo(4.5));
    expect(_contrast(_ink, frostedMid), greaterThanOrEqualTo(4.5));

    // Dark face: lifted off black, capped at white, white text still 4.5:1.
    final darkBlack = await _centerPixel(tester, dark, black);
    final darkMid = await _centerPixel(tester, dark, mid);
    final darkWhite = await _centerPixel(tester, dark, _white);
    final darkYellow = await _centerPixel(
      tester,
      dark,
      const Color(0xFFFFE082),
    );
    expect(darkBlack.r * 255, closeTo(26, 2));
    expect(darkMid.r * 255, closeTo(67, 3));
    expect(darkWhite.r * 255, closeTo(109, 4));
    expect(_contrast(_white, darkBlack), greaterThanOrEqualTo(4.5));
    expect(_contrast(_white, darkMid), greaterThanOrEqualTo(4.5));
    expect(_contrast(_white, darkWhite), greaterThanOrEqualTo(4.5));
    expect(_contrast(_white, darkYellow), greaterThanOrEqualTo(4.5));
  });

  testWidgets(
    'rendered dark frosted preset matches its calibrated gray and saturated profile',
    (tester) async {
      const frostedDark = DropletMaterial.frostedDark;
      const hybridDark = DropletMaterial.hybridDark;
      const black = Color(0xFF000000);
      const stage = Color(0xFF121315);
      const mid = Color(0xFF808080);
      const yellow = Color(0xFFFFE082);
      const red = Color(0xFFFF0000);
      const sky = Color(0xFF38BDF7);
      const darkBlue = Color(0xFF0D1F4D);

      // Neutral ramp at body centre: distinct from hybridDark and closer to
      // upstream FROSTED.dark (30 / 44 / 110 / 138).
      final fdBlack = await _centerPixel(tester, frostedDark, black);
      final fdStage = await _centerPixel(tester, frostedDark, stage);
      final fdMid = await _centerPixel(tester, frostedDark, mid);
      final fdWhite = await _centerPixel(tester, frostedDark, _white);
      final hdMid = await _centerPixel(tester, hybridDark, mid);
      expect(fdBlack.r * 255, closeTo(41, 2));
      expect(fdStage.r * 255, closeTo(48, 2));
      expect(fdMid.r * 255, closeTo(89, 3));
      expect(fdWhite.r * 255, closeTo(137, 4));
      expect(fdMid.r * 255 - hdMid.r * 255, greaterThan(18));

      // Preserves upstream FROSTED.dark's own white-text contrast (~3.44:1
      // over white, ~3.38:1 over #FFE082).
      expect(_contrast(_white, fdWhite), greaterThanOrEqualTo(3.4));
      final fdYellow = await _centerPixel(tester, frostedDark, yellow);
      expect(_contrast(_white, fdYellow), greaterThanOrEqualTo(4.0));

      // Saturated backdrops (measured residual documented in
      // docs/measurements/dark-frosted-2026-12-28.md).
      final fdRed = await _centerPixel(tester, frostedDark, red);
      expect(fdRed.r * 255, closeTo(137, 4));
      expect(fdRed.g * 255, closeTo(41, 3));
      expect(fdRed.b * 255, closeTo(41, 3));

      final fdSky = await _centerPixel(tester, frostedDark, sky);
      expect(fdSky.r * 255, closeTo(41, 3));
      expect(fdSky.g * 255, closeTo(124, 4));
      expect(fdSky.b * 255, closeTo(140, 4));

      final fdDarkBlue = await _centerPixel(tester, frostedDark, darkBlue);
      expect(fdDarkBlue.r * 255, closeTo(41, 3));
      expect(fdDarkBlue.g * 255, closeTo(52, 3));
      expect(fdDarkBlue.b * 255, closeTo(94, 4));
    },
  );

  testWidgets('fallback and high contrast paths use the new presets safely', (
    tester,
  ) async {
    for (final dark in [
      DropletMaterial.hybridDark,
      DropletMaterial.frostedDark,
    ]) {
      await tester.pumpWidget(
        _host(
          DropletSurface(
            material: dark,
            renderer: .fallback,
            child: const Text('Fallback'),
          ),
        ),
      );
      expect(find.text('Fallback'), findsOneWidget);
      final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(filter.filter, ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10));

      await tester.pumpWidget(
        _host(
          DropletSurface(material: dark, child: const Text('Opaque')),
          highContrast: true,
          brightness: Brightness.dark,
        ),
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('Opaque'), findsOneWidget);
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(DropletSurface),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final color = (box.decoration as ShapeDecoration).color!;
      expect(color.a, 1);
      expect(color.r, dark.tint.r);
      expect(color.g, dark.tint.g);
      expect(color.b, dark.tint.b);
      expect(_contrast(_white, color), greaterThanOrEqualTo(4.5));
      expect(tester.takeException(), isNull);
    }
  });
}
