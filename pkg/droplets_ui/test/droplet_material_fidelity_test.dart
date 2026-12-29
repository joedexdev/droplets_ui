import 'dart:math' as math;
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

// Independent upstream `glass-surface.tsx` / `engine.ts:1639-1645` reference
// equation (commit 64e81488), intentionally not calling DropletFaceProfile.
(double, double, double) _upstreamToneMap(
  double r,
  double g,
  double b, {
  required double lift,
  required double gain,
  required double curve,
  required double saturation,
}) {
  final luma = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  final most = math.max(r, math.max(g, b));
  final least = math.min(r, math.min(g, b));
  final chroma = most - least;
  final t = ((chroma - 0.12) / 0.6).clamp(0.0, 1.0);
  final smooth = t * t * (3.0 - 2.0 * t);
  final sat = saturation * (1.0 - 0.38 * smooth);
  final base = lift + luma * (gain - curve * luma);
  return (
    (base + (r - luma) * sat).clamp(0.0, 1.0),
    (base + (g - luma) * sat).clamp(0.0, 1.0),
    (base + (b - luma) * sat).clamp(0.0, 1.0),
  );
}

// Independent upstream `engine.ts:2178-2180` kit top-dim at body centre.
(double, double, double) _upstreamKitTopDimCenter(double kl) {
  final t = ((0.0 - (-0.05)) / (0.75 - (-0.05))).clamp(0.0, 1.0);
  final s = t * t * (3.0 - 2.0 * t);
  final top = ((1.0 - s) * 0.3 * 0.6 + 0.02) * kl;
  final rg = math.pow(1.0 - top, 1.0 / 2.2).toDouble();
  final b = math.pow(1.0 - 0.72 * top, 1.0 / 2.2).toDouble();
  return (rg, rg, b);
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
/// RGBA pixel.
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
  test('presets carry the exact upstream 64e81488 face values', () {
    expect(DropletMaterial.clear.tint, const Color(0x1FFFFFFF));
    expect(DropletMaterial.clear.blurSigma, 0);
    expect(DropletMaterial.clear.optics.face, isNull);

    const frosted = DropletMaterial.frosted;
    expect(frosted.tint, const Color(0x80FFFFFF));
    expect(frosted.blurSigma, 10);
    // Legacy optics stay calibrated for cohesion/non-face renderers (F1).
    expect(frosted.optics.saturation, 1.8);
    expect(frosted.optics.light, 1.0);
    expect(frosted.optics.bendMode, DropletBendMode.edge);
    expect(frosted.optics.reflection, 0);
    expect(frosted.optics.pressLight, isNull);
    expect(frosted.optics.face, DropletFaceProfile.frostedLight);
    expect(frosted.optics.face!.saturation, 1.2);

    const hybrid = DropletMaterial.hybrid;
    expect(hybrid.tint, frosted.tint);
    expect(hybrid.blurSigma, frosted.blurSigma);
    expect(hybrid.optics.saturation, 1.8);
    expect(hybrid.optics.light, 1.5);
    expect(hybrid.optics.face, DropletFaceProfile.hybridLight);
    expect(hybrid.optics.face!.saturation, 1.2);
    expect(hybrid.optics.face!.shine, closeTo(0.198 * 1.5, 1e-9));
    expect(hybrid.optics.face!.follow, 1.0);

    const dark = DropletMaterial.hybridDark;
    expect(dark.tint, const Color(0xA3282828));
    expect(dark.blurSigma, 10);
    expect(dark.optics.saturation, 2.6);
    expect(dark.optics.light, 1.0);
    expect(dark.optics.face, DropletFaceProfile.hybridDark);
    expect(dark.optics.face!.saturation, 1.3);
    expect(dark.optics.face!.kitLight, 0.6);
    expect(dark.optics.face!.hairline, 0.0);
    expect(DropletMaterial.hybridFor(Brightness.light), hybrid);
    expect(DropletMaterial.hybridFor(Brightness.dark), dark);

    const frostedDark = DropletMaterial.frostedDark;
    expect(frostedDark, isNot(dark));
    expect(frostedDark.tint, const Color(0x94464646));
    expect(frostedDark.blurSigma, 10);
    expect(frostedDark.optics.saturation, 2.3);
    expect(frostedDark.optics.light, 1.0);
    expect(frostedDark.optics.face, DropletFaceProfile.frostedDark);
    expect(frostedDark.optics.face!.saturation, 1.3);
    expect(frostedDark.optics.face!.hairline, 0.46);
    expect(frostedDark.optics.face!.hairlineCap, 0.0);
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

  test('dark and light hybrid fallback tints keep 4.5:1 text contrast', () {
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

  testWidgets('rendered presets match upstream 64e81488 body tone equations', (
    tester,
  ) async {
    const black = Color(0xFF000000);
    const stage = Color(0xFF121315);
    const mid = Color(0xFF808080);
    const hi = Color(0xFFC0C0C0);
    const yellow = Color(0xFFFFE082);
    const red = Color(0xFFFF0000);
    const sky = Color(0xFF38BDF7);
    const darkBlue = Color(0xFF0D1F4D);

    // FROSTED.light / HYBRID.light: exact lift/gain/curve with no global top dim.
    for (final material in [DropletMaterial.frosted, DropletMaterial.hybrid]) {
      for (final backdrop in [black, mid, hi, _white, red, sky]) {
        final px = await _centerPixel(tester, material, backdrop);
        final (er, eg, eb) = _upstreamToneMap(
          backdrop.r,
          backdrop.g,
          backdrop.b,
          lift: 128 / 255,
          gain: 0.55,
          curve: 0.06,
          saturation: 1.2,
        );
        expect(px.r * 255, closeTo(er * 255, 2.0));
        expect(px.g * 255, closeTo(eg * 255, 2.0));
        expect(px.b * 255, closeTo(eb * 255, 2.0));
      }
      final overWhite = await _centerPixel(tester, material, _white);
      expect(_contrast(_ink, overWhite), greaterThanOrEqualTo(4.5));
    }

    // FROSTED.dark: exact upstream FROSTED.dark curve (no more 20-38 level gap!).
    for (final backdrop in [
      black,
      stage,
      mid,
      hi,
      _white,
      yellow,
      red,
      sky,
      darkBlue,
    ]) {
      final px = await _centerPixel(
        tester,
        DropletMaterial.frostedDark,
        backdrop,
      );
      final (er, eg, eb) = _upstreamToneMap(
        backdrop.r,
        backdrop.g,
        backdrop.b,
        lift: 30 / 255,
        gain: 0.83,
        curve: 0.405,
        saturation: 1.3,
      );
      expect(px.r * 255, closeTo(er * 255, 2.0));
      expect(px.g * 255, closeTo(eg * 255, 2.0));
      expect(px.b * 255, closeTo(eb * 255, 2.0));
    }
    final fdWhite = await _centerPixel(
      tester,
      DropletMaterial.frostedDark,
      _white,
    );
    expect(_contrast(_white, fdWhite), greaterThanOrEqualTo(3.4));

    // HYBRID.dark: exact upstream HYBRID.dark tone curve * kit topDim(0.6).
    final (dr, dg, db) = _upstreamKitTopDimCenter(0.6);
    for (final backdrop in [black, mid, _white, yellow, red, sky]) {
      final px = await _centerPixel(
        tester,
        DropletMaterial.hybridDark,
        backdrop,
      );
      final (er, eg, eb) = _upstreamToneMap(
        backdrop.r,
        backdrop.g,
        backdrop.b,
        lift: 30 / 255,
        gain: 0.62,
        curve: 0.34,
        saturation: 1.3,
      );
      expect(px.r * 255, closeTo(er * dr * 255, 2.0));
      expect(px.g * 255, closeTo(eg * dg * 255, 2.0));
      expect(px.b * 255, closeTo(eb * db * 255, 2.0));
      expect(_contrast(_white, px), greaterThanOrEqualTo(4.5));
    }
  });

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
