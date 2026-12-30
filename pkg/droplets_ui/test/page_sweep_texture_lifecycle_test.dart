import 'dart:ui' as ui;

import 'package:droplets_ui/src/foundation/droplet_page_optics.dart';
import 'package:droplets_ui/src/foundation/droplet_sweep_textures.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _image(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xff357a91), ui.BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  PageWaveField field() => PageWaveField(
    width: 64,
    height: 64,
    origin: (x: 32, y: 32),
    from: PageWaveFrom.center,
  );

  test(
    'cancelled preparation preserves caller ownership and is single use',
    () async {
      final image = await _image(64, 64);
      final cancellation = PageSweepPreparation()..cancel();
      expect(
        await PageSweepTextures.prepare(
          field: field(),
          newPage: image,
          cancellation: cancellation,
        ),
        isNull,
      );
      expect(image.debugDisposed, isFalse);
      await expectLater(
        PageSweepTextures.prepare(
          field: field(),
          newPage: image,
          cancellation: cancellation,
        ),
        throwsStateError,
      );
      image.dispose();
    },
  );

  test(
    'rejects dimension and budget mismatches without consuming caller handles',
    () async {
      final image = await _image(64, 64);
      final mismatch = await _image(63, 64);
      for (final budget in [0, 1, pageMaxSourcePixels + 1]) {
        await expectLater(
          PageSweepTextures.prepare(
            field: field(),
            newPage: image,
            cancellation: PageSweepPreparation(),
            maxTrackedPixels: budget,
          ),
          throwsArgumentError,
        );
      }
      await expectLater(
        PageSweepTextures.prepare(
          field: field(),
          newPage: image,
          oldPage: mismatch,
          cancellation: PageSweepPreparation(),
        ),
        throwsArgumentError,
      );
      expect(image.debugDisposed, isFalse);
      expect(mismatch.debugDisposed, isFalse);
      image.dispose();
      mismatch.dispose();
    },
  );

  test(
    'prepared texture clones retain independently and dispose idempotently',
    () async {
      final image = await _image(64, 64);
      final future = PageSweepTextures.prepare(
        field: field(),
        newPage: image,
        cancellation: PageSweepPreparation(),
      );
      image.dispose(); // prepare must retain its source before its first await.
      final textures = await future;
      expect(textures, isNotNull);
      expect(textures!.matches(field()), isTrue);
      final clone = textures.newPage.clone();
      expect(clone.sharp.isCloneOf(textures.newPage.sharp), isTrue);
      textures.dispose();
      textures.dispose();
      expect(textures.matches(field()), isFalse);
      expect(clone.sharp.debugDisposed, isFalse);
      final pixels = await clone.sharp.toByteData();
      expect(pixels, isNotNull);
      clone.dispose();
      clone.dispose();
      expect(clone.disposed, isTrue);
      expect(() => clone.clone(), throwsStateError);
    },
  );
}
