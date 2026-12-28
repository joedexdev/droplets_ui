import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/src/foundation/droplet_diagnostics.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';
import 'package:droplets_ui/src/foundation/droplet_surface.dart';
import 'package:droplets_ui/src/physics/droplet_motion.dart';

const _size = Size(320, 224);
const _material = DropletMaterial(tint: Color(0x22FFFFFF), blurSigma: 4);
const _clear = DropletMaterial(tint: Color(0x22FFFFFF));

Future<ui.Image> _source(bool alternate) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(
    alternate ? const Color(0xFF903431) : const Color(0xFF233A66),
    BlendMode.src,
  );
  for (var y = 0; y < 224; y += 8) {
    for (var x = 0; x < 320; x += 8) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), 4, 4),
        Paint()
          ..color = Color(
            0xFF000000 |
                ((x * 7 + y * 3) % 256) << 16 |
                ((x * 2 + y * 5) % 256) << 8 |
                ((x * 3 + y * 7) % 256),
          ),
      );
    }
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(320, 224);
  } finally {
    picture.dispose();
  }
}

Future<void> _waitForCapture(
  WidgetTester tester,
  DropletSceneController controller,
  int count,
) async {
  for (var i = 0; i < 60 && controller.captureCount < count; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  await tester.pumpAndSettle();
  expect(controller.captureCount, count);
}

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey key) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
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
  }))!;
}

void _expectBindings({
  bool full = false,
  bool region = false,
  bool hit = false,
}) {
  final snapshot = DropletDiagnostics.snapshot();
  if (!DropletDiagnostics.enabled) {
    expect(snapshot, {'enabled': false});
    return;
  }
  final counts = snapshot['counts'] as Map;
  final fullCount = counts['sceneFullBind'] as int;
  final regionCount = counts['sceneRegionBind'] as int;
  final hitCount = counts['sceneBindingHit'] as int;
  expect(fullCount, full ? greaterThan(0) : 0);
  expect(regionCount, region ? greaterThan(0) : 0);
  if (hit) expect(hitCount, greaterThan(0));
  expect(counts['sceneBindingMiss'], fullCount + regionCount);
  expect(counts['sceneOpticalDraw'], fullCount + regionCount + hitCount);
  final timer = (snapshot['wallTimers'] as Map)['sceneBindWall'] as Map;
  expect(timer['samples'], fullCount + regionCount);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('region-only scene bindings match fresh full binds and reset', (
    tester,
  ) async {
    final controller = DropletSceneController();
    final first = (await tester.runAsync(() => _source(false)))!;
    final second = (await tester.runAsync(() => _source(true)))!;
    final pixels = ValueNotifier(first);
    final boundaryKey = GlobalKey();
    final background = ValueListenableBuilder<ui.Image>(
      valueListenable: pixels,
      builder: (context, image, child) => RawImage(
        image: image,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
      ),
    );
    var identity = 0;
    var offset = const Offset(32, 40);
    var scale = 1.0;
    var size = const Size(140, 96);
    var material = _material;
    var radius = 21.0;
    var quality = DropletQuality.reference;
    var dpr = 1.0;
    Widget tree() => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(devicePixelRatio: dpr),
        child: Center(
          child: SizedBox.fromSize(
            size: _size,
            child: DropletScene(
              controller: controller,
              pixelRatio: 1,
              background: background,
              child: Stack(
                children: [
                  Positioned(
                    left: offset.dx,
                    top: offset.dy,
                    width: size.width,
                    height: size.height,
                    child: Transform.scale(
                      scale: scale,
                      alignment: Alignment.topLeft,
                      child: RepaintBoundary(
                        key: boundaryKey,
                        child: DropletSurface(
                          key: ValueKey(identity),
                          material: material,
                          quality: quality,
                          renderer: .explicit,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(radius),
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> rebuild() async {
      await tester.pumpWidget(tree());
      // Repaint even if only the retained ancestor moved.
      controller.invalidateGeometry();
      await tester.pumpAndSettle();
    }

    Future<void> compareFresh(Uint8List incremental) async {
      DropletDiagnostics.reset();
      identity++;
      await rebuild();
      _expectBindings(full: true);
      final fresh = await _pixels(tester, boundaryKey);
      expect(listEquals(incremental, fresh), isTrue);
    }

    try {
      await tester.runAsync(() async {
        await DropletSurface.precache(_material, explicitSource: true);
        await DropletSurface.precache(_clear, explicitSource: true);
      });
      await tester.pumpWidget(tree());
      await _waitForCapture(tester, controller, 1);
      final initial = await _pixels(tester, boundaryKey);
      DropletDiagnostics.reset();
      offset = const Offset(57.25, 29.5);
      scale = 1.125;
      await rebuild();
      _expectBindings(region: true);
      expect(controller.captureCount, 1);
      final moved = await _pixels(tester, boundaryKey);
      expect(listEquals(initial, moved), isFalse);

      DropletDiagnostics.reset();
      controller.invalidateGeometry();
      await tester.pumpAndSettle();
      _expectBindings(hit: true);
      await compareFresh(moved);

      // A second incremental move on the same new shader exercises both
      // changing source origin and changing source extent.
      DropletDiagnostics.reset();
      offset = const Offset(19.5, 63.25);
      scale = .875;
      await rebuild();
      _expectBindings(region: true);
      final movedAgain = await _pixels(tester, boundaryKey);
      expect(listEquals(movedAgain, moved), isFalse);
      await compareFresh(movedAgain);
      expect(controller.captureCount, 1);

      // Each static key component must invalidate the region-only path.
      for (final change in <VoidCallback>[
        () => size = const Size(152, 104),
        () => material = material.copyWith(tint: const Color(0x44FFFFFF)),
        () => radius = 13,
        () => quality = DropletQuality.efficient,
        () => dpr = 1.25,
        // Changing frost to clear also replaces the shader program.
        () => material = _clear,
      ]) {
        DropletDiagnostics.reset();
        change();
        await rebuild();
        _expectBindings(full: true);
        final actual = await _pixels(tester, boundaryKey);
        await compareFresh(actual);
      }
      expect(controller.captureCount, 1);

      final oldTexture = await _pixels(tester, boundaryKey);
      DropletDiagnostics.reset();
      pixels.value = second;
      controller.invalidate();
      await _waitForCapture(tester, controller, 2);
      _expectBindings(full: true);
      final newTexture = await _pixels(tester, boundaryKey);
      expect(listEquals(oldTexture, newTexture), isFalse);
      await compareFresh(newTexture);
      expect(controller.captureCount, 2);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      pixels.dispose();
      first.dispose();
      second.dispose();
      DropletDiagnostics.reset();
    }
  });
}
