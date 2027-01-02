import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_page_optics.dart'
    show PageWaveSample;

Future<void> pollUntil(
  WidgetTester tester,
  bool Function() ready,
  String reason, {
  int maxIterations = 600,
  Duration timeout = const Duration(seconds: 25),
  Duration step = const Duration(milliseconds: 16),
  Duration delay = const Duration(milliseconds: 5),
  void Function()? onTick,
  void Function()? onTimeout,
  bool checkAfterStep = false,
  String Function()? onFail,
}) async {
  final watch = Stopwatch()..start();
  final tick = onTick ?? () => expect(tester.takeException(), isNull);
  for (var i = 0; i < maxIterations; i++) {
    if (checkAfterStep) {
      if (watch.elapsed >= timeout) break;
    } else {
      tick();
    }
    if (ready()) return;
    if (!checkAfterStep && watch.elapsed > timeout) break;
    await tester.pump(step);
    await tester.runAsync<void>(() => Future<void>.delayed(delay));
    if (checkAfterStep) tick();
  }
  onTimeout?.call();
  fail(onFail != null ? onFail() : reason);
}

Future<Uint8List> readRgba(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Future<Uint8List> captureRgba(
  WidgetTester tester,
  GlobalKey key, {
  double pixelRatio = 1,
  Size? expectedSize,
}) async => (await tester.runAsync<Uint8List>(() async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  try {
    if (expectedSize != null) {
      expect(image.width, expectedSize.width);
      expect(image.height, expectedSize.height);
    }
    return await readRgba(image);
  } finally {
    image.dispose();
  }
}))!;

Future<void> writePngFile(ui.Image image, String path) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File(path).writeAsBytes(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Future<void> savePngIfConfigured(
  ui.Image image,
  String dir,
  String name, {
  String prefix = '',
}) async {
  if (dir.isEmpty) return;
  await Directory(dir).create(recursive: true);
  await writePngFile(image, '$dir/$prefix$name.png');
}

Future<void> captureLayerPng(
  WidgetTester tester,
  Directory? output,
  String name,
  Size viewport,
) async {
  if (output == null) return;
  final layer = tester.binding.renderViews.single.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & viewport);
    try {
      await writePngFile(image, '${output.path}/$name.png');
    } finally {
      image.dispose();
    }
  });
}

