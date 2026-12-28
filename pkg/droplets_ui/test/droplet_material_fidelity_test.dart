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

    // Preserve the control-side transparent/opaque tint thresholds.
    expect(frosted.tint.a, greaterThan(0.35));
    expect(dark.tint.a, greaterThan(frosted.tint.a));
    expect(dark.tint.a, lessThan(0.70));
  });

  test('presets keep the prefiltered edge-frost programs', () {
    for (final material in [
      DropletMaterial.frosted,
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

  testWidgets('fallback and high contrast paths use the new presets safely', (
    tester,
  ) async {
    const dark = DropletMaterial.hybridDark;
    await tester.pumpWidget(
      _host(
        const DropletSurface(
          material: dark,
          renderer: .fallback,
          child: Text('Fallback'),
        ),
      ),
    );
    expect(find.text('Fallback'), findsOneWidget);
    final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(filter.filter, ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10));

    await tester.pumpWidget(
      _host(
        const DropletSurface(material: dark, child: Text('Opaque')),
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
  });
}
