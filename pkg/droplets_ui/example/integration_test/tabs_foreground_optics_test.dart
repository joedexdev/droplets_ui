import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

const _material = DropletMaterial(
  tint: Color(0x00000000),
  optics: DropletOptics(refraction: 2, magnify: .25, dispersion: 0, light: 0),
);
const _labels = <int, Widget>{
  0: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.star, color: Color(0xFF008800), size: 19),
      SizedBox(width: 6),
      Text('ALPHA', style: TextStyle(color: Color(0xFFCC0000), fontSize: 16)),
    ],
  ),
  1: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.favorite, color: Color(0xFF008800), size: 19),
      SizedBox(width: 6),
      Text('BETA', style: TextStyle(color: Color(0xFFCC0000), fontSize: 16)),
    ],
  ),
  2: Text('GAMMA', style: TextStyle(color: Color(0xFFCC0000), fontSize: 16)),
};

class _Pixels {
  const _Pixels(this.width, this.height, this.bytes);
  final int width, height;
  final Uint8List bytes;

  static Future<_Pixels> read(ui.Image image) async {
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return _Pixels(
      image.width,
      image.height,
      Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      ),
    );
  }

  int colorAt(int x, int y) {
    x = x.clamp(0, width - 1);
    y = y.clamp(0, height - 1);
    final i = (y * width + x) * 4;
    final r = bytes[i], g = bytes[i + 1], b = bytes[i + 2];
    if (r > g + 80 && r > b + 80) return 1;
    if (g > r + 70 && g > b + 70) return 2;
    return 0;
  }

  int count(int color) {
    var count = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (colorAt(x, y) == color) count++;
      }
    }
    return count;
  }
}

DropletSurface _lens(WidgetTester tester) =>
    tester.widget<DropletSurface>(find.byType(DropletSurface));

