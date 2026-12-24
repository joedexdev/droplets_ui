import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/painting.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_shader_programs.dart';

void main() {
  test(
    'tinted intent survives press optics, interpolation and value comparison',
    () {
      const tinted = LiquidMaterial.tinted(Color(0xff155dfc));
      expect(tinted.isTinted, isTrue);
      expect(
        tinted
            .copyWith(
              optics: tinted.optics.copyWith(pressLight: LiquidPressLight.none),
            )
            .isTinted,
        isTrue,
      );
      expect(LiquidMaterial.lerp(tinted, tinted, .5), tinted);
      expect(
        tinted,
        isNot(const LiquidMaterial(tint: Color(0xff155dfc), blurSigma: 3)),
      );
    },
  );
  test(
    'own-color glass selects generated lighting without Gaussian prefilter',
    () {
      const tinted = LiquidMaterial.tinted(Color(0xff155dfc));
      expect(
        LiquidShaderPrograms.canPrefilter(tinted, explicit: true),
        isFalse,
      );
      expect(
        LiquidShaderPrograms.assetFor(tinted, explicit: true),
        endsWith('surface_edge_tinted.frag'),
      );
      expect(
        LiquidShaderPrograms.assetFor(tinted, explicit: false),
        endsWith('surface_edge_tinted_live.frag'),
      );
      expect(
        LiquidShaderPrograms.assetFor(
          tinted.copyWith(
            optics: tinted.optics.copyWith(pressLight: LiquidPressLight.none),
          ),
          explicit: true,
        ),
        endsWith('surface_edge_tinted_press.frag'),
      );
    },
  );
}
