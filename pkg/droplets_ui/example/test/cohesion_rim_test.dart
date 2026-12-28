import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

void main() {
  testWidgets('a tight field casts a fading shadow outside its hit box', (
    tester,
  ) async {
    const size = Size(200, 48);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xff626262), BlendMode.src);
    final picture = recorder.endRecording();
    final source = picture.toImageSync(200, 48);
    picture.dispose();
    addTearDown(source.dispose);
    final key = GlobalKey();
    final geometry = DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.roundedRect(
          Offset.zero & size,
          corners: BorderRadius.circular(24),
        ),
      ],
      smoothness: 0,
    );
    Future<ByteData> render(bool extend) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 360,
                height: 200,
                child: Center(
                  child: DropletCohesionSurface(
                    outputSize: size,
                    geometry: geometry,
                    source: DropletImageSource(source),
                    extendShadow: extend,
                    shadow: const DropletMergedShadow(
                      opacity: .11484,
                      softness: 34.0272,
                      offset: 8.008,
                      flush: true,
                    ),
                    child: const SizedBox(key: ValueKey('editor')),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byKey(const ValueKey('editor'))), size);
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        } finally {
          image.dispose();
        }
      }))!;
    }

    await tester.runAsync(
      () => DropletCohesionSurface.precache(DropletMaterial.clear),
    );
    final clipped = await render(false);
    final extended = await render(true);
    int pixel(int y) => (360 * y + 180) * 4;
    int alpha(int y) => extended.getUint8(pixel(y) + 3);
    expect(extended.getUint32(pixel(100)), clipped.getUint32(pixel(100)));
    expect(clipped.getUint8(pixel(128) + 3), 0);
    expect(alpha(128), greaterThan(alpha(150)));
    expect(alpha(150), greaterThan(0));
    expect(alpha(194), 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('optical rim follows the outside of a joined panel', (
    tester,
  ) async {
    const size = Size(160, 100);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xff222222), BlendMode.src);
    final picture = recorder.endRecording();
    final source = picture.toImageSync(160, 100);
    picture.dispose();
    addTearDown(source.dispose);
    final geometry = DropletCohesionGeometry(
      shapes: [
        for (final x in [20.0, 68.0])
          DropletCohesionShape.roundedRect(
            Rect.fromLTWH(x, 20, 72, 60),
            corners: BorderRadius.circular(16),
          ),
      ],
      smoothness: 6,
    );
    final key = GlobalKey();
    Future<ByteData> render(DropletMaterial material, BorderSide rim) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: DropletCohesionSurface(
                outputSize: size,
                geometry: geometry,
                source: DropletImageSource(source),
                material: material,
                rim: rim,
              ),
            ),
          ),
        ),
      );
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        } finally {
          image.dispose();
        }
      }))!;
    }

    for (final material in [
      DropletMaterial.clear,
      const DropletMaterial(
        tint: Color(0x99000000),
        blurSigma: 10.25,
        optics: DropletOptics(light: 0),
      ),
      const DropletMaterial.tinted(Color(0x99000000)),
    ]) {
      await tester.runAsync(() => DropletCohesionSurface.precache(material));
      final plain = await render(material, BorderSide.none);
      final lined = await render(
        material,
        const BorderSide(color: Color(0xc9ffffff), width: .3),
      );
      var changed = 0;
      for (var y = 0; y < 100; y++) {
        for (var x = 0; x < 160; x++) {
          final offset = (y * 160 + x) * 4;
          if (plain.getUint32(offset) == lined.getUint32(offset)) continue;
          expect(lined.getUint8(offset + 3), plain.getUint8(offset + 3));
          expect(
            geometry.distanceTo(Offset(x + .5, y + .5)).abs(),
            lessThan(2),
          );
          changed++;
        }
      }
      expect(changed, greaterThan(100));
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
