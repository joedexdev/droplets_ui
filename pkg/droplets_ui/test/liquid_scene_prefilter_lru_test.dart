import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';

ui.Image _sourceImage() {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFF335577), ui.BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return picture.toImageSync(64, 64);
  } finally {
    picture.dispose();
  }
}

DropletSceneFrame _frame(ui.Image image) => DropletSceneFrame(
  image,
  const ui.Size(64, 64),
  RenderRepaintBoundary(),
  null,
  () {},
);

const _sigmas = [1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 4.5];

void main() {
  testWidgets('eight distinct sigmas stay cached without thrashing', (
    tester,
  ) async {
    final source = _sourceImage();
    final frame = _frame(source);
    addTearDown(() {
      frame.disposePrefiltered();
      source.dispose();
    });

    final first = [
      for (final sigma in _sigmas) frame.prefilteredForSigma(sigma),
    ];
    for (final image in first) {
      expect(image, isNotNull);
      expect(image!.debugDisposed, isFalse);
    }
    expect(first.toSet().length, _sigmas.length);

    for (var i = 0; i < _sigmas.length; i++) {
      expect(frame.prefilteredForSigma(_sigmas[i]), same(first[i]));
      expect(first[i]!.debugDisposed, isFalse);
    }
  });

  testWidgets('touching the oldest entry evicts the second-oldest entry', (
    tester,
  ) async {
    final source = _sourceImage();
    final frame = _frame(source);
    addTearDown(() {
      frame.disposePrefiltered();
      source.dispose();
    });

    final images = [
      for (final sigma in _sigmas) frame.prefilteredForSigma(sigma)!,
    ];

    // Refresh the oldest entry; it must survive the next insertion.
    expect(frame.prefilteredForSigma(_sigmas.first), same(images.first));
    final ninth = frame.prefilteredForSigma(5.0);
    expect(ninth, isNotNull);
    expect(ninth, isNot(same(images.last)));

    expect(
      images[1].debugDisposed,
      isTrue,
      reason: 'the least recently used entry (second-oldest) is evicted',
    );
    for (var i = 0; i < images.length; i++) {
      if (i == 1) continue;
      expect(images[i].debugDisposed, isFalse, reason: 'entry $i stays cached');
    }
    expect(ninth!.debugDisposed, isFalse);
    expect(frame.prefilteredForSigma(_sigmas.first), same(images.first));
  });

  testWidgets('disposePrefiltered disposes all retained images', (
    tester,
  ) async {
    final source = _sourceImage();
    final frame = _frame(source);
    addTearDown(() {
      frame.disposePrefiltered();
      source.dispose();
    });

    final images = [
      for (final sigma in _sigmas) frame.prefilteredForSigma(sigma)!,
    ];
    // Refresh one entry so disposal covers re-ordered entries as well.
    expect(frame.prefilteredForSigma(_sigmas.first), same(images.first));
    for (final image in images) {
      expect(image.debugDisposed, isFalse);
    }

    frame.disposePrefiltered();

    for (final image in images) {
      expect(image.debugDisposed, isTrue);
    }
    expect(source.debugDisposed, isFalse);
  });
}
