import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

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

  test(
    'default controller keeps eager tier changes without effect shedding',
    () {
      final controller = LiquidQualityController(windowSize: 5);
      void badWindow() {
        for (var i = 0; i < 5; i++) {
          controller.recordFrame(
            const Duration(milliseconds: 1),
            const Duration(milliseconds: 25),
          );
        }
      }

      expect(controller.shedEffectsFirst, isFalse);
      expect(controller.frameBudget, const Duration(microseconds: 16667));
      expect(controller.effectReduction, 0);
      badWindow();
      expect(controller.quality, LiquidQuality.high);
      expect(controller.effectReduction, 0);
      badWindow();
      expect(controller.quality, LiquidQuality.balanced);
      expect(controller.effectReduction, 0);
      controller.dispose();
    },
  );

  test('opt-in shedding stages effects before tier changes', () {
    final controller = LiquidQualityController(
      windowSize: 5,
      downWindows: 2,
      upWindows: 2,
      minimum: LiquidQuality.efficient,
      shedEffectsFirst: true,
    );
    var notifications = 0;
    controller.addListener(() => notifications++);
    void windows(int count, int rasterMs) {
      for (var w = 0; w < count; w++) {
        for (var i = 0; i < 5; i++) {
          controller.recordFrame(
            const Duration(milliseconds: 1),
            Duration(milliseconds: rasterMs),
          );
        }
      }
    }

    for (var stage = 1; stage <= 3; stage++) {
      windows(1, 25);
      expect(controller.quality, LiquidQuality.high);
      expect(controller.effectReduction, stage - 1);
      windows(1, 25);
      expect(controller.quality, LiquidQuality.high);
      expect(controller.effectReduction, stage);
    }
    windows(1, 25);
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, LiquidQuality.balanced);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, LiquidQuality.balanced);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, LiquidQuality.efficient);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, LiquidQuality.efficient);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, LiquidQuality.efficient);
    expect(controller.effectReduction, 3);
    expect(notifications, 5);

    windows(1, 4);
    expect(controller.quality, LiquidQuality.efficient);
    expect(controller.effectReduction, 3);
    windows(1, 4);
    expect(controller.quality, LiquidQuality.balanced);
    expect(controller.effectReduction, 3);
    windows(1, 4);
    expect(controller.quality, LiquidQuality.balanced);
    expect(controller.effectReduction, 3);
    windows(1, 4);
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 3);
    for (var stage = 2; stage >= 0; stage--) {
      windows(1, 4);
      expect(controller.quality, LiquidQuality.high);
      expect(controller.effectReduction, stage + 1);
      windows(1, 4);
      expect(controller.quality, LiquidQuality.high);
      expect(controller.effectReduction, stage);
    }
    windows(1, 4);
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 0);
    windows(1, 4);
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 0);
    expect(notifications, 10);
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

  testWidgets('auto consumers observe staged reduction while explicit bypass', (
    tester,
  ) async {
    final controller = LiquidQualityController(
      windowSize: 5,
      downWindows: 2,
      upWindows: 2,
      shedEffectsFirst: true,
    );
    var autoBuilds = 0, fixedBuilds = 0;
    LiquidQuality? auto, fixed;
    int? autoReduction;
    List<int>? fixedReductions;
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
                autoReduction = LiquidAdaptiveQuality.effectReduction(
                  context,
                  .auto,
                );
                return const SizedBox();
              },
            ),
            Builder(
              builder: (context) {
                fixedBuilds++;
                fixed = LiquidAdaptiveQuality.resolve(context, .high);
                fixedReductions = [
                  LiquidAdaptiveQuality.effectReduction(context, .efficient),
                  LiquidAdaptiveQuality.effectReduction(context, .balanced),
                  LiquidAdaptiveQuality.effectReduction(context, .high),
                  LiquidAdaptiveQuality.effectReduction(context, .reference),
                ];
                return const SizedBox();
              },
            ),
          ],
        ),
      ),
    );
    expect(auto, LiquidQuality.high);
    expect(autoReduction, 0);
    expect(fixed, LiquidQuality.high);
    expect(fixedReductions, everyElement(0));
    expect(autoBuilds, 1);
    expect(fixedBuilds, 1);

    for (var i = 0; i < 10; i++) {
      controller.recordFrame(
        const Duration(milliseconds: 1),
        const Duration(milliseconds: 24),
      );
    }
    await tester.pump();
    expect(auto, LiquidQuality.high);
    expect(autoReduction, 1);
    expect(fixedReductions, everyElement(0));
    expect(autoBuilds, 2);
    expect(fixedBuilds, 1);

    for (var i = 0; i < 10; i++) {
      controller.recordFrame(
        const Duration(milliseconds: 1),
        const Duration(milliseconds: 24),
      );
    }
    await tester.pump();
    expect(auto, LiquidQuality.high);
    expect(autoReduction, 2);
    expect(autoBuilds, 3);
    expect(fixedBuilds, 1);

    for (var i = 0; i < 10; i++) {
      controller.recordFrame(
        const Duration(milliseconds: 1),
        const Duration(milliseconds: 24),
      );
    }
    await tester.pump();
    expect(auto, LiquidQuality.high);
    expect(autoReduction, 3);
    expect(autoBuilds, 4);
    expect(fixedBuilds, 1);

    for (var i = 0; i < 10; i++) {
      controller.recordFrame(
        const Duration(milliseconds: 1),
        const Duration(milliseconds: 24),
      );
    }
    await tester.pump();
    expect(auto, LiquidQuality.balanced);
    expect(autoReduction, 3);
    expect(fixedReductions, everyElement(0));
    expect(autoBuilds, 5);
    expect(fixedBuilds, 1);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('effect reduction is zero without an adaptive scope', (
    tester,
  ) async {
    late int autoReduction, explicitReduction;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          autoReduction = LiquidAdaptiveQuality.effectReduction(context, .auto);
          explicitReduction = LiquidAdaptiveQuality.effectReduction(
            context,
            .reference,
          );
          return const SizedBox();
        },
      ),
    );
    expect(autoReduction, 0);
    expect(explicitReduction, 0);
  });

  test('refresh rate retargets budget while retaining policy state', () {
    final controller = LiquidQualityController(
      windowSize: 5,
      downWindows: 2,
      upWindows: 2,
      shedEffectsFirst: true,
    );
    void badSamples(int count) {
      for (var i = 0; i < count; i++) {
        controller.recordFrame(
          const Duration(milliseconds: 1),
          const Duration(milliseconds: 25),
        );
      }
    }

    expect(controller.frameBudget, const Duration(microseconds: 16667));
    badSamples(5); // One complete bad window; hysteresis has one to go.
    controller.updateRefreshRate(120);
    expect(controller.frameBudget, const Duration(microseconds: 8333));
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 0);
    badSamples(5); // Retained pressure counter advances to stage 1.
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 1);

    badSamples(4); // Partial window pending across the retarget.
    controller.updateRefreshRate(90);
    expect(controller.frameBudget, const Duration(microseconds: 11111));
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 1);
    badSamples(1); // Completes the retained window.
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 1);
    badSamples(5); // Second bad window advances to stage 2.
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 2);
    controller.dispose();
  });

  test('retargeted budget changes pressure thresholds', () {
    final controller = LiquidQualityController(
      windowSize: 5,
      downWindows: 2,
      upWindows: 2,
      minimum: LiquidQuality.efficient,
      initial: LiquidQuality.balanced,
    );
    controller.updateRefreshRate(120);
    // 10 ms is a fast frame at 60 Hz but over budget at 120 Hz.
    for (var w = 0; w < 2; w++) {
      for (var i = 0; i < 5; i++) {
        controller.recordFrame(
          const Duration(milliseconds: 1),
          const Duration(milliseconds: 10),
        );
      }
    }
    expect(controller.quality, LiquidQuality.efficient);
    controller.dispose();
  });

  test('refresh rate budget rounds to microseconds and stays positive', () {
    final controller = LiquidQualityController();
    for (final (hz, micros) in [
      (60.0, 16667),
      (90.0, 11111),
      (120.0, 8333),
      (144.0, 6944),
      (240.0, 4167),
      (5e6, 1),
    ]) {
      controller.updateRefreshRate(hz);
      expect(
        controller.frameBudget,
        Duration(microseconds: micros),
        reason: '$hz Hz',
      );
    }
    controller.dispose();
  });

  test('invalid refresh rates throw and leave policy unchanged', () {
    final controller = LiquidQualityController(
      windowSize: 5,
      downWindows: 2,
      upWindows: 2,
      shedEffectsFirst: true,
    );
    for (var i = 0; i < 10; i++) {
      controller.recordFrame(
        const Duration(milliseconds: 1),
        const Duration(milliseconds: 25),
      );
    }
    expect(controller.quality, LiquidQuality.high);
    expect(controller.effectReduction, 1);
    for (final hz in [
      0.0,
      -0.0,
      -60.0,
      double.nan,
      double.infinity,
      double.negativeInfinity,
      double.minPositive,
    ]) {
      expect(
        () => controller.updateRefreshRate(hz),
        throwsArgumentError,
        reason: '$hz Hz',
      );
      expect(controller.frameBudget, const Duration(microseconds: 16667));
      expect(controller.quality, LiquidQuality.high);
      expect(controller.effectReduction, 1);
    }
    controller.dispose();
  });
}
