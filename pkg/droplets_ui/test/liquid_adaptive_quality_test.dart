import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

void main() {
  test('bounded hysteresis, explicit floor and slow recovery', () {
    final controller = DropletQualityController(windowSize: 5);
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
    expect(controller.quality, DropletQuality.high);
    windows(1, 25);
    expect(controller.quality, DropletQuality.balanced);
    windows(4, 25);
    expect(controller.quality, DropletQuality.balanced);
    windows(3, 4);
    expect(controller.quality, DropletQuality.balanced);
    windows(1, 13); // dead band resets recovery
    windows(3, 4);
    expect(controller.quality, DropletQuality.balanced);
    windows(1, 4);
    expect(controller.quality, DropletQuality.high);
    expect(notifications, 2);
    controller.dispose();
  });

  test(
    'default controller keeps eager tier changes without effect shedding',
    () {
      final controller = DropletQualityController(windowSize: 5);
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
      expect(controller.quality, DropletQuality.high);
      expect(controller.effectReduction, 0);
      badWindow();
      expect(controller.quality, DropletQuality.balanced);
      expect(controller.effectReduction, 0);
      controller.dispose();
    },
  );

  test('opt-in shedding stages effects before tier changes', () {
    final controller = DropletQualityController(
      windowSize: 5,
      downWindows: 2,
      upWindows: 2,
      minimum: DropletQuality.efficient,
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
      expect(controller.quality, DropletQuality.high);
      expect(controller.effectReduction, stage - 1);
      windows(1, 25);
      expect(controller.quality, DropletQuality.high);
      expect(controller.effectReduction, stage);
    }
    windows(1, 25);
    expect(controller.quality, DropletQuality.high);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, DropletQuality.balanced);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, DropletQuality.balanced);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, DropletQuality.efficient);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, DropletQuality.efficient);
    expect(controller.effectReduction, 3);
    windows(1, 25);
    expect(controller.quality, DropletQuality.efficient);
    expect(controller.effectReduction, 3);
    expect(notifications, 5);

    windows(1, 4);
    expect(controller.quality, DropletQuality.efficient);
    expect(controller.effectReduction, 3);
    windows(1, 4);
    expect(controller.quality, DropletQuality.balanced);
    expect(controller.effectReduction, 3);
    windows(1, 4);
    expect(controller.quality, DropletQuality.balanced);
    expect(controller.effectReduction, 3);
    windows(1, 4);
    expect(controller.quality, DropletQuality.high);
    expect(controller.effectReduction, 3);
    for (var stage = 2; stage >= 0; stage--) {
      windows(1, 4);
      expect(controller.quality, DropletQuality.high);
      expect(controller.effectReduction, stage + 1);
      windows(1, 4);
      expect(controller.quality, DropletQuality.high);
      expect(controller.effectReduction, stage);
    }
    windows(1, 4);
    expect(controller.quality, DropletQuality.high);
    expect(controller.effectReduction, 0);
    windows(1, 4);
    expect(controller.quality, DropletQuality.high);
    expect(controller.effectReduction, 0);
    expect(notifications, 10);
    controller.dispose();
  });

  testWidgets('only auto consumers rebuild for quality changes', (
    tester,
  ) async {
    final controller = DropletQualityController(windowSize: 5);
    var autoBuilds = 0, fixedBuilds = 0;
    DropletQuality? auto, fixed;
    await tester.pumpWidget(
      DropletAdaptiveQuality(
        controller: controller,
        observeFrames: false,
        child: Column(
          textDirection: TextDirection.ltr,
          children: [
            Builder(
              builder: (context) {
                autoBuilds++;
                auto = DropletAdaptiveQuality.resolve(context, .auto);
                return const SizedBox();
              },
            ),
            Builder(
              builder: (context) {
                fixedBuilds++;
                fixed = DropletAdaptiveQuality.resolve(context, .reference);
                return const SizedBox();
              },
            ),
          ],
        ),
      ),
    );
    expect(auto, DropletQuality.high);
    expect(fixed, DropletQuality.reference);
    for (var i = 0; i < 10; i++) {
      controller.recordFrame(
        const Duration(milliseconds: 1),
        const Duration(milliseconds: 24),
      );
    }
    await tester.pump();
    expect(auto, DropletQuality.balanced);
    expect(fixed, DropletQuality.reference);
    expect(autoBuilds, 2);
    expect(fixedBuilds, 1);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('auto consumers observe staged reduction while explicit bypass', (
    tester,
  ) async {
    final controller = DropletQualityController(
      windowSize: 5,
      downWindows: 2,
      upWindows: 2,
      shedEffectsFirst: true,
    );
    var autoBuilds = 0, fixedBuilds = 0;
    DropletQuality? auto, fixed;
    int? autoReduction;
    List<int>? fixedReductions;
    await tester.pumpWidget(
      DropletAdaptiveQuality(
        controller: controller,
        observeFrames: false,
        child: Column(
          textDirection: TextDirection.ltr,
          children: [
            Builder(
              builder: (context) {
                autoBuilds++;
                auto = DropletAdaptiveQuality.resolve(context, .auto);
                autoReduction = DropletAdaptiveQuality.effectReduction(
                  context,
                  .auto,
                );
                return const SizedBox();
              },
            ),
            Builder(
              builder: (context) {
                fixedBuilds++;
                fixed = DropletAdaptiveQuality.resolve(context, .high);
                fixedReductions = [
                  DropletAdaptiveQuality.effectReduction(context, .efficient),
                  DropletAdaptiveQuality.effectReduction(context, .balanced),
                  DropletAdaptiveQuality.effectReduction(context, .high),
                  DropletAdaptiveQuality.effectReduction(context, .reference),
                ];
                return const SizedBox();
              },
            ),
          ],
        ),
      ),
    );
    expect(auto, DropletQuality.high);
    expect(autoReduction, 0);
    expect(fixed, DropletQuality.high);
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
    expect(auto, DropletQuality.high);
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
    expect(auto, DropletQuality.high);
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
    expect(auto, DropletQuality.high);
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
    expect(auto, DropletQuality.balanced);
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
          autoReduction = DropletAdaptiveQuality.effectReduction(
            context,
            .auto,
          );
          explicitReduction = DropletAdaptiveQuality.effectReduction(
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
    final controller = DropletQualityController(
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
    expect(controller.quality, DropletQuality.high);
    expect(controller.effectReduction, 0);
    badSamples(5); // Retained pressure counter advances to stage 1.
    expect(controller.quality, DropletQuality.high);
    expect(controller.effectReduction, 1);

    badSamples(4); // Partial window pending across the retarget.
    controller.updateRefreshRate(90);
    expect(controller.frameBudget, const Duration(microseconds: 11111));
    expect(controller.quality, DropletQuality.high);
    expect(controller.effectReduction, 1);
    badSamples(1); // Completes the retained window.
    expect(controller.quality, DropletQuality.high);
    expect(controller.effectReduction, 1);
    badSamples(5); // Second bad window advances to stage 2.
    expect(controller.quality, DropletQuality.high);
    expect(controller.effectReduction, 2);
    controller.dispose();
  });

  test('retargeted budget changes pressure thresholds', () {
    final controller = DropletQualityController(
      windowSize: 5,
      downWindows: 2,
      upWindows: 2,
      minimum: DropletQuality.efficient,
      initial: DropletQuality.balanced,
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
    expect(controller.quality, DropletQuality.efficient);
    controller.dispose();
  });

  test('refresh rate budget rounds to microseconds and stays positive', () {
    final controller = DropletQualityController();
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
    final controller = DropletQualityController(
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
    expect(controller.quality, DropletQuality.high);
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
      expect(controller.quality, DropletQuality.high);
      expect(controller.effectReduction, 1);
    }
    controller.dispose();
  });
}
