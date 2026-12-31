import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:droplets_ui/src/controls/droplet_carousel.dart';
import 'package:droplets_ui/src/controls/droplet_carousel_edge.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _bend = DropletCarouselBend.standard;

void main() {
  test('glide curve is the source critically damped omega-5 spring', () {
    expect(DropletCarouselGlide.omega, 5);
    expect(DropletCarouselGlide.duration, const Duration(milliseconds: 2300));
    const durationSeconds = 2.3;
    for (final t in [0.0, 0.05, 0.1, 0.2, 0.35, 0.5, 0.75, 0.99]) {
      final x = 5 * durationSeconds * t;
      final expected = 1 - (1 + x) * math.exp(-x);
      expect(DropletCarouselGlide.curve.transform(t), closeTo(expected, 1e-12));
    }
    // A full 324 px step is within the source rest threshold at the end.
    final residual =
        (1 + 5 * durationSeconds) * math.exp(-5 * durationSeconds) * 324;
    expect(residual, lessThan(0.05));
    final speed = 25 * durationSeconds * math.exp(-5 * durationSeconds) * 324;
    expect(speed, lessThan(1));
    // Curve.transform clamps the endpoint to exactly 1, which is the final
    // snap the source applies once its shift and speed fall under rest.
    expect(DropletCarouselGlide.curve.transform(1), 1);
  });

  test('bend geometry matches the source paint numbers for both demos', () {
    // Horizontal demo: 680 px window, slide min(72cqw, 308px), 16 px gap.
    final horizontal = DropletCarouselEdgeGeometry.resolve(
      size: const Size(680, 360),
      axis: Axis.horizontal,
      viewportFraction: (308 + 16) / 680,
      bend: _bend,
      slideGap: 16,
    );
    expect(horizontal.slideLength, closeTo(308, 1e-9));
    expect(horizontal.full, closeTo(2 * 3.15 * 308, 1e-9));
    expect(horizontal.room, 186);
    expect(horizontal.thick, 186);
    expect(horizontal.glass, 186);
    expect(horizontal.bent, 112);
    expect(horizontal.meet, 186);
    expect(horizontal.depth, 112);
    final by = 112 / (2 * 3.15 * 308);
    expect(horizontal.push, closeTo(2 * 308 * by, 1e-9));
    expect(horizontal.reach, closeTo(2 * 308 * by, 1e-9));
    expect(horizontal.swell, 0.095);
    expect(horizontal.swellReach, closeTo(0.89 * 308 * by, 1e-9));
    expect(horizontal.bow, 0.31);
    expect(horizontal.split, 1.255);
    expect(horizontal.active, isTrue);

    // Vertical demo: 512 px tall window, 264 px wide frame, slide 307.2 px.
    final vertical = DropletCarouselEdgeGeometry.resolve(
      size: const Size(264, 512),
      axis: Axis.vertical,
      viewportFraction: (307.2 + 16) / 512,
      bend: _bend,
      slideGap: 16,
    );
    expect(vertical.slideLength, closeTo(307.2, 1e-9));
    expect(vertical.full, closeTo(2 * 3.15 * 307.2, 1e-9));
    expect(vertical.room, 102);
    expect(vertical.thick, 102);
    expect(vertical.glass, 102);
    expect(vertical.bent, 61);
    expect(vertical.meet, 102);
    expect(vertical.active, isTrue);
  });

  test('bend depths under eight pixels fall back to plain slides', () {
    final narrow = DropletCarouselEdgeGeometry.resolve(
      size: const Size(320, 300),
      axis: Axis.horizontal,
      viewportFraction: (308 + 16) / 320,
      bend: _bend,
      slideGap: 16,
    );
    // Only 6 px beside the middle slide: no thick glass.
    expect(narrow.room, 6);
    expect(narrow.glass, 0);
    expect(narrow.active, isFalse);
    expect(narrow.push, 0);
    expect(narrow.split, 0);
    final tiny = DropletCarouselEdgeGeometry.resolve(
      size: const Size(0, 0),
      axis: Axis.horizontal,
      viewportFraction: 0.5,
      bend: _bend,
    );
    expect(tiny.active, isFalse);
  });

  test('falloff, bow and chromatic split follow the source equations', () {
    expect(carouselEdgeFall(0, 20, 30), closeTo(1, 1e-12));
    expect(carouselEdgeFall(30, 20, 30), closeTo(0, 1e-12));
    expect(carouselEdgeFall(60, 20, 30), 0);
    expect(
      carouselEdgeFall(10, 20, 30),
      greaterThan(carouselEdgeFall(20, 20, 30)),
    );
    expect(carouselEdgeFall(0, 0, 30), 0);

    double pushAt(double along, double across) => carouselEdgePush(
      along: along,
      across: across,
      windowAlong: 400,
      windowAcross: 200,
      bend: _bend,
      amplitude: 20,
      reachScale: 30,
      depth: 60,
    );
    // Positive near the left end, negative near the right, zero in the middle.
    expect(pushAt(0, 100), greaterThan(0));
    expect(pushAt(399, 100), lessThan(0));
    expect(pushAt(200, 100), closeTo(0, 1e-12));
    // Bow: stronger along the middle line than at the slide's top/bottom.
    expect(pushAt(0, 100), greaterThan(pushAt(0, 0)));
    expect(pushAt(0, 100) / pushAt(0, -30), closeTo(1 + _bend.bow, 1e-9));
    expect(pushAt(0, 230), closeTo(pushAt(0, -30), 1e-12));
    // Colour split offsets are a share of the push: red further, blue less.
    final geometry = DropletCarouselEdgeGeometry.resolve(
      size: const Size(680, 360),
      axis: Axis.horizontal,
      viewportFraction: (308 + 16) / 680,
      bend: _bend,
      slideGap: 16,
    );
    final push = carouselEdgePush(
      along: 0,
      across: 180,
      windowAlong: geometry.along,
      windowAcross: geometry.across,
      bend: _bend,
      amplitude: geometry.push,
      reachScale: geometry.reach,
      depth: geometry.depth,
    );
    final far = push * geometry.split;
    expect(far, greaterThan(push));
    expect(-far, lessThan(-push));
  });

  testWidgets('carousel defaults use glide and opt-in source bend', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: DropletCarousel.builder(itemCount: 3, itemBuilder: _plainPage),
      ),
    );
    final carousel = tester.widget<DropletCarousel>(
      find.byType(DropletCarousel),
    );
    expect(carousel.duration, DropletCarouselGlide.duration);
    expect(carousel.curve, same(DropletCarouselGlide.curve));
    expect(carousel.bend, isNull);
    expect(carousel.fade, isNull);
    expect(find.byType(ShaderMask), findsNothing);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('bend adds one cached-source mask and no backdrop pass', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 680,
            height: 360,
            child: DropletCarousel.builder(
              itemCount: 4,
              bend: _bend,
              slideGap: 16,
              itemBuilder: _plainPage,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    // Idle frames do not recapture or churn the tree.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('autoplay pause uses elapsed stopwatch and preserves remaining', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: Center(
            child: SizedBox(
              width: 300,
              height: 200,
              child: DropletCarousel.builder(
                itemCount: 4,
                autoplay: true,
                autoplayInterval: const Duration(milliseconds: 1200),
                onPageChanged: changed.add,
                itemBuilder: _plainPage,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    // Real elapsed time (Stopwatch) is the only source of spent interval.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    final hold = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(changed, isEmpty);
    await hold.up();
    await tester.pump();
    // ~900 ms remain: a full reset (1200 ms) would still be waiting at 1000 ms.
    await tester.pump(const Duration(milliseconds: 500));
    expect(changed, isEmpty);
    await tester.pump(const Duration(milliseconds: 500));
    expect(changed, [1]);
    expect(tester.takeException(), isNull);
  });

  test('mask stops are transparent and symmetric and RTL shift flips', () {
    const bent = 0.15;
    const meet = 0.35;
    final stops = carouselEdgeMaskStops(bent, meet);
    expect(stops, [0.0, bent, meet, 1 - meet, 1 - bent, 1.0]);
    expect(carouselEdgeMaskColors[0].a, 0);
    expect(carouselEdgeMaskColors[1].a, 0);
    expect(carouselEdgeMaskColors[2].a, 1);
    expect(carouselEdgeMaskColors[3].a, 1);
    expect(carouselEdgeMaskColors[4].a, 0);
    expect(carouselEdgeMaskColors[5].a, 0);
    expect(carouselEdgeShift(12, rtl: false), 12);
    expect(carouselEdgeShift(12, rtl: true), -12);
  });

  testWidgets('shader pixels are symmetric and translucent at the hand', (
    tester,
  ) async {
    final result = await tester.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(
        DropletCarouselEdge.asset,
      );
      final shader = program.fragmentShader();
      final rec = ui.PictureRecorder();
      final c = ui.Canvas(rec);
      c.drawRect(
        const ui.Rect.fromLTWH(0, 0, 64, 32),
        ui.Paint()..color = const ui.Color(0x80C86432),
      );
      final source = rec.endRecording().toImageSync(64, 32);
      final outRec = ui.PictureRecorder();
      final outCanvas = ui.Canvas(outRec);
      shader
        ..setFloat(0, 64)
        ..setFloat(1, 32)
        ..setFloat(2, 0)
        ..setFloat(3, 0)
        ..setFloat(4, 12)
        ..setFloat(5, 20)
        ..setFloat(6, 20)
        ..setFloat(7, 14)
        ..setFloat(8, 0.095)
        ..setFloat(9, 12)
        ..setFloat(10, 0.31)
        ..setFloat(11, 1.255)
        ..setImageSampler(0, source);
      outCanvas.drawRect(
        const ui.Rect.fromLTWH(0, 0, 64, 32),
        ui.Paint()..shader = shader,
      );
      final out = outRec.endRecording().toImageSync(64, 32);
      final bytes = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
      source.dispose();
      out.dispose();
      return bytes;
    });
    expect(result, isNotNull);
    List<int> rgba(int x, int y) {
      final i = (y * 64 + x) * 4;
      return [for (var k = 0; k < 4; k++) result!.getUint8(i + k)];
    }

    final left = rgba(2, 16);
    final right = rgba(61, 16);
    expect(left[3], greaterThan(80));
    expect(left[3], lessThan(170));
    for (var k = 0; k < 4; k++) {
      expect(left[k], closeTo(right[k], 4));
    }
    final edgeAlpha = rgba(2, 16)[3];
    final handAlpha = rgba(16, 16)[3];
    expect(handAlpha, greaterThan(0));
    expect(handAlpha, lessThan(edgeAlpha));
    expect(rgba(24, 16)[3], 0);
    expect(rgba(32, 16)[3], 0);
  });

  testWidgets('scroll fallback avoids holes and cache invalidates once', (
    tester,
  ) async {
    DropletCarouselEdge.debugCaptureCount = 0;
    final controller = DropletCarouselController(
      viewportFraction: (308 + 16) / 680,
    );
    addTearDown(controller.dispose);
    Widget build(
      Size size, {
      double dpr = 1,
      Brightness brightness = Brightness.light,
    }) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(
          devicePixelRatio: dpr,
          platformBrightness: brightness,
        ),
        child: Center(
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: DropletCarousel.builder(
              controller: controller,
              itemCount: 4,
              bend: _bend,
              slideGap: 16,
              itemBuilder: _plainPage,
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(build(const Size(680, 360)));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ShaderMask), findsOneWidget);
    final captures = DropletCarouselEdge.debugCaptureCount;
    expect(captures, 1);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(DropletCarouselEdge.debugCaptureCount, captures);

    await tester.pumpWidget(build(const Size(680, 380)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(DropletCarouselEdge.debugCaptureCount, greaterThan(captures));
    final afterResize = DropletCarouselEdge.debugCaptureCount;
    await tester.pumpWidget(
      build(const Size(680, 380), brightness: Brightness.dark),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(DropletCarouselEdge.debugCaptureCount, greaterThan(afterResize));

    final drag = await tester.startGesture(const Offset(500, 200));
    await drag.moveBy(const Offset(-120, 0));
    await tester.pump();
    expect(find.byType(ShaderMask), findsNothing);
    await drag.up();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test(
    'fade geometry, mask stops and progressive blur layers match source',
    () {
      const fade = DropletCarouselFade.standard;
      expect(fade.edgeFraction, 0.20);
      expect(fade.maxEdge, 240);
      expect(fade.blur, 16);
      expect(fade.layers, 4);
      expect(fade.edgeFor(680), closeTo(136, 1e-9));
      expect(fade.edgeFor(2000), 240);
      expect(fade.edgeFor(100), closeTo(20, 1e-9));

      expect(carouselFadeMaskStops(0.2), [0.0, 0.2, 0.8, 1.0]);
      expect(carouselFadeMaskColors.map((c) => c.a), [0.0, 1.0, 1.0, 0.0]);
      for (var i = 0; i < 4; i++) {
        expect(carouselFadeLayerStops(i, 4), [0.0, i / 4, (i + 1) / 4, 1.0]);
        expect(carouselFadeLayerColors.map((c) => c.a), [0, 0, 1, 1]);
        final expected = 16 / math.pow(2, 4 - 1 - i);
        expect(
          carouselFadeLayerSigma(16, 4, i),
          closeTo(expected.toDouble(), 1e-9),
        );
      }
      expect(carouselFadeLayerSigma(16, 4, 0), 2);
      expect(carouselFadeLayerSigma(16, 4, 3), 16);

      // Source frame room: max(16, ceil(across * swell / 2) + 2) for active
      // glass, max(pad, ceil(blur * 2.5)) when fade blur is on.
      expect(
        carouselFadeRoom(
          bend: false,
          glassActive: false,
          across: 360,
          swell: 0,
          fade: true,
          blur: 16,
        ),
        40,
      );
      expect(
        carouselFadeRoom(
          bend: false,
          glassActive: false,
          across: 360,
          swell: 0,
          fade: true,
          blur: 0,
        ),
        16,
      );
      expect(
        carouselFadeRoom(
          bend: true,
          glassActive: true,
          across: 360,
          swell: 0.095,
          fade: false,
          blur: 16,
        ),
        20,
      );
      expect(
        carouselFadeRoom(
          bend: true,
          glassActive: false,
          across: 360,
          swell: 0.095,
          fade: false,
          blur: 16,
        ),
        16,
      );
      expect(
        carouselFadeRoom(
          bend: true,
          glassActive: true,
          across: 360,
          swell: 0.095,
          fade: true,
          blur: 16,
        ),
        40,
      );
    },
  );

  testWidgets(
    'fade adds end mask and progressive blur only above source sm breakpoint',
    (tester) async {
      DropletCarouselEdge.debugCaptureCount = 0;
      Widget build(double screenWidth, {Axis axis = Axis.horizontal}) =>
          MediaQuery(
            data: MediaQueryData(
              size: Size(screenWidth, 600),
              devicePixelRatio: 1,
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox(
                  width: axis == Axis.horizontal ? 680 : 264,
                  height: axis == Axis.horizontal ? 360 : 512,
                  child: DropletCarousel.builder(
                    itemCount: 4,
                    fade: DropletCarouselFade.standard,
                    scrollDirection: axis,
                    itemBuilder: _plainPage,
                  ),
                ),
              ),
            ),
          );

      await tester.pumpWidget(build(800));
      await tester.pump();
      // Fade-only does not need a snapshot capture or edge shader draw.
      expect(DropletCarouselEdge.debugCaptureCount, 0);
      // One outer fade mask plus one mask per progressive blur band.
      expect(find.byType(ShaderMask), findsNWidgets(9));
      expect(find.byType(BackdropFilter), findsNWidgets(8));
      // Layout stays 680x360 while horizontal bands gain the 40 px room
      // above/below for blur spread.
      expect(
        tester.getSize(find.byType(DropletCarouselEdge)),
        const Size(680, 360),
      );
      expect(tester.getSize(find.byType(BackdropFilter).first).height, 440);
      expect(
        tester.getSize(find.byType(BackdropFilter).first).width,
        closeTo(136, 1e-6),
      );

      await tester.pumpWidget(build(500));
      await tester.pump();
      expect(find.byType(ShaderMask), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(DropletCarouselEdge.debugCaptureCount, 0);

      await tester.pumpWidget(build(800, axis: Axis.vertical));
      await tester.pump();
      expect(find.byType(ShaderMask), findsNWidgets(9));
      expect(find.byType(BackdropFilter), findsNWidgets(8));
      // Vertical layout stays 264x512 while bands expand left/right by 40.
      expect(
        tester.getSize(find.byType(DropletCarouselEdge)),
        const Size(264, 512),
      );
      expect(tester.getSize(find.byType(BackdropFilter).first).width, 344);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('idle slide content mutation throttles and refreshes snapshot', (
    tester,
  ) async {
    DropletCarouselEdge.debugCaptureCount = 0;
    final controller = DropletCarouselController(
      viewportFraction: (308 + 16) / 680,
    );
    addTearDown(controller.dispose);
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Center(
            child: SizedBox(
              width: 680,
              height: 360,
              child: DropletCarousel.builder(
                controller: controller,
                itemCount: 4,
                bend: _bend,
                slideGap: 16,
                itemBuilder: (context, index) => ValueListenableBuilder<int>(
                  valueListenable: revision,
                  builder: (context, value, _) => ColoredBox(
                    color: Color(0xFF334455 + (value + index) * 0x010101),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final initial = DropletCarouselEdge.debugCaptureCount;
    expect(initial, 1);

    // A single mutation after rest schedules exactly one recapture.
    revision.value++;
    await tester.pump();
    expect(DropletCarouselEdge.debugCaptureCount, initial);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pump();
    expect(DropletCarouselEdge.debugCaptureCount, initial + 1);

    // Continuous rebuilds during an in-slide animation keep refreshing the
    // edge snapshot at a bounded throttle instead of pushing one trailing
    // capture out forever until the animation stops.
    for (var i = 0; i < 6; i++) {
      revision.value++;
      await tester.pump(const Duration(milliseconds: 16));
    }
    final during = DropletCarouselEdge.debugCaptureCount;
    expect(during, greaterThan(initial + 1));
    expect(during - (initial + 1), lessThanOrEqualTo(4));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pump();
    final settled = DropletCarouselEdge.debugCaptureCount;
    expect(settled - during, lessThanOrEqualTo(1));

    // Idle frames do not recapture.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(DropletCarouselEdge.debugCaptureCount, settled);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ticking custom paint refreshes edges without starving', (
    tester,
  ) async {
    DropletCarouselEdge.debugCaptureCount = 0;
    final controller = DropletCarouselController(
      viewportFraction: (308 + 16) / 680,
    );
    addTearDown(controller.dispose);
    final ticking = ValueNotifier<bool>(false);
    addTearDown(ticking.dispose);
    Widget build() => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: Center(
          child: SizedBox(
            width: 680,
            height: 360,
            child: DropletCarousel.builder(
              controller: controller,
              itemCount: 4,
              bend: _bend,
              slideGap: 16,
              itemBuilder: (context, index) =>
                  _TickingSlide(ticking: ticking, tint: index * 30),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(build());
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final initial = DropletCarouselEdge.debugCaptureCount;
    expect(initial, greaterThanOrEqualTo(1));

    // A static settled painter stays at zero recapture.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(DropletCarouselEdge.debugCaptureCount, initial);

    ticking.value = true;
    await tester.pump();
    final before = DropletCarouselEdge.debugCaptureCount;
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final during = DropletCarouselEdge.debugCaptureCount;
    // Several source image updates happen while the painter is still
    // ticking, but not one synchronous snapshot for every painted frame.
    expect(during - before, greaterThanOrEqualTo(2));
    expect(during - before, lessThanOrEqualTo(14));

    ticking.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    final stopped = DropletCarouselEdge.debugCaptureCount;
    expect(stopped - during, lessThanOrEqualTo(1));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(DropletCarouselEdge.debugCaptureCount, stopped);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('ticking content does not capture while scrolling', (
    tester,
  ) async {
    DropletCarouselEdge.debugCaptureCount = 0;
    final controller = DropletCarouselController(
      viewportFraction: (308 + 16) / 680,
    );
    addTearDown(controller.dispose);
    final ticking = ValueNotifier<bool>(true);
    addTearDown(ticking.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Center(
            child: SizedBox(
              width: 680,
              height: 360,
              child: DropletCarousel.builder(
                controller: controller,
                itemCount: 4,
                bend: _bend,
                slideGap: 16,
                itemBuilder: (context, index) =>
                    _TickingSlide(ticking: ticking, tint: index * 30),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));
    final gesture = await tester.startGesture(const Offset(500, 200));
    await gesture.moveBy(const Offset(-60, 0));
    await tester.pump(const Duration(milliseconds: 16));
    final duringDrag = DropletCarouselEdge.debugCaptureCount;
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(-8, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(DropletCarouselEdge.debugCaptureCount, duringDrag);
    }
    ticking.value = false;
    await tester.pump();
    await gesture.up();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final afterScroll = DropletCarouselEdge.debugCaptureCount;
    expect(afterScroll - duringDrag, lessThanOrEqualTo(1));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(DropletCarouselEdge.debugCaptureCount, afterScroll);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'resize while scrolled invalidates cache without build mutation',
    (tester) async {
      DropletCarouselEdge.debugCaptureCount = 0;
      final controller = DropletCarouselController(
        viewportFraction: (308 + 16) / 680,
      );
      addTearDown(controller.dispose);
      Widget build(Size size) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Center(
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: DropletCarousel.builder(
                controller: controller,
                itemCount: 4,
                bend: _bend,
                slideGap: 16,
                itemBuilder: _plainPage,
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(build(const Size(680, 360)));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(ShaderMask), findsOneWidget);
      final beforeResize = DropletCarouselEdge.debugCaptureCount;
      // Scroll slightly so _shift.value is non-zero before resizing mid-scroll.
      final drag = await tester.startGesture(const Offset(500, 200));
      await drag.moveBy(const Offset(-25, 0));
      await tester.pump();
      // Resize while _shift.value != 0: must not mutate ValueNotifier during build.
      await tester.pumpWidget(build(const Size(680, 400)));
      expect(tester.takeException(), isNull);
      await drag.up();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 16));
      expect(DropletCarouselEdge.debugCaptureCount, greaterThan(beforeResize));
      expect(find.byType(ShaderMask), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  test('edge cyclic delta folds whole-period recenter jumps', () {
    expect(carouselEdgeCyclicDelta(-1360, 1700), closeTo(340, 1e-9));
    expect(carouselEdgeCyclicDelta(340, 1700), closeTo(340, 1e-9));
    expect(carouselEdgeCyclicDelta(1360, 1700), closeTo(-340, 1e-9));
    expect(carouselEdgeCyclicDelta(-1700, 1700), closeTo(0, 1e-9));
    expect(carouselEdgeCyclicDelta(double.nan, 1700), isNaN);
    expect(carouselEdgeCyclicDelta(50, 0), 50);
  });

  testWidgets('recenter keeps bend shift continuous and adds no capture', (
    tester,
  ) async {
    DropletCarouselEdge.debugCaptureCount = 0;
    final controller = DropletCarouselController(
      initialPage: 1,
      viewportFraction: 0.5,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Center(
            child: SizedBox(
              width: 680,
              height: 360,
              child: DropletCarousel.builder(
                controller: controller,
                itemCount: 5,
                bend: _bend,
                slideGap: 16,
                itemBuilder: _plainPage,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(DropletCarouselEdge), findsOneWidget);
    final initialCaptures = DropletCarouselEdge.debugCaptureCount;
    expect(initialCaptures, greaterThanOrEqualTo(1));
    final edgeElement = tester.element(find.byType(DropletCarouselEdge));
    final physical = tester.widget<PageView>(find.byType(PageView)).controller!;
    final shifts = <double>[];
    void record() {
      shifts.add(DropletCarouselEdge.debugShiftOf(edgeElement));
    }

    physical.addListener(record);
    await tester.drag(find.byType(PageView), const Offset(-210, 0));
    await tester.pumpAndSettle();
    physical.removeListener(record);
    expect(controller.index, 2);
    final unit = 680 * 0.5;
    expect(shifts, isNotEmpty);
    expect(
      shifts.every((s) => s.isFinite && s.abs() <= unit + 1),
      isTrue,
      reason: 'cyclic recenter must not jump by count*unit: $shifts',
    );
    expect(
      shifts.any((s) => s > unit * 0.9),
      isTrue,
      reason: 'drag shift should approach one page: $shifts',
    );
    expect(DropletCarouselEdge.debugCaptureCount, initialCaptures + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('explicit carousel jump recaptures bend source once', (
    tester,
  ) async {
    DropletCarouselEdge.debugCaptureCount = 0;
    final controller = DropletCarouselController(
      initialPage: 1,
      viewportFraction: 0.5,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Center(
            child: SizedBox(
              width: 680,
              height: 360,
              child: DropletCarousel.builder(
                controller: controller,
                itemCount: 5,
                bend: _bend,
                slideGap: 16,
                itemBuilder: _plainPage,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final initial = DropletCarouselEdge.debugCaptureCount;
    expect(initial, greaterThanOrEqualTo(1));
    controller.jumpToPage(3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    expect(DropletCarouselEdge.debugCaptureCount, initial + 1);
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ticking edge content does not capture during ballistic fling', (
    tester,
  ) async {
    DropletCarouselEdge.debugCaptureCount = 0;
    final controller = DropletCarouselController(
      initialPage: 0,
      viewportFraction: (308 + 16) / 680,
    );
    addTearDown(controller.dispose);
    final ticking = ValueNotifier<bool>(false);
    addTearDown(ticking.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Center(
            child: SizedBox(
              width: 680,
              height: 360,
              child: DropletCarousel.builder(
                controller: controller,
                itemCount: 5,
                bend: _bend,
                slideGap: 16,
                itemBuilder: (context, index) =>
                    _TickingSlide(ticking: ticking, tint: index * 30),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final physical = tester.widget<PageView>(find.byType(PageView)).controller!;

    ticking.value = true;
    final gesture = await tester.startGesture(const Offset(500, 200));
    await gesture.moveBy(
      const Offset(-50, 0),
      timeStamp: const Duration(milliseconds: 20),
    );
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(
      const Offset(-50, 0),
      timeStamp: const Duration(milliseconds: 40),
    );
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.up(timeStamp: const Duration(milliseconds: 50));
    final releaseCaptures = DropletCarouselEdge.debugCaptureCount;
    expect(physical.position.isScrollingNotifier.value, isTrue);
    var sawScrolling = false;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (physical.position.isScrollingNotifier.value) {
        sawScrolling = true;
        expect(
          DropletCarouselEdge.debugCaptureCount,
          releaseCaptures,
          reason: 'capture started during ballistic scroll at frame $i',
        );
      } else {
        break;
      }
    }
    expect(sawScrolling, isTrue);
    ticking.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));
    await tester.pump();
    final after = DropletCarouselEdge.debugCaptureCount;
    expect(after - releaseCaptures, 1);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(DropletCarouselEdge.debugCaptureCount, after);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('edge capture retries after a dirty-paint skip', (tester) async {
    DropletCarouselEdge.debugCaptureCount = 0;
    final controller = DropletCarouselController(
      viewportFraction: (308 + 16) / 680,
    );
    addTearDown(controller.dispose);
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Center(
            child: SizedBox(
              width: 680,
              height: 360,
              child: DropletCarousel.builder(
                controller: controller,
                itemCount: 5,
                bend: _bend,
                slideGap: 16,
                itemBuilder: (context, index) => ValueListenableBuilder<int>(
                  valueListenable: revision,
                  builder: (context, value, _) => ColoredBox(
                    color: Color(0xFF334455 + (value + index) * 0x010101),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final initial = DropletCarouselEdge.debugCaptureCount;
    expect(initial, greaterThanOrEqualTo(1));
    final boundaryFinder = find
        .descendant(
          of: find.byType(DropletCarouselEdge),
          matching: find.byType(RepaintBoundary),
        )
        .first;
    final boundary = tester.renderObject<RenderRepaintBoundary>(boundaryFinder);
    expect(boundary.debugNeedsPaint, isFalse);

    revision.value++;
    await tester.pump();
    tester.binding.addPostFrameCallback((_) => boundary.markNeedsPaint());
    await tester.pump(const Duration(milliseconds: 32));
    expect(DropletCarouselEdge.debugCaptureCount, initial);
    await tester.pump();
    expect(DropletCarouselEdge.debugCaptureCount, initial + 1);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(DropletCarouselEdge.debugCaptureCount, initial + 1);
    expect(tester.takeException(), isNull);
  });
}

Widget _plainPage(BuildContext context, int index) =>
    Center(child: Text('Page $index'));

class _TickingSlide extends StatefulWidget {
  const _TickingSlide({required this.ticking, required this.tint});

  final ValueListenable<bool> ticking;
  final int tint;

  @override
  State<_TickingSlide> createState() => _TickingSlideState();
}

class _TickingSlideState extends State<_TickingSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    widget.ticking.addListener(_onTicking);
    if (widget.ticking.value) _controller.repeat();
  }

  void _onTicking() {
    if (!mounted) return;
    if (widget.ticking.value) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
    setState(() {});
  }

  @override
  void dispose() {
    widget.ticking.removeListener(_onTicking);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => CustomPaint(
      painter: _TickingPainter(_controller.value, widget.tint),
      child: const SizedBox.expand(),
    ),
  );
}

class _TickingPainter extends CustomPainter {
  const _TickingPainter(this.value, this.tint);

  final double value;
  final int tint;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = Color.fromARGB(
          255,
          (60 + tint + 120 * value).round().clamp(0, 255),
          90,
          120,
        ),
    );
  }

  @override
  bool shouldRepaint(_TickingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.tint != tint;
}
