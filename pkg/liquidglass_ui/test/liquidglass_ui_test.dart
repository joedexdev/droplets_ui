import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

void main() {
  testWidgets('surface preserves child interaction and typed material API', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: LiquidSurface(
            material: .clear,
            padding: const EdgeInsets.all(8),
            child: TextButton(
              onPressed: () => taps++,
              child: const Text('Save'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Save'));
    expect(taps, 1);
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('solid material avoids the blur pass', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LiquidSurface(
          material: .solid(Colors.blue),
          child: Text('Content'),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Content'), findsOneWidget);
  });

  testWidgets('high contrast uses opaque fallback and preserves child', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(highContrast: true),
          child: LiquidSurface(material: .frosted, child: Text('Readable')),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Readable'), findsOneWidget);
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(LiquidSurface),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    expect((box.decoration as ShapeDecoration).color!.a, 1);
  });

  testWidgets('explicit source replacement retains independent image handles', (
    tester,
  ) async {
    final images = await tester.runAsync(() async {
      final result = <ui.Image>[];
      for (final color in [Colors.red, Colors.blue]) {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(color, BlendMode.src);
        final picture = recorder.endRecording();
        result.add(await picture.toImage(32, 32));
        picture.dispose();
      }
      return result;
    });
    final first = images![0], second = images[1];
    Widget scene(ui.Image? image) => MaterialApp(
      home: Center(
        child: LiquidSurface(
          renderer: .fallback,
          source: image == null ? null : LiquidImageSource(image),
          child: const SizedBox(width: 32, height: 32),
        ),
      ),
    );
    try {
      await tester.pumpWidget(scene(first));
      await tester.pumpWidget(scene(second));
      await tester.pumpWidget(scene(null));
      await tester.pumpWidget(const SizedBox());
      expect(first.width, 32);
      expect(second.width, 32);
      expect(tester.takeException(), isNull);
    } finally {
      first.dispose();
      second.dispose();
    }
  });
}
