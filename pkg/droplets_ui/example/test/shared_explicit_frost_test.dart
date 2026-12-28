import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

void main() {
  testWidgets(
    'explicit siblings filter once and release after the last paint',
    (tester) async {
      const frost = DropletMaterial(tint: Color(0x33FFFFFF), blurSigma: 8);
      await tester.runAsync(
        () => DropletSurface.precache(frost, explicitSource: true),
      );
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(const Color(0xFF778899), BlendMode.src);
      final picture = recorder.endRecording();
      final source = picture.toImageSync(64, 64);
      picture.dispose();
      addTearDown(source.dispose);
      final clone = source.clone();
      addTearDown(clone.dispose);

      // A 64px source mapped to 32 logical pixels has sigma 16 in texels.
      // The prefilter halves each axis, distinct from the 64px source handles.
      final created = <ui.Image>[];
      final previous = ui.Image.onCreate;
      ui.Image.onCreate = (image) {
        previous?.call(image);
        if (image.width == 32 && image.height == 32) created.add(image);
      };
      addTearDown(() => ui.Image.onCreate = previous);

      Future<void> show(List<int> ids, ui.Image input) => tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final id in ids)
                  SizedBox.square(
                    key: ValueKey(id),
                    dimension: 32,
                    child: DropletSurface(
                      source: DropletImageSource(input),
                      renderer: .explicit,
                      material: frost,
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

      await show([1, 2], source);
      expect(created, hasLength(1));
      await show([2], clone);
      expect(created.single.debugDisposed, isFalse);
      await show([], clone);
      expect(created.single.debugDisposed, isTrue);
      await show([3], source);
      expect(created, hasLength(2));
      expect(created.last.debugDisposed, isFalse);
      await show([], source);
      expect(created.last.debugDisposed, isTrue);
    },
  );

  testWidgets('auto sheds reflection and releases the blur on recovery', (
    tester,
  ) async {
    const reflective = DropletMaterial(
      tint: Color(0x33FFFFFF),
      blurSigma: 8,
      optics: DropletOptics(reflection: .5, reflectionReach: 6),
    );
    const simple = DropletMaterial(tint: Color(0x33FFFFFF), blurSigma: 8);
    await tester.runAsync(() async {
      await DropletSurface.precache(reflective, explicitSource: true);
      await DropletSurface.precache(simple, explicitSource: true);
    });
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFF778899), BlendMode.src);
    final picture = recorder.endRecording();
    final source = picture.toImageSync(64, 64);
    picture.dispose();
    addTearDown(source.dispose);
    final controller = DropletQualityController(
      shedEffectsFirst: true,
      windowSize: 5,
      downWindows: 1,
      upWindows: 1,
    );
    addTearDown(controller.dispose);
    final blurs = <ui.Image>[];
    final previous = ui.Image.onCreate;
    ui.Image.onCreate = (image) {
      previous?.call(image);
      if (image.width == 32 && image.height == 32) blurs.add(image);
    };
    addTearDown(() => ui.Image.onCreate = previous);
    Future<void> show(DropletQuality quality) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DropletAdaptiveQuality(
          controller: controller,
          observeFrames: false,
          child: Center(
            child: SizedBox.square(
              dimension: 32,
              child: DropletSurface(
                material: reflective,
                quality: quality,
                renderer: .explicit,
                source: DropletImageSource(source),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> window(int ms) async {
      for (var i = 0; i < 5; i++) {
        controller.recordFrame(Duration.zero, Duration(milliseconds: ms));
      }
      await tester.pump();
    }

    await show(.auto);
    expect(blurs, isEmpty);
    await window(22);
    expect(controller.effectReduction, 1);
    expect(blurs, hasLength(1));
    await show(.high);
    expect(blurs.single.debugDisposed, isTrue);
    await show(.auto);
    expect(blurs, hasLength(2));
    await window(1);
    expect(controller.effectReduction, 0);
    expect(blurs.last.debugDisposed, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
