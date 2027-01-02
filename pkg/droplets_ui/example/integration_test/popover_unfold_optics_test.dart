import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

const _material = DropletMaterial(
  tint: Color(0x00000000),
  optics: DropletOptics(light: 0, dispersion: 0),
);

Future<ui.Image> _image() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xffdf321e), BlendMode.src);
  for (var x = 0.0; x < 320; x += 16) {
    canvas.drawRect(
      Rect.fromLTWH(x, 0, 4, 240),
      Paint()..color = const Color(0xfff77925),
    );
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(320, 240);
  } finally {
    picture.dispose();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'optical unfold samples real source, native content is above it, and glass returns after dismissal',
    (tester) async {
      await tester.runAsync<void>(
        () => DropletCohesionSurface.precache(_material),
      );
      final image = (await tester.runAsync(_image))!;
      final controller = MenuController();
      final boundaryKey = GlobalKey();
      const marker = ValueKey('unfold-marker');
      var opens = 0, closes = 0, choices = 0;
      final surface = find.byType(DropletCohesionSurface);
      try {
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: MaterialApp(
              theme: ThemeData(splashFactory: InkRipple.splashFactory),
              home: Scaffold(
                backgroundColor: Colors.black,
                body: Center(
                  child: DropletPopover(
                    controller: controller,
                    material: _material,
                    source: DropletImageSource(image),
                    constraints: const BoxConstraints(maxWidth: 216),
                    onOpen: () => opens++,
                    onClose: () => closes++,
                    builder: (context, menu, child) => TextButton(
                      onPressed: menu.open,
                      child: const Text('Open popover'),
                    ),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          key: marker,
                          width: 20,
                          height: 20,
                          child: ColoredBox(color: Color(0xff00ff00)),
                        ),
                        DropletMenuItemButton(
                          onPressed: () => choices++,
                          child: const Text('Choose'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open popover'));
        var sawCohesion = false;
        for (var i = 0; i < 80; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          if (surface.evaluate().isNotEmpty) {
            final geometry = tester
                .widget<DropletCohesionSurface>(surface)
                .geometry;
            if (geometry.shapes.length == 2 && geometry.smoothness > 0) {
              sawCohesion = true;
              break;
            }
          }
        }
        expect(sawCohesion, isTrue);
        await tester.pumpAndSettle();
        expect(controller.isOpen, isTrue);
        expect(surface, findsOneWidget);
        final geometry = tester
            .widget<DropletCohesionSurface>(surface)
            .geometry;
        expect(geometry.shapes, hasLength(1));
        final panel = geometry.shapes.single.bounds.shift(
          tester.getTopLeft(surface),
        );
        final markerCenter = tester.getCenter(find.byKey(marker));
        final sample = Offset(panel.left + 14, panel.center.dy);
        final pixels = (await tester.runAsync(() async {
          final boundary =
              boundaryKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final captured = await boundary.toImage(pixelRatio: 1);
          try {
            final data = (await captured.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            List<int> rgb(Offset p) {
              final point = boundary.globalToLocal(p);
              final i =
                  (point.dy.floor() * captured.width + point.dx.floor()) * 4;
              return [
                data.getUint8(i),
                data.getUint8(i + 1),
                data.getUint8(i + 2),
              ];
            }

            return [rgb(sample), rgb(markerCenter)];
          } finally {
            captured.dispose();
          }
        }))!;
        expect(
          pixels[0][0],
          greaterThan(pixels[0][1] + 60),
          reason: 'Transparent glass must sample the explicit red source, not the black page.',
        );
        expect(
          pixels[1][1],
          greaterThan(pixels[1][0] + 100),
          reason: 'The native overlay foreground must paint above the passive optical body.',
        );

        await tester.tap(find.text('Choose'));
        await tester.pump();
        expect(choices, 1);
        expect(controller.isOpen, isFalse);
        expect(
          surface,
          findsOneWidget,
          reason: 'Glass returns after native content closes.',
        );
        await tester.pump(const Duration(milliseconds: 160));
        controller.open();
        await tester.pumpAndSettle();
        expect(controller.isOpen, isTrue);
        expect(surface, findsOneWidget);
        controller.close();
        await tester.pumpAndSettle();
        expect(surface, findsNothing);
        expect(opens, 2);
        expect(closes, 2);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        image.dispose();
      }
    },
  );
}
