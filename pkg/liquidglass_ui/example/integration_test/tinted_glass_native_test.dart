import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final brightness in Brightness.values) {
    testWidgets('own-color glass retains top lighting and rim: $brightness', (
      tester,
    ) async {
      const material = LiquidMaterial.tinted(Color(0xff155dfc));
      await tester.runAsync(
        () => LiquidSurface.precache(material, explicitSource: true),
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: 320,
                  height: 180,
                  child: LiquidScene(
                    background: ColoredBox(
                      color: brightness == Brightness.dark
                          ? const Color(0xff121315)
                          : const Color(0xffececee),
                    ),
                    child: Center(
                      child: SizedBox(
                        width: 160,
                        height: 48,
                        child: LiquidButton(
                          onPressed: () {},
                          material: material,
                          child: const Text('Continue'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        try {
          return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
              .buffer
              .asUint8List();
        } finally {
          image.dispose();
        }
      });
      int blue(int x, int y) => bytes![(y * 320 + x) * 4 + 2];
      // Avoid foreground glyphs and both rim bands. The top reflection is
      // darker than the lower interior in the pinned engine's tinted branch.
      expect(blue(120, 96), greaterThan(blue(120, 84) + 3));
      final changes = (blue(82, 90) - blue(120, 90)).abs();
      expect(changes, greaterThan(3));
      expect(tester.takeException(), isNull);
    });
  }
}
