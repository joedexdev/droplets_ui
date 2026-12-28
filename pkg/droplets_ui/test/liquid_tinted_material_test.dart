import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/painting.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';

void main() {
  test(
    'tinted intent survives press optics, interpolation and value comparison',
    () {
      const tinted = DropletMaterial.tinted(Color(0xff155dfc));
      expect(tinted.isTinted, isTrue);
      expect(
        tinted
            .copyWith(
              optics: tinted.optics.copyWith(
                pressLight: DropletPressLight.none,
              ),
            )
            .isTinted,
        isTrue,
      );
      expect(DropletMaterial.lerp(tinted, tinted, .5), tinted);
      expect(
        tinted,
        isNot(const DropletMaterial(tint: Color(0xff155dfc), blurSigma: 3)),
      );
    },
  );
  test(
    'own-color glass selects generated lighting without Gaussian prefilter',
    () {
      const tinted = DropletMaterial.tinted(Color(0xff155dfc));
      expect(
        DropletShaderPrograms.canPrefilter(tinted, explicit: true),
        isFalse,
      );
      expect(
        DropletShaderPrograms.assetFor(tinted, explicit: true),
        endsWith('surface_edge_tinted.frag'),
      );
      expect(
        DropletShaderPrograms.assetFor(tinted, explicit: false),
        endsWith('surface_edge_tinted_live.frag'),
      );
      expect(
        DropletShaderPrograms.assetFor(
          tinted.copyWith(
            optics: tinted.optics.copyWith(pressLight: DropletPressLight.none),
          ),
          explicit: true,
        ),
        endsWith('surface_edge_tinted_press.frag'),
      );
    },
  );
}
