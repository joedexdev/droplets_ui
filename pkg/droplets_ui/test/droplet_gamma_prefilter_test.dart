import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:droplets_ui/src/foundation/droplet_prefilter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'gamma blur caches distinct powers and retains alpha-weighted pixels',
    () async {
      await warmUpPrefilterGamma();
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawColor(const ui.Color(0xff000000), ui.BlendMode.src);
      canvas.drawRect(
        const ui.Rect.fromLTWH(64, 0, 64, 64),
        ui.Paint()..color = const ui.Color(0xffffffff),
      );
      final picture = recorder.endRecording();
      final source = await picture.toImage(128, 64);
      picture.dispose();
      final decoded = <double>[];
      final leases = <SharedExplicitBlur>[];
      for (final gamma in [0.8, 1.0, 1.4]) {
        final lease = SharedExplicitBlur.acquire(
          source,
          source,
          8,
          8,
          gamma: gamma,
        )!;
        leases.add(lease);
        final bytes = (await lease.image.toByteData())!;
        // Average the two symmetric centre pixels so raster alignment cannot
        // choose which side of the black/white boundary this test measures.
        double center(int x) {
          final offset = (32 * lease.image.width + x) * 4;
          final alpha = bytes.getUint8(offset + 3) / 255;
          expect(alpha, closeTo(1, .01));
          return math
              .pow(bytes.getUint8(offset) / 255 / alpha, 1 / gamma)
              .toDouble();
        }

        decoded.add((center(63) + center(64)) / 2);
      }
      expect(decoded[1], closeTo(.5, .025));
      expect(decoded[0], lessThan(decoded[1] - .04));
      expect(decoded[2], greaterThan(decoded[1] + .07));
      final same = SharedExplicitBlur.acquire(
        source,
        source,
        8,
        8,
        gamma: 1.4,
      )!;
      expect(identical(same.image, leases.last.image), isTrue);
      expect(identical(leases.first.image, leases.last.image), isFalse);
      same.release();
      for (final lease in leases) {
        lease.release();
      }
      source.dispose();
    },
  );

  test(
    'gamma is part of cache identity and invalid powers fail closed',
    () async {
      expect(prefilterSigmaKey(10, 10), prefilterSigmaKey(10, 10, gamma: 1));
      expect(
        prefilterSigmaKey(10, 10, gamma: .8),
        isNot(prefilterSigmaKey(10, 10, gamma: 1.4)),
      );
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
          .drawColor(const ui.Color(0xff808080), ui.BlendMode.src);
      final picture = recorder.endRecording();
      final source = await picture.toImage(32, 32);
      picture.dispose();
      for (final gamma in [0.0, -1.0, double.nan, double.infinity]) {
        expect(createPrefilteredBlurImage(source, 4, 4, gamma: gamma), isNull);
      }
      source.dispose();
    },
  );
}
