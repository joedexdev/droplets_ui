import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

Future<ui.Image> _source() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint()..isAntiAlias = false;
  for (var y = 0; y < 5; y++) {
    for (var x = 0; x < 7; x++) {
      canvas.drawRect(
        ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
        paint..color = ui.Color.fromARGB(x == 2 ? 128 : 255, x * 30, y * 50, 9),
      );
    }
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(7, 5);
  } finally {
    picture.dispose();
  }
}

Future<List<int>> _pixels(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer
        .asUint8List();

void main() {
  test(
    'viewport preserves exact pixels, orientation and independent ownership',
    () async {
      final image = await _source();
      final bytes = await _pixels(image);
      final copy = await DropletImageSource(image).cropToImage();
      expect(copy.isCloneOf(image), isTrue);
      const area = ui.Rect.fromLTRB(2, 1, 7, 5);
      final crop = await DropletImageSource(image, rect: area).cropToImage();
      image.dispose();
      addTearDown(copy.dispose);
      addTearDown(crop.dispose);
      expect([crop.width, crop.height], [5, 4]);
      expect(await _pixels(crop), [
        for (var y = 1; y < 5; y++)
          ...bytes.sublist((y * 7 + 2) * 4, (y + 1) * 7 * 4),
      ]);
      expect(await _pixels(copy), bytes);
    },
  );

  test(
    'invalid or fractional bounds never silently shift a viewport',
    () async {
      final image = await _source();
      addTearDown(image.dispose);
      for (final rect in [
        ui.Rect.zero,
        const ui.Rect.fromLTRB(-1, 0, 4, 1),
        const ui.Rect.fromLTRB(2, 1, 8, 5),
        const ui.Rect.fromLTRB(.5, 0, 2.5, 2),
        const ui.Rect.fromLTRB(0, 0, 2, 1.25),
        const ui.Rect.fromLTRB(0, double.nan, 2, 2),
      ]) {
        await expectLater(
          DropletImageSource(image, rect: rect).cropToImage(),
          throwsArgumentError,
        );
      }
      expect(image.debugDisposed, isFalse);
    },
  );
}
