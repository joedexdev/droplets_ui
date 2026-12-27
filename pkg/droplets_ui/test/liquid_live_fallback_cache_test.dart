import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

void _exposePackageShaderAssets() {
  final assets = Directory('build/unit_test_assets');
  final source = Directory('${assets.path}/shaders');
  final packageDir = Directory('${assets.path}/packages/droplets_ui');
  final target = Directory('${packageDir.path}/shaders');
  if (!source.existsSync() || target.existsSync()) return;
  packageDir.createSync(recursive: true);
  try {
    Link(target.path).createSync('../../shaders');
  } on FileSystemException {
    for (final entity in source.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relative = entity.path.substring(source.path.length + 1);
      final copy = File('${target.path}/$relative');
      copy.parent.createSync(recursive: true);
      entity.copySync(copy.path);
    }
  }
}

Future<ui.Image> _sourceImage(WidgetTester tester) async {
  final result = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 64, 64),
      Paint()..color = const Color(0xFF345678),
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(64, 64);
    } finally {
      picture.dispose();
    }
  });
  return result!;
}

Widget _host({required Widget child, Size size = const Size(140, 90)}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: const MediaQueryData(devicePixelRatio: 2),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(size: size, child: child),
      ),
    ),
  );
}

void main() {
  setUpAll(_exposePackageShaderAssets);

  testWidgets(
    'fallback BackdropFilter reuses ImageFilter until blurSigma changes',
    (tester) async {
      var sigma = 6.0;
      var label = 'first';

      Widget tree() => _host(
        child: LiquidSurface(
          material: LiquidMaterial(
            tint: const Color(0x55FFFFFF),
            blurSigma: sigma,
          ),
          renderer: LiquidRenderMode.fallback,
          child: SizedBox.expand(child: SizedBox.shrink(key: ValueKey(label))),
        ),
      );

      ui.ImageFilter filter() =>
          tester.widget<BackdropFilter>(find.byType(BackdropFilter)).filter!;

      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(find.byType(BackdropFilter), findsOneWidget);
      final first = filter();

      // Rebuilding without changing sigma keeps the exact same filter handle.
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(identical(filter(), first), isTrue);

      // Rebuilding due to an unrelated child change also reuses it.
      label = 'second';
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(identical(filter(), first), isTrue);

      // Changing sigma creates a new cached filter, then reuses that one.
      sigma = 17.5;
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      final second = filter();
      expect(identical(second, first), isFalse);
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(identical(filter(), second), isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'fallback image painter reuses filter and Paint across rebuilds',
    (tester) async {
      final image = await _sourceImage(tester);
      var sigma = 4.0;
      var label = 'first';

      Widget tree() => _host(
        child: LiquidSurface(
          material: LiquidMaterial(
            tint: const Color(0x55FFFFFF),
            blurSigma: sigma,
          ),
          source: LiquidImageSource(image),
          renderer: LiquidRenderMode.fallback,
          child: SizedBox.expand(child: SizedBox.shrink(key: ValueKey(label))),
        ),
      );

      CustomPaint fallbackPaint() => tester.widget<CustomPaint>(
        find
            .descendant(
              of: find.byType(LiquidSurface),
              matching: find.byType(CustomPaint),
            )
            .first,
      );

      try {
        await tester.pumpWidget(tree());
        expect(tester.takeException(), isNull);
        final firstPainter = fallbackPaint().painter!;
        final dynamic firstDynamic = firstPainter;
        final firstFilter = firstDynamic.imageFilter as ui.ImageFilter;
        final firstPaint = firstDynamic.paintObject as Paint;

        await tester.pumpWidget(tree());
        expect(tester.takeException(), isNull);
        final secondPaint = fallbackPaint().painter!;
        final dynamic secondDynamic = secondPaint;
        expect(identical(secondDynamic.imageFilter, firstFilter), isTrue);
        expect(identical(secondDynamic.paintObject, firstPaint), isTrue);

        label = 'second';
        await tester.pumpWidget(tree());
        expect(tester.takeException(), isNull);
        final thirdDynamic = fallbackPaint().painter! as dynamic;
        expect(identical(thirdDynamic.imageFilter, firstFilter), isTrue);
        expect(identical(thirdDynamic.paintObject, firstPaint), isTrue);

        sigma = 11.25;
        await tester.pumpWidget(tree());
        expect(tester.takeException(), isNull);
        final resizedDynamic = fallbackPaint().painter! as dynamic;
        expect(identical(resizedDynamic.imageFilter, firstFilter), isFalse);
        expect(identical(resizedDynamic.paintObject, firstPaint), isTrue);

        await tester.pumpWidget(const SizedBox.shrink());
        expect(tester.takeException(), isNull);
      } finally {
        image.dispose();
      }
    },
  );

  testWidgets('live and fallback surfaces pump, resize and dispose cleanly', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await LiquidSurface.precache(
        const LiquidMaterial(tint: Color(0x33FFFFFF)),
      );
      await LiquidSurface.precache(
        const LiquidMaterial(tint: Color(0x55FFFFFF), blurSigma: 8),
      );
    });

    var size = const Size(140, 90);

    Widget tree() => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 2),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.fromSize(
                size: size,
                child: const LiquidSurface(
                  renderer: LiquidRenderMode.backdrop,
                  material: LiquidMaterial(tint: Color(0x33FFFFFF)),
                  child: SizedBox.expand(),
                ),
              ),
              SizedBox.fromSize(
                size: size,
                child: const LiquidSurface(
                  renderer: LiquidRenderMode.fallback,
                  material: LiquidMaterial(
                    tint: Color(0x55FFFFFF),
                    blurSigma: 8,
                  ),
                  child: SizedBox.expand(),
                ),
              ),
              SizedBox.fromSize(
                size: size,
                child: Transform.rotate(
                  angle: 0.3,
                  child: const LiquidSurface(
                    renderer: LiquidRenderMode.backdrop,
                    material: LiquidMaterial(tint: Color(0x33FFFFFF)),
                    child: SizedBox.expand(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.pumpWidget(tree());
    await tester.pump();
    expect(tester.takeException(), isNull);

    size = const Size(190, 130);
    await tester.pumpWidget(tree());
    await tester.pump();
    expect(tester.takeException(), isNull);

    size = const Size(96, 64);
    await tester.pumpWidget(tree());
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