Future<ui.Image> loadPngImage(String path) async {
  final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<ui.Image> buildHorizontalPanel(
  List<ui.Image> images, {
  int? width,
  int? height,
}) async {
  final w = width ?? images.first.width;
  final h = height ?? images.first.height;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  for (var i = 0; i < images.length; i++) {
    canvas.drawImage(images[i], Offset((i * w).toDouble(), 0), Paint());
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(w * images.length, h);
  } finally {
    picture.dispose();
  }
}

Future<void> saveHorizontalPanel(
  List<ui.Image> images,
  Future<void> Function(ui.Image) save, {
  int? width,
  int? height,
}) async {
  final panel = await buildHorizontalPanel(
    images,
    width: width,
    height: height,
  );
  try {
    await save(panel);
  } finally {
    panel.dispose();
  }
}

double roundedRectSdf(double x, double y, Rect bounds, List<double> radii) {
  final px = x - bounds.center.dx;
  final py = y - bounds.center.dy;
  final r = px < 0
      ? (py < 0 ? radii[0] : radii[3])
      : (py < 0 ? radii[1] : radii[2]);
  final qx = px.abs() - bounds.width / 2 + r;
  final qy = py.abs() - bounds.height / 2 + r;
  final ox = math.max(qx, 0.0);
  final oy = math.max(qy, 0.0);
  return math.sqrt(ox * ox + oy * oy) + math.min(math.max(qx, qy), 0.0) - r;
}

class PixelDifference {
  PixelDifference({this.countLabel = 'count'});
  final String countLabel;
  final _histogram = List<int>.filled(256, 0);
  int count = 0, total = 0, max = 0, changed = 0;

  void add(int a, int b) {
    final delta = (a - b).abs();
    _histogram[delta]++;
    count++;
    total += delta;
    if (delta > max) max = delta;
    if (delta != 0) changed++;
  }

  double get mae => count == 0 ? 0 : total / count;
  int get p95 {
    var running = 0;
    final target = (count * .95).ceil();
    for (var i = 0; i < _histogram.length; i++) {
      running += _histogram[i];
      if (running >= target) return i;
    }
    throw StateError('Invalid difference histogram');
  }

  @override
  String toString() =>
      '$countLabel=$count changed=$changed mae=$mae p95=$p95 max=$max';
}

PixelDifference cropDifference(
  Uint8List full,
  Uint8List cropped,
  int fullWidth,
  Rect pixelCrop, {
  String countLabel = 'count',
  bool checkCropLength = false,
  String? logLabel,
}) {
  final result = PixelDifference(countLabel: countLabel);
  final left = pixelCrop.left.toInt();
  final top = pixelCrop.top.toInt();
  final width = pixelCrop.width.toInt();
  final height = pixelCrop.height.toInt();
  if (checkCropLength) expect(cropped.length, width * height * 4);
  String? first;
  for (var y = 0; y < height; y++) {
    final fullRow = ((top + y) * fullWidth + left) * 4;
    final cropRow = y * width * 4;
    for (var x = 0; x < width * 4; x++) {
      final a = full[fullRow + x], b = cropped[cropRow + x];
      result.add(a, b);
      if (logLabel != null && a != b && first == null) {
        first = 'crop pixel (${x ~/ 4}, $y) channel ${x % 4}: $a != $b';
      }
    }
  }
  if (logLabel != null) debugPrint('$logLabel $result first=$first');
  return result;
}

({PixelDifference all, PixelDifference inside, PixelDifference outside})
compareRegionPixels(
  Uint8List a,
  Uint8List b,
  int width,
  int height,
  Rect lens,
  double ratio, {
  bool blockAlignOutside = false,
  bool checkLengths = true,
  bool requireNonEmpty = false,
  String countLabel = 'count',
}) {
  if (checkLengths) {
    expect(a.length, width * height * 4);
    expect(b.length, a.length);
  }
  final all = PixelDifference(countLabel: countLabel);
  final inside = PixelDifference(countLabel: countLabel);
  final outside = PixelDifference(countLabel: countLabel);
  // Include a two-output-pixel fringe around the nominal body to tolerate
  // the shape's antialias support. All other scene pixels must be identical.
  var bounds = Rect.fromLTRB(
    lens.left * ratio,
    lens.top * ratio,
    lens.right * ratio,
    lens.bottom * ratio,
  ).inflate(2);
  if (blockAlignOutside) {
    // Apple Silicon Metal 16-px MTLTextureCompressionTypeLossy macroblocks
    // straddling the lens edge can shift up to 15 px outside.
    bounds = Rect.fromLTRB(
      (bounds.left / 16).floor() * 16.0,
      (bounds.top / 16).floor() * 16.0,
      (bounds.right / 16).ceil() * 16.0,
      (bounds.bottom / 16).ceil() * 16.0,
    );
  }
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final hit = bounds.contains(Offset(x + .5, y + .5));
      final start = (y * width + x) * 4;
      for (var c = 0; c < 4; c++) {
        final av = a[start + c], bv = b[start + c];
        all.add(av, bv);
        (hit ? inside : outside).add(av, bv);
      }
    }
  }
  if (requireNonEmpty) {
    expect(inside.count, greaterThan(0));
    expect(outside.count, greaterThan(0));
  }
  return (all: all, inside: inside, outside: outside);
}

void assertSourceTexel(
  ui.Image image,
  Rect region,
  Uint8List pixels,
  Rect lens,
  Offset p,
  Color expected, {
  String? reason,
}) {
  final sx = region.width / lens.width;
  final sy = region.height / lens.height;
  final x = (region.left + (p.dx - lens.left) * sx).floor();
  final y = (region.top + (p.dy - lens.top) * sy).floor();
  expect(x, inInclusiveRange(0, image.width - 1));
  expect(y, inInclusiveRange(0, image.height - 1));
  final i = (y * image.width + x) * 4;
  final argb = expected.toARGB32();
  expect(pixels.sublist(i, i + 4), [
    (argb >> 16) & 255,
    (argb >> 8) & 255,
    argb & 255,
    255,
  ], reason: reason);
}

