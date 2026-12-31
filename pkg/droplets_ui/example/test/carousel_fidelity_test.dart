import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_variants/carousel_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/carousel_demo_support.dart';
import 'package:droplets_ui_example/catalog_variants/carousel_vertical_demo.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pumpDemo(
  WidgetTester tester,
  Widget demo, {
  double width = 680,
  bool reducedMotion = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(680, 520));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFECECEE),
        body: Builder(
          builder: (context) {
            final child = Center(
              child: SizedBox(width: width, child: demo),
            );
            if (!reducedMotion) return child;
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child,
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // The carousel shader asset loads through the engine; give the test's
  // event loop a turn so the cached glass paints before assertions.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 15)),
  );
  await tester.pumpAndSettle();
}

double _fillFactor(WidgetTester tester, int slide, {required bool vertical}) {
  final fill = find.descendant(
    of: find.bySemanticsLabel('Slide $slide'),
    matching: find.byType(FractionallySizedBox),
  );
  final box = tester.widget<FractionallySizedBox>(fill.first);
  return ((vertical ? box.heightFactor : box.widthFactor) ?? 1).clamp(0, 1);
}

double _page(WidgetTester tester) => tester
    .widget<DropletCarousel>(find.byType(DropletCarousel))
    .controller!
    .page!;

