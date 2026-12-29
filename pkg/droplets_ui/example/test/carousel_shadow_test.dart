import 'dart:ui' as ui;

import 'package:droplets_ui_example/catalog_variants/carousel_demo_support.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('exterior control shadow never leaks inside the control', (
    tester,
  ) async {
    final bytes = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, 80, 80),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      // The control interior is solid green; the shadow is painted over it in
      // foreground, as CarouselDemoExteriorShadow does.
      const face = ui.Rect.fromLTWH(20, 20, 40, 40);
      canvas.drawRect(face, ui.Paint()..color = const ui.Color(0xFF00FF00));
      canvas.save();
      canvas.translate(face.left, face.top);
      paintCarouselExteriorShadow(
        canvas,
        face.size,
        color: const ui.Color(0xFF000000),
        circle: false,
        radius: 0,
      );
      canvas.restore();
      final image = recorder.endRecording().toImageSync(80, 80);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data;
    });
    expect(bytes, isNotNull);
    List<int> rgba(int x, int y) {
      final i = (y * 80 + x) * 4;
      return [for (var k = 0; k < 4; k++) bytes!.getUint8(i + k)];
    }

    // Interior stays pure green: BlurStyle.outer must not touch the shape.
    expect(rgba(40, 40), [0, 255, 0, 255]);
    expect(rgba(22, 22), [0, 255, 0, 255]);
    // Exterior just below the control carries the soft shadow.
    final below = rgba(40, 64);
    expect(below[1], lessThan(255));
    expect(below[3], 255);
  });
}
