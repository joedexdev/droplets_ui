import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

const _clear = LiquidMaterial(tint: Color(0x66E6F2FF));
const _frost = LiquidMaterial(tint: Color(0x55FFFFFF), blurSigma: 8);

Future<ui.Image> _sourceImage(
  WidgetTester tester, {
  int width = 96,
  int height = 96,
  int seed = 0,
}) async {
  final result = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint();
    for (var y = 0; y < height; y += 4) {
      for (var x = 0; x < width; x += 4) {
        paint.color = Color.fromARGB(
          255,
          (x * 7 + seed * 31) % 256,
          (y * 11 + seed * 17) % 256,
          ((x + y) * 13 + seed * 5) % 256,
        );
        canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 4, 4), paint);
      }
    }
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
  });
  return result!;
}

Future<void> _precache(WidgetTester tester) async {
  await tester.runAsync(() async {
    await LiquidSurface.precache(_clear, explicitSource: true);
    await LiquidSurface.precache(_frost, explicitSource: true);
  });
}

// Flutter bundles the tested package's own assets unprefixed, while
// LiquidShaderPrograms addresses them by package key. Mirror the package
// namespace in the generated test asset directory before loading shaders.
void _exposePackageShaderAssets() {
  final assets = Directory('build/unit_test_assets');
  final source = Directory('${assets.path}/shaders');
  final packageDir = Directory('${assets.path}/packages/droplets_ui');
  final target = Directory('${packageDir.path}/shaders');
  if (!source.existsSync() || target.existsSync()) return;
  packageDir.createSync(recursive: true);
  try {
    Link(target.path).createSync('../../shaders');
  } on FileSystemException {
    for (final entity in source.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relative = entity.path.substring(source.path.length + 1);
      final copy = File('${target.path}/$relative');
      copy.parent.createSync(recursive: true);
      entity.copySync(copy.path);
    }
  }
}

Widget _host({
  required Size size,
  required ui.Image image,
  required Rect region,
  required LiquidMaterial material,
  required double radius,
  required double dpr,
  required LiquidQuality quality,
  required GlobalKey liveBoundary,
  required GlobalKey freshBoundary,
  required int freshGeneration,
  bool withFresh = true,
}) {
  Widget surface(Key key) => SizedBox.fromSize(
    size: size,
    child: LiquidSurface(
      key: key,
      source: LiquidImageSource(image, rect: region),
      material: material,
      quality: quality,
      renderer: .explicit,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
      ),
      child: const SizedBox.expand(),
    ),
  );

  return Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(devicePixelRatio: dpr),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              key: liveBoundary,
              child: surface(const ValueKey('surface-live')),
            ),
            if (withFresh)
              RepaintBoundary(
                key: freshBoundary,
                child: surface(ValueKey('surface-fresh-$freshGeneration')),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey boundaryKey) async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final result = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
  return result!;
}

Finder _customPaintFinder(String id) => find.descendant(
  of: find.byKey(ValueKey('surface-$id')),
  matching: find.byType(CustomPaint),
);

ui.FragmentShader _shaderOf(WidgetTester tester, {String id = 'live'}) {
  final paint = tester.widget<CustomPaint>(_customPaintFinder(id).first);
  final dynamic painter = paint.painter;
  expect(painter, isNotNull);
  return painter.shader as ui.FragmentShader;
}

void _corruptTint(ui.FragmentShader shader) {
  shader
    ..setFloat(20, 1)
    ..setFloat(21, 0)
    ..setFloat(22, 0)
    ..setFloat(23, 1);
}

void _restoreTint(ui.FragmentShader shader, Color tint) {
  shader
    ..setFloat(20, tint.r)
    ..setFloat(21, tint.g)
    ..setFloat(22, tint.b)
    ..setFloat(23, tint.a);
}

void _repaintLive(WidgetTester tester) {
  tester
      .renderObject<RenderCustomPaint>(_customPaintFinder('live').first)
      .markNeedsPaint();
}