void main() {
  for (final vertical in const [false, true]) {
    final demo = vertical
        ? const CarouselVerticalDemo()
        : const CarouselBasicDemo();
    final name = vertical ? 'vertical' : 'basic';

    testWidgets('$name geometry, glass, fade and dot morph match source', (
      tester,
    ) async {
      await _pumpDemo(tester, demo);

      // Source geometry: 48 px discs and a 48 px-thick pill; dots 8 px,
      // selected bar 24 px, 48 px hit cells, pill padding 12 px.
      final pill = find.descendant(
        of: find.byType(CarouselDemoIndicators),
        matching: find.byType(DropletSurface),
      );
      expect(
        tester.getSize(pill),
        vertical ? const Size(48, 208) : const Size(208, 48),
      );
      expect(
        tester.getSize(find.byType(DropletCarouselPlayPause)),
        const Size(48, 48),
      );
      if (vertical) {
        expect(
          tester.getSize(find.byType(DropletCarouselPrevious)),
          const Size(48, 48),
        );
        expect(
          tester.getSize(find.byType(DropletCarouselNext)),
          const Size(48, 48),
        );
      }
      for (var i = 1; i <= 7; i++) {
        final label = find.bySemanticsLabel('Slide $i');
        expect(label, findsOneWidget);
        final cell = tester.getSize(label);
        if (vertical) {
          expect(cell.width, 48);
          expect(cell.height, i == 2 ? 40 : 24);
        } else {
          expect(cell.height, 48);
          expect(cell.width, i == 2 ? 40 : 24);
        }
      }

      // Dot morph is 400 ms cubic-bezier(0.645, 0.045, 0.355, 1).
      final morph = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: find.bySemanticsLabel('Slide 1'),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect(morph.duration, const Duration(milliseconds: 400));
      expect(morph.curve, const Cubic(0.645, 0.045, 0.355, 1));
      final track = morph.decoration! as BoxDecoration;
      expect(track.color, const Color(0xFF171717).withValues(alpha: 0.35));
      expect(
        tester.getSize(
          find.descendant(
            of: find.bySemanticsLabel('Slide 2'),
            matching: find.byType(AnimatedContainer),
          ),
        ),
        vertical ? const Size(8, 24) : const Size(24, 8),
      );

      // The pinned demos pass `bend` without `fade`: the ends are thick glass
      // (one cached-source shader pass over each end plus the source handover
      // mask on the slides) and never the source's 4-layer backdrop blur.
      final clipFinder = find
          .ancestor(of: find.byType(PageView), matching: find.byType(ClipRRect))
          .first;
      expect(
        find.descendant(of: clipFinder, matching: find.byType(ShaderMask)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: clipFinder, matching: find.byType(BackdropFilter)),
        findsNothing,
      );
      // Controls carry the source exterior shadow without a backdrop shadow.
      expect(
        find.descendant(
          of: find.byType(CarouselDemoIndicators),
          matching: find.byType(CarouselDemoExteriorShadow),
        ),
        findsOneWidget,
      );
      expect(
        find.byType(CarouselDemoExteriorShadow),
        findsNWidgets(vertical ? 4 : 2),
      );
      final clip = tester.widget<ClipRRect>(clipFinder);
      expect(clip.borderRadius, BorderRadius.circular(20));
      final glass = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(CarouselDemoIndicators),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((box) => box.decoration)
          .whereType<BoxDecoration>()
          .toList();
      expect(glass, isNotEmpty);
      final rim = glass
          .where((d) => d.border != null && d.gradient != null)
          .first;
      expect((rim.border! as Border).top.color, const Color(0x1A000000));
      final style = tester
          .widget<DropletCarouselPlayPause>(
            find.byType(DropletCarouselPlayPause),
          )
          .style!;
      expect(style.backgroundColor!.resolve(const {}), const Color(0x99FFFFFF));
      expect(style.side!.resolve(const {})!.color, const Color(0x1A000000));
    });

    testWidgets('$name hover and background lifecycle pause without reset', (
      tester,
    ) async {
      await _pumpDemo(tester, demo);
      expect(_page(tester), 1);
      await tester.tap(find.bySemanticsLabel('Start slide rotation'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final running = _fillFactor(tester, 2, vertical: vertical);
      expect(running, inInclusiveRange(0.25, 0.45));

      // Hover pauses the fill where it stands; leaving resumes from there.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(PageView)));
      await tester.pump();
      final hovered = _fillFactor(tester, 2, vertical: vertical);
      expect(hovered, closeTo(running, 0.04));
      await tester.pump(const Duration(seconds: 1));
      expect(
        _fillFactor(tester, 2, vertical: vertical),
        closeTo(hovered, 1e-6),
      );
      await mouse.moveTo(
        vertical ? const Offset(670, 5) : const Offset(5, 515),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final resumed = _fillFactor(tester, 2, vertical: vertical);
      expect(resumed, greaterThan(hovered + 0.1));

      // Hidden tab pauses both the fill and autoplay timer; resuming
      // continues the countdown instead of restarting it.
      try {
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        final hidden = _fillFactor(tester, 2, vertical: vertical);
        expect(hidden, closeTo(resumed, 0.04));
        await tester.pump(const Duration(seconds: 2));
        expect(
          _fillFactor(tester, 2, vertical: vertical),
          closeTo(hidden, 1e-6),
        );
        expect(_page(tester), 1);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          _fillFactor(tester, 2, vertical: vertical),
          greaterThan(hidden + 0.1),
        );
      } finally {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }

      await tester.tap(find.bySemanticsLabel('Pause slide rotation'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('$name keyboard steps wrap and reduced motion jumps', (
      tester,
    ) async {
      await _pumpDemo(tester, demo);
      await tester.tapAt(tester.getCenter(find.byType(PageView)));
      await tester.pump();
      final next = vertical
          ? LogicalKeyboardKey.arrowDown
          : LogicalKeyboardKey.arrowRight;
      final previous = vertical
          ? LogicalKeyboardKey.arrowUp
          : LogicalKeyboardKey.arrowLeft;
      await tester.sendKeyEvent(next);
      await tester.pumpAndSettle();
      expect(_page(tester), 2);
      await tester.sendKeyEvent(previous);
      await tester.pumpAndSettle();
      expect(_page(tester), 1);
      await tester.sendKeyEvent(previous);
      await tester.pumpAndSettle();
      expect(_page(tester), 0);
      await tester.sendKeyEvent(previous);
      await tester.pumpAndSettle();
      expect(_page(tester), 6);

      await _pumpDemo(tester, demo, reducedMotion: true);
      final play = tester.widget<DropletCarouselPlayPause>(
        find.byType(DropletCarouselPlayPause),
      );
      expect(play.onPressed, isNull);
      expect(_fillFactor(tester, 2, vertical: vertical), 1.0);
      await tester.tap(find.bySemanticsLabel('Slide 3'));
      await tester.pump();
      await tester.pump();
      expect(_page(tester), 2);
      expect(_fillFactor(tester, 3, vertical: vertical), 1.0);
    });
  }
}
