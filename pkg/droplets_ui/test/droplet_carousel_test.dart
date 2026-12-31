import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart'
    show
        DropletButton,
        DropletMaterial,
        DropletMotion,
        DropletTheme,
        DropletThemeData;
import 'package:droplets_ui/src/controls/droplet_carousel.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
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
  DropletCarouselController? controller,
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

class _StatefulPage extends StatefulWidget {
  const _StatefulPage({required this.logical, required this.onState});
  final int logical;
  final ValueChanged<(int, State)> onState;

  @override
  State<_StatefulPage> createState() => _StatefulPageState();
}

class _StatefulPageState extends State<_StatefulPage> {
  int counter = 0;

  @override
  void initState() {
    super.initState();
    widget.onState((widget.logical, this));
  }

  @override
  Widget build(BuildContext context) => Center(
    child: GestureDetector(
      key: ValueKey('page-tap-${widget.logical}'),
      onTap: () => setState(() => counter++),
      child: Text('Page ${widget.logical} #$counter'),
    ),
  );
}

Map<int, State> _pageStates(WidgetTester tester) {
  final out = <int, State>{};
  for (final element in find.byType(_StatefulPage).evaluate()) {
    final widget = element.widget as _StatefulPage;
    expect(
      out.containsKey(widget.logical),
      isFalse,
      reason: 'duplicate logical page ${widget.logical}',
    );
    out[widget.logical] = (element as StatefulElement).state;
  }
  return out;
}

