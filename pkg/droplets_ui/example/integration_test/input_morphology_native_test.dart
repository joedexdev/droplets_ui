import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/cohesion_painter_probe.dart';
import 'package:droplets_ui/src/controls/droplet_input_geometry.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(240, 48);
const _material = DropletMaterial(tint: Color(0x00FFFFFF));

Future<ui.Image> _image(Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Offset.zero & _size, Paint()..color = color);
  for (var x = 0.0; x < _size.width; x += 12) {
    canvas.drawRect(
      Rect.fromLTWH(x, 0, 2, _size.height),
      Paint()..color = Color.lerp(color, Colors.white, .25)!,
    );
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(240, 48);
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    }))!;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native shared input neck responds to the actual source', (
    tester,
  ) async {
    await tester.runAsync(() => DropletCohesionSurface.precache(_material));
    final warm = (await tester.runAsync(() => _image(Colors.red)))!;
    final cool = (await tester.runAsync(() => _image(Colors.blue)))!;
    final key = GlobalKey();
    final g = DropletInputGeometry(
      size: _size,
      apart: .85,
      closing: 0,
      direction: TextDirection.ltr,
      shape: const StadiumBorder(),
    ).geometry;
    Widget host(ui.Image image) => MaterialApp(
      home: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox.fromSize(
            size: _size,
            child: ColoredBox(
              color: Colors.black,
              child: DropletCohesionSurface(
                outputSize: _size,
                geometry: g,
                source: DropletImageSource(image),
                material: _material,
              ),
            ),
          ),
        ),
      ),
    );
    try {
      await tester.pumpWidget(host(warm));
      await tester.pumpAndSettle();
      final a = await _capture(tester, key);
      await tester.pumpWidget(host(cool));
      await tester.pumpAndSettle();
      final b = await _capture(tester, key);
      var witnesses = 0;
      for (var x = 0; x < 240; x++) {
        final p = Offset(x + .5, 24.5);
        if (g.shapes.every((s) => s.distanceTo(p) > .3) &&
            g.distanceTo(p) < -.5) {
          final i = (24 * 240 + x) * 4;
          expect(a[i] - b[i], greaterThan(30));
          expect(b[i + 2] - a[i + 2], greaterThan(30));
          witnesses++;
        }
      }
      expect(witnesses, greaterThan(0));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      warm.dispose();
      cool.dispose();
    }
  });

  testWidgets('native field uses one optical sampler across split and merge', (
    tester,
  ) async {
    await tester.runAsync(() => DropletCohesionSurface.precache(_material));
    final image = (await tester.runAsync(() => _image(Colors.blue)))!;
    final controller = TextEditingController();
    Widget host() => MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 240,
            child: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: DropletTextField(
                source: DropletImageSource(image),
                material: _material,
                controller: controller,
              ),
            ),
          ),
        ),
      ),
    );
    DropletCohesionSurface surface() => tester.widget<DropletCohesionSurface>(
      find.byType(DropletCohesionSurface),
    );
    try {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(surface().geometry.shapes, hasLength(1));
      final editor = tester.state(find.byType(EditableText));
      controller.text = 'hello';
      await tester.pumpAndSettle();
      expect(surface().geometry.shapes, hasLength(2));
      expect(surface().source.image, same(image));
      final body = surface().geometry.shapes.first.bounds;
      final drop = surface().geometry.shapes.last.bounds;
      expect(drop.left - body.right, closeTo(drop.height * .25, .001));
      expect(
        find.descendant(
          of: find.byType(DropletCohesionSurface),
          matching: find.byWidgetPredicate(
            (w) => w is CustomPaint && isActualCohesionPainter(w.painter),
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
      expect(surface().geometry.shapes, hasLength(1));
      expect(tester.state(find.byType(EditableText)), same(editor));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      image.dispose();
    }
  });
}
