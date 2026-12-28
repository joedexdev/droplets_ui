import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_gpu/droplets_ui_gpu.dart';

void main() {
  testWidgets('adaptive fallback resolves auto and preserves fixed quality', (
    tester,
  ) async {
    final controller = DropletQualityController(
      minimum: .efficient,
      windowSize: 5,
      downWindows: 1,
      upWindows: 2,
    );
    final auto = GlobalKey(), fixed = GlobalKey();
    try {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DropletAdaptiveQuality(
            controller: controller,
            observeFrames: false,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (key, quality) in [
                    (auto, DropletQuality.auto),
                    (fixed, DropletQuality.reference),
                  ])
                    DropletGpuSurface(
                      key: key,
                      enabled: false,
                      size: const Size(64, 48),
                      material: const DropletMaterial.solid(Color(0xFF334455)),
                      quality: quality,
                      child: const SizedBox.expand(),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      DropletQuality? tier(Key key) => tester
          .widget<DropletSurface>(
            find.descendant(
              of: find.byKey(key),
              matching: find.byType(DropletSurface),
            ),
          )
          .quality;
      expect(tier(auto), DropletQuality.high);
      expect(tier(fixed), DropletQuality.reference);
      for (var i = 0; i < 10; i++) {
        controller.recordFrame(
          const Duration(milliseconds: 20),
          const Duration(milliseconds: 24),
        );
      }
      await tester.pump();
      expect(tier(auto), DropletQuality.efficient);
      expect(tier(fixed), DropletQuality.reference);
      for (var i = 0; i < 20; i++) {
        controller.recordFrame(
          const Duration(milliseconds: 1),
          const Duration(milliseconds: 1),
        );
      }
      await tester.pump();
      expect(tier(auto), DropletQuality.high);
      expect(tier(fixed), DropletQuality.reference);
    } finally {
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    }
  });

  testWidgets(
    'explicit source absence or invalid region never selects live optics',
    (tester) async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(const Color(0xFF224466), BlendMode.src);
      final picture = recorder.endRecording();
      final source = (await tester.runAsync(() => picture.toImage(64, 64)))!;
      picture.dispose();
      try {
        Widget app(DropletImageSource? input) => Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: DropletGpuSurface(
              enabled: false,
              size: const Size(64, 64),
              source: input,
              material: const DropletMaterial.solid(Color(0xFF224466)),
              child: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pumpWidget(app(DropletImageSource(source)));
        expect(
          tester.widget<DropletSurface>(find.byType(DropletSurface)).renderer,
          DropletRenderMode.explicit,
        );
        await tester.pumpWidget(
          app(
            DropletImageSource(source, rect: const Rect.fromLTWH(-1, 0, 64, 64)),
          ),
        );
        expect(
          tester.widget<DropletSurface>(find.byType(DropletSurface)).renderer,
          DropletRenderMode.fallback,
        );
        await tester.pumpWidget(app(null));
        expect(
          tester.widget<DropletSurface>(find.byType(DropletSurface)).renderer,
          DropletRenderMode.fallback,
        );
        await tester.pumpWidget(const SizedBox());
        expect(tester.takeException(), isNull);
      } finally {
        source.dispose();
      }
    },
  );

  testWidgets('disabled GPU preserves child state and portable fallback', (
    tester,
  ) async {
    var taps = 0;
    Widget app({required Size size}) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: DropletGpuSurface(
          enabled: false,
          size: size,
          material: const DropletMaterial.solid(Color(0xFF263547)),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const Center(child: Text('action')),
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(size: const Size(140, 80)));
    expect(find.byType(DropletSurface), findsOneWidget);
    expect(find.byType(RawImage), findsNothing);
    expect(tester.getSize(find.byType(DropletGpuSurface)), const Size(140, 80));
    await tester.tap(find.text('action'));
    await tester.pumpWidget(app(size: const Size(160, 100)));
    await tester.tap(find.text('action'));
    expect(taps, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'rejects unsupported geometry, contrast, solid and non-edge press',
    (tester) async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(const Color(0xFF224466), BlendMode.src);
      final picture = recorder.endRecording();
      final source = (await tester.runAsync(() => picture.toImage(64, 64)))!;
      picture.dispose();
      try {
        const region = Rect.fromLTWH(0, 0, 64, 64);
        const material = DropletMaterial.clear;
        bool supports({
          DropletMaterial m = material,
          Size size = const Size(64, 64),
          ShapeBorder shape = const StadiumBorder(),
        }) => DropletGpuRenderer.supportsRequest(
          source: source,
          region: region,
          size: size,
          dpr: 1,
          shape: shape,
          material: m,
        );
        expect(supports(), isTrue);
        expect(supports(size: const Size(63.5, 64)), isFalse);
        expect(supports(size: const Size(4097, 1)), isFalse);
        expect(supports(size: const Size(2001, 2000)), isFalse);
        expect(supports(size: const Size(4294967296, 4294967296)), isFalse);
        expect(supports(shape: const CircleBorder()), isFalse);
        expect(
          supports(m: const DropletMaterial.solid(Color(0xFF000000))),
          isFalse,
        );
        final press = material.copyWith(
          optics: material.optics.copyWith(
            pressLight: const DropletPressLight(directionalMix: .5),
          ),
        );
        expect(supports(m: press), isTrue);
        expect(
          supports(
            m: press.copyWith(optics: press.optics.copyWith(bendMode: .radial)),
          ),
          isFalse,
        );
        for (final (m, shape, contrast) in [
          (material, const CircleBorder(), false),
          (material, const StadiumBorder(), true),
          (
            const DropletMaterial.solid(Color(0xFF112233)),
            const StadiumBorder(),
            false,
          ),
        ]) {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: MediaQuery(
                data: MediaQueryData(
                  devicePixelRatio: 1,
                  highContrast: contrast,
                ),
                child: Center(
                  child: DropletGpuSurface(
                    size: const Size(64, 64),
                    source: DropletImageSource(source),
                    material: m,
                    shape: shape,
                    child: const Text('fallback'),
                    onGpuError: (error, stack) =>
                        fail('Unsupported request attempted GPU: $error'),
                  ),
                ),
              ),
            ),
          );
          expect(find.byType(DropletSurface), findsOneWidget);
          expect(find.byType(RawImage), findsNothing);
        }
        await tester.pumpWidget(const SizedBox());
      } finally {
        source.dispose();
      }
    },
  );
}
