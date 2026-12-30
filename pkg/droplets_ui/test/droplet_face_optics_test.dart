import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_prefilter.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';

Future<ui.Image> _buildImage(
  WidgetTester tester,
  int width,
  int height,
  void Function(Canvas, Size) draw,
) async {
  final result = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder), Size(width.toDouble(), height.toDouble()));
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
  });
  return result!;
}

Future<({List<int> bytes, int width, int height})> _renderSurface(
  WidgetTester tester, {
  required DropletMaterial material,
  required ui.Image image,
  required Rect sourceRect,
  required Size surfaceSize,
  Size canvasSize = const Size(240, 120),
  DropletRenderMode renderer = DropletRenderMode.explicit,
  Brightness brightness = Brightness.light,
  ShapeBorder shape = const StadiumBorder(),
  bool highContrast = false,
}) async {
  await tester.runAsync(
    () => DropletSurface.precache(
      material,
      explicitSource: renderer != .backdrop,
    ),
  );
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(devicePixelRatio: 1, highContrast: highContrast),
        child: DropletBrightness(
          brightness: brightness,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox.fromSize(
                size: canvasSize,
                child: Center(
                  child: SizedBox.fromSize(
                    size: surfaceSize,
                    child: DropletSurface(
                      source: renderer == .backdrop
                          ? null
                          : DropletImageSource(image, rect: sourceRect),
                      material: material,
                      quality: DropletQuality.reference,
                      renderer: renderer,
                      shape: shape,
                      child: const SizedBox.expand(),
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
  await tester.pump();
  await tester.pump();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final data = await tester.runAsync(() async {
    final rendered = await boundary.toImage(pixelRatio: 1);
    try {
      final bd = (await rendered.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return (
        bytes: List<int>.from(
          bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes),
        ),
        width: rendered.width,
        height: rendered.height,
      );
    } finally {
      rendered.dispose();
    }
  });
  await tester.pumpWidget(const SizedBox());
  return data!;
}

Color _pixelAt(({List<int> bytes, int width, int height}) img, int x, int y) {
  final i = (y * img.width + x) * 4;
  return Color.fromARGB(
    img.bytes[i + 3],
    img.bytes[i],
    img.bytes[i + 1],
    img.bytes[i + 2],
  );
}

void main() {
  test('DropletFaceProfile matches upstream 64e81488 equations', () {
    // Source-derived neutral tone curve checks: lift + luma*(gain - curve*luma)
    expect(
      DropletFaceProfile.frostedDark.toneMap(const Color(0xFF000000)).r * 255,
      closeTo(30.0, 0.2),
    );
    expect(
      DropletFaceProfile.frostedDark.toneMap(const Color(0xFF808080)).r * 255,
      closeTo(110.2, 0.4),
    );
    expect(
      DropletFaceProfile.frostedDark.toneMap(const Color(0xFFFFFFFF)).r * 255,
      closeTo(138.4, 0.4),
    );
    expect(
      DropletFaceProfile.hybridDark.toneMap(const Color(0xFF808080)).r * 255,
      closeTo(87.5, 0.4),
    );
    expect(
      DropletFaceProfile.hybridDark.toneMap(const Color(0xFFFFFFFF)).r * 255,
      closeTo(101.4, 0.4),
    );

    // Chroma compression reduces saturation above 0.12 toward 0.62*sat at 0.72.
    final vivid = const Color(0xFFFF0000);
    final mapped = DropletFaceProfile.frostedDark.toneMap(vivid);
    final luma = 0.2126;
    final expectedSat = 1.3 * (1.0 - 0.38);
    expect(
      mapped.r,
      closeTo(
        (30 / 255 + luma * (0.83 - 0.405 * luma) + (1.0 - luma) * expectedSat)
            .clamp(0.0, 1.0),
        1e-3,
      ),
    );

    // Exterior hairline alpha: dark page caps top/bottom at 0 and flanks at 0.9.
    expect(
      DropletFaceProfile.frostedDark.hairlineAlpha(pageLuma: 0.08, normalY: 1),
      0.0,
    );
    expect(
      DropletFaceProfile.frostedDark.hairlineAlpha(pageLuma: 0.08, normalY: 0),
      closeTo(0.9, 1e-6),
    );
    expect(
      DropletFaceProfile.hybridDark.hairlineAlpha(pageLuma: 0.08, normalY: 0),
      0.0,
    );
    expect(
      DropletFaceProfile.frostedLight.hairlineAlpha(pageLuma: 0.93, normalY: 1),
      closeTo(0.38 * 0.3 / 0.93, 1e-6),
    );
    expect(
      DropletFaceProfile.frostedLight.hairlineAlpha(pageLuma: 0.93, normalY: 0),
      closeTo(0.38 / 0.93, 1e-6),
    );

    // copyWith(tint:) keeps dye synchronized without staleness (F5).
    final a = DropletMaterial.frosted.copyWith(tint: const Color(0x800088FF));
    expect(a.optics.face!.dye, const Color(0x800088FF));
    expect(DropletMaterial.frosted.optics.face!.dye, isNull);
    final b = a.copyWith(tint: const Color(0x80FF4400));
    expect(b.tint, const Color(0x80FF4400));
    expect(b.optics.face!.dye, const Color(0x80FF4400));
    final restored = b.copyWith(tint: DropletMaterial.frosted.tint);
    expect(restored.optics.face!.dye, isNull);
    final cleared = a.copyWith(clearDye: true);
    expect(cleared.tint, const Color(0x800088FF));
    expect(cleared.optics.face!.dye, isNull);
    final explicitDye = DropletMaterial.frosted.copyWith(
      dye: const Color(0x8000AA55),
    );
    expect(explicitDye.tint, DropletMaterial.frosted.tint);
    expect(explicitDye.optics.face!.dye, const Color(0x8000AA55));
    // Explicit dye is NOT clobbered by a subsequent tint change.
    expect(
      explicitDye.copyWith(tint: const Color(0x80FF0000)).optics.face!.dye,
      const Color(0x8000AA55),
    );
    // lerp kitLight transition suppresses hairline on the kit-light side.
    final midKit = DropletFaceProfile.lerp(
      DropletFaceProfile.frostedLight,
      DropletFaceProfile.hybridDark,
      0.75,
    )!;
    expect(midKit.kitLight, 0.6);
    expect(midKit.hairline, 0.0);
    expect(
      DropletFaceProfile.lerp(
        DropletFaceProfile.frostedLight,
        DropletFaceProfile.frostedDark,
        0,
      ),
      DropletFaceProfile.frostedLight,
    );
    expect(
      DropletFaceProfile.lerp(
        DropletFaceProfile.frostedLight,
        DropletFaceProfile.frostedDark,
        1,
      ),
      DropletFaceProfile.frostedDark,
    );
    expect(
      DropletFaceProfile.lerp(
        DropletFaceProfile.frostedLight,
        DropletFaceProfile.hybridDark,
        0.25,
      )!.kitLight,
      -1,
    );
    expect(
      DropletFaceProfile.lerp(
        DropletFaceProfile.frostedLight,
        DropletFaceProfile.hybridDark,
        0.75,
      )!.kitLight,
      0.6,
    );
  });

  test('all 8 edge-frost shader variants load and compile cleanly', () async {
    for (final asset in const [
      'packages/droplets_ui/shaders/surface_edge_frost.frag',
      'packages/droplets_ui/shaders/surface_edge_frost_prefiltered.frag',
      'packages/droplets_ui/shaders/surface_edge_frost_live.frag',
      'packages/droplets_ui/shaders/surface_edge_frost_reflection.frag',
      'packages/droplets_ui/shaders/surface_edge_frost_press.frag',
      'packages/droplets_ui/shaders/surface_edge_frost_press_prefiltered.frag',
      'packages/droplets_ui/shaders/surface_edge_frost_press_live.frag',
      'packages/droplets_ui/shaders/surface_edge_frost_press_reflection.frag',
    ]) {
      final program = await DropletShaderPrograms.loadAsset(asset);
      expect(program, isNotNull, reason: asset);
    }
  });

  testWidgets('full explicit faceFrost performs real gamma-weighted blur', (
    tester,
  ) async {
    // Half black, half white split directly through the surface centre.
    final split = await _buildImage(tester, 240, 120, (canvas, size) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width / 2, size.height),
        Paint()..color = const Color(0xFF000000),
      );
      canvas.drawRect(
        Rect.fromLTWH(size.width / 2, 0, size.width / 2, size.height),
        Paint()..color = const Color(0xFFFFFFFF),
      );
    });
    // frostEdge != 1 selects the full (non-prefiltered) surface_edge_frost.frag
    // so we exercise the actual gamma-weighted faceFrost loop.
    DropletMaterial materialWithGamma(double gamma) => DropletMaterial(
      tint: const Color(0x80FFFFFF),
      blurSigma: 10,
      optics: DropletOptics(
        frostEdge: 1.002,
        face: DropletFaceProfile(
          gamma: gamma,
          lift: 0,
          gain: 1,
          curve: 0,
          saturation: 1,
          shine: 0,
          sheen: 0,
          hairline: 0,
          spill: 0,
        ),
      ),
    );
    expect(
      DropletShaderPrograms.canPrefilter(
        materialWithGamma(1.4),
        explicit: true,
      ),
      isFalse,
    );

    final low = await _renderSurface(
      tester,
      material: materialWithGamma(0.8),
      image: split,
      sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
      surfaceSize: const Size(160, 56),
    );
    final mid = await _renderSurface(
      tester,
      material: materialWithGamma(1.0),
      image: split,
      sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
      surfaceSize: const Size(160, 56),
    );
    final high = await _renderSurface(
      tester,
      material: materialWithGamma(1.4),
      image: split,
      sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
      surfaceSize: const Size(160, 56),
    );
    split.dispose();

    final pLow = _pixelAt(low, 120, 60).r * 255;
    final pMid = _pixelAt(mid, 120, 60).r * 255;
    final pHigh = _pixelAt(high, 120, 60).r * 255;
    // Expected analytic midpoint of 50/50 B/W: pow(0.5, 1/gamma) * 255
    expect(pLow, lessThan(pMid - 12));
    expect(pHigh, greaterThan(pMid + 12));
    expect(pLow, closeTo(math.pow(0.5, 1 / 0.8) * 255, 18));
    expect(pMid, closeTo(127.5, 18));
    expect(pHigh, closeTo(math.pow(0.5, 1 / 1.4) * 255, 18));
  });

  testWidgets(
    'outer edge bleed and faceFinish brighten the top rim over black',
    (tester) async {
      // Dark interior with bright white surround outside the 160x56 surface.
      final framed = await _buildImage(tester, 240, 120, (canvas, size) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = const Color(0xFFFFFFFF),
        );
        canvas.drawRect(
          const Rect.fromLTWH(40, 32, 160, 56),
          Paint()..color = const Color(0xFF000000),
        );
      });
      final img = await _renderSurface(
        tester,
        material: DropletMaterial.frostedDark,
        image: framed,
        sourceRect: const Rect.fromLTWH(40, 32, 160, 56),
        surfaceSize: const Size(160, 56),
        brightness: Brightness.dark,
      );
      framed.dispose();

      final center = _pixelAt(img, 120, 60);
      final topRim = _pixelAt(img, 120, 32); // within 1px of top rim
      final bottomInterior = _pixelAt(img, 120, 80);
      expect(center.r * 255, closeTo(30, 3));
      expect(topRim.r * 255, greaterThan(center.r * 255 + 25));
      expect(topRim.r * 255, greaterThan(bottomInterior.r * 255 + 20));
    },
  );

  testWidgets(
    'exterior faceHairline respects theme brightness and hybridDark suppresses it',
    (tester) async {
      final white = await _buildImage(tester, 240, 120, (canvas, size) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = const Color(0xFFFFFFFF),
        );
      });
      final lightImg = await _renderSurface(
        tester,
        material: DropletMaterial.frosted,
        image: white,
        sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
        surfaceSize: const Size(160, 56),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
        brightness: Brightness.light,
      );
      final hybridDarkImg = await _renderSurface(
        tester,
        material: DropletMaterial.hybridDark,
        image: white,
        sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
        surfaceSize: const Size(160, 56),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
        brightness: Brightness.dark,
      );
      white.dispose();

      // Outside the 160x56 box (centered in 240x120 -> x in [40,200), y in [32,88)):
      // Flank hairline pixel at (39, 60) should be darker than top cap pixel at (120, 31).
      final flankLight = _pixelAt(lightImg, 39, 60);
      final topLight = _pixelAt(lightImg, 120, 31);
      expect(flankLight.a, greaterThan(topLight.a));

      // HYBRID.dark suppresses exterior hairline completely.
      final flankHybridDark = _pixelAt(hybridDarkImg, 39, 60);
      expect(flankHybridDark.a, 0.0);
    },
  );

  testWidgets('dyed frosted copyWith(tint:) tints through upstream uFaceTint', (
    tester,
  ) async {
    final white = await _buildImage(tester, 240, 120, (canvas, size) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFFFFFFF),
      );
    });
    final dyed = DropletMaterial.frosted.copyWith(
      tint: const Color(0xFF0066FF),
    );
    final img = await _renderSurface(
      tester,
      material: dyed,
      image: white,
      sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
      surfaceSize: const Size(160, 56),
    );
    white.dispose();

    final center = _pixelAt(img, 120, 60);
    expect(center.b, greaterThan(center.r + 0.5));
  });

  testWidgets('F2: face reflection visibly mirrors contrasting neighbor color', (
    tester,
  ) async {
    final framed = await _buildImage(tester, 240, 120, (canvas, size) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFFF0000),
      );
      canvas.drawRect(
        const Rect.fromLTWH(40, 32, 160, 56),
        Paint()..color = const Color(0xFF000000),
      );
    });
    final noRefl = DropletMaterial.frostedDark.copyWith(
      optics: DropletMaterial.frostedDark.optics.copyWith(
        reflection: 0,
        face: DropletFaceProfile.frostedDark.copyWith(spill: 0),
      ),
    );
    final withRefl = DropletMaterial.frostedDark.copyWith(
      optics: DropletMaterial.frostedDark.optics.copyWith(
        reflection: 1,
        face: DropletFaceProfile.frostedDark.copyWith(spill: 0),
      ),
    );
    final imgNo = await _renderSurface(
      tester,
      material: noRefl,
      image: framed,
      sourceRect: const Rect.fromLTWH(40, 32, 160, 56),
      surfaceSize: const Size(160, 56),
      brightness: Brightness.dark,
    );
    final imgYes = await _renderSurface(
      tester,
      material: withRefl,
      image: framed,
      sourceRect: const Rect.fromLTWH(40, 32, 160, 56),
      surfaceSize: const Size(160, 56),
      brightness: Brightness.dark,
    );
    framed.dispose();

    // Rim pixel at top edge should reflect significantly more red when enabled.
    final rimNo = _pixelAt(imgNo, 120, 34);
    final rimYes = _pixelAt(imgYes, 120, 34);
    expect(
      (rimYes.r - rimYes.g) * 255,
      greaterThan((rimNo.r - rimNo.g) * 255 + 25),
    );
  });

  testWidgets(
    'F4: default prefiltered explicit path applies real gamma-weighted blur',
    (tester) async {
      final split = await _buildImage(tester, 240, 120, (canvas, size) {
        canvas.drawRect(
          Rect.fromLTWH(0, 0, size.width / 2, size.height),
          Paint()..color = const Color(0xFF000000),
        );
        canvas.drawRect(
          Rect.fromLTWH(size.width / 2, 0, size.width / 2, size.height),
          Paint()..color = const Color(0xFFFFFFFF),
        );
      });
      DropletMaterial prefilteredGamma(double gamma) => DropletMaterial(
        tint: const Color(0x80FFFFFF),
        blurSigma: 10,
        optics: DropletOptics(
          face: DropletFaceProfile(
            gamma: gamma,
            lift: 0,
            gain: 1,
            curve: 0,
            saturation: 1,
            shine: 0,
            sheen: 0,
            hairline: 0,
            spill: 0,
          ),
        ),
      );
      expect(
        DropletShaderPrograms.canPrefilter(
          prefilteredGamma(1.4),
          explicit: true,
        ),
        isTrue,
      );
      final low = await _renderSurface(
        tester,
        material: prefilteredGamma(0.8),
        image: split,
        sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
        surfaceSize: const Size(160, 56),
      );
      final mid = await _renderSurface(
        tester,
        material: prefilteredGamma(1.0),
        image: split,
        sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
        surfaceSize: const Size(160, 56),
      );
      final high = await _renderSurface(
        tester,
        material: prefilteredGamma(1.4),
        image: split,
        sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
        surfaceSize: const Size(160, 56),
      );
      split.dispose();

      final pLow = _pixelAt(low, 120, 60).r * 255;
      final pMid = _pixelAt(mid, 120, 60).r * 255;
      final pHigh = _pixelAt(high, 120, 60).r * 255;
      expect(pLow, lessThan(pMid - 12));
      expect(pHigh, greaterThan(pMid + 12));
      expect(pLow, closeTo(math.pow(0.5, 1 / 0.8) * 255, 14));
      expect(pMid, closeTo(127.5, 14));
      expect(pHigh, closeTo(math.pow(0.5, 1 / 1.4) * 255, 14));
    },
  );

  testWidgets(
    'F6: exterior hairline keeps full flank opacity along tall vertical sides',
    (tester) async {
      final white = await _buildImage(tester, 200, 200, (canvas, size) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = const Color(0xFFFFFFFF),
        );
      });
      final img = await _renderSurface(
        tester,
        material: DropletMaterial.frostedDark,
        image: white,
        sourceRect: const Rect.fromLTWH(0, 0, 200, 200),
        surfaceSize: const Size(100, 140),
        canvasSize: const Size(200, 200),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
        brightness: Brightness.dark,
      );
      white.dispose();

      // Box centered at x in [50,150), y in [30,170), corner radius 20 ->
      // straight vertical left side runs y in [50, 150].
      final topFlank = _pixelAt(img, 49, 54);
      final midFlank = _pixelAt(img, 49, 100);
      final botFlank = _pixelAt(img, 49, 146);
      expect(topFlank.a, greaterThan(0.5));
      expect(topFlank.a, closeTo(midFlank.a, 0.1));
      expect(botFlank.a, closeTo(midFlank.a, 0.1));
      expect(_pixelAt(img, 100, 29).a, 0.0);
    },
  );

  testWidgets(
    'F7: DropletFaceProfile.spill scales rim color spill proportionally',
    (tester) async {
      final framed = await _buildImage(tester, 240, 120, (canvas, size) {
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = const Color(0xFF00AAFF),
        );
        canvas.drawRect(
          const Rect.fromLTWH(40, 32, 160, 56),
          Paint()..color = const Color(0xFF202020),
        );
      });
      Future<Color> rimAt(double spill) async {
        final mat = DropletMaterial.frostedDark.copyWith(
          optics: DropletMaterial.frostedDark.optics.copyWith(
            face: DropletFaceProfile.frostedDark.copyWith(spill: spill),
          ),
        );
        final img = await _renderSurface(
          tester,
          material: mat,
          image: framed,
          sourceRect: const Rect.fromLTWH(40, 32, 160, 56),
          surfaceSize: const Size(160, 56),
          brightness: Brightness.dark,
        );
        return _pixelAt(img, 120, 34);
      }

      final s0 = await rimAt(0.0);
      final sHalf = await rimAt(0.5);
      final sFull = await rimAt(1.0);
      framed.dispose();

      expect(sHalf.b * 255, greaterThan(s0.b * 255 + 4));
      expect(sFull.b * 255, greaterThan(sHalf.b * 255 + 4));
    },
  );

  testWidgets('F8: hybridDark rim highlights right side brighter than left', (
    tester,
  ) async {
    final flat = await _buildImage(tester, 240, 120, (canvas, size) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFF202020),
      );
    });
    final img = await _renderSurface(
      tester,
      material: DropletMaterial.hybridDark,
      image: flat,
      sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
      surfaceSize: const Size(160, 56),
      brightness: Brightness.dark,
    );
    flat.dispose();

    // Rim line sits ~2px inside the left/right edges (x in [40, 200)).
    final leftRim = _pixelAt(img, 42, 60);
    final rightRim = _pixelAt(img, 197, 60);
    expect(rightRim.r * 255, greaterThan(leftRim.r * 255 + 8));
  });

  testWidgets('live edge-frost shader binds full face ABI cleanly', (
    tester,
  ) async {
    await tester.runAsync(
      () => DropletSurface.precache(
        DropletMaterial.frostedDark,
        explicitSource: false,
      ),
    );
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: DropletBrightness(
            brightness: Brightness.dark,
            child: Stack(
              children: [
                const Positioned.fill(
                  child: ColoredBox(color: Color(0xFF808080)),
                ),
                Center(
                  child: RepaintBoundary(
                    key: key,
                    child: const SizedBox(
                      width: 160,
                      height: 56,
                      child: DropletSurface(
                        material: DropletMaterial.frostedDark,
                        quality: DropletQuality.reference,
                        renderer: DropletRenderMode.backdrop,
                        shape: StadiumBorder(),
                        child: SizedBox.expand(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  test('DropletFaceProfile.share validates, lerps, and scales hairline', () {
    const base = DropletFaceProfile.hybridLight;
    expect(base.share, 1.0);
    expect(
      base.copyWith(share: 1.0).hairlineAlpha(pageLuma: 0.93, normalY: 0),
      closeTo(base.hairlineAlpha(pageLuma: 0.93, normalY: 0), 1e-12),
    );
    expect(
      base.copyWith(share: 0.5).hairlineAlpha(pageLuma: 0.93, normalY: 0),
      closeTo(base.hairlineAlpha(pageLuma: 0.93, normalY: 0) * 0.5, 1e-12),
    );
    expect(
      base.copyWith(share: 0.0).hairlineAlpha(pageLuma: 0.93, normalY: 0),
      0.0,
    );
    // Cap at 0.9 MUST occur before multiplying by share (engine.ts:1286,1910):
    // hairline=1.0, pageLuma=0.35 => raw v=2.857 -> capped 0.9 * 0.5 = 0.45.
    final saturated = base.copyWith(hairline: 1.0, share: 0.5);
    expect(
      saturated.hairlineAlpha(pageLuma: 0.35, normalY: 0),
      closeTo(0.45, 1e-12),
    );
    expect(
      base
          .copyWith(hairline: 1.0, share: 1.0)
          .hairlineAlpha(pageLuma: 0.35, normalY: 0),
      closeTo(0.9, 1e-12),
    );
    final mid = DropletFaceProfile.lerp(
      base.copyWith(share: 1.0),
      base.copyWith(share: 0.0),
      0.25,
    )!;
    expect(mid.share, closeTo(0.75, 1e-12));
    expect(base == base.copyWith(share: 0.5), isFalse);
    expect(() => base.copyWith(share: -0.01), throwsA(isA<AssertionError>()));
    expect(() => base.copyWith(share: 1.01), throwsA(isA<AssertionError>()));
    expect(
      () => base.copyWith(share: double.nan),
      throwsA(isA<AssertionError>()),
    );
  });

  testWidgets('uFaceMeta.w blends face and lens continuously in one pass', (
    tester,
  ) async {
    final flat = await _buildImage(tester, 240, 120, (canvas, size) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFDC3220),
      );
    });
    DropletMaterial mat(DropletFaceProfile? face) => DropletMaterial(
      tint: const Color(0x00000000),
      blurSigma: face == null ? 0 : 10,
      optics: DropletOptics(
        refraction: 0.6,
        dispersion: 0.12,
        light: 1,
        frostMix: 0,
        face: face,
      ),
    );
    final full = await _renderSurface(
      tester,
      material: mat(DropletFaceProfile.hybridDark.copyWith(share: 1.0)),
      image: flat,
      sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
      surfaceSize: const Size(88, 88),
      brightness: Brightness.dark,
    );
    final half = await _renderSurface(
      tester,
      material: mat(DropletFaceProfile.hybridDark.copyWith(share: 0.5)),
      image: flat,
      sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
      surfaceSize: const Size(88, 88),
      brightness: Brightness.dark,
    );
    final zero = await _renderSurface(
      tester,
      material: mat(DropletFaceProfile.hybridDark.copyWith(share: 0.0)),
      image: flat,
      sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
      surfaceSize: const Size(88, 88),
      brightness: Brightness.dark,
    );
    final none = await _renderSurface(
      tester,
      material: mat(null),
      image: flat,
      sourceRect: const Rect.fromLTWH(0, 0, 240, 120),
      surfaceSize: const Size(88, 88),
      brightness: Brightness.dark,
    );
    flat.dispose();

    final pFull = _pixelAt(full, 120, 60);
    final pHalf = _pixelAt(half, 120, 60);
    final pZero = _pixelAt(zero, 120, 60);
    final pNone = _pixelAt(none, 120, 60);
    // share == 0 matches pure lens (face: null) with no extra face shading.
    expect((pZero.r - pNone.r).abs() * 255, lessThanOrEqualTo(1));
    expect((pZero.g - pNone.g).abs() * 255, lessThanOrEqualTo(1));
    expect((pZero.b - pNone.b).abs() * 255, lessThanOrEqualTo(1));
    expect((pZero.a - pNone.a).abs() * 255, lessThanOrEqualTo(1));
    // share == 1 darkens the bright red into the hybridDark face tone.
    expect(pFull.r * 255, lessThan(pZero.r * 255 - 20));
    // share == 0.5 sits strictly between share == 0 and share == 1.
    expect(pHalf.r * 255, greaterThan(pFull.r * 255 + 5));
    expect(pHalf.r * 255, lessThan(pZero.r * 255 - 5));
    expect(pHalf.r * 255, closeTo((pFull.r + pZero.r) * 0.5 * 255, 6));
  });

  testWidgets('SharedExplicitBlur key excludes face.share (zero extra blurs)', (
    tester,
  ) async {
    final flat = await _buildImage(tester, 128, 64, (canvas, size) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFF4080C0),
      );
    });
    final f1 = DropletFaceProfile.hybridLight.copyWith(share: 1.0);
    final f2 = DropletFaceProfile.hybridLight.copyWith(share: 0.4);
    final b1 = await tester.runAsync<SharedExplicitBlur?>(
      () async =>
          SharedExplicitBlur.acquire(flat, flat, 10, 10, gamma: f1.gamma),
    );
    final b2 = await tester.runAsync<SharedExplicitBlur?>(
      () async =>
          SharedExplicitBlur.acquire(flat, flat, 10, 10, gamma: f2.gamma),
    );
    expect(b1, isNotNull);
    expect(b2, isNotNull);
    expect(identical(b1!.image, b2!.image), isTrue);
    b1.release();
    b2.release();
    flat.dispose();
  });
}
