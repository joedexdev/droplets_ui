import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native button label has staggered real blurred glyph pixels', (
    tester,
  ) async {
    final oldPolicy = binding.framePolicy;
    final oldDilation = timeDilation;
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 440);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final stage = GlobalKey();
    const before = 'J                 J';
    const after = 'I                 I';
    var label = before;
    var activations = 0;
    final paint = find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == '_SwapPaint',
    );
    dynamic swap() => tester.widget(paint);
    Widget host(DropletMotion motion) => MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: RepaintBoundary(
            key: stage,
            child: SizedBox(
              width: 420,
              height: 140,
              child: ColoredBox(
                color: Colors.white,
                child: Center(
                  child: StatefulBuilder(
                    builder: (context, update) => DropletButton(
                      material: const DropletMaterial.solid(Colors.white),
                      motion: motion,
                      style: const DropletButtonStyle(
                        foregroundColor: WidgetStatePropertyAll(Colors.black),
                        textStyle: WidgetStatePropertyAll(
                          TextStyle(fontSize: 24, fontFamily: 'Geist Mono'),
                        ),
                      ),
                      onPressed: () => update(() {
                        label = after;
                        activations++;
                      }),
                      child: Text(label),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Future<({int first, int last})> ink() async {
      final rect = tester
          .getRect(find.text(after))
          .shift(-tester.getTopLeft(find.byKey(stage)));
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(stage),
      );
      return (await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        try {
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          var first = 0, last = 0;
          for (
            var y = (rect.top - 20).floor().clamp(0, image.height - 1);
            y < (rect.bottom + 20).ceil().clamp(0, image.height);
            y++
          ) {
            for (
              var x = (rect.left - 20).floor().clamp(0, image.width - 1);
              x < (rect.right + 20).ceil().clamp(0, image.width);
              x++
            ) {
              final value = 255 - data.getUint8((y * image.width + x) * 4);
              if (x < rect.center.dx) {
                first += value;
              } else {
                last += value;
              }
            }
          }
          return (first: first, last: last);
        } finally {
          image.dispose();
        }
      }))!;
    }

    try {
      await tester.pumpWidget(host(DropletMotion.elastic));
      await tester.pumpAndSettle();
      final native = tester.element(find.byType(DropletActionTarget));
      final element = tester.element(find.text(before));
      timeDilation = 8;
      await tester.pump();
      await tester.tap(find.text(before));
      await tester.pump();
      expect(activations, 1);
      expect(tester.element(find.text(after)), same(element));
      expect(tester.element(find.byType(DropletActionTarget)), same(native));
      expect(swap().letters, after.length);
      expect(swap().baseMs, 400);
      final total = 400 + (after.length - 1) * 10;
      final watch = Stopwatch()..start();
      while ((swap().animation.value as double) * total < 90 &&
          watch.elapsed.inSeconds < 10) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      final phase = (swap().animation.value as double) * total;
      expect(phase, inInclusiveRange(90, 165));
      final early = await ink();
      expect(
        early.first,
        greaterThan(100),
        reason: 'first actual glyph is visible',
      );
      expect(early.last, 0, reason: 'last actual glyph is still delayed');
      timeDilation = oldDilation;
      await tester.pumpAndSettle();
      final settled = await ink();
      expect(settled.first, greaterThan(early.first));
      expect(settled.last, greaterThan(100));
      await tester.pumpWidget(host(DropletMotion.none));
      await tester.pumpAndSettle();
      expect(
        await ink(),
        settled,
        reason: 'settled labels paint the original child',
      );
      debugPrint(
        'CONTENT_SWAP_NATIVE phase=$phase early=$early settled=$settled',
      );
      expect(tester.takeException(), isNull);
    } finally {
      timeDilation = oldDilation;
      binding.framePolicy = oldPolicy;
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
