import 'dart:math' as math;
import 'dart:ui' show Rect;

const atlasMaxDimension = 4096;
const atlasMaxPixels = 4000000;

typedef AtlasExtent = ({int width, int height});
typedef AtlasLayout = ({int width, int height, List<Rect> tiles});

/// Keeps an optimal horizontal strip. For uneven or wide batches, try shelves
/// along each axis, ordered by decreasing thickness. This is a bounded search,
/// not an exhaustive packing solver. The renderer accepts at most 64 tiles.
AtlasLayout layoutAtlas(List<AtlasExtent> sizes) {
  if (sizes.isEmpty) throw ArgumentError.value(sizes, 'sizes');
  var area = 0, width = 0, height = 0;
  for (final size in sizes) {
    if (size.width <= 0 || size.height <= 0) {
      throw ArgumentError.value(size, 'sizes');
    }
    if (size.width > atlasMaxDimension || size.height > atlasMaxDimension) {
      throw UnsupportedError('Lens exceeds the atlas dimension limit');
    }
    width += size.width;
    height = math.max(height, size.height);
    area += size.width * size.height;
  }
  if (area > atlasMaxPixels) {
    throw UnsupportedError('Atlas exceeds the 4M pixel budget');
  }

  AtlasLayout? best;
  var limit = atlasMaxPixels + 1;
  if (width <= atlasMaxDimension && width * height < limit) {
    var x = 0.0;
    final tiles = <Rect>[];
    for (final size in sizes) {
      tiles.add(
        Rect.fromLTWH(x, 0, size.width.toDouble(), size.height.toDouble()),
      );
      x += size.width;
    }
    best = (
      width: width,
      height: height,
      tiles: List<Rect>.unmodifiable(tiles),
    );
    limit = width * height;
    if (limit == area) return best;
  }

  final count = sizes.length;
  final order = List.generate(count, (i) => i);
  final used = List.filled(count, 0);
  final start = List.filled(count, 0);
  final xs = List.filled(count, 0);
  final ys = List.filled(count, 0);
  for (final vertical in [false, true]) {
    int length(int i) => vertical ? sizes[i].height : sizes[i].width;
    int thickness(int i) => vertical ? sizes[i].width : sizes[i].height;
    order.sort((a, b) {
      final byThickness = thickness(b).compareTo(thickness(a));
      if (byThickness != 0) return byThickness;
      final byLength = length(b).compareTo(length(a));
      return byLength != 0 ? byLength : a.compareTo(b);
    });
    // Prefixes align the first shelf with whole tiles, including repeated
    // sizes. Also try the hardware bound and a roughly square texture.
    final candidates = <int>{atlasMaxDimension, math.sqrt(area).ceil()};
    var prefix = 0;
    for (final i in order) {
      prefix += length(i);
      if (prefix > atlasMaxDimension) break;
      candidates.add(prefix);
    }
    candidate:
    for (final capacity in candidates) {
      var rows = 0, span = 0, depth = 0;
      for (final i in order) {
        final extent = length(i);
        if (extent > capacity) continue candidate;
        var row = 0;
        while (row < rows && used[row] + extent > capacity) {
          row++;
        }
        if (row == rows) {
          used[row] = 0;
          start[row] = depth;
          depth += thickness(i);
          if (depth > atlasMaxDimension) continue candidate;
          rows++;
        }
        xs[i] = vertical ? start[row] : used[row];
        ys[i] = vertical ? used[row] : start[row];
        used[row] += extent;
        span = math.max(span, used[row]);
        if (span * depth >= limit) continue candidate;
      }
      limit = span * depth;
      best = (
        width: vertical ? depth : span,
        height: vertical ? span : depth,
        tiles: List<Rect>.unmodifiable([
          for (var i = 0; i < count; i++)
            Rect.fromLTWH(
              xs[i].toDouble(),
              ys[i].toDouble(),
              sizes[i].width.toDouble(),
              sizes[i].height.toDouble(),
            ),
        ]),
      );
      if (limit == area) return best;
    }
  }
  return best ??
      (throw UnsupportedError(
        'No safe atlas layout within 4096 per side and 4M pixels',
      ));
}
