import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_reference_track.dart';
import 'package:material_ui/material_ui.dart';

import 'native_test_helpers.dart';

const _enabled = bool.fromEnvironment('LIQUID_REFERENCE_TRACK_NATIVE');
const _resultDir = String.fromEnvironment('LIQUID_RESULT_DIR');

Future<Uint8List> _rgba(ui.Image image) => readRgba(image);

Future<void> _checkSource(
  WidgetTester tester,
  ReferenceControlGlass glass,
  DropletImageSource source,
  bool slider,
) async {
  final image = source.image;
  final region = source.rect!;
  expect(region.left, greaterThanOrEqualTo(0));
  expect(region.top, greaterThanOrEqualTo(0));
  expect(region.right, lessThanOrEqualTo(image.width));
  expect(region.bottom, lessThanOrEqualTo(image.height));
  expect(image.width * image.height, lessThanOrEqualTo(262144));
  final data = (await tester.runAsync(() => readRgba(image)))!;
  void sample(Offset p, Color expected) => assertSourceTexel(
    image,
    region,
    data,
    glass.lens,
    p,
    expected,
    reason: 'Exact local track/surface source texel at $p',
  );

  final track = glass.track.rect;
  sample(
    Offset(track.left + track.width * .25, track.center.dy),
    glass.track.active,
  );
  sample(
    Offset(track.left + track.width * .75, track.center.dy),
    slider ? glass.track.inactive : glass.track.active,
  );
  sample(Offset(track.center.dx, track.top - 12), glass.surface);
}

Future<({Uint8List bytes, int width, int height})> _capture(
  WidgetTester tester,
  GlobalKey key,
  String name,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final shot = (await tester.runAsync(() => boundary.toImage(pixelRatio: 2)))!;
  try {
    final bytes = (await tester.runAsync(() async {
      await savePngIfConfigured(shot, _resultDir, name);
      return _rgba(shot);
    }))!;
    return (bytes: bytes, width: shot.width, height: shot.height);
  } finally {
    shot.dispose();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final slider in [false, true]) {
    final name = slider ? 'slider' : 'switch';
    testWidgets('$name real local track optics and no-bend control', (
      tester,
    ) async {
      final boundary = GlobalKey();
      void changedBool(bool _) {}
      void changedDouble(double _) {}
      Widget host(DropletMaterial? material) => MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: boundary,
              child: ColoredBox(
                color: const Color(0xFFDEDFE2),
                child: SizedBox(
                  width: 340,
                  height: 160,
                  child: Center(
                    child: slider
                        ? SizedBox(
                            width: 240,
                            child: DropletSlider(
                              value: .5,
                              onChanged: changedDouble,
                              motion: DropletMotion.none,
                              material: material,
                            ),
                          )
                        : DropletSwitch(
                            value: true,
                            onChanged: changedBool,
                            motion: DropletMotion.none,
                            material: material,
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(host(null));
      await tester.pumpAndSettle();
      final target = slider
          ? find.byType(DropletSlider)
          : find.byType(DropletSwitch);
      final gesture = await tester.startGesture(tester.getCenter(target));
      try {
        // Switch's tap-down recognizer has a deadline; keep the same pointer
        // held while the controlled value and all geometry remain unchanged.
        await tester.pump(const Duration(milliseconds: 150));
        await tester.pumpAndSettle();
        ReferenceControlGlass glass() => tester.widget<ReferenceControlGlass>(
          find.byType(ReferenceControlGlass),
        );
        expect(glass().press, closeTo(1, 1e-8));
        expect(glass().material.optics.refraction, greaterThan(0));
        await tester.runAsync(() async {
          await DropletSurface.precache(glass().material, explicitSource: true);
        });
        await tester.pumpAndSettle();
        final lensFinder = find.byType(DropletSurface);
        expect(lensFinder, findsOneWidget);
        final surface = tester.widget<DropletSurface>(lensFinder);
        expect(surface.renderer, DropletRenderMode.explicit);
        expect(surface.source, isNotNull);
        void requireShader() {
          expect(
            find.descendant(
              of: lensFinder,
              matching: find.byWidgetPredicate(
                (w) =>
                    w is CustomPaint &&
                    w.painter.runtimeType.toString() == '_ExplicitPainter',
              ),
            ),
            findsOneWidget,
            reason: 'Must actually render the explicit optical shader.',
          );
        }

        requireShader();
        await _checkSource(tester, glass(), surface.source!, slider);
        final pressed = glass();
        final stageRect = tester.getRect(find.byKey(boundary));
        final lensRect = tester.getRect(lensFinder).shift(-stageRect.topLeft);
        final a = await _capture(tester, boundary, '$name-bending');

        // Counterfactual: same exact source, geometry, tint, rim and press
        // state, only bend/dispersion disabled. A changed interior with a
        // byte-identical exterior demonstrates actual local track sampling.
        final noBend = pressed.material.copyWith(
          optics: pressed.material.optics.copyWith(
            refraction: 0,
            dispersion: 0,
          ),
        );
        await tester.pumpWidget(host(noBend));
        await tester.pumpAndSettle();
        requireShader();
        expect(glass().lens, pressed.lens);
        expect(glass().track, pressed.track);
        final nextSource = tester.widget<DropletSurface>(lensFinder).source!;
        expect(identical(nextSource.image, surface.source!.image), isTrue);
        await _checkSource(tester, glass(), nextSource, slider);
        final b = await _capture(tester, boundary, '$name-zero-bend');
        expect(a.width, b.width);
        expect(a.height, b.height);
        final diff = compareLensRegion(
          a.bytes,
          b.bytes,
          a.width,
          a.height,
          lensRect,
          pressed.radius,
          dpr: 2,
          exteriorChannels: 4,
        );
        expect(diff.changed, greaterThan(30));
        expect(diff.mae, greaterThan(.25));
        expect(diff.exterior, 0);
        debugPrint(
          'REFERENCE_TRACK $name interior MAE='
          '${diff.mae} changed=${diff.changed} '
          'exteriorMax=${diff.exterior} source=${nextSource.image.width}x'
          '${nextSource.image.height}',
        );
      } finally {
        await gesture.cancel();
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }
    }, skip: !_enabled);
  }
}
