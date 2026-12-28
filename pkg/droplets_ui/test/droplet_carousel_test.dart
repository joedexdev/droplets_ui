import 'dart:async';
import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart'
    show
        DropletButton,
        DropletMaterial,
        DropletMotion,
        DropletTheme,
        DropletThemeData;
import 'package:droplets_ui/src/controls/droplet_carousel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _solid = DropletMaterial.solid(Color(0xffeceff4));
const _interval = Duration(seconds: 1);

Widget host(
  Widget child, {
  bool reduced = false,
  bool motion = true,
  Size size = const Size(280, 200),
}) => WidgetsApp(
  color: const Color(0xff18314f),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  builder: (context, navigator) => MediaQuery(
    data: MediaQueryData(disableAnimations: reduced),
    child: DropletTheme(
      data: DropletThemeData(
        material: _solid,
        buttonMaterial: _solid,
        motion: motion ? DropletMotion.elastic : DropletMotion.none,
      ),
      child: navigator!,
    ),
  ),
  home: Center(
    child: SizedBox(width: size.width, height: size.height, child: child),
  ),
);

DropletCarousel carousel({
  int itemCount = 3,
  PageController? controller,
  ValueChanged<int>? onPageChanged,
  Axis scrollDirection = Axis.horizontal,
  bool autoplay = false,
  Duration interval = _interval,
  bool loop = true,
  IndexedWidgetBuilder? itemBuilder,
}) => DropletCarousel.builder(
  itemCount: itemCount,
  controller: controller,
  onPageChanged: onPageChanged,
  scrollDirection: scrollDirection,
  autoplay: autoplay,
  autoplayInterval: interval,
  loop: loop,
  itemBuilder: itemBuilder ?? (context, i) => Center(child: Text('Page $i')),
);

Future<void> advance(
  WidgetTester tester, [
  Duration duration = _interval,
]) async {
  await tester.pump(duration);
  await tester.pumpAndSettle();
}

Widget controlsPage(
  BuildContext context,
  int index, {
  bool playPause = true,
  bool indicators = true,
}) => Stack(
  children: [
    Center(child: Text('Page $index')),
    if (indicators)
      const Positioned(
        top: 6,
        left: 0,
        right: 0,
        child: Center(child: DropletCarouselIndicators()),
      ),
    Positioned(
      bottom: 6,
      left: 0,
      right: 0,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const DropletCarouselPrevious(),
          const SizedBox(width: 4),
          if (playPause) ...[
            const DropletCarouselPlayPause(),
            const SizedBox(width: 4),
          ],
          const DropletCarouselNext(),
        ],
      ),
    ),
  ],
);

bool isSelected(WidgetTester tester, Finder finder) =>
    tester.getSemantics(finder).getSemanticsData().flagsCollection.isSelected ==
    ui.Tristate.isTrue;

