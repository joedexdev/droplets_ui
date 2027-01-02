import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_gpu/src/generated_surface_binding.dart';

void main() {
  test('isSurfaceEdgeFrost matches edge-frost variants only', () {
    const face = DropletFaceProfile.frostedLight;
    const tint = Color(0x38FFFFFF);
    expect(isSurfaceEdgeFrost(DropletMaterial.clear), isFalse);
    expect(
      isSurfaceEdgeFrost(const DropletMaterial.solid(Color(0xFF112233))),
      isFalse,
    );
    expect(
      isSurfaceEdgeFrost(DropletMaterial.tinted(const Color(0x507A3290))),
      isFalse,
    );
    expect(
      isSurfaceEdgeFrost(
        const DropletMaterial(
          tint: tint,
          blurSigma: 8,
          optics: DropletOptics(bendMode: .radial, face: face),
        ),
      ),
      isFalse,
    );
    expect(
      isSurfaceEdgeFrost(
        const DropletMaterial(
          tint: tint,
          blurSigma: 8,
          optics: DropletOptics(bendMode: .bezel, face: face),
        ),
      ),
      isFalse,
    );
    expect(
      isSurfaceEdgeFrost(
        const DropletMaterial(
          tint: tint,
          blurSigma: 0.01,
          optics: DropletOptics(face: face),
        ),
      ),
      isFalse,
    );
    expect(
      isSurfaceEdgeFrost(const DropletMaterial(tint: tint, blurSigma: 8)),
      isTrue,
    );
    expect(
      isSurfaceEdgeFrost(
        const DropletMaterial(
          tint: tint,
          blurSigma: 8,
          optics: DropletOptics(
            face: face,
            pressLight: DropletPressLight(directionalMix: 0.5),
          ),
        ),
      ),
      isTrue,
    );
  });

  test('packSurface packs base, press, edge-frost face and viewport slots', () async {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFF224466), BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(200, 100);
    picture.dispose();
    try {
      const tint = Color(0x38FFFFFF);
      const radii = BorderRadius.all(Radius.circular(12));
      const region = Rect.fromLTWH(20, 10, 80, 40);
      const size = Size(80, 40);
      const viewport = Rect.fromLTWH(10, 5, 100, 50);

      final clear = packSurface(
        DropletMaterial.clear,
        radii,
        1,
        32,
        image: image,
        region: region,
        size: size,
        viewportClamp: viewport,
      );
      expect(clear.length, 52);
      expect(clear[44], closeTo(10.5 / 200, 1e-6));
      expect(clear[45], closeTo(5.5 / 100, 1e-6));
      expect(clear[46], closeTo(109.5 / 200, 1e-6));
      expect(clear[47], closeTo(54.5 / 100, 1e-6));
      expect(clear[48], closeTo(10 / 200, 1e-6));
      expect(clear[49], closeTo(5 / 100, 1e-6));
      expect(clear[50], closeTo(2.0, 1e-6));
      expect(clear[51], closeTo(2.0, 1e-6));

      final clearPress = packSurface(
        DropletMaterial.clear.copyWith(
          optics: DropletMaterial.clear.optics.copyWith(
            pressLight: const DropletPressLight(directionalMix: 0.5),
          ),
        ),
        radii,
        1,
        32,
        image: image,
        region: region,
        size: size,
      );
      expect(clearPress.length, 64);
      expect(clearPress[44], closeTo(0.5, 1e-6));
      expect(clearPress[56], 0.0);
      expect(clearPress[58], 1.0);
      expect(clearPress[62], 1.0);
      expect(clearPress[63], 1.0);

      final frostNullFace = packSurface(
        const DropletMaterial(tint: tint, blurSigma: 8),
        radii,
        1,
        32,
        image: image,
        region: region,
        size: size,
        viewportClamp: viewport,
      );
      expect(frostNullFace.length, 68);
      expect(frostNullFace.sublist(42, 58), [
        0, 0, 0, 1,
        1, 0, 0, 0,
        0, -1, 0, 0,
        0, 0, 0, 0,
      ]);
      expect(frostNullFace[60], closeTo(10.5 / 200, 1e-6));
      expect(frostNullFace[66], closeTo(2.0, 1e-6));

      const dye = Color.from(alpha: 0.25, red: 0.2, green: 0.4, blue: 0.8);
      final face = DropletFaceProfile.frostedLight.copyWith(
        dye: dye,
        share: 0.35,
      );
      final frostFace = packSurface(
        DropletMaterial(
          tint: tint,
          blurSigma: 8,
          optics: DropletOptics(face: face),
        ),
        radii,
        1,
        32,
        image: image,
        region: region,
        size: size,
        viewportClamp: viewport,
        faceGammaOverride: 1.0,
      );
      expect(frostFace.length, 68);
      expect(frostFace[42], closeTo(face.lift, 1e-6));
      expect(frostFace[43], closeTo(face.gain, 1e-6));
      expect(frostFace[44], closeTo(face.curve, 1e-6));
      expect(frostFace[45], closeTo(face.saturation, 1e-6));
      expect(frostFace[46], closeTo(1.0, 1e-6));
      expect(frostFace[47], closeTo(face.shine, 1e-6));
      expect(frostFace[48], closeTo(face.sheen, 1e-6));
      expect(frostFace[49], closeTo(face.follow, 1e-6));
      expect(frostFace[50], closeTo(1.0, 1e-6));
      expect(frostFace[51], closeTo(face.kitLight, 1e-6));
      expect(frostFace[52], closeTo(face.spill, 1e-6));
      expect(frostFace[53], closeTo(1.0 - 0.35, 1e-6));
      expect(frostFace[54], closeTo(dye.r, 1e-6));
      expect(frostFace[55], closeTo(dye.g, 1e-6));
      expect(frostFace[56], closeTo(dye.b, 1e-6));
      expect(frostFace[57], closeTo(dye.a, 1e-6));
      expect(frostFace[60], closeTo(10.5 / 200, 1e-6));
      expect(frostFace[66], closeTo(2.0, 1e-6));

      final frostPressFace = packSurface(
        DropletMaterial(
          tint: tint,
          blurSigma: 8,
          optics: DropletOptics(
            face: face,
            pressLight: const DropletPressLight(
              directionalMix: 0.6,
              glow: DropletLightSpot(center: Offset(3, 4), radius: 5, amount: 0.7),
            ),
          ),
        ),
        radii,
        1,
        32,
        image: image,
        region: region,
        size: size,
        viewportClamp: viewport,
      );
      expect(frostPressFace.length, 80);
      expect(frostPressFace[44], closeTo(0.6, 1e-6));
      expect(frostPressFace[45], closeTo(3.0, 1e-6));
      expect(frostPressFace[46], closeTo(4.0, 1e-6));
      expect(frostPressFace[47], closeTo(5.0, 1e-6));
      expect(frostPressFace[48], closeTo(0.7, 1e-6));
      expect(frostPressFace[53], closeTo(face.lift, 1e-6));
      expect(frostPressFace[57], closeTo(face.gamma, 1e-6));
      expect(frostPressFace[64], closeTo(1.0 - 0.35, 1e-6));
      expect(frostPressFace[68], closeTo(dye.a, 1e-6));
      expect(frostPressFace[72], closeTo(10.5 / 200, 1e-6));
      expect(frostPressFace[78], closeTo(2.0, 1e-6));
    } finally {
      image.dispose();
    }
  });
}
