import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('disjoint capture keeps independent lens coordinates and clips', (
    tester,
  ) async {
    if (!DropletCapabilities.supportsBackdrop) {
      markTestSkipped('Shader filters unavailable');
      return;
    }
    const frost = DropletMaterial(tint: Color(0x33ffffff), blurSigma: 4);
    await tester.runAsync(() async {
      await DropletSurface.precache(frost);
      await DropletSurface.precache(DropletMaterial.clear);
    });
    final key = GlobalKey();
    final dpr = tester.view.devicePixelRatio;
    Future<Uint8List> capture(
      bool grouped,
      double dx, {
      bool glass = true,
    }) async {
      final lenses = Stack(
        children: [
          for (var i = 0; i < 3; i++)
            Positioned(
              left: 12 + 100.0 * i + dx,
              top: 25.0 + i * 8,
              width: 66,
              height: 44,
              child: DropletSurface(
                renderer: .backdrop,
                material: i == 1 ? DropletMaterial.clear : frost,
                child: const SizedBox.expand(),
              ),
            ),
        ],
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 320,
                height: 128,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Color(0xff152477), Color(0xffee9044)],
                          stops: [0, .043],
                          tileMode: TileMode.mirror,
                        ),
                      ),
                    ),
                    if (glass)
                      grouped
                          ? DropletGroup.disjoint(child: lenses)
                          : DropletGroup(child: lenses),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      if (glass) {
        final layers = <BackdropFilterLayer>[];
        void visit(Layer layer) {
          if (layer is BackdropFilterLayer) layers.add(layer);
          if (layer is ContainerLayer) {
            for (
              var child = layer.firstChild;
              child != null;
              child = child.nextSibling
            ) {
              visit(child);
            }
          }
        }

        visit(boundary.debugLayer!);
        expect(layers, hasLength(3));
        for (final layer in layers) {
          expect(
            layer.backdropKey,
            grouped ? same(layers.first.backdropKey) : isNull,
          );
          if (grouped) expect(layer.backdropKey, isNotNull);
          expect(layer.filter, isNotNull);
        }
      }
      return (await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: dpr);
        try {
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          return Uint8List.sublistView(data);
        } finally {
          image.dispose();
        }
      }))!;
    }

    final plain = await capture(false, 0, glass: false);
    for (final dx in [0.0, 8.5, 13.0]) {
      final separate = await capture(false, dx);
      final shared = await capture(true, dx);
      var maxDelta = 0;
      final changed = [0, 0, 0];
      for (var i = 0; i < separate.length; i++) {
        final delta = (separate[i] - shared[i]).abs();
        if (delta > maxDelta) maxDelta = delta;
        if ((plain[i] - shared[i]).abs() > 12) {
          final x = (i ~/ 4 % (320 * dpr).ceil()) / dpr;
          final index = ((x - dx) / 100).floor();
          if (index >= 0 && index < 3) changed[index]++;
        }
      }
      debugPrint('DISJOINT dx=$dx maxDelta=$maxDelta changed=$changed');
      expect(changed, everyElement(greaterThan(100)));
      expect(maxDelta, lessThanOrEqualTo(1));
    }
  });

  testWidgets('painted lens and wallpaper change together in one frame', (
    tester,
  ) async {
    const frost = DropletMaterial(tint: Color(0x22ffffff), blurSigma: 4);
    await tester.runAsync(
      () => DropletSurface.precache(frost, explicitSource: true),
    );
    final key = GlobalKey();
    final color = ValueNotifier(const Color(0xfffe1010));
    addTearDown(color.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 128,
              height: 64,
              child: DropletScene.painted(
                painter: _ColorPainter(color),
                child: const Center(
                  child: RepaintBoundary(
                    child: SizedBox.square(
                      dimension: 48,
                      child: DropletSurface(
                        material: frost,
                        child: SizedBox.expand(),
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
    Future<void> verify(int channel) async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      try {
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        for (final x in [4, 64]) {
          final offset = 4 * (32 * image.width + x);
          final dominant = bytes.getUint8(offset + channel);
          final other = bytes.getUint8(offset + 2 - channel);
          expect(dominant - other, greaterThan(100), reason: 'x=$x');
        }
      } finally {
        image.dispose();
      }
    }

    await verify(0);
    color.value = const Color(0xff1010fe);
    await tester.pump();
    await verify(2);
    await tester.pumpWidget(const SizedBox());
  });
}

class _ColorPainter extends CustomPainter {
  _ColorPainter(this.color) : super(repaint: color);
  final ValueNotifier<Color> color;
  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawColor(color.value, BlendMode.src);
  @override
  bool shouldRepaint(_ColorPainter oldDelegate) => color != oldDelegate.color;
}
