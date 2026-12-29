import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart'
    show DropletSceneFrame;

class _Bands extends CustomPainter {
  _Bands(this.color) : super(repaint: color);
  final ValueNotifier<Color> color;
  int paints = 0;
  @override
  void paint(Canvas canvas, Size size) {
    paints++;
    canvas.drawColor(color.value, BlendMode.src);
  }

  @override
  bool shouldRepaint(_Bands oldDelegate) => oldDelegate.color != color;
}

void main() {
  testWidgets('one painter update and one shared frost for two lenses', (
    tester,
  ) async {
    final controller = DropletSceneController();
    addTearDown(controller.dispose);
    final color = ValueNotifier(const Color(0xff30a030));
    addTearDown(color.dispose);
    final bands = _Bands(color);
    final frost = DropletMaterial.frosted.copyWith(blurSigma: 12);
    await tester.runAsync(
      () => DropletSurface.precache(frost, explicitSource: true),
    );
    final blurs = <ui.Image>[];
    final previous = ui.Image.onCreate;
    ui.Image.onCreate = (image) {
      previous?.call(image);
      if (image.width == 64 && image.height == 32) blurs.add(image);
    };
    addTearDown(() => ui.Image.onCreate = previous);
    final lens = SizedBox.square(
      dimension: 32,
      child: DropletSurface(material: frost, child: SizedBox.expand()),
    );
    Widget tree(_Bands painter, {int budget = 8192}) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox(
          width: 128,
          height: 64,
          child: DropletScene.painted(
            controller: controller,
            painter: painter,
            pixelRatio: 1,
            maxPixels: budget,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [lens, lens],
            ),
          ),
        ),
      ),
    );
    DropletSceneFrame frame() => DropletSceneFrame.maybeOf(
      tester.element(find.byType(DropletSurface).first),
    )!.value!;
    await tester.pumpWidget(tree(bands));
    expect(bands.paints, 1);
    final first = frame();
    expect(first.image.width, 128);
    expect(blurs, isNotEmpty);
    final blur = first.prefilteredForSigma(
      12,
      gamma: frost.optics.face!.gamma,
    )!;
    // Gamma encoding adds a temporary texture which must be retired. Only
    // retained outputs (including each lens lease) share the Gaussian image.
    final retained = blurs.where((image) => !image.debugDisposed).toList();
    expect(retained, isNotEmpty);
    expect(retained.every((image) => image.isCloneOf(blur)), isTrue);
    await tester.pumpWidget(tree(_Bands(color)));
    controller.invalidateGeometry();
    await tester.pump();
    expect(frame(), same(first));
    color.value = const Color(0xff553300);
    color.value = const Color(0xffaa6633);
    await tester.pump();
    expect(frame(), isNot(same(first)));
    expect(first.image.debugDisposed, isTrue);
    expect(blur.debugDisposed, isTrue);
    final second = frame();
    expect(
      second.image.isCloneOf(
        tester.widget<RawImage>(find.byType(RawImage)).image!,
      ),
      isTrue,
    );
    controller.invalidate();
    await tester.pump();
    expect(second.image.debugDisposed, isTrue);
    await tester.pumpWidget(tree(bands, budget: 2048));
    final last = frame();
    expect(last.image.width * last.image.height, lessThanOrEqualTo(2048));
    expect(controller.captureCount, 0);
    await tester.pumpWidget(const SizedBox());
    expect(last.image.debugDisposed, isTrue);
    expect(blurs.every((image) => image.debugDisposed), isTrue);
    color.value = const Color(0xff010101);
    expect(tester.takeException(), isNull);
  });
}
