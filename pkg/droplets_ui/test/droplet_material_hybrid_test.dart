import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + .05) / (lo + .05);
}

Widget _host(
  Widget child, {
  DropletThemeData? theme,
  Brightness brightness = Brightness.light,
}) => MediaQuery(
  data: const MediaQueryData(size: Size(400, 300), disableAnimations: true),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: DropletBrightness(
      brightness: brightness,
      child: DropletTheme(
        data: theme ?? const DropletThemeData(),
        child: Center(child: child),
      ),
    ),
  ),
);

void main() {
  test('clear and frosted presets are preserved', () {
    expect(DropletMaterial.clear.tint, const Color(0x1FFFFFFF));
    expect(DropletMaterial.clear.blurSigma, 0);
    expect(DropletMaterial.clear.isSolid, isFalse);
    expect(DropletMaterial.clear.isTinted, isFalse);
    expect(DropletMaterial.frosted.tint, const Color(0x80FFFFFF));
    expect(DropletMaterial.frosted.blurSigma, 10);
    expect(DropletMaterial.frosted.isSolid, isFalse);
    expect(DropletMaterial.frosted.isTinted, isFalse);
    expect(DropletMaterial.frosted.optics.bendMode, DropletBendMode.edge);
  });

  test('hybrid is a real frosted body with stronger directional rim light', () {
    const clear = DropletMaterial.clear;
    const frosted = DropletMaterial.frosted;
    const hybrid = DropletMaterial.hybrid;
    expect(hybrid, isNot(clear));
    expect(hybrid, isNot(frosted));
    expect(hybrid.isSolid, isFalse);
    expect(hybrid.isTinted, isFalse);
    expect(hybrid.blurSigma, greaterThan(0));
    expect(hybrid.blurSigma, frosted.blurSigma);
    expect(hybrid.tint, frosted.tint);
    expect(hybrid.optics.bendMode, DropletBendMode.edge);
    expect(hybrid.optics.reflection, 0);
    expect(hybrid.optics.pressLight, isNull);
    expect(hybrid.optics.light, greaterThan(frosted.optics.light));
    expect(hybrid.optics.light, 1.5);

    // Uses the existing edge-frost program, not a solid or clear fallback.
    expect(
      DropletShaderPrograms.assetFor(hybrid, explicit: true),
      endsWith('surface_edge_frost.frag'),
    );
    expect(DropletShaderPrograms.canPrefilter(hybrid, explicit: true), isTrue);
    expect(
      DropletShaderPrograms.canPrefilter(hybrid, explicit: false),
      isFalse,
    );
  });

  test(
    'hybrid dark resolves darker body with at least 4.5:1 white contrast',
    () {
      const light = DropletMaterial.hybrid;
      const dark = DropletMaterial.hybridDark;
      expect(DropletMaterial.hybridFor(Brightness.light), light);
      expect(DropletMaterial.hybridFor(Brightness.dark), dark);
      expect(
        DropletMaterial.frostedFor(Brightness.dark),
        DropletMaterial.frostedDark,
      );
      expect(
        DropletMaterial.frostedFor(Brightness.light),
        DropletMaterial.frosted,
      );
      expect(dark, isNot(light));
      expect(dark.isSolid, isFalse);
      expect(dark.isTinted, isFalse);
      expect(dark.blurSigma, light.blurSigma);
      expect(dark.optics.light, 1.0);
      expect(dark.optics.bendMode, DropletBendMode.edge);
      expect(dark.optics.face, DropletFaceProfile.hybridDark);
      expect(dark.optics.face!.kitLight, 0.6);
      expect(dark.optics.saturation, greaterThan(light.optics.saturation));
      expect(dark.tint.a, greaterThan(light.tint.a));
      expect(
        dark.tint.computeLuminance(),
        lessThan(light.tint.computeLuminance()),
      );

      // Mirror the shader's tint blend over the brightest possible backdrop.
      final overWhite = Color.alphaBlend(dark.tint, const Color(0xFFFFFFFF));
      expect(
        _contrast(const Color(0xFFFFFFFF), overWhite),
        greaterThanOrEqualTo(4.5),
      );
      final overBrightColor = Color.alphaBlend(
        dark.tint,
        const Color(0xFFFFE082),
      );
      expect(
        _contrast(const Color(0xFFFFFFFF), overBrightColor),
        greaterThanOrEqualTo(4.5),
      );
      // Light hybrid keeps bright frost with dark ink legible over white.
      final lightOverWhite = Color.alphaBlend(
        light.tint,
        const Color(0xFFFFFFFF),
      );
      expect(
        _contrast(const Color(0xFF171717), lightOverWhite),
        greaterThanOrEqualTo(4.5),
      );
    },
  );

  test('hybrid interpolates and copies preserve its appearance family', () {
    const light = DropletMaterial.hybrid;
    const dark = DropletMaterial.hybridDark;
    expect(DropletMaterial.lerp(light, light, .5), light);
    expect(DropletMaterial.lerp(light, dark, 0), light);
    expect(DropletMaterial.lerp(light, dark, 1), dark);
    final mid = DropletMaterial.lerp(light, dark, .5);
    expect(mid.blurSigma, light.blurSigma);
    expect(mid.optics.light, closeTo(1.25, 1e-9));
    expect(mid.optics.bendMode, DropletBendMode.edge);
    expect(mid.isTinted, isFalse);
    expect(light.copyWith(tint: light.tint), light);
  });

  testWidgets('existing DropletTheme scopes hybrid light and dark materials', (
    tester,
  ) async {
    const light = DropletThemeData(buttonMaterial: DropletMaterial.hybrid);
    const dark = DropletThemeData(buttonMaterial: DropletMaterial.hybridDark);
    DropletMaterial surfaceMaterial() {
      final surface = tester.widget<DropletSurface>(
        find.descendant(
          of: find.byType(DropletButton),
          matching: find.byType(DropletSurface),
        ),
      );
      return surface.material!;
    }

    await tester.pumpWidget(
      _host(
        DropletButton(onPressed: () {}, child: const Text('Light')),
        theme: light,
      ),
    );
    var material = surfaceMaterial();
    expect(material.tint, DropletMaterial.hybrid.tint);
    expect(material.blurSigma, DropletMaterial.hybrid.blurSigma);
    expect(material.optics.light, 1.5);
    expect(material.optics.bendMode, DropletBendMode.edge);

    await tester.pumpWidget(
      _host(
        DropletButton(onPressed: () {}, child: const Text('Dark')),
        theme: dark,
      ),
    );
    material = surfaceMaterial();
    expect(material.tint, DropletMaterial.hybridDark.tint);
    expect(material.blurSigma, DropletMaterial.hybridDark.blurSigma);
    expect(material.optics.light, 1.0);
    expect(material.optics.saturation, 2.6);
    expect(material.optics.face, DropletFaceProfile.hybridDark);
    expect(material.optics.face!.kitLight, 0.6);
    expect(material.optics.bendMode, DropletBendMode.edge);

    // The base theme.material path scopes hybrid too.
    await tester.pumpWidget(
      _host(
        DropletButton(onPressed: () {}, child: const Text('Base theme')),
        theme: const DropletThemeData(material: DropletMaterial.hybrid),
      ),
    );
    material = surfaceMaterial();
    expect(material.tint, DropletMaterial.hybrid.tint);
    expect(material.blurSigma, DropletMaterial.hybrid.blurSigma);
    expect(material.optics.light, 1.5);

    // Explicit light material still overrides the scoped dark theme.
    await tester.pumpWidget(
      _host(
        DropletButton(
          onPressed: () {},
          material: DropletMaterial.hybrid,
          child: const Text('Explicit'),
        ),
        theme: dark,
      ),
    );
    material = surfaceMaterial();
    expect(material.tint, DropletMaterial.hybrid.tint);

    late DropletMaterial resolved;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) {
            resolved = DropletMaterial.hybridFor(
              DropletTheme.brightnessOf(context),
            );
            return const SizedBox.shrink();
          },
        ),
        brightness: Brightness.dark,
      ),
    );
    expect(resolved, DropletMaterial.hybridDark);
    expect(tester.takeException(), isNull);
  });
}