void main() {
  testWidgets('pages are built lazily and distant indices stay unmounted', (
    tester,
  ) async {
    final built = <int>[];
    final pages = DropletCarouselController();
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
      final pages = DropletCarouselController();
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
    final pages = DropletCarouselController();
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
      final first = DropletCarouselController();
      final second = DropletCarouselController(initialPage: 2);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final changed = <int>[];
      Widget build(DropletCarouselController? controller) => host(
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
    final pages = DropletCarouselController(initialPage: 4);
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

  testWidgets(
    'release ballistic spring matches upstream 0.34s critical spring',
    (tester) async {
      const omega = 2 * 3.141592653589793 / 0.34;
      for (final axis in Axis.values) {
        await tester.pumpWidget(
          host(carousel(itemCount: 4, scrollDirection: axis)),
        );
        final pageView = tester.widget<PageView>(find.byType(PageView));
        final spring = pageView.physics!.spring;
        expect(spring.mass, closeTo(1, 1e-9));
        expect(spring.stiffness, closeTo(omega * omega, 1e-3));
        expect(spring.damping, closeTo(2 * omega, 1e-3));
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('release target matches UI SDK projection and next-page rule', (
    tester,
  ) async {
    // Four 300 px pages: candidates 0,300,600,900.
    double? target(double pixels, double velocity) =>
        carouselReleaseTargetPixels(
          pixels: pixels,
          velocity: velocity,
          minScrollExtent: 0,
          maxScrollExtent: 900,
          viewportDimension: 300,
          viewportFraction: 1,
        );
    // Below 0.5 px/ms (500 px/s) picks nearest page, no fling.
    expect(target(340, 450), 300);
    expect(target(450, -450), 300);
    // A fling projects velocity * .99 / .01, converted from px/s to px;
    // the target must also be at least the next page in the direction.
    expect(target(300, 1000), 600);
    expect(target(300, 2000), 600);
    expect(target(300, -1000), 0);
    expect(target(450, 1000), 600);
    expect(target(750, -1000), 600);
    expect(target(900, 2000), 900);
    // Physics uses this target and source critically damped spring.
    final metrics = FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 900,
      pixels: 300,
      viewportDimension: 300,
      axisDirection: AxisDirection.right,
      devicePixelRatio: 1,
    );
    await tester.pumpWidget(host(carousel(itemCount: 4)));
    final physics = tester.widget<PageView>(find.byType(PageView)).physics!;
    final simulation = physics.createBallisticSimulation(metrics, 1000);
    expect(simulation, isNotNull);
    // Momentum fling (>= 500 px/s) uses source damping ratio 0.88:
    // omega = 2*pi/0.34, decay = .88*omega, damped = omega*sqrt(1-.88^2).
    const omega = 2 * 3.141592653589793 / 0.34;
    const zeta = 0.88;
    final decay = zeta * omega;
    final damped = omega * math.sqrt(1 - zeta * zeta);
    final b = (1000 - decay * 300) / damped;
    final expected =
        600 +
        math.exp(-decay * 0.1) *
            (-300 * math.cos(damped * 0.1) + b * math.sin(damped * 0.1));
    expect(simulation!.x(0.1), closeTo(expected, 0.01));
    expect(simulation.isDone(10), isTrue);
    // Slow release (< 500 px/s) uses critically damped spring and nearest page.
    expect(physics.createBallisticSimulation(metrics, 400), isNull);
    final slow = physics.createBallisticSimulation(metrics, -400);
    expect(slow, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('distant in-range indicator selection glides without jumps', (
    tester,
  ) async {
    final pages = DropletCarouselController();
    addTearDown(pages.dispose);
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 6,
          controller: pages,
          onPageChanged: changed.add,
          itemBuilder: (context, index) => Stack(
            children: [
              Center(child: Text('Page $index')),
              const Positioned(
                bottom: 4,
                left: 0,
                right: 0,
                child: DropletCarouselControls(showPlayPause: false),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Slide 4 of 6').hitTestable());
    await tester.pump();
    expect(changed, [3]);
    // Still between pages after one frame: no immediate jump to target.
    await tester.pump(const Duration(milliseconds: 32));
    expect(pages.page!, greaterThan(0));
    expect(pages.page!, lessThan(3));
    await tester.pumpAndSettle();
    expect(changed, [3]);
    expect(pages.page, closeTo(3, 1e-6));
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
    final pages = DropletCarouselController(initialPage: 2);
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
    final pages = DropletCarouselController();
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
    final pages = DropletCarouselController();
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
  testWidgets(
    'controller validates attachment/targets and exposes logical state',
    (tester) async {
      final controller = DropletCarouselController(
        initialPage: 1,
        viewportFraction: 0.5,
      );
      addTearDown(controller.dispose);
      expect(controller.index, isNull);
      expect(controller.page, isNull);
      expect(controller.progress, 0);
      expect(controller.hasClients, isFalse);
      expect(() => controller.jumpToPage(0), throwsStateError);
      expect(() => controller.animateToPage(0), throwsStateError);

      final changed = <int>[];
      await tester.pumpWidget(
        host(
          carousel(
            itemCount: 5,
            controller: controller,
            onPageChanged: changed.add,
          ),
        ),
      );
      await tester.pump();
      expect(controller.hasClients, isTrue);
      expect(controller.index, 1);
      expect(controller.page, closeTo(1, 1e-9));
      expect(controller.progress, closeTo(1 / 5, 1e-9));
      expect(changed, isEmpty);

      expect(() => controller.jumpToPage(-1), throwsRangeError);
      expect(() => controller.jumpToPage(5), throwsRangeError);
      expect(() => controller.animateToPage(5), throwsRangeError);

      final travel = controller.animateToPage(
        3,
        duration: const Duration(milliseconds: 400),
        curve: Curves.linear,
      );
      // Target selection updates logical index/onPageChanged immediately.
      expect(controller.index, 3);
      expect(changed, [3]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.page!, greaterThan(1.2));
      expect(controller.page!, lessThan(2.8));
      expect(controller.progress, closeTo(controller.page! / 5, 1e-9));
      await tester.pumpAndSettle();
      await travel;
      expect(controller.page, closeTo(3, 1e-6));
      expect(controller.progress, closeTo(3 / 5, 1e-6));

      // Ownership: another carousel cannot attach this controller while live.
      final other = DropletCarouselController();
      addTearDown(other.dispose);
      await tester.pumpWidget(
        host(
          Row(
            children: [
              Expanded(child: carousel(itemCount: 3, controller: other)),
              Expanded(child: carousel(itemCount: 3, controller: other)),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isA<StateError>());
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(controller.hasClients, isFalse);
    },
  );

  testWidgets('interrupted animations and disposal complete their futures', (
    tester,
  ) async {
    final controller = DropletCarouselController(viewportFraction: 0.5);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      host(carousel(itemCount: 5, controller: controller)),
    );
    await tester.pump();

    var firstDone = false;
    final first = controller
        .animateToPage(
          4,
          duration: const Duration(seconds: 2),
          curve: Curves.linear,
        )
        .then((_) => firstDone = true);
    await tester.pump(const Duration(milliseconds: 100));
    expect(firstDone, isFalse);
    final second = controller.animateToPage(
      2,
      duration: const Duration(milliseconds: 300),
      curve: Curves.linear,
    );
    await tester.pump();
    await first;
    expect(firstDone, isTrue);
    expect(controller.index, 2);
    await tester.pumpAndSettle();
    await second;
    expect(controller.page, closeTo(2, 1e-6));

    var jumpDone = false;
    final jumpInterrupted = controller
        .animateToPage(
          0,
          duration: const Duration(seconds: 2),
          curve: Curves.linear,
        )
        .then((_) => jumpDone = true);
    await tester.pump(const Duration(milliseconds: 100));
    controller.jumpToPage(4);
    await tester.pump();
    await jumpInterrupted;
    expect(jumpDone, isTrue);
    expect(controller.index, 4);
    expect(controller.page, closeTo(4, 1e-6));

    var disposedDone = false;
    final pending = controller
        .animateToPage(
          1,
          duration: const Duration(seconds: 2),
          curve: Curves.linear,
        )
        .then((_) => disposedDone = true);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await pending;
    expect(disposedDone, isTrue);
    expect(controller.hasClients, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wrap animates seamlessly and preserves keyed page state', (
    tester,
  ) async {
    final controller = DropletCarouselController(
      initialPage: 4,
      viewportFraction: 0.5,
    );
    addTearDown(controller.dispose);
    final states = <int, State>{};
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 5,
          controller: controller,
          onPageChanged: changed.add,
          itemBuilder: (context, logical) => _StatefulPage(
            logical: logical,
            onState: (entry) => states[entry.$1] = entry.$2,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(controller.index, 4);
    expect(controller.page, closeTo(4, 1e-9));

    // Mutate visible page state to prove rotation reuses the same State.
    final before = _pageStates(tester);
    expect(before.containsKey(4), isTrue);
    await tester.tap(find.byKey(const ValueKey('page-tap-4')));
    await tester.pump();
    expect(find.text('Page 4 #1'), findsOneWidget);

    // Forward wrap: last -> first; page moves continuously before settling.
    final forward = controller.animateToPage(
      0,
      duration: const Duration(milliseconds: 400),
      curve: Curves.linear,
    );
    expect(controller.index, 0);
    expect(changed, [0]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.page!, greaterThan(4));
    expect(controller.page!, lessThan(5));
    await tester.pumpAndSettle();
    await forward;
    expect(controller.page, closeTo(0, 1e-6));
    expect(changed, [0]);
    final afterForward = _pageStates(tester);
    expect(afterForward.containsKey(0), isTrue);
    for (final entry in afterForward.entries) {
      if (before.containsKey(entry.key)) {
        expect(
          identical(before[entry.key], entry.value),
          isTrue,
          reason: 'state preserved for logical ${entry.key}',
        );
      }
    }
    expect(find.text('Page 4 #1'), findsOneWidget);

    // Backward wrap: first -> last.
    await tester.tap(find.byKey(const ValueKey('page-tap-0')));
    await tester.pump();
    expect(find.text('Page 0 #1'), findsOneWidget);
    final backward = controller.animateToPage(
      4,
      duration: const Duration(milliseconds: 400),
      curve: Curves.linear,
    );
    expect(controller.index, 4);
    expect(changed, [0, 4]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.page!, greaterThan(4));
    expect(controller.page!, lessThan(5));
    await tester.pumpAndSettle();
    await backward;
    expect(controller.page, closeTo(4, 1e-6));
    final afterBackward = _pageStates(tester);
    expect(afterBackward.containsKey(4), isTrue);
    expect(find.text('Page 4 #1'), findsOneWidget);
    expect(find.text('Page 0 #1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('small item counts and wide viewports remain valid and unique', (
    tester,
  ) async {
    for (final (count, fraction) in [(2, 1.0), (3, 0.5), (3, 0.2)]) {
      final controller = DropletCarouselController(
        initialPage: count - 1,
        viewportFraction: fraction,
      );
      final changed = <int>[];
      final states = <int, State>{};
      await tester.pumpWidget(
        host(
          carousel(
            itemCount: count,
            controller: controller,
            onPageChanged: changed.add,
            itemBuilder: (context, logical) => _StatefulPage(
              logical: logical,
              onState: (entry) => states[entry.$1] = entry.$2,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(controller.index, count - 1);
      // Every built logical page appears at most once, with a unique key.
      final seen = <int>{};
      for (final element in find.byType(_StatefulPage).evaluate()) {
        final logical = (element.widget as _StatefulPage).logical;
        expect(seen.add(logical), isTrue);
      }
      final travel = controller.animateToPage(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.linear,
      );
      expect(controller.index, 0);
      await tester.pumpAndSettle();
      await travel;
      expect(controller.page, closeTo(0, 1e-6));
      expect(changed.last, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });

  testWidgets('drag and release wrap at both boundaries for horizontal axis', (
    tester,
  ) async {
    final controller = DropletCarouselController(
      initialPage: 4,
      viewportFraction: 0.5,
    );
    addTearDown(controller.dispose);
    final changed = <int>[];
    final states = <int, State>{};
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 5,
          controller: controller,
          onPageChanged: changed.add,
          itemBuilder: (context, logical) => _StatefulPage(
            logical: logical,
            onState: (entry) => states[entry.$1] = entry.$2,
          ),
        ),
      ),
    );
    await tester.pump();
    final before = _pageStates(tester);
    await tester.drag(find.byType(PageView), const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(controller.index, 0);
    expect(changed, [0]);
    expect(controller.page, closeTo(0, 1e-6));
    final afterForward = _pageStates(tester);
    for (final entry in afterForward.entries) {
      if (before.containsKey(entry.key)) {
        expect(
          identical(before[entry.key], entry.value),
          isTrue,
          reason: 'drag wrap preserves logical ${entry.key}',
        );
      }
    }
    await tester.drag(find.byType(PageView), const Offset(180, 0));
    await tester.pumpAndSettle();
    expect(controller.index, 4);
    expect(changed, [0, 4]);
    expect(controller.page, closeTo(4, 1e-6));
    expect(find.byType(_StatefulPage), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  testWidgets('controller next/previous and external dispose while attached', (
    tester,
  ) async {
    final controller = DropletCarouselController(
      initialPage: 1,
      viewportFraction: 0.5,
    );
    await tester.pumpWidget(
      host(carousel(itemCount: 5, controller: controller)),
    );
    await tester.pump();
    final next = controller.nextPage(
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    await tester.pumpAndSettle();
    await next;
    expect(controller.index, 2);
    expect(controller.page, closeTo(2, 1e-6));
    final previous = controller.previousPage(
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    await tester.pumpAndSettle();
    await previous;
    expect(controller.index, 1);
    // nextPage/previousPage follow the carousel's loop semantics.
    final wrap = controller.previousPage(
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    expect(controller.index, 0);
    await tester.pumpAndSettle();
    await wrap;
    final wrapBack = controller.previousPage(
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    expect(controller.index, 4);
    await tester.pumpAndSettle();
    await wrapBack;
    expect(controller.page, closeTo(4, 1e-6));
    final wrapForward = controller.nextPage(
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    expect(controller.index, 0);
    await tester.pumpAndSettle();
    await wrapForward;
    expect(controller.page, closeTo(0, 1e-6));

    // Disposing an external controller while attached completes pending work
    // and leaves widget teardown safe.
    var done = false;
    final pending = controller
        .animateToPage(
          3,
          duration: const Duration(seconds: 2),
          curve: Curves.linear,
        )
        .then((_) => done = true);
    await tester.pump(const Duration(milliseconds: 100));
    controller.dispose();
    await tester.pump();
    await pending;
    expect(done, isTrue);
    expect(controller.hasClients, isFalse);
    expect(() => controller.jumpToPage(0), throwsStateError);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('vertical drag wrap preserves state at both boundaries', (
    tester,
  ) async {
    final controller = DropletCarouselController(
      initialPage: 4,
      viewportFraction: 0.5,
    );
    addTearDown(controller.dispose);
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 5,
          scrollDirection: Axis.vertical,
          controller: controller,
          onPageChanged: changed.add,
          itemBuilder: (context, logical) =>
              _StatefulPage(logical: logical, onState: (_) {}),
        ),
      ),
    );
    await tester.pump();
    final before = _pageStates(tester);
    await tester.drag(find.byType(PageView), const Offset(0, -130));
    await tester.pumpAndSettle();
    expect(controller.index, 0);
    expect(changed, [0]);
    expect(controller.page, closeTo(0, 1e-6));
    final after = _pageStates(tester);
    for (final entry in after.entries) {
      if (before.containsKey(entry.key)) {
        expect(identical(before[entry.key], entry.value), isTrue);
      }
    }
    await tester.drag(find.byType(PageView), const Offset(0, 130));
    await tester.pumpAndSettle();
    expect(controller.index, 4);
    expect(changed, [0, 4]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('continuous pointer drag crosses loop boundary without rebase', (
    tester,
  ) async {
    final controller = DropletCarouselController(
      initialPage: 4,
      viewportFraction: 0.5,
    );
    addTearDown(controller.dispose);
    final changed = <int>[];
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 5,
          controller: controller,
          onPageChanged: changed.add,
          itemBuilder: (context, logical) =>
              _StatefulPage(logical: logical, onState: (_) {}),
        ),
      ),
    );
    await tester.pump();
    final before = _pageStates(tester);
    expect(controller.index, 4);
    expect(controller.page, closeTo(4, 1e-9));
    await tester.tap(find.byKey(const ValueKey('page-tap-4')));
    await tester.pump();
    expect(find.text('Page 4 #1'), findsOneWidget);

    final pageView = tester.widget<PageView>(find.byType(PageView));
    final physical = pageView.controller!;
    final box = tester.getRect(find.byType(PageView));
    final unit = box.width * 0.5;
    final gesture = await tester.startGesture(
      Offset(box.right - 20, box.center.dy),
    );
    // Cross the gesture arena's touch slop, then sample continuous moves.
    await gesture.moveBy(const Offset(-20, 0));
    await tester.pump();
    var previousPage = controller.page!;
    final pixels = <double>[];
    const step = Offset(-13, 0);
    const steps = 12;
    for (var i = 0; i < steps; i++) {
      await gesture.moveBy(step);
      await tester.pump();
      final pixelsNow = physical.position.pixels;
      expect(
        pixels.isEmpty || pixelsNow > pixels.last,
        isTrue,
        reason: 'physical scroll pixels must advance under the active drag',
      );
      pixels.add(pixelsNow);
      final pageNow = controller.page!;
      final forward = (pageNow - previousPage) % 5;
      expect(forward, closeTo(13 / unit, 0.02));
      previousPage = pageNow;
    }
    expect(physical.page!, greaterThan(3));
    expect(changed, [0]);
    expect(controller.index, 0);
    expect(controller.page!, lessThan(1));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.index, 0);
    expect(controller.page, closeTo(0, 1e-6));
    expect(changed, [0]);
    final after = _pageStates(tester);
    for (final entry in after.entries) {
      if (before.containsKey(entry.key)) {
        expect(
          identical(before[entry.key], entry.value),
          isTrue,
          reason: 'state preserved for logical ${entry.key}',
        );
      }
    }
    expect(find.text('Page 4 #1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'catching a ballistic loop scroll does not recenter mid-gesture',
    (tester) async {
      final controller = DropletCarouselController(
        initialPage: 4,
        viewportFraction: 0.5,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        host(
          carousel(
            itemCount: 5,
            controller: controller,
            itemBuilder: (context, logical) =>
                _StatefulPage(logical: logical, onState: (_) {}),
          ),
        ),
      );
      await tester.pump();
      final pageView = tester.widget<PageView>(find.byType(PageView));
      final physical = pageView.controller!;
      final box = tester.getRect(find.byType(PageView));
      final gesture = await tester.startGesture(
        Offset(box.center.dx + 70, box.center.dy),
      );
      await gesture.moveBy(
        const Offset(-35, 0),
        timeStamp: const Duration(milliseconds: 20),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await gesture.moveBy(
        const Offset(-35, 0),
        timeStamp: const Duration(milliseconds: 40),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await gesture.up(timeStamp: const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 16));
      expect(physical.position.isScrollingNotifier.value, isTrue);
      expect(
        physical.page,
        isNot(closeTo(physical.page!.roundToDouble(), 1e-6)),
      );

      final hold = await tester.startGesture(
        Offset(box.left + 30, box.top + 30),
      );
      await tester.pump();
      final heldPixels = physical.position.pixels;
      final heldPage = controller.page;
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(physical.position.pixels, closeTo(heldPixels, 1e-6));
        expect(controller.page, closeTo(heldPage!, 1e-9));
      }
      await hold.up();
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(controller.page, closeTo(controller.page!.roundToDouble(), 1e-6));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('small counts fall back when viewport coverage exceeds pages', (
    tester,
  ) async {
    // Directional room (2r+3 pages) and shortest-glide window must both fit;
    // otherwise a loop can expose blank edges or duplicate a page.
    for (final (count, fraction, loops) in [
      (4, 0.3, false),
      (8, 0.3, false),
      (9, 0.3, true),
      (3, 0.4, false),
      (4, 0.4, false),
      (5, 0.4, true),
      (4, 0.5, false),
      (5, 0.5, true),
    ]) {
      final controller = DropletCarouselController(
        initialPage: count - 1,
        viewportFraction: fraction,
      );
      final changed = <int>[];
      await tester.pumpWidget(
        host(
          carousel(
            itemCount: count,
            controller: controller,
            onPageChanged: changed.add,
            itemBuilder: (context, logical) =>
                _StatefulPage(logical: logical, onState: (_) {}),
          ),
        ),
      );
      await tester.pump();
      final seen = <int>{};
      for (final element in find.byType(_StatefulPage).evaluate()) {
        final logical = (element.widget as _StatefulPage).logical;
        expect(seen.add(logical), isTrue);
      }
      expect(controller.index, count - 1);
      final travel = controller.animateToPage(
        0,
        duration: const Duration(milliseconds: 400),
        curve: Curves.linear,
      );
      expect(controller.index, 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      if (loops) {
        expect(
          controller.page!,
          greaterThan(count - 1),
          reason: 'count $count fraction $fraction should wrap forward',
        );
      } else {
        expect(
          controller.page!,
          allOf(greaterThan(0), lessThan(count - 1)),
          reason: 'count $count fraction $fraction should rewind finitely',
        );
      }
      await tester.pumpAndSettle();
      await travel;
      expect(controller.page, closeTo(0, 1e-6));
      expect(changed.last, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
  testWidgets('directional loop guard falls back for small peeking counts', (
    tester,
  ) async {
    for (final (count, fraction) in [(4, 0.4), (4, 0.5), (5, 0.3)]) {
      final controller = DropletCarouselController(
        initialPage: count - 1,
        viewportFraction: fraction,
      );
      final changed = <int>[];
      await tester.pumpWidget(
        host(
          carousel(
            itemCount: count,
            controller: controller,
            onPageChanged: changed.add,
            itemBuilder: (context, logical) =>
                _StatefulPage(logical: logical, onState: (_) {}),
          ),
        ),
      );
      await tester.pump();
      final box = tester.getRect(find.byType(PageView));
      await tester.drag(
        find.byType(PageView),
        Offset(-box.width * fraction, 0),
      );
      await tester.pumpAndSettle();
      expect(
        controller.index,
        count - 1,
        reason: '($count, $fraction) must fall back instead of blank wrapping',
      );
      expect(changed, isEmpty);
      final seen = <int>{};
      for (final element in find.byType(_StatefulPage).evaluate()) {
        final logical = (element.widget as _StatefulPage).logical;
        expect(seen.add(logical), isTrue);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });

  testWidgets('long delta loop glide stays inside safe target window', (
    tester,
  ) async {
    final controller = DropletCarouselController(
      initialPage: 0,
      viewportFraction: 0.5,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 5,
          controller: controller,
          itemBuilder: (context, logical) =>
              _StatefulPage(logical: logical, onState: (_) {}),
        ),
      ),
    );
    await tester.pump();
    final before = _pageStates(tester);
    expect(controller.index, 0);
    final travel = controller.animateToPage(
      2,
      duration: const Duration(milliseconds: 400),
      curve: Curves.linear,
    );
    expect(controller.index, 2);
    expect(controller.page, closeTo(0, 1e-9));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final physical = tester.widget<PageView>(find.byType(PageView)).controller!;
    expect(physical.page, greaterThan(1));
    expect(physical.page, lessThan(3));
    expect(controller.page, closeTo(1, 0.08));
    await tester.pumpAndSettle();
    await travel;
    expect(controller.page, closeTo(2, 1e-6));
    final after = _pageStates(tester);
    for (final entry in after.entries) {
      if (before.containsKey(entry.key)) {
        expect(identical(before[entry.key], entry.value), isTrue);
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'replacing physical mid-scroll resets scroll flags for autoplay',
    (tester) async {
      final controller = DropletCarouselController();
      addTearDown(controller.dispose);
      final changed = <int>[];
      Widget build(int count) => host(
        carousel(
          itemCount: count,
          controller: controller,
          autoplay: true,
          onPageChanged: changed.add,
        ),
      );
      await tester.pumpWidget(build(4));
      await tester.pump();
      final drag = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await drag.moveBy(const Offset(-30, 0));
      await tester.pump();
      expect(controller.page!, greaterThan(0));
      expect(changed, isEmpty);

      await tester.pumpWidget(build(5));
      await drag.up();
      await tester.pump();
      await advance(tester);
      expect(changed, isNotEmpty);
      expect(controller.index, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('itemCount clamp callback is deduplicated across a jump', (
    tester,
  ) async {
    final controller = DropletCarouselController(initialPage: 4);
    addTearDown(controller.dispose);
    final changed = <int>[];
    Widget build(int count) => host(
      carousel(
        itemCount: count,
        controller: controller,
        onPageChanged: changed.add,
      ),
    );
    await tester.pumpWidget(build(5));
    await tester.pump();
    await tester.pumpWidget(build(3), phase: EnginePhase.build);
    controller.jumpToPage(2);
    await tester.pump();
    expect(changed, [2]);
    expect(controller.index, 2);
    expect(controller.page, closeTo(2, 1e-6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('retargeting a mid-flight animateToPage keeps fractional page', (
    tester,
  ) async {
    final controller = DropletCarouselController(initialPage: 0);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      host(carousel(itemCount: 6, controller: controller)),
    );
    await tester.pump();
    final first = controller.animateToPage(
      3,
      duration: const Duration(seconds: 2),
      curve: Curves.linear,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    final before = controller.page!;
    expect(before, greaterThan(1));
    expect(before, lessThan(2));
    final second = controller.animateToPage(
      2,
      duration: const Duration(milliseconds: 400),
      curve: Curves.linear,
    );
    expect(controller.page, closeTo(before, 1e-6));
    await tester.pump();
    expect(controller.page!, closeTo(before, 0.05));
    await tester.pumpAndSettle();
    await first;
    await second;
    expect(controller.page, closeTo(2, 1e-6));
    expect(controller.index, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('external controls rebuild only on discrete index changes', (
    tester,
  ) async {
    final controller = DropletCarouselController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      host(
        Column(
          children: [
            Expanded(
              child: carousel(
                itemCount: 5,
                controller: controller,
                itemBuilder: (context, index) =>
                    Center(child: Text('Page $index')),
              ),
            ),
            DropletCarouselControls(
              controller: controller,
              itemCount: 5,
              loop: false,
              showPlayPause: false,
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final stepElements = find
        .byWidgetPredicate(
          (w) => w.runtimeType.toString() == '_CarouselStepButton',
        )
        .evaluate()
        .toSet();
    final indicatorElement = tester.element(
      find.byType(DropletCarouselIndicators),
    );
    var builds = 0;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      if (stepElements.contains(element) || element == indicatorElement) {
        builds++;
      }
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    expect(controller.page!, greaterThan(0));
    expect(controller.index, 0);
    expect(builds, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.index, 0);
    expect(builds, 0);

    final next = controller.nextPage(
      duration: const Duration(milliseconds: 200),
      curve: Curves.linear,
    );
    await tester.pumpAndSettle();
    await next;
    expect(controller.index, 1);
    expect(builds, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('scroll semantics report logical slide indices', (tester) async {
    final handle = tester.ensureSemantics();
    int? scrollIndex() {
      int? found;
      void visit(SemanticsNode node) {
        if (found == null && node.scrollIndex != null) {
          found = node.scrollIndex;
        }
        node.visitChildren((child) {
          visit(child);
          return true;
        });
      }

      // ignore: deprecated_member_use
      final owner = tester.binding.pipelineOwner.semanticsOwner!;
      visit(owner.rootSemanticsNode!);
      return found;
    }

    final controller = DropletCarouselController(initialPage: 3);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 5,
          controller: controller,
          itemBuilder: (context, index) =>
              Semantics(label: 'Page $index', child: Text('Page $index')),
        ),
      ),
    );
    await tester.pump();
    expect(controller.index, 3);
    expect(scrollIndex(), 3);
    controller.jumpToPage(1);
    await tester.pump();
    expect(controller.index, 1);
    expect(scrollIndex(), 1);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
  testWidgets('peeking scroll semantics expose logical child indices', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final controller = DropletCarouselController(
      initialPage: 3,
      viewportFraction: 0.5,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      host(
        carousel(
          itemCount: 5,
          controller: controller,
          itemBuilder: (context, index) =>
              Semantics(label: 'Page $index', child: Text('Page $index')),
        ),
      ),
    );
    await tester.pump();
    int? scrollIndex;
    final pageIndexes = <int>{};
    void visit(SemanticsNode node) {
      if (node.scrollIndex != null) scrollIndex ??= node.scrollIndex;
      final label = node.label;
      if (label.startsWith('Page ')) {
        final parsed = int.tryParse(label.split('\n').first.substring(5));
        if (parsed != null) pageIndexes.add(node.indexInParent!);
      }
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    // ignore: deprecated_member_use
    final owner = tester.binding.pipelineOwner.semanticsOwner!;
    visit(owner.rootSemanticsNode!);
    expect(scrollIndex, 2);
    expect(pageIndexes, containsAll(<int>[2, 3, 4]));
    expect(pageIndexes.any((i) => i < 2), isFalse);

    controller.jumpToPage(1);
    await tester.pump();
    scrollIndex = null;
    pageIndexes.clear();
    visit(owner.rootSemanticsNode!);
    expect(scrollIndex, 0);
    expect(pageIndexes, containsAll(<int>[0, 1, 2]));
    expect(tester.takeException(), isNull);
    handle.dispose();
  });
}
