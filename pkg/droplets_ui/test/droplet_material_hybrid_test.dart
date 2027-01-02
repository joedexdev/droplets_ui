import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';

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
  test('preset solid/tint flags and hybrid-only edge optics stay distinct', () {
    const clear = DropletMaterial.clear;
    const frosted = DropletMaterial.frosted;
    const hybrid = DropletMaterial.hybrid;
    const dark = DropletMaterial.hybridDark;
    for (final material in [clear, frosted, hybrid, dark]) {
      expect(material.isSolid, isFalse);
      expect(material.isTinted, isFalse);
    }
    expect(hybrid, isNot(clear));
    expect(hybrid, isNot(frosted));
    expect(hybrid.blurSigma, greaterThan(0));
    expect(hybrid.optics.bendMode, DropletBendMode.edge);
    expect(dark.optics.bendMode, DropletBendMode.edge);
    expect(hybrid.optics.reflection, 0);
    expect(hybrid.optics.pressLight, isNull);
    expect(hybrid.optics.light, greaterThan(frosted.optics.light));
    expect(
      DropletShaderPrograms.canPrefilter(hybrid, explicit: false),
      isFalse,
    );
    expect(dark, isNot(hybrid));
    expect(
      dark.tint.computeLuminance(),
      lessThan(hybrid.tint.computeLuminance()),
    );
  });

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
