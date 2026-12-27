import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui_gpu/src/atlas_layout.dart';

const int _maxDimension = 4096;
const int _maxPixels = 4000000;

({int width, int height, List<Rect> tiles}) _checkedLayout(
  List<({int width, int height})> sizes,
) {
  final result = layoutAtlas(sizes);
  expect(result.width, inInclusiveRange(1, _maxDimension));
  expect(result.height, inInclusiveRange(1, _maxDimension));
  expect(result.width * result.height, lessThanOrEqualTo(_maxPixels));
  expect(result.tiles, hasLength(sizes.length));
  var totalArea = 0;
  for (var i = 0; i < sizes.length; i++) {
    final size = sizes[i], tile = result.tiles[i];
    expect(tile.left, isNonNegative);
    expect(tile.top, isNonNegative);
    expect(tile.left, tile.left.roundToDouble());
    expect(tile.top, tile.top.roundToDouble());
    expect(tile.width, size.width.toDouble(), reason: 'width $i');
    expect(tile.height, size.height.toDouble(), reason: 'height $i');
    expect(tile.right, lessThanOrEqualTo(result.width.toDouble()));
    expect(tile.bottom, lessThanOrEqualTo(result.height.toDouble()));
    totalArea += size.width * size.height;
    for (var j = 0; j < i; j++) {
      final other = result.tiles[j];
      final overlaps =
          tile.left < other.right &&
          tile.right > other.left &&
          tile.top < other.bottom &&
          tile.bottom > other.top;
      expect(overlaps, isFalse, reason: 'tile $i overlaps tile $j');
    }
  }
  expect(result.width * result.height, greaterThanOrEqualTo(totalArea));
  return result;
}

