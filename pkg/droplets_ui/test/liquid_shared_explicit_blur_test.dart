import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_prefilter.dart';

Future<ui.Image> _image(
  WidgetTester tester, {
  int width = 64,
  int height = 64,
  Color color = const Color(0xFF335577),
}) async {
  final result = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(color, BlendMode.src);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
  });
  return result!;
}

Widget _host(Widget surface) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(devicePixelRatio: 1),
    child: Center(child: surface),
  ),
);

Widget _surface({required Key key, required DropletImageSource? source}) =>
    SizedBox.fromSize(
      key: key,
      size: const Size(32, 32),
      child: DropletSurface(
        source: source,
        material: const DropletMaterial(tint: Color(0x60FFFFFF), blurSigma: 8),
        renderer: .fallback,
        child: const SizedBox.expand(),
      ),
    );

void main() {
  testWidgets('siblings share a blur and release safely in either order', (
    tester,
  ) async {
    for (final firstReleasesFirst in [true, false]) {
      final source = await _image(tester);
      final firstRetained = source.clone();
      try {
        final first = SharedExplicitBlur.acquire(source, firstRetained, 4, 4)!;
        final second = SharedExplicitBlur.acquire(source, source, 4, 4)!;
        expect(second, same(first));
        expect(second.image, same(first.image));
        expect(first.image.debugDisposed, isFalse);

        final firstLease = firstReleasesFirst ? first : second;
        final lastLease = firstReleasesFirst ? second : first;
        firstLease.release();
        expect(first.image.debugDisposed, isFalse);
        expect(first.image.width, greaterThan(0));
        lastLease.release();
        expect(first.image.debugDisposed, isTrue);

        final reacquired = SharedExplicitBlur.acquire(source, source, 4, 4)!;
        expect(reacquired, isNot(same(first)));
        expect(reacquired.image, isNot(same(first.image)));
        expect(reacquired.image.debugDisposed, isFalse);
        reacquired.release();
        expect(reacquired.image.debugDisposed, isTrue);
      } finally {
        firstRetained.dispose();
        source.dispose();
      }
    }
  });

  testWidgets('differing sigma or source allocates independent blurs', (
    tester,
  ) async {
    final source = await _image(tester);
    final otherSource = await _image(tester, color: const Color(0xFF663311));
    final leases = <SharedExplicitBlur>[];
    try {
      final smallSigma = SharedExplicitBlur.acquire(source, source, 4, 4)!;
      leases.add(smallSigma);
      final largeSigma = SharedExplicitBlur.acquire(source, source, 8, 8)!;
      leases.add(largeSigma);
      final other = SharedExplicitBlur.acquire(otherSource, otherSource, 4, 4)!;
      leases.add(other);

      expect(largeSigma, isNot(same(smallSigma)));
      expect(largeSigma.image, isNot(same(smallSigma.image)));
      expect(other, isNot(same(smallSigma)));
      expect(other.image, isNot(same(smallSigma.image)));
      expect(other.image, isNot(same(largeSigma.image)));
      expect(
        [
          smallSigma,
          largeSigma,
          other,
        ].every((lease) => !lease.image.debugDisposed),
        isTrue,
      );

      smallSigma.release();
      leases.remove(smallSigma);
      expect(smallSigma.image.debugDisposed, isTrue);
      expect(largeSigma.image.debugDisposed, isFalse);
      expect(other.image.debugDisposed, isFalse);

      largeSigma.release();
      leases.remove(largeSigma);
      expect(largeSigma.image.debugDisposed, isTrue);
      expect(other.image.debugDisposed, isFalse);

      other.release();
      leases.remove(other);
      expect(other.image.debugDisposed, isTrue);
    } finally {
      for (final lease in leases) {
        lease.release();
      }
      source.dispose();
      otherSource.dispose();
    }
  });

  testWidgets('replacement keeps the new blur and retires the old lease', (
    tester,
  ) async {
    final source = await _image(tester);
    final leases = <SharedExplicitBlur>[];
    try {
      final oldSiblingA = SharedExplicitBlur.acquire(source, source, 4, 4)!;
      final oldSiblingB = SharedExplicitBlur.acquire(source, source, 4, 4)!;
      final replacement = SharedExplicitBlur.acquire(source, source, 8, 8)!;
      leases.addAll([oldSiblingA, replacement]);
      expect(oldSiblingB, same(oldSiblingA));
      expect(replacement, isNot(same(oldSiblingA)));

      oldSiblingA.release();
      leases.remove(oldSiblingA);
      expect(oldSiblingA.image.debugDisposed, isFalse);
      expect(replacement.image.debugDisposed, isFalse);

      oldSiblingB.release();
      expect(oldSiblingA.image.debugDisposed, isTrue);
      expect(replacement.image.debugDisposed, isFalse);

      final recreated = SharedExplicitBlur.acquire(source, source, 4, 4)!;
      leases.add(recreated);
      expect(recreated, isNot(same(oldSiblingA)));
      expect(recreated.image.debugDisposed, isFalse);

      replacement.release();
      leases.remove(replacement);
      expect(replacement.image.debugDisposed, isTrue);
      expect(recreated.image.debugDisposed, isFalse);

      recreated.release();
      leases.remove(recreated);
      expect(recreated.image.debugDisposed, isTrue);
    } finally {
      for (final lease in leases) {
        lease.release();
      }
      source.dispose();
    }
  });

  testWidgets('DropletSurface tolerates clone and replacement source updates', (
    tester,
  ) async {
    final source = await _image(tester);
    final otherSource = await _image(tester, color: const Color(0xFF663311));
    final clone = source.clone();
    final key = const ValueKey(0);
    try {
      await tester.pumpWidget(
        _host(_surface(key: key, source: DropletImageSource(source))),
      );
      expect(tester.takeException(), isNull);

      // A clone-of update names the same underlying image and must not throw
      // or dispose either caller-owned handle.
      await tester.pumpWidget(
        _host(_surface(key: key, source: DropletImageSource(clone))),
      );
      expect(tester.takeException(), isNull);
      expect(source.debugDisposed, isFalse);
      expect(clone.debugDisposed, isFalse);

      await tester.pumpWidget(
        _host(_surface(key: key, source: DropletImageSource(otherSource))),
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
      expect(source.debugDisposed, isFalse);
      expect(clone.debugDisposed, isFalse);
      expect(otherSource.debugDisposed, isFalse);
    } finally {
      clone.dispose();
      source.dispose();
      otherSource.dispose();
    }
  });
}
