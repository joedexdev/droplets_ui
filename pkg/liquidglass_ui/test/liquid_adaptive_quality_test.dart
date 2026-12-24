import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

void main() {
  test('bounded hysteresis, explicit floor and slow recovery', () {
    final controller = LiquidQualityController(windowSize: 5);
    var notifications = 0;
    controller.addListener(() => notifications++);
    void windows(int count, int rasterMs) {
      for (var i = 0; i < count * 5; i++) {
        controller.recordFrame(
          const Duration(milliseconds: 1),
          Duration(milliseconds: rasterMs),
        );
      }
    }

    windows(1, 25);
    expect(controller.quality, LiquidQuality.high);
    windows(1, 25);
    expect(controller.quality, LiquidQuality.balanced);
    windows(4, 25);
    expect(controller.quality, LiquidQuality.balanced);
    windows(3, 4);
    expect(controller.quality, LiquidQuality.balanced);
    windows(1, 13); // dead band resets recovery
    windows(3, 4);
    expect(controller.quality, LiquidQuality.balanced);
    windows(1, 4);
    expect(controller.quality, LiquidQuality.high);
    expect(notifications, 2);
    controller.dispose();
  });

  testWidgets('only auto consumers rebuild for quality changes', (
    tester,
  ) async {
    final controller = LiquidQualityController(windowSize: 5);
    var autoBuilds = 0, fixedBuilds = 0;
    LiquidQuality? auto, fixed;
    await tester.pumpWidget(
      LiquidAdaptiveQuality(
        controller: controller,
        observeFrames: false,
        child: Column(
          textDirection: TextDirection.ltr,
          children: [
            Builder(
              builder: (context) {
                autoBuilds++;
                auto = LiquidAdaptiveQuality.resolve(context, .auto);
                return const SizedBox();
              },
            ),
            Builder(
              builder: (context) {
                fixedBuilds++;
                fixed = LiquidAdaptiveQuality.resolve(context, .reference);
                return const SizedBox();
              },
            ),
          ],
        ),
      ),
    );
    expect(auto, LiquidQuality.high);
    expect(fixed, LiquidQuality.reference);
    for (var i = 0; i < 10; i++) {
      controller.recordFrame(
        const Duration(milliseconds: 1),
        const Duration(milliseconds: 24),
      );
    }
    await tester.pump();
    expect(auto, LiquidQuality.balanced);
    expect(fixed, LiquidQuality.reference);
    expect(autoBuilds, 2);
    expect(fixedBuilds, 1);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