Future<void> _until(
  WidgetTester tester,
  bool Function() predicate,
  String description,
) async {
  final watch = Stopwatch()..start();
  for (var i = 0; i < 600; i++) {
    expect(tester.takeException(), isNull);
    if (predicate()) return;
    if (watch.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail('Timed out: $description');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'real captured labels and icons bend while the explicit lens moves',
    (tester) async {
      await tester.runAsync<void>(
        () => DropletSurface.precache(_material, explicitSource: true),
      );
      final key = GlobalKey();
      final calls = <int?>[];
      int selected = 0;
      var reduced = false;
      late StateSetter update;
      Widget tree() => MaterialApp(
        home: Center(
          child: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return MediaQuery(
                data: MediaQueryData(
                  devicePixelRatio: 1,
                  disableAnimations: reduced,
                ),
                child: RepaintBoundary(
                  key: key,
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: DropletSlidingSegmentedControl<int>(
                      material: _material,
                      children: _labels,
                      groupValue: selected,
                      onValueChanged: (value) {
                        calls.add(value);
                        if (value != null) update(() => selected = value);
                      },
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      ui.Image? retained;
      TestGesture? gesture;
      try {
        await tester.pumpWidget(tree());
        await tester.pumpAndSettle();
        final surface = find.byType(DropletSurface);
        expect(_lens(tester).material!.isSolid, isTrue);
        final rest = tester.getRect(surface);
        expect(rest.height, 32);
        final alphaElement = tester.element(find.text('ALPHA'));
        final betaElement = tester.element(find.text('BETA'));
        final start = tester.getCenter(find.text('ALPHA'));
        final end = tester.getCenter(find.text('BETA'));
        gesture = await tester.startGesture(start);
        await _until(tester, () {
          final lens = _lens(tester);
          return lens.source != null &&
              tester.getSize(surface).height > rest.height * 1.25 &&
              lens.material!.optics.refraction > 1.5;
        }, 'actual explicit foreground lens opens');
        // Allow the prepared core program to attach and the press to settle.
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        final lens = _lens(tester);
        expect(lens.renderer, DropletRenderMode.explicit);
        expect(lens.source!.isValid, isTrue);
        expect(lens.material!.isSolid, isFalse);
        final source = lens.source!;
        retained = source.image.clone();
        final root =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final rect = tester
            .getRect(surface)
            .shift(-tester.getTopLeft(find.byKey(key)));
        final capture = (await tester.runAsync<(_Pixels, _Pixels)>(() async {
          final pixels = await _Pixels.read(retained!);
          final frame = await root.toImage(pixelRatio: 1);
          try {
            return (pixels, await _Pixels.read(frame));
          } finally {
            frame.dispose();
          }
        }))!;
        final (sourcePixels, outputPixels) = capture;
        expect(
          sourcePixels.count(1),
          greaterThan(100),
          reason: 'actual red glyph pixels',
        );
        expect(
          sourcePixels.count(2),
          greaterThan(50),
          reason: 'actual green icon pixels',
        );
        // Compare the optical result against the corresponding unwarped
        // source samples well inside the pill. Lighting/tint/dispersion
        // disabled: material color-class changes must be sampling changes.
        var moved = 0, visible = 0;
        final region = source.region;
        final radius = rect.shortestSide / 2;
        for (
          var y = math.max(0, rect.top.ceil());
          y < math.min(outputPixels.height, rect.bottom.floor());
          y++
        ) {
          for (
            var x = math.max(0, rect.left.ceil());
            x < math.min(outputPixels.width, rect.right.floor());
            x++
          ) {
            final point = Offset(x + .5, y + .5);
            final q = point - rect.center;
            final dx = math.max(0.0, q.dx.abs() - rect.width / 2 + radius);
            if (math.sqrt(dx * dx + q.dy * q.dy) >= radius - 3) continue;
            final sx =
                (region.left +
                        (point.dx - rect.left) / rect.width * region.width)
                    .floor();
            final sy =
                (region.top +
                        (point.dy - rect.top) / rect.height * region.height)
                    .floor();
            final base = sourcePixels.colorAt(sx, sy);
            final actual = outputPixels.colorAt(x, y);
            if (actual != 0) visible++;
            if (base != actual && (base != 0 || actual != 0)) moved++;
          }
        }
        debugPrint(
          'TABS_FOREGROUND_OPTICS source red=${sourcePixels.count(1)} green=${sourcePixels.count(2)} visible=$visible changed=$moved',
        );
        expect(visible, greaterThan(40));
        expect(
          moved,
          greaterThan(20),
          reason: 'unwarped flat highlight must not pass',
        );
        expect(calls, isEmpty);
        final beforeDrag = source.region;
        await gesture.moveBy(const Offset(24, 0));
        await gesture.moveTo(end);
        await _until(tester, () {
          final current = _lens(tester);
          return current.source != null &&
              current.source!.region.center.dx > beforeDrag.center.dx + 20;
        }, 'moving lens remaps the local foreground texture');
        expect(calls, isEmpty);
        expect(tester.element(find.text('ALPHA')), same(alphaElement));
        expect(tester.element(find.text('BETA')), same(betaElement));
        expect(find.byIcon(Icons.star), findsOneWidget);
        expect(find.byIcon(Icons.favorite), findsOneWidget);
        await gesture.up();
        gesture = null;
        await _until(
          tester,
          () => _lens(tester).material!.isSolid && selected == 1,
          'controlled selection commits and settles',
        );
        expect(calls, [1]);
        expect(_lens(tester).source, isNull);
        expect(tester.getSize(surface).height, 32);
        expect(tester.getCenter(surface).dx, closeTo(end.dx, 20));

        // Reduced motion during a second press disposes optical ownership
        // and restores the flat highlight, without duplicating callbacks.
        gesture = await tester.startGesture(end);
        await _until(
          tester,
          () => _lens(tester).source != null,
          'second real lens',
        );
        update(() => reduced = true);
        await tester.pump();
        expect(_lens(tester).source, isNull);
        expect(_lens(tester).material!.isSolid, isTrue);
        await gesture.cancel();
        gesture = null;
        await tester.pumpAndSettle();
        expect(calls, [1]);
        expect(tester.takeException(), isNull);
      } finally {
        await gesture?.cancel();
        await tester.pumpWidget(const SizedBox.shrink());
        retained?.dispose();
      }
    },
  );
}
