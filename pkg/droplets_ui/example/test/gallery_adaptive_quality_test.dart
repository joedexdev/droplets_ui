import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_page.dart';
import 'package:droplets_ui_example/gallery.dart';
import 'package:droplets_ui_example/motion_studio.dart';

Widget _app(Widget page) => WidgetsApp(
  color: const Color(0xff15181b),
  pageRouteBuilder: catalogRouteFactory,
  builder: (_, navigator) => LiquidBrightness(
    brightness: Brightness.dark,
    child: LiquidNotificationHost(child: navigator!),
  ),
  home: page,
);

void main() {
  testWidgets('shared gallery allocates for the fitted physical width', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2.75;
    tester.view.physicalSize = const Size(1080, 2340);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const LiquidGallery()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Shared scene'));
    await tester.tap(find.text('Shared scene'));
    await tester.pumpAndSettle();
    final scene = find.byType(LiquidScene);
    final wallpaper = find.descendant(
      of: scene,
      matching: find.byType(RawImage),
    );
    final image = tester.widget<RawImage>(wallpaper.first).image!;
    // 24 logical pixels of horizontal padding on both sides.
    expect(image.width, closeTo(1080 - 48 * 2.75, 1));
    expect(image.height, closeTo(948 * 420 / 720, 1));
    expect(tester.widget<LiquidScene>(scene).controller!.captureCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'interactive gallery defaults to adaptive quality and follows refresh rate',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.display.refreshRate = 120;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(const LiquidGallery()));
      await tester.pump();

      final adaptive = find.byType(LiquidAdaptiveQuality);
      expect(adaptive, findsOneWidget);
      final controller = tester
          .widget<LiquidAdaptiveQuality>(adaptive)
          .controller;
      expect(controller.shedEffectsFirst, isTrue);
      expect(controller.frameBudget, const Duration(microseconds: 8333));
      expect(
        tester
            .widget<LiquidDropdownMenu<LiquidQuality>>(
              find.byType(LiquidDropdownMenu<LiquidQuality>),
            )
            .initialSelection,
        LiquidQuality.auto,
      );

      tester.view.display.refreshRate = 90;
      await tester.pump();
      expect(controller.frameBudget, const Duration(microseconds: 11111));
      expect(controller.quality, LiquidQuality.high);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'motion studio sheds effects first and follows refresh rate changes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1000, 900);
      tester.view.display.refreshRate = 120;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(const MotionStudio()));
      await tester.pump();

      final adaptive = find.byType(LiquidAdaptiveQuality);
      expect(adaptive, findsOneWidget);
      final controller = tester
          .widget<LiquidAdaptiveQuality>(adaptive)
          .controller;
      expect(controller.shedEffectsFirst, isTrue);
      expect(controller.frameBudget, const Duration(microseconds: 8333));

      tester.view.display.refreshRate = 144;
      await tester.pump();
      expect(controller.frameBudget, const Duration(microseconds: 6944));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