void main() {
  test('single tile and equal-height strip stay unchanged', () {
    final single = _checkedLayout([(width: 120, height: 80)]);
    expect(single.width, 120);
    expect(single.height, 80);
    expect(single.tiles, [const Rect.fromLTWH(0, 0, 120, 80)]);

    final equal = _checkedLayout([
      (width: 70, height: 40),
      (width: 130, height: 40),
      (width: 50, height: 40),
    ]);
    expect(equal.width, 250);
    expect(equal.height, 40);
    expect(equal.tiles, const [
      Rect.fromLTWH(0, 0, 70, 40),
      Rect.fromLTWH(70, 0, 130, 40),
      Rect.fromLTWH(200, 0, 50, 40),
    ]);
  });

  test('optimal strip is preserved even when heights differ', () {
    // The two tiles cannot share a row or a column without a 300x200 box.
    final result = _checkedLayout([
      (width: 200, height: 100),
      (width: 100, height: 200),
    ]);
    expect(result.width, 300);
    expect(result.height, 200);
    expect(result.tiles, const [
      Rect.fromLTWH(0, 0, 200, 100),
      Rect.fromLTWH(200, 0, 100, 200),
    ]);
  });

  test('mixed sizes pack more tightly than the horizontal strip', () {
    final sizes = [
      (width: 100, height: 100),
      (width: 100, height: 50),
      (width: 100, height: 50),
    ];
    final result = _checkedLayout(sizes);
    expect(result.width * result.height, 20000);
    expect(result.width * result.height, lessThan(300 * 100));
  });

  test('mixed sizes reduce padded area and preserve request order', () {
    final sizes = [
      (width: 140, height: 40),
      (width: 50, height: 120),
      (width: 120, height: 100),
      (width: 70, height: 80),
      (width: 90, height: 60),
      (width: 60, height: 60),
    ];
    final result = _checkedLayout(sizes);
    final stripArea =
        sizes.fold(0, (sum, s) => sum + s.width) *
        sizes.map((s) => s.height).reduce((a, b) => a > b ? a : b);
    expect(result.width * result.height, lessThan(stripArea));
  });

  test('layout is deterministic', () {
    final sizes = [
      for (var i = 0; i < 20; i++)
        (width: 90 + (i * 17) % 80, height: 55 + (i * 23) % 70),
    ];
    final first = layoutAtlas(sizes);
    final second = layoutAtlas(sizes);
    expect(second.width, first.width);
    expect(second.height, first.height);
    expect(second.tiles, first.tiles);
  });

  test('seeded random mixed-size batches stay exact, ordered and disjoint', () {
    for (var count = 1; count <= 64; count++) {
      final random = math.Random(0x5eed + count);
      final sizes = [
        for (var i = 0; i < count; i++)
          (width: 1 + random.nextInt(64), height: 1 + random.nextInt(64)),
      ];
      final result = _checkedLayout(sizes);
      final repeated = layoutAtlas(sizes);
      expect(repeated.width, result.width, reason: 'batch $count width');
      expect(repeated.height, result.height, reason: 'batch $count height');
      expect(repeated.tiles, result.tiles, reason: 'batch $count tiles');
    }
  });

  test('64 wide lenses wrap into multi-row shelves within bounds', () {
    const tile = (width: 200, height: 100);
    final sizes = List.filled(64, tile);
    final stripWidth = sizes.fold<int>(0, (sum, size) => sum + size.width);
    expect(stripWidth, 12800);
    expect(stripWidth, greaterThan(_maxDimension));
    final result = _checkedLayout(sizes);
    expect(result.width, lessThanOrEqualTo(_maxDimension));
    expect(result.height, lessThanOrEqualTo(_maxDimension));
    expect(result.width * result.height, lessThanOrEqualTo(_maxPixels));
    expect(result.height, greaterThan(tile.height));
    expect(
      result.tiles.map((tile) => tile.top).toSet().length,
      greaterThan(1),
      reason: 'wide lenses must span multiple rows',
    );
  });

  test('vertical shelves beat the strip for tall narrow tiles', () {
    final sizes = [
      (width: 40, height: 200),
      (width: 40, height: 200),
      (width: 25, height: 400),
    ];
    final stripWidth = sizes.fold<int>(0, (sum, size) => sum + size.width);
    expect(stripWidth, 105);
    final result = _checkedLayout(sizes);
    expect(result.width, 65);
    expect(result.height, 400);
    expect(result.tiles, const [
      Rect.fromLTWH(0, 0, 40, 200),
      Rect.fromLTWH(0, 200, 40, 200),
      Rect.fromLTWH(40, 0, 25, 400),
    ]);
    expect(result.width * result.height, 26000);
    expect(result.width * result.height, lessThan(stripWidth * 400));
  });

  test('64 wider repeated lenses fit under 4096 and 4M pixels', () {
    for (final size in [(width: 300, height: 200), (width: 320, height: 160)]) {
      final sizes = List.filled(64, size);
      final result = _checkedLayout(sizes);
      expect(result.tiles, hasLength(64));
      expect(result.width, lessThanOrEqualTo(_maxDimension));
      expect(result.height, lessThanOrEqualTo(_maxDimension));
      expect(result.width * result.height, lessThanOrEqualTo(_maxPixels));
      expect(
        result.width * result.height,
        lessThan(64 * size.width * size.width),
      );
    }
  });

  test('64 mixed wider lenses fit under 4096 and 4M pixels', () {
    final sizes = [
      for (var i = 0; i < 64; i++)
        (width: 280 + (i % 7) * 10, height: 170 + (i % 4) * 10),
    ];
    final totalArea = sizes.fold(0, (sum, s) => sum + s.width * s.height);
    expect(totalArea, lessThanOrEqualTo(_maxPixels));
    final result = _checkedLayout(sizes);
    expect(result.tiles, hasLength(64));
    expect(result.width * result.height, lessThanOrEqualTo(_maxPixels));
  });

  test('rejects empty input and non-positive sizes', () {
    expect(() => layoutAtlas([]), throwsArgumentError);
    expect(() => layoutAtlas([(width: 0, height: 10)]), throwsArgumentError);
    expect(() => layoutAtlas([(width: 10, height: 0)]), throwsArgumentError);
    expect(() => layoutAtlas([(width: -1, height: 10)]), throwsArgumentError);
    expect(() => layoutAtlas([(width: 10, height: -2)]), throwsArgumentError);
    expect(
      () => layoutAtlas([(width: 10, height: 10), (width: 10, height: -1)]),
      throwsArgumentError,
    );
  });

  test('rejects total area above four million pixels', () {
    expect(
      () => layoutAtlas([
        (width: 2000, height: 1001),
        (width: 2000, height: 1001),
      ]),
      throwsUnsupportedError,
    );
    expect(
      () => layoutAtlas([(width: 4096, height: 4096)]),
      throwsUnsupportedError,
    );
  });

  test('throws UnsupportedError when no safe layout fits', () {
    expect(
      () => layoutAtlas([(width: 4097, height: 1)]),
      throwsUnsupportedError,
    );
    expect(
      () => layoutAtlas([(width: 1, height: 4097)]),
      throwsUnsupportedError,
    );
    expect(
      () => layoutAtlas([(width: 4096, height: 977)]),
      throwsUnsupportedError,
    );
    expect(
      () => layoutAtlas([
        (width: 300, height: 200),
        for (var i = 0; i < 63; i++) (width: 310, height: 210),
      ]),
      throwsUnsupportedError,
    );
    // Total area is under 4M, but the 4000-wide column forces both tiles into
    // a 4000x1490 box, which exceeds the pixel budget.
    expect(
      () =>
          layoutAtlas([(width: 4000, height: 500), (width: 2000, height: 990)]),
      throwsUnsupportedError,
    );
  });

  test('accepts conservative edge dimensions', () {
    final fullWidth = _checkedLayout([(width: 4096, height: 976)]);
    expect(fullWidth.width, 4096);
    expect(fullWidth.height, 976);
    expect(fullWidth.width * fullWidth.height, 3997696);

    final fullHeight = _checkedLayout([
      for (var i = 0; i < 4; i++) (width: 200, height: 1024),
    ]);
    expect(fullHeight.width * fullHeight.height, lessThanOrEqualTo(_maxPixels));

    final edgeWide = _checkedLayout([(width: 4096, height: 1)]);
    expect(edgeWide.width, 4096);
    expect(edgeWide.height, 1);
    expect(edgeWide.tiles, [const Rect.fromLTWH(0, 0, 4096, 1)]);

    final edgeTall = _checkedLayout([(width: 1, height: 4096)]);
    expect(edgeTall.width, 1);
    expect(edgeTall.height, 4096);
    expect(edgeTall.tiles, [const Rect.fromLTWH(0, 0, 1, 4096)]);
  });

  test('64-lens heterogeneous packing is bounded and fast', () {
    final random = math.Random(20261227);
    final sizes = [
      for (var i = 0; i < 64; i++)
        (width: 24 + random.nextInt(180), height: 16 + random.nextInt(140)),
    ];
    final totalArea = sizes.fold<int>(0, (sum, s) => sum + s.width * s.height);
    expect(totalArea, lessThanOrEqualTo(_maxPixels));
    final expected = _checkedLayout(sizes);
    const iterations = 20;
    final stopwatch = Stopwatch()..start();
    var last = expected;
    for (var i = 0; i < iterations; i++) {
      last = layoutAtlas(sizes);
    }
    stopwatch.stop();
    final elapsedUs = stopwatch.elapsedMicroseconds;
    debugPrint(
      '64-lens heterogeneous packing: $iterations layouts in $elapsedUs us '
      '(${elapsedUs ~/ iterations} us/layout)',
    );
    expect(last.width, expected.width);
    expect(last.height, expected.height);
    expect(last.tiles, expected.tiles);
    expect(
      elapsedUs,
      lessThan(5000000),
      reason: '64-lens packing took $elapsedUs us for $iterations layouts',
    );
  });
}