({int changed, int exterior, double mae}) compareLensRegion(
  Uint8List bent,
  Uint8List flat,
  int width,
  int height,
  Rect bounds,
  double radius, {
  double dpr = 1,
  int exteriorChannels = 3,
}) {
  final inner = RRect.fromRectAndRadius(
    bounds.deflate(2),
    Radius.circular(math.max(0, radius - 2)),
  );
  var changed = 0, exterior = 0, count = 0, sum = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final p = Offset((x + .5) / dpr, (y + .5) / dpr);
      final i = (y * width + x) * 4;
      if (inner.contains(p)) {
        for (var c = 0; c < 3; c++) {
          final delta = (bent[i + c] - flat[i + c]).abs();
          count++;
          sum += delta;
          if (delta > 4) changed++;
        }
      } else if (!bounds.inflate(2).contains(p)) {
        for (var c = 0; c < exteriorChannels; c++) {
          final delta = (bent[i + c] - flat[i + c]).abs();
          if (delta > exterior) exterior = delta;
        }
      }
    }
  }
  expect(count, greaterThan(100));
  return (changed: changed, exterior: exterior, mae: sum / count);
}

class TestPixels {
  const TestPixels(this.width, this.height, this.bytes);
  final int width, height;
  final Uint8List bytes;

  static Future<TestPixels> read(ui.Image image) async =>
      TestPixels(image.width, image.height, await readRgba(image));

  double tap(PagePoint uv, int channel) {
    final x = (uv.x * width - .5).clamp(0.0, width - 1.0);
    final y = (uv.y * height - .5).clamp(0.0, height - 1.0);
    final x0 = x.floor(), y0 = y.floor(), fx = x - x0, fy = y - y0;
    final x1 = math.min(x0 + 1, width - 1), y1 = math.min(y0 + 1, height - 1);
    double at(int a, int b) => bytes[(b * width + a) * 4 + channel].toDouble();
    return (at(x0, y0) * (1 - fx) + at(x1, y0) * fx) * (1 - fy) +
        (at(x0, y1) * (1 - fx) + at(x1, y1) * fx) * fy;
  }

  int changed(
    TestPixels other, {
    Rect? excluding,
    TestPixels? also,
    int left = 8,
    int top = 8,
    int rightMargin = 8,
    int bottomMargin = 8,
  }) {
    expect((width, height), (other.width, other.height));
    if (also != null) expect((width, height), (also.width, also.height));
    bool differs(int i, TestPixels b) {
      var delta = 0;
      for (var c = 0; c < 3; c++) {
        delta += (bytes[i + c] - b.bytes[i + c]).abs();
      }
      return delta > 15;
    }

    var count = 0;
    for (var y = top; y < height - bottomMargin; y++) {
      for (var x = left; x < width - rightMargin; x++) {
        if (excluding?.contains(Offset(x + .5, y + .5)) ?? false) continue;
        final i = (y * width + x) * 4;
        if (differs(i, other) && (also == null || differs(i, also))) count++;
      }
    }
    return count;
  }
}

const _spectralWeights = [
  [.571, 0.0, 0.0],
  [.343, .206, 0.0],
  [.086, .588, .086],
  [0.0, .206, .343],
  [0.0, 0.0, .571],
];

List<double> sampleSpectralLens(
  PageWaveField field,
  PageWaveSample s,
  PageOpticalSource source,
  double Function(PagePoint uv, int c, double nearMix, double farMix)
  readCopy, {
  bool clampToAlpha = true,
}) {
  double tap(double t, int c) => readCopy(
    field.sampleUv(source, (
      x: s.source.x + s.split.x * t,
      y: s.source.y + s.split.y * t,
    )),
    c,
    s.nearMix,
    s.farMix,
  );
  final splitSq =
      (s.split.x * s.split.x + s.split.y * s.split.y) /
      (field.scale * field.scale);
  final alpha = clampToAlpha ? tap(0, 3) : null;
  double channel(int c) {
    if (splitSq < .0625) return tap(0, c);
    var sum = 0.0;
    for (var i = 0; i < 5; i++) {
      sum += tap(i / 2 - 1, c) * _spectralWeights[i][c];
    }
    return alpha == null ? sum : sum.clamp(0.0, alpha);
  }

  return [channel(0), channel(1), channel(2), ?alpha];
}
