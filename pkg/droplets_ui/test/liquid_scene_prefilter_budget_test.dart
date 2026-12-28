import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_prefilter.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';
import 'package:droplets_ui/src/foundation/droplet_scene_capture_plan.dart';

ui.Image _sourceImage(int width, int height) {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF335577), ui.BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return picture.toImageSync(width, height);
  } finally {
    picture.dispose();
  }
}

DropletSceneFrame _frame(
  ui.Image image,
  int logicalExtent, {
  required int cacheBytes,
}) => DropletSceneFrame(
  image,
  ui.Size(logicalExtent.toDouble(), logicalExtent.toDouble()),
  RenderRepaintBoundary(),
  null,
  () {},
  prefilterCacheBytes: cacheBytes,
);

void main() {
  testWidgets('scene prefilter cache bounds bytes and keeps LRU order', (
    tester,
  ) async {
    final source = _sourceImage(64, 64);
    const entryBytes = 64 * 64 * 4;
    final frame = _frame(source, 64, cacheBytes: entryBytes * 2);
    addTearDown(() {
      frame.disposePrefiltered();
      source.dispose();
    });

    final first = frame.prefilteredForSigma(1)!;
    final second = frame.prefilteredForSigma(2)!;
    expect(frame.prefilteredForSigma(1), same(first));
    final third = frame.prefilteredForSigma(3)!;

    expect(third.debugDisposed, isFalse);
    expect(first.debugDisposed, isFalse, reason: 'refreshed entry stays');
    expect(second.debugDisposed, isTrue, reason: 'LRU entry is evicted');
    expect(frame.prefilteredForSigma(1), same(first));
  });

  testWidgets('oversized current entry neither thrashes nor leaks', (
    tester,
  ) async {
    final source = _sourceImage(128, 128);
    // Two 64x64 regular entries fit (2 * 16 KiB); a 128x128 entry is 64 KiB.
    final frame = _frame(source, 128, cacheBytes: 40 * 1024);
    addTearDown(() {
      frame.disposePrefiltered();
      source.dispose();
    });

    final regularA = frame.prefilteredForSigma(10)!;
    final regularB = frame.prefilteredForSigma(11)!;
    final oversizedA = frame.prefilteredForSigma(1)!;
    expect(oversizedA.width, 128);
    expect(frame.prefilteredForSigma(1), same(oversizedA));
    expect(frame.prefilteredForSigma(10), same(regularA));
    expect(frame.prefilteredForSigma(11), same(regularB));

    final oversizedB = frame.prefilteredForSigma(2)!;
    expect(oversizedB, isNot(same(oversizedA)));
    expect(oversizedA.debugDisposed, isTrue);
    expect(oversizedB.debugDisposed, isFalse);
    expect(regularA.debugDisposed, isFalse);
    expect(regularB.debugDisposed, isFalse);
    expect(frame.prefilteredForSigma(2), same(oversizedB));
    expect(frame.prefilteredForSigma(10), same(regularA));

    frame.disposePrefiltered();
    expect(oversizedB.debugDisposed, isTrue);
    expect(regularA.debugDisposed, isTrue);
    expect(regularB.debugDisposed, isTrue);
    expect(source.debugDisposed, isFalse);
  });

  testWidgets('shared explicit blur coalesces sigma bins and guards release', (
    tester,
  ) async {
    final source = _sourceImage(64, 64);
    addTearDown(source.dispose);

    final first = SharedExplicitBlur.acquire(source, source, 4.0, 4.0)!;
    final sibling = SharedExplicitBlur.acquire(source, source, 4.1, 4.0)!;
    expect(sibling, same(first));
    expect(sibling.image, same(first.image));

    first.release();
    expect(first.image.debugDisposed, isFalse);
    sibling.release();
    expect(first.image.debugDisposed, isTrue);
    sibling.release(); // Stale extra release is harmless.
    expect(first.image.debugDisposed, isTrue);
  });

  testWidgets(
    'active explicit leases above 8 MiB never duplicate a live blur',
    (tester) async {
      final sources = [
        _sourceImage(1024, 1024),
        _sourceImage(1024, 1024),
        _sourceImage(1024, 1024),
      ];
      addTearDown(() {
        for (final source in sources) {
          source.dispose();
        }
      });

      final regularA = SharedExplicitBlur.acquire(
        sources[0],
        sources[0],
        1,
        1,
      )!;
      final regularB = SharedExplicitBlur.acquire(
        sources[1],
        sources[1],
        1,
        1,
      )!;
      final overflowA = SharedExplicitBlur.acquire(
        sources[2],
        sources[2],
        1,
        1,
      )!;
      final overflowB = SharedExplicitBlur.acquire(
        sources[2],
        sources[2],
        2,
        2,
      )!;
      try {
        expect(overflowB, isNot(same(overflowA)));
        expect(regularA.image.debugDisposed, isFalse);
        expect(regularB.image.debugDisposed, isFalse);
        expect(overflowA.image.debugDisposed, isFalse);
        expect(overflowB.image.debugDisposed, isFalse);
        final replacement = SharedExplicitBlur.acquire(
          sources[2],
          sources[2],
          1,
          1,
        )!;
        expect(
          replacement,
          same(overflowA),
          reason: 'all in-use textures stay shareable until their last release',
        );
        replacement.release();
      } finally {
        overflowA.release();
        expect(overflowA.image.debugDisposed, isTrue);
        expect(overflowB.image.debugDisposed, isFalse);
        overflowB.release();
        regularA.release();
        regularB.release();
      }
      expect(regularA.image.debugDisposed, isTrue);
      expect(regularB.image.debugDisposed, isTrue);
      expect(overflowB.image.debugDisposed, isTrue);
    },
  );

  testWidgets('quarter-texel bins respect resolution boundaries', (
    tester,
  ) async {
    final source = _sourceImage(128, 128);
    final frame = _frame(source, 128, cacheBytes: 1 << 20);
    addTearDown(() {
      frame.disposePrefiltered();
      source.dispose();
    });
    expect(frame.prefilteredForSigma(9.99)!.width, 128);
    expect(frame.prefilteredForSigma(10)!.width, 64);
    expect(frame.prefilteredForSigma(23.99)!.width, 64);
    expect(frame.prefilteredForSigma(24)!.width, 32);
  });

  test('capture planners apply optional RGBA byte ceilings', () {
    final plan = SceneFullCapturePlan.tryCreate(
      const ui.Size(20, 20),
      1,
      maxPixels: 400,
      maxBytes: 400,
    )!;
    expect(plan.pixelSize, const ui.Size(10, 10));
    expect(plan.maxPixels, 400);
    expect(plan.maxBytes, 400);
    expect(plan.estimatedRgbaBytes, 400);
    expect(plan.matches(const ui.Size(20, 20), 1, 400, maxBytes: 400), isTrue);
    expect(plan.matches(const ui.Size(20, 20), 1, 400), isFalse);
    expect(
      SceneFullCapturePlan.tryCreate(
        const ui.Size(20, 20),
        1,
        maxPixels: 400,
        maxBytes: 3,
      ),
      isNull,
    );
    expect(
      SceneCaptureGrid.tryCreate(
        const ui.Size(10, 10),
        1,
        maxPixels: 100,
        maxBytes: 399,
      ),
      isNull,
    );
    expect(
      SceneCaptureGrid.tryCreate(
        const ui.Size(10, 10),
        1,
        maxPixels: 100,
        maxBytes: 400,
      )!.pixelSize,
      const ui.Size(10, 10),
    );
    final diagnostic = plan.diagnosticSnapshot();
    expect(diagnostic['maxBytes'], 400);
    expect(diagnostic['effectivePixelBudget'], 100);
  });
}
