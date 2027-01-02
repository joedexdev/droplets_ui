import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

const _solid = DropletMaterial.solid(Color(0xffeceff4));

Widget _host(Widget child) => WidgetsApp(
  color: const Color(0xff18314f),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  builder: (context, navigator) => MediaQuery(
    data: const MediaQueryData(disableAnimations: false),
    child: DropletTheme(
      data: const DropletThemeData(
        material: _solid,
        buttonMaterial: _solid,
        motion: DropletMotion.elastic,
      ),
      child: navigator!,
    ),
  ),
  home: Center(child: SizedBox(width: 280, height: 200, child: child)),
);

Widget _carousel({
  required DropletCarouselController controller,
  required ValueNotifier<bool> throwOnScrollStart,
}) => NotificationListener<ScrollStartNotification>(
  onNotification: (notification) {
    if (throwOnScrollStart.value) {
      throw StateError('blocked scroll start');
    }
    return false;
  },
  child: DropletCarousel.builder(
    itemCount: 4,
    controller: controller,
    loop: false,
    itemBuilder: (context, index) => Center(child: Text('Page $index')),
  ),
);

void main() {
  testWidgets('unexpected programmatic scroll errors propagate and recover', (
    tester,
  ) async {
    final controller = DropletCarouselController();
    addTearDown(controller.dispose);
    final throwOnScrollStart = ValueNotifier(true);
    addTearDown(throwOnScrollStart.dispose);

    await tester.pumpWidget(
      _host(
        _carousel(
          controller: controller,
          throwOnScrollStart: throwOnScrollStart,
        ),
      ),
    );
    await tester.pump();

    final failed = controller.animateToPage(
      2,
      duration: const Duration(milliseconds: 300),
      curve: Curves.linear,
    );
    await expectLater(
      failed,
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'blocked scroll start',
        ),
      ),
    );

    throwOnScrollStart.value = false;
    await tester.pumpAndSettle();
    final recovered = controller.animateToPage(
      1,
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    await recovered;
    expect(controller.index, 1);
    expect(controller.page, closeTo(1, 1e-6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('superseded programmatic animations still complete normally', (
    tester,
  ) async {
    final controller = DropletCarouselController();
    addTearDown(controller.dispose);
    final throwOnScrollStart = ValueNotifier(false);
    addTearDown(throwOnScrollStart.dispose);

    await tester.pumpWidget(
      _host(
        _carousel(
          controller: controller,
          throwOnScrollStart: throwOnScrollStart,
        ),
      ),
    );
    await tester.pump();

    final first = controller.animateToPage(
      3,
      duration: const Duration(seconds: 2),
      curve: Curves.linear,
    );
    await tester.pump(const Duration(milliseconds: 100));
    final second = controller.animateToPage(
      1,
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    await tester.pump();
    await first;
    await tester.pumpAndSettle();
    await second;
    expect(controller.index, 1);
    expect(controller.page, closeTo(1, 1e-6));
    expect(tester.takeException(), isNull);
  });
}