void main() {
  testWidgets('pages are built lazily and distant indices stay unmounted', (
    tester,
  ) async {
    final built = <int>[];
    final pages = PageController();
    addTearDown(pages.dispose);
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 5000,
          controller: pages,
          itemBuilder: (context, i) {
            built.add(i);
            return Center(child: Text('Page $i'));
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Page 0'), findsOneWidget);
    expect(built, contains(0));
    expect(built, isNot(contains(4999)));
    expect(built.length, lessThan(10));

    pages.jumpToPage(2500);
    await tester.pumpAndSettle();
    expect(find.text('Page 2500'), findsOneWidget);
    expect(built, contains(2500));
    expect(built.length, lessThan(20));
    expect(tester.takeException(), isNull);
  });

  testWidgets('autoplay is off by default and wraps when enabled', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(host(carousel(onPageChanged: changed.add)));
    expect(
      tester.widget<DropletCarousel>(find.byType(DropletCarousel)).autoplay,
      isFalse,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(changed, isEmpty);
    expect(find.text('Page 0'), findsOneWidget);

    await tester.pumpWidget(
      host(carousel(onPageChanged: changed.add, autoplay: true)),
    );
    await tester.pump();
    for (final page in [1, 2, 0]) {
      await advance(tester);
      expect(changed.last, page);
      expect(find.text('Page $page'), findsOneWidget);
    }
    expect(changed, [1, 2, 0]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-looping autoplay stops at the last page', (tester) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 3,
          autoplay: true,
          loop: false,
          onPageChanged: changed.add,
        ),
      ),
    );
    await advance(tester);
    expect(changed, [1]);
    await advance(tester);
    expect(changed, [1, 2]);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(changed, [1, 2]);
    expect(find.text('Page 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('autoplay pauses while touched and resets after a drag', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(carousel(itemCount: 4, autoplay: true, onPageChanged: changed.add)),
    );
    final hold = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(changed, isEmpty);
    expect(find.text('Page 0'), findsOneWidget);

    await hold.up();
    await tester.pump();
    await advance(tester);
    expect(changed, [1]);

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(changed.last, 2);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(changed.last, 2);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(changed.last, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('focus inside the carousel pauses autoplay until focus leaves', (
    tester,
  ) async {
    final changed = <int>[];
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      host(
        carousel(
          autoplay: true,
          onPageChanged: changed.add,
          itemBuilder: (context, i) => Focus(
            focusNode: i == 0 ? focus : null,
            child: Center(child: Text('Page $i')),
          ),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    await tester.pump(const Duration(seconds: 4));
    expect(changed, isEmpty);
    expect(find.text('Page 0'), findsOneWidget);

    focus.unfocus();
    await tester.pump();
    await advance(tester);
    expect(changed, [1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a covered route pauses autoplay and popping resumes it', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(carousel(autoplay: true, onPageChanged: changed.add)),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        PageRouteBuilder<void>(
          opaque: false,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, _, _) => const Center(child: Text('Popup')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Popup'), findsOneWidget);
    expect(find.text('Page 0'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(changed, isEmpty);

    navigator.pop();
    await tester.pumpAndSettle();
    await advance(tester);
    expect(changed, [1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TickerMode pauses autoplay and re-enabling resumes', (
    tester,
  ) async {
    final changed = <int>[];
    Widget build(bool enabled) => host(
      TickerMode(
        enabled: enabled,
        child: carousel(autoplay: true, onPageChanged: changed.add),
      ),
    );
    await tester.pumpWidget(build(false));
    await tester.pump(const Duration(seconds: 4));
    expect(changed, isEmpty);

    await tester.pumpWidget(build(true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(build(false));
    await tester.pump(const Duration(seconds: 4));
    expect(changed, isEmpty);

    await tester.pumpWidget(build(true));
    await tester.pump();
    await advance(tester);
    expect(changed, [1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion suppresses autoplay and snaps navigation', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          autoplay: true,
          onPageChanged: changed.add,
          itemBuilder: controlsPage,
        ),
        reduced: true,
      ),
    );
    await tester.pump(const Duration(seconds: 4));
    expect(changed, isEmpty);
    final play = find.descendant(
      of: find.byType(DropletCarouselPlayPause).hitTestable(),
      matching: find.byType(DropletButton),
    );
    expect(tester.widget<DropletButton>(play).onPressed, isNull);

    await tester.tap(find.text('›').hitTestable());
    await tester.pump();
    expect(changed, [1]);
    expect(find.text('Page 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(changed, [1]);

    await tester.tap(find.text('‹').hitTestable());
    await tester.pump();
    expect(changed, [1, 0]);
    expect(find.text('Page 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('turning reduced motion on pauses an in-flight countdown', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(carousel(autoplay: true, onPageChanged: changed.add)),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(
      host(carousel(autoplay: true, onPageChanged: changed.add), reduced: true),
    );
    await tester.pump(const Duration(seconds: 4));
    expect(changed, isEmpty);

    await tester.pumpWidget(
      host(carousel(autoplay: true, onPageChanged: changed.add)),
    );
    await tester.pump();
    await advance(tester);
    expect(changed, [1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('theme motion policy also suppresses autoplay', (tester) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(carousel(autoplay: true, onPageChanged: changed.add), motion: false),
    );
    await tester.pump(const Duration(seconds: 4));
    expect(changed, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('app lifecycle background pauses and resume continues autoplay', (
    tester,
  ) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    final changed = <int>[];
    await tester.pumpWidget(
      host(carousel(autoplay: true, onPageChanged: changed.add)),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(changed, isEmpty);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await advance(tester);
    expect(changed, [1]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(changed, [1]);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await advance(tester);
    expect(changed, [1, 2]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'external controller drives pages, reports changes, and survives unmount',
    (tester) async {
      final pages = PageController();
      addTearDown(pages.dispose);
      final changed = <int>[];
      await tester.pumpWidget(
        host(
          carousel(itemCount: 5, controller: pages, onPageChanged: changed.add),
        ),
      );
      expect(find.text('Page 0'), findsOneWidget);

      pages.jumpToPage(3);
      await tester.pumpAndSettle();
      expect(changed, [3]);
      expect(find.text('Page 3'), findsOneWidget);

      final travel = pages.animateToPage(
        1,
        duration: const Duration(milliseconds: 200),
        curve: Curves.linear,
      );
      await tester.pumpAndSettle();
      await travel;
      expect(changed.last, 1);
      expect(find.text('Page 1'), findsOneWidget);

      await tester.pumpWidget(host(const SizedBox.shrink()));
      await tester.pump();
      expect(pages.hasClients, isFalse);

      await tester.pumpWidget(
        host(
          carousel(itemCount: 5, controller: pages, onPageChanged: changed.add),
        ),
      );
      await tester.pump();
      expect(pages.hasClients, isTrue);
      pages.jumpToPage(4);
      await tester.pumpAndSettle();
      expect(changed.last, 4);
      expect(find.text('Page 4'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('external controller changes reset the autoplay countdown', (
    tester,
  ) async {
    final pages = PageController();
    addTearDown(pages.dispose);
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 5,
          controller: pages,
          autoplay: true,
          onPageChanged: changed.add,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    pages.jumpToPage(3);
    await tester.pump();
    expect(changed, [3]);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    expect(changed, [3]);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(changed, [3, 4]);
    expect(find.text('Page 4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'replacing and removing an external controller keeps the page coherent',
    (tester) async {
      final first = PageController();
      final second = PageController(initialPage: 2);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final changed = <int>[];
      Widget build(PageController? controller) => host(
        carousel(
          itemCount: 4,
          controller: controller,
          onPageChanged: changed.add,
        ),
      );
      await tester.pumpWidget(build(first));
      await tester.pump();
      expect(find.text('Page 0'), findsOneWidget);

      await tester.pumpWidget(build(second));
      await tester.pumpAndSettle();
      expect(find.text('Page 2'), findsOneWidget);
      expect(first.hasClients, isFalse);
      second.jumpToPage(3);
      await tester.pumpAndSettle();
      expect(changed.last, 3);
      expect(find.text('Page 3'), findsOneWidget);

      await tester.pumpWidget(build(null));
      await tester.pumpAndSettle();
      expect(find.text('Page 3'), findsOneWidget);
      expect(second.hasClients, isFalse);

      await tester.pumpWidget(build(first));
      await tester.pumpAndSettle();
      expect(first.hasClients, isTrue);
      expect(find.text('Page 0'), findsOneWidget);
      first.jumpToPage(1);
      await tester.pumpAndSettle();
      expect(changed.last, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('shrinking itemCount clamps the controller to a valid page', (
    tester,
  ) async {
    final pages = PageController(initialPage: 4);
    addTearDown(pages.dispose);
    final changed = <int>[];
    Widget build(int count) => host(
      carousel(itemCount: count, controller: pages, onPageChanged: changed.add),
    );
    await tester.pumpWidget(build(5));
    await tester.pump();
    expect(find.text('Page 4'), findsOneWidget);

    await tester.pumpWidget(build(2));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('Page 1'), findsOneWidget);
    expect(changed.last, 1);
    expect(pages.page, 1);

    await tester.pumpWidget(build(0));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Page '), findsNothing);

    await tester.pumpWidget(build(3));
    await tester.pumpAndSettle();
    expect(find.text('Page 0'), findsOneWidget);
    pages.jumpToPage(2);
    await tester.pumpAndSettle();
    expect(find.text('Page 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty carousel builds safely without navigating', (
    tester,
  ) async {
    var calls = 0;
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 0,
          autoplay: true,
          onPageChanged: changed.add,
          itemBuilder: (context, i) {
            calls++;
            return Text('Page $i');
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(calls, 0);
    expect(changed, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposing cancels autoplay without late callbacks', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(carousel(autoplay: true, onPageChanged: changed.add)),
    );
    await tester.pumpWidget(host(const SizedBox.shrink()));
    await tester.pump(const Duration(seconds: 5));
    expect(changed, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vertical carousels swipe and autoplay along the vertical axis', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 3,
          scrollDirection: Axis.vertical,
          autoplay: true,
          onPageChanged: changed.add,
        ),
      ),
    );
    final pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.scrollDirection, Axis.vertical);
    await tester.drag(find.byType(PageView), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(changed, [1]);
    expect(find.text('Page 1'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(changed, [1]);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(changed, [1, 2]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('onPageChanged fires once per settled swipe', (tester) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(carousel(itemCount: 4, onPageChanged: changed.add)),
    );
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(changed, [1]);
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(changed, [1, 2]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scoped controls navigate, wrap and select indicators', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 3,
          onPageChanged: changed.add,
          itemBuilder: controlsPage,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Page 0'), findsOneWidget);
    expect(isSelected(tester, find.bySemanticsLabel('Slide 1 of 3')), isTrue);

    await tester.tap(find.text('›').hitTestable());
    await tester.pumpAndSettle();
    expect(changed, [1]);
    expect(find.text('Page 1'), findsOneWidget);
    expect(isSelected(tester, find.bySemanticsLabel('Slide 2 of 3')), isTrue);

    await tester.tap(find.text('‹').hitTestable());
    await tester.pumpAndSettle();
    expect(changed, [1, 0]);
    expect(find.text('Page 0'), findsOneWidget);

    await tester.tap(find.text('‹').hitTestable());
    await tester.pumpAndSettle();
    expect(changed, [1, 0, 2]);
    expect(find.text('Page 2'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Slide 1 of 3').hitTestable());
    await tester.pumpAndSettle();
    expect(changed, [1, 0, 2, 0]);
    expect(find.text('Page 0'), findsOneWidget);
    expect(isSelected(tester, find.bySemanticsLabel('Slide 1 of 3')), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scoped play control toggles autoplay and its label', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 3,
          onPageChanged: changed.add,
          itemBuilder: (context, i) => Stack(
            children: [
              Center(child: Text('Page $i')),
              const Positioned(
                bottom: 4,
                left: 0,
                right: 0,
                child: DropletCarouselControls(showIndicators: false),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Play').hitTestable(), findsOneWidget);

    await tester.tap(find.text('Play').hitTestable());
    await tester.pump();
    expect(find.text('Pause').hitTestable(), findsOneWidget);
    await advance(tester);
    expect(changed, [1]);
    expect(find.text('Page 1'), findsOneWidget);

    await tester.tap(find.text('Pause').hitTestable());
    await tester.pump();
    expect(find.text('Play').hitTestable(), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(changed, [1]);
    expect(find.text('Page 1'), findsOneWidget);

    await tester.tap(find.text('Play').hitTestable());
    await tester.pump();
    await advance(tester);
    expect(changed, [1, 2]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-looping scoped controls disable at the ends', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 3,
          loop: false,
          onPageChanged: changed.add,
          itemBuilder: controlsPage,
        ),
      ),
    );
    await tester.pump();
    final previous = find.descendant(
      of: find.byType(DropletCarouselPrevious).hitTestable(),
      matching: find.byType(DropletButton),
    );
    final next = find.descendant(
      of: find.byType(DropletCarouselNext).hitTestable(),
      matching: find.byType(DropletButton),
    );
    expect(tester.widget<DropletButton>(previous).onPressed, isNull);
    expect(tester.widget<DropletButton>(next).onPressed, isNotNull);

    await tester.tap(find.text('›').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('›').hitTestable());
    await tester.pumpAndSettle();
    expect(changed, [1, 2]);
    expect(find.text('Page 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(
      tester
          .widget<DropletButton>(
            find.descendant(
              of: find.byType(DropletCarouselNext).hitTestable(),
              matching: find.byType(DropletButton),
            ),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<DropletButton>(
            find.descendant(
              of: find.byType(DropletCarouselPrevious).hitTestable(),
              matching: find.byType(DropletButton),
            ),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('external controller and explicit controls stay in sync', (
    tester,
  ) async {
    final pages = PageController(initialPage: 2);
    addTearDown(pages.dispose);
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        Column(
          children: [
            Expanded(
              child: carousel(
                itemCount: 4,
                controller: pages,
                onPageChanged: changed.add,
              ),
            ),
            DropletCarouselControls(controller: pages, itemCount: 4),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Page 2'), findsOneWidget);
    expect(changed, isEmpty);
    expect(isSelected(tester, find.bySemanticsLabel('Slide 3 of 4')), isTrue);

    pages.jumpToPage(1);
    await tester.pumpAndSettle();
    expect(changed, [1]);
    expect(find.text('Page 1'), findsOneWidget);
    expect(isSelected(tester, find.bySemanticsLabel('Slide 2 of 4')), isTrue);

    await tester.tap(find.bySemanticsLabel('Slide 4 of 4'));
    await tester.pumpAndSettle();
    expect(changed, [1, 3]);
    expect(find.text('Page 3'), findsOneWidget);
    expect(isSelected(tester, find.bySemanticsLabel('Slide 4 of 4')), isTrue);

    await tester.tap(find.text('‹'));
    await tester.pumpAndSettle();
    expect(changed.last, 2);
    expect(find.text('Page 2'), findsOneWidget);

    pages.jumpToPage(0);
    await tester.pumpAndSettle();
    await tester.tap(find.text('‹'));
    await tester.pumpAndSettle();
    expect(changed.last, 3);
    expect(find.text('Page 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('explicit play control can drive autoplay', (tester) async {
    final changed = <int>[];
    var playing = false;
    late StateSetter setHostState;
    final pages = PageController();
    addTearDown(pages.dispose);
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (context, setState) {
            setHostState = setState;
            return Column(
              children: [
                Expanded(
                  child: carousel(
                    itemCount: 4,
                    controller: pages,
                    autoplay: playing,
                    onPageChanged: changed.add,
                  ),
                ),
                DropletCarouselControls(
                  controller: pages,
                  itemCount: 4,
                  playing: playing,
                  onPlayPause: () => setState(() => playing = !playing),
                ),
              ],
            );
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Play'), findsOneWidget);

    await tester.tap(find.text('Play'));
    await tester.pump();
    expect(setHostState, isNotNull);
    expect(find.text('Pause'), findsOneWidget);
    // A settling pump can consume subsequent autoplay intervals while
    // the controls animate. Advance exactly one interval and one slide.
    await tester.pump(_interval);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 360));
    await tester.pump();
    expect(changed, [1]);

    await tester.tap(find.text('Pause'));
    await tester.pump();
    expect(find.text('Play'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(changed, [1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('non-looping explicit controls disable at the ends', (
    tester,
  ) async {
    final pages = PageController();
    addTearDown(pages.dispose);
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        Column(
          children: [
            Expanded(
              child: carousel(
                itemCount: 3,
                controller: pages,
                loop: false,
                onPageChanged: changed.add,
              ),
            ),
            Row(
              children: [
                DropletCarouselPrevious(
                  controller: pages,
                  itemCount: 3,
                  loop: false,
                ),
                DropletCarouselNext(
                  controller: pages,
                  itemCount: 3,
                  loop: false,
                ),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    final previous = find.descendant(
      of: find.byType(DropletCarouselPrevious),
      matching: find.byType(DropletButton),
    );
    final next = find.descendant(
      of: find.byType(DropletCarouselNext),
      matching: find.byType(DropletButton),
    );
    expect(tester.widget<DropletButton>(previous).onPressed, isNull);
    expect(tester.widget<DropletButton>(next).onPressed, isNotNull);

    await tester.tap(find.text('›'));
    await tester.pumpAndSettle();
    expect(changed, [1]);
    expect(tester.widget<DropletButton>(previous).onPressed, isNotNull);
    await tester.tap(find.text('›'));
    await tester.pumpAndSettle();
    expect(changed, [1, 2]);
    expect(tester.widget<DropletButton>(next).onPressed, isNull);
    await tester.tap(find.text('‹'));
    await tester.pumpAndSettle();
    expect(changed, [1, 2, 1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('explicit previous and next accept direct callbacks', (
    tester,
  ) async {
    var previous = 0;
    var next = 0;
    await tester.pumpWidget(
      host(
        Row(
          children: [
            DropletCarouselPrevious(onPressed: () => previous++),
            DropletCarouselNext(onPressed: () => next++),
          ],
        ),
      ),
    );
    await tester.tap(find.text('‹'));
    await tester.tap(find.text('›'));
    await tester.pumpAndSettle();
    expect(previous, 1);
    expect(next, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('singular indicator alias constructs the same widget', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const DropletCarouselIndicator(index: 1, itemCount: 3)),
    );
    await tester.pump();
    expect(find.byType(DropletCarouselIndicators), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