void main() {
  setUpAll(_exposePackageShaderAssets);

  testWidgets('moving resizing and hitting explicit paints reuse static binds', (
    tester,
  ) async {
    await _precache(tester);
    final source = await _sourceImage(tester);
    var size = const Size(48, 40);
    var region = const Rect.fromLTWH(8, 8, 48, 40);
    var material = _clear;
    var radius = 12.0;
    var dpr = 1.0;
    final liveBoundary = GlobalKey();
    final freshBoundary = GlobalKey();
    var generation = 0;

    Widget tree() => _host(
      size: size,
      image: source,
      region: region,
      material: material,
      radius: radius,
      dpr: dpr,
      quality: LiquidQuality.reference,
      liveBoundary: liveBoundary,
      freshBoundary: freshBoundary,
      freshGeneration: generation,
    );

    Future<void> pumpBoth() async {
      generation++;
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
    }

    Future<void> expectMatchesFresh() async {
      final live = await _pixels(tester, liveBoundary);
      final fresh = await _pixels(tester, freshBoundary);
      expect(listEquals(live, fresh), isTrue);
    }

    try {
      await pumpBoth();
      await expectMatchesFresh();
      var shader = _shaderOf(tester);

      // Re-painting the same region and size must not overwrite static floats.
      _corruptTint(shader);
      _repaintLive(tester);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        listEquals(
          await _pixels(tester, liveBoundary),
          await _pixels(tester, freshBoundary),
        ),
        isFalse,
      );
      _restoreTint(shader, material.tint);
      _repaintLive(tester);
      await tester.pump();
      await expectMatchesFresh();

      // A pure region translation takes the float 4..7 fast path.
      region = const Rect.fromLTWH(20, 14, 48, 40);
      await pumpBoth();
      await expectMatchesFresh();

      _corruptTint(shader);
      region = const Rect.fromLTWH(4, 20, 48, 40);
      await pumpBoth();
      expect(
        listEquals(
          await _pixels(tester, liveBoundary),
          await _pixels(tester, freshBoundary),
        ),
        isFalse,
      );
      _restoreTint(shader, material.tint);
      _repaintLive(tester);
      await tester.pump();
      await expectMatchesFresh();

      // Changing only region width/height still writes floats 4..7 alone.
      _corruptTint(shader);
      region = const Rect.fromLTWH(12, 16, 39, 31);
      await pumpBoth();
      expect(
        listEquals(
          await _pixels(tester, liveBoundary),
          await _pixels(tester, freshBoundary),
        ),
        isFalse,
      );
      _restoreTint(shader, material.tint);
      _repaintLive(tester);
      await tester.pump();
      await expectMatchesFresh();

      // A surface resize changes size and forces a full bind.
      _corruptTint(shader);
      size = const Size(56, 44);
      await pumpBoth();
      await expectMatchesFresh();

      // Static changes each invalidate the cached binding and rebind tint.
      _corruptTint(shader);
      material = _clear.copyWith(tint: const Color(0x77DDF4FF));
      await pumpBoth();
      await expectMatchesFresh();

      _corruptTint(shader);
      radius = 5;
      await pumpBoth();
      await expectMatchesFresh();

      _corruptTint(shader);
      dpr = 1.25;
      await pumpBoth();
      await expectMatchesFresh();

      _corruptTint(shader);
      await tester.pumpWidget(
        _host(
          size: size,
          image: source,
          region: region,
          material: material,
          radius: radius,
          dpr: dpr,
          quality: LiquidQuality.efficient,
          liveBoundary: liveBoundary,
          freshBoundary: freshBoundary,
          freshGeneration: ++generation,
        ),
      );
      expect(tester.takeException(), isNull);
      await expectMatchesFresh();

      // Switching shader programs replaces and disposes the fragment shader.
      final clearShader = _shaderOf(tester);
      _corruptTint(clearShader);
      material = _frost;
      await pumpBoth();
      shader = _shaderOf(tester);
      expect(shader, isNot(same(clearShader)));
      expect(clearShader.debugDisposed, isTrue);
      await expectMatchesFresh();

      // Toggling prefiltered frost back to clear switches shaders and
      // invalidates the retained prefilter binding.
      final frostShader = shader;
      _corruptTint(frostShader);
      material = _clear;
      await pumpBoth();
      expect(frostShader.debugDisposed, isTrue);
      await expectMatchesFresh();

      // Frost uses prefiltered blur; toggling back on must full bind again.
      final nextClearShader = _shaderOf(tester);
      _corruptTint(nextClearShader);
      material = _frost;
      await pumpBoth();
      expect(nextClearShader.debugDisposed, isTrue);
      await expectMatchesFresh();
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
      source.dispose();
    }
  });

  testWidgets('source replacement and clone updates match fresh surfaces', (
    tester,
  ) async {
    await _precache(tester);
    final first = await _sourceImage(tester, seed: 0);
    final second = await _sourceImage(tester, seed: 3);
    var clone = second.clone();
    var image = first;
    var region = const Rect.fromLTWH(8, 8, 48, 40);
    const size = Size(48, 40);
    final liveBoundary = GlobalKey();
    final freshBoundary = GlobalKey();
    var generation = 0;

    Widget tree() => _host(
      size: size,
      image: image,
      region: region,
      material: _clear,
      radius: 12,
      dpr: 1,
      quality: LiquidQuality.reference,
      liveBoundary: liveBoundary,
      freshBoundary: freshBoundary,
      freshGeneration: generation,
    );

    Future<void> pumpBoth() async {
      generation++;
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
    }

    try {
      await pumpBoth();
      expect(
        listEquals(
          await _pixels(tester, liveBoundary),
          await _pixels(tester, freshBoundary),
        ),
        isTrue,
      );

      // Replacing the source invalidates the cached binding and image.
      final shader = _shaderOf(tester);
      _corruptTint(shader);
      image = second;
      await pumpBoth();
      expect(
        listEquals(
          await _pixels(tester, liveBoundary),
          await _pixels(tester, freshBoundary),
        ),
        isTrue,
      );

      // A clone of the same underlying image must not replace the retained
      // image handle or force a new binding; corrupting static floats persists
      // through the clone update.
      _corruptTint(shader);
      image = clone;
      await pumpBoth();
      // The clone update does not change painter inputs enough to repaint by
      // itself; force the paint to observe the retained cache.
      _repaintLive(tester);
      await tester.pump();
      expect(
        listEquals(
          await _pixels(tester, liveBoundary),
          await _pixels(tester, freshBoundary),
        ),
        isFalse,
      );
      _restoreTint(shader, _clear.tint);
      _repaintLive(tester);
      await tester.pump();
      expect(
        listEquals(
          await _pixels(tester, liveBoundary),
          await _pixels(tester, freshBoundary),
        ),
        isTrue,
      );

      // Region changes after a clone update still take the fast binding path.
      _corruptTint(shader);
      region = const Rect.fromLTWH(16, 12, 48, 40);
      await pumpBoth();
      expect(
        listEquals(
          await _pixels(tester, liveBoundary),
          await _pixels(tester, freshBoundary),
        ),
        isFalse,
      );
      _restoreTint(shader, _clear.tint);
      _repaintLive(tester);
      await tester.pump();
      expect(
        listEquals(
          await _pixels(tester, liveBoundary),
          await _pixels(tester, freshBoundary),
        ),
        isTrue,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
      expect(first.debugDisposed, isFalse);
      expect(second.debugDisposed, isFalse);
      expect(clone.debugDisposed, isFalse);
      clone.dispose();
      first.dispose();
      second.dispose();
    }
  });

  testWidgets('prefiltered frost reuses blur across moves and releases it', (
    tester,
  ) async {
    await _precache(tester);
    final source = await _sourceImage(tester);
    final other = await _sourceImage(tester, seed: 5);
    var clone = other.clone();
    var image = source;
    var region = const Rect.fromLTWH(0, 0, 64, 64);
    const size = Size(32, 32);
    final boundary = GlobalKey();
    final created = <ui.Image>[];
    final previous = ui.Image.onCreate;
    ui.Image.onCreate = (image) {
      previous?.call(image);
      if (image.width == 48 && image.height == 48) created.add(image);
    };
    addTearDown(() => ui.Image.onCreate = previous);

    Widget tree() => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: Center(
          child: RepaintBoundary(
            key: boundary,
            child: SizedBox.fromSize(
              size: size,
              child: LiquidSurface(
                key: const ValueKey('surface-live'),
                source: LiquidImageSource(image, rect: region),
                material: _frost,
                quality: LiquidQuality.reference,
                renderer: .explicit,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );

    try {
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(created, hasLength(1));
      final firstBlur = created.single;
      expect(firstBlur.debugDisposed, isFalse);

      // Moving the region position keeps sigma and the shared blur lease.
      // It still takes the region-only fast bind with the prefiltered sampler
      // retained, so corrupted static uniforms persist through the repaint.
      final shader = _shaderOf(tester);
      _corruptTint(shader);
      region = const Rect.fromLTWH(16, 12, 64, 64);
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(created, hasLength(1));
      expect(firstBlur.debugDisposed, isFalse);
      expect(shader.debugDisposed, isFalse);
      final corruptedMove = await _pixels(tester, boundary);
      _restoreTint(shader, _frost.tint);
      _repaintLive(tester);
      await tester.pump();
      final restoredMove = await _pixels(tester, boundary);
      expect(listEquals(corruptedMove, restoredMove), isFalse);

      // A region resize within the same quantized sigma key reuses the blur
      // image and keeps the fast bind path.
      _corruptTint(shader);
      region = const Rect.fromLTWH(16, 12, 64.25, 64);
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(created, hasLength(1));
      expect(firstBlur.debugDisposed, isFalse);
      final corruptedTinyResize = await _pixels(tester, boundary);
      _restoreTint(shader, _frost.tint);
      _repaintLive(tester);
      await tester.pump();
      expect(
        listEquals(corruptedTinyResize, await _pixels(tester, boundary)),
        isFalse,
      );

      // A region resize that changes sigma allocates a new blur and retires
      // the previous lease immediately. The changed blurred image also
      // invalidates the static binding and restores static uniforms.
      _corruptTint(shader);
      region = const Rect.fromLTWH(16, 12, 32, 64);
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(created, hasLength(2));
      expect(firstBlur.debugDisposed, isTrue);
      final secondBlur = created.last;
      expect(secondBlur.debugDisposed, isFalse);
      final resized = await _pixels(tester, boundary);
      _restoreTint(shader, _frost.tint);
      _repaintLive(tester);
      await tester.pump();
      expect(listEquals(resized, await _pixels(tester, boundary)), isTrue);

      // Replacing the source releases the old blur lease and allocates for
      // the new immutable source.
      image = other;
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(created, hasLength(3));
      expect(secondBlur.debugDisposed, isTrue);
      final thirdBlur = created.last;
      expect(thirdBlur.debugDisposed, isFalse);

      // A clone of the same underlying image retains the existing blur.
      image = clone;
      await tester.pumpWidget(tree());
      expect(tester.takeException(), isNull);
      expect(created, hasLength(3));
      expect(thirdBlur.debugDisposed, isFalse);
      expect(source.debugDisposed, isFalse);
      expect(other.debugDisposed, isFalse);
      expect(clone.debugDisposed, isFalse);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
      expect(created.every((image) => image.debugDisposed), isTrue);
      expect(source.debugDisposed, isFalse);
      expect(other.debugDisposed, isFalse);
      expect(clone.debugDisposed, isFalse);
      clone.dispose();
      source.dispose();
      other.dispose();
    }
  });
}
