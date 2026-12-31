import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(devicePixelRatio: 1),
    child: Center(child: child),
  ),
);

Widget _lens({
  required Rect target,
  required Rect selectedTarget,
  required Widget child,
  bool pressed = false,
  bool dragging = false,
  bool apart = false,
  Axis axis = Axis.horizontal,
  double? cornerRadius,
}) => DropletTabsOpticalLens(
  target: target,
  selectedTarget: selectedTarget,
  trackColor: const Color(0xffdddddd),
  surfaceColor: const Color(0xffffffff),
  restingColor: const Color(0x14000000),
  material: DropletMaterial.clear,
  pressed: pressed,
  dragging: dragging,
  apart: apart,
  axis: axis,
  cornerRadius: cornerRadius,
  child: child,
);

Future<DropletSurface> _waitOptical(WidgetTester tester) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    final surfaces = tester.widgetList<DropletSurface>(
      find.byType(DropletSurface),
    );
    for (final s in surfaces) {
      if (s.source != null && !s.material!.isSolid) return s;
    }
  }
  fail('captured optical lens did not appear');
}

Object? _lensProperty(WidgetTester tester, String name) => tester
    .state(find.byType(DropletTabsOpticalLens))
    .toDiagnosticsNode()
    .getProperties()
    .singleWhere((property) => property.name == name)
    .value;

Future<Size> _waitLabels(WidgetTester tester) async {
  for (var i = 0; i < 90; i++) {
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 16));
    final size = _lensProperty(tester, 'labelPixels');
    if (size is Size) return size;
  }
  fail('the hybrid lens did not bind a live label image');
}

Future<Map<String, int>> _countRebuilds(Future<void> Function() action) async {
  final counts = <String, int>{};
  final previous = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, _) {
    final name = element.widget.runtimeType.toString();
    counts[name] = (counts[name] ?? 0) + 1;
  };
  try {
    await action();
  } finally {
    debugOnRebuildDirtyWidget = previous;
  }
  return counts;
}

void main() {
  setUp(DropletTabsOpticalLens.resetDebugCounters);

  testWidgets(
    'geometry ticks rebuild only the lens layer, never the foreground '
    'or a fresh capture',
    (tester) async {
      const rest = Rect.fromLTWH(10, 8, 90, 32);
      const moved = Rect.fromLTWH(110, 8, 90, 32);
      Widget build(Rect target) => _host(
        SizedBox(
          width: 220,
          height: 48,
          child: _lens(
            target: target,
            selectedTarget: target,
            child: const _ProbeForeground(),
          ),
        ),
      );
      await tester.pumpWidget(build(rest));
      await tester.pumpAndSettle();
      // Let the initial source capture complete, then reset the counters.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync<void>(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      DropletTabsOpticalLens.resetDebugCounters();
      // Move the target: the lens slides with the source already cached.
      await tester.pumpWidget(build(moved));
      final counts = await _countRebuilds(() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      });
      expect(DropletTabsOpticalLens.debugTickCount, greaterThan(5));
      expect(
        DropletTabsOpticalLens.debugCaptureCount,
        0,
        reason: 'geometry must reuse the static foreground snapshot',
      );
      expect(counts['_ProbeForeground'] ?? 0, 0);
      expect(counts['Text'] ?? 0, 0);
      expect(
        counts['DropletTabsOpticalLens'] ?? 0,
        0,
        reason: 'spring ticks must not rebuild the optical lens widget',
      );
      expect(counts['AnimatedBuilder'] ?? 0, greaterThan(0));
      // The probe child painted once and its render boundary was untouched.
      expect(find.byType(_ProbeForeground), findsOneWidget);
    },
  );

  testWidgets('snapshot samples real foreground pixels and region follows the '
      'warped lens', (tester) async {
    const rest = Rect.fromLTWH(20, 4, 80, 40);
    const moved = Rect.fromLTWH(110, 4, 80, 40);
    Widget build(Rect target, {bool pressed = false}) => _host(
      SizedBox(
        width: 220,
        height: 48,
        child: _lens(
          target: target,
          selectedTarget: rest,
          pressed: pressed,
          child: const SizedBox(
            width: 220,
            height: 48,
            child: ColoredBox(
              color: Color(0xffe02020),
              child: Center(
                child: Text('LABEL', style: TextStyle(fontSize: 16)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(build(rest, pressed: true));
    await tester.pump();
    final optical = await _waitOptical(tester);
    final source = optical.source!;
    final image = source.image;
    final region = source.region;
    expect(region.left, greaterThanOrEqualTo(0));
    expect(region.top, greaterThanOrEqualTo(0));
    expect(region.right, lessThanOrEqualTo(image.width.toDouble()));
    expect(region.bottom, lessThanOrEqualTo(image.height.toDouble()));
    // Center of the lens region maps to the red foreground block we captured.
    final px = await tester.runAsync<ByteData?>(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    expect(px, isNotNull);
    final cx = region.center.dx.floor().clamp(0, image.width - 1);
    final cy = region.center.dy.floor().clamp(0, image.height - 1);
    final offset = (cy * image.width + cx) * 4;
    expect(px!.getUint8(offset), greaterThan(180));
    expect(px.getUint8(offset + 1), lessThan(90));
    expect(px.getUint8(offset + 2), lessThan(90));
    // Warped lens optics are active over the sampled source, with pixel scale.
    final optics = optical.material!.optics;
    expect(optics.magnify, greaterThan(0.0));
    expect(optics.refraction, greaterThan(0.0));
    expect(optics.dispersion, greaterThan(0.0));
    // Travel reuses the same snapshot image; only the sampled region moves.
    final before = DropletTabsOpticalLens.debugCaptureCount;
    await tester.pumpWidget(build(moved, pressed: true));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final surfaces = tester
        .widgetList<DropletSurface>(find.byType(DropletSurface))
        .where((s) => s.source != null && !s.material!.isSolid)
        .toList();
    expect(surfaces, hasLength(1));
    final movedSource = surfaces.single.source!;
    expect(
      identical(movedSource.image, image),
      isTrue,
      reason: 'no re-capture while geometry alone changes',
    );
    expect(movedSource.region, isNot(region));
    expect(DropletTabsOpticalLens.debugCaptureCount, before);
  });

  testWidgets('rounded-rectangle lens keeps its corner shape while swollen', (
    tester,
  ) async {
    const rest = Rect.fromLTWH(20, 4, 90, 40);
    Widget build({required bool pressed}) => _host(
      SizedBox(
        width: 220,
        height: 48,
        child: _lens(
          target: rest,
          selectedTarget: rest,
          pressed: pressed,
          cornerRadius: 12,
          child: const SizedBox(width: 220, height: 48, child: Text('AB')),
        ),
      ),
    );
    await tester.pumpWidget(build(pressed: true));
    await tester.pump();
    final optical = await _waitOptical(tester);
    expect(optical.shape, isA<RoundedRectangleBorder>());
    final radius = (optical.shape as RoundedRectangleBorder).borderRadius;
    expect(radius, isA<BorderRadius>());
    expect((radius as BorderRadius).topLeft.x, lessThanOrEqualTo(20.01));
    await tester.pumpWidget(build(pressed: false));
    await tester.pumpAndSettle();
  });

  testWidgets('apart glass shrinks on the press spring when cancelled and '
      'returns to the controlled highlight', (tester) async {
    const rest = Rect.fromLTWH(10, 8, 80, 32);
    const press = Rect.fromLTWH(140, 8, 80, 32);
    Widget build({required bool apart, required bool pressed}) => _host(
      SizedBox(
        width: 232,
        height: 48,
        child: _lens(
          target: apart ? press : rest,
          selectedTarget: rest,
          apart: apart,
          pressed: pressed,
          child: const SizedBox(
            width: 232,
            height: 48,
            child: ColoredBox(color: Color(0xff2020e0)),
          ),
        ),
      ),
    );
    await tester.pumpWidget(build(apart: false, pressed: false));
    await tester.pumpAndSettle();
    for (var i = 0; i < 10; i++) {
      await tester.runAsync<void>(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    // Hold on another option: glass grows out of the press point (bud 0->1).
    await tester.pumpWidget(build(apart: true, pressed: true));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    Rect lensRect() {
      final finder = find.byWidgetPredicate(
        (w) => w is DropletSurface && !w.material!.isSolid,
      );
      return tester.getRect(finder.first);
    }

    // Before full growth the apart lens is still smaller than the swollen pill.
    final early = lensRect();
    await tester.pump(const Duration(milliseconds: 240));
    final grown = lensRect();
    final origin = tester.getTopLeft(find.byType(DropletTabsOpticalLens));
    expect(early.height, lessThan(grown.height));
    expect(grown.center.dx - origin.dx, closeTo(140 + 40, 1.0));
    // Release/cancel with the same selection: instead of snapping away, the
    // glass keeps shrinking on the press spring and then hands back the flat
    // highlight at the selected option.
    await tester.pumpWidget(build(apart: false, pressed: false));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isTrue);
    final shrinking = tester
        .widgetList<DropletSurface>(find.byType(DropletSurface))
        .where((s) => !s.material!.isSolid);
    if (shrinking.isNotEmpty) {
      final rect = tester.getRect(
        find.byWidgetPredicate(
          (w) => w is DropletSurface && !w.material!.isSolid,
        ),
      );
      expect(rect.width, lessThan(grown.width));
    }
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    final resting = tester
        .widgetList<DropletSurface>(find.byType(DropletSurface))
        .where((s) => s.material!.isSolid)
        .toList();
    expect(resting, hasLength(1));
    expect(
      tester.getRect(find.byType(DropletSurface)).center.dx - origin.dx,
      closeTo(rest.center.dx, 1.0),
    );
  });

  testWidgets('highlight fades 140 ms ease-out on entry and cancel without '
      'jump or bud coupling', (tester) async {
    const rest = Rect.fromLTWH(10, 8, 80, 32);
    const press = Rect.fromLTWH(140, 8, 80, 32);
    Widget build({
      required bool apart,
      required bool pressed,
      bool settle = false,
    }) => _host(
      SizedBox(
        width: 232,
        height: 48,
        child: _lens(
          target: apart ? press : rest,
          selectedTarget: rest,
          apart: apart,
          pressed: pressed,
          child: const SizedBox(
            width: 232,
            height: 48,
            child: ColoredBox(color: Color(0xff208020)),
          ),
        ),
      ),
    );
    double highlightOpacity() {
      final surface = find.byWidgetPredicate(
        (w) => w is DropletSurface && w.material?.isSolid == true,
      );
      if (surface.evaluate().isEmpty) return 0;
      final opacities = find.ancestor(
        of: surface.first,
        matching: find.byType(Opacity),
      );
      if (opacities.evaluate().isEmpty) return 1;
      return tester.widget<Opacity>(opacities.first).opacity;
    }

    await tester.pumpWidget(build(apart: false, pressed: false));
    await tester.pumpAndSettle();
    for (var i = 0; i < 12; i++) {
      await tester.runAsync<void>(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    expect(highlightOpacity(), closeTo(1, 1e-6));

    // Enter apart: highlight stays mounted and fades with ease-out (1 -> 0).
    await tester.pumpWidget(build(apart: true, pressed: true));
    await tester.pump(const Duration(milliseconds: 16));
    final first = highlightOpacity();
    expect(first, greaterThan(0.5));
    expect(first, lessThan(0.95));
    await tester.pump(const Duration(milliseconds: 16));
    final second = highlightOpacity();
    expect(second, lessThan(first));
    // Ease-out drops faster than linear in the first third of the fade.
    expect(second, lessThan(0.7));
    await tester.pump(const Duration(milliseconds: 140));
    expect(highlightOpacity(), closeTo(0, 1e-6));

    // Reset and start a second apart, cancel before 140 ms: the returning
    // highlight continues upward from its current opacity with no jump.
    await tester.pumpWidget(build(apart: false, pressed: false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(build(apart: true, pressed: true));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    final beforeCancel = highlightOpacity();
    expect(beforeCancel, greaterThan(0.2));
    expect(beforeCancel, lessThan(0.9));
    await tester.pumpWidget(build(apart: false, pressed: false));
    await tester.pump(const Duration(milliseconds: 16));
    final afterCancel = highlightOpacity();
    expect(afterCancel, greaterThanOrEqualTo(beforeCancel));
    expect(afterCancel, lessThan(1));
    await tester.pumpAndSettle();
    expect(highlightOpacity(), closeTo(1, 1e-6));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('drag-back settle keeps the lens instead of shrinking it', (
    tester,
  ) async {
    const rest = Rect.fromLTWH(10, 8, 80, 32);
    const press = Rect.fromLTWH(140, 8, 80, 32);
    Widget build({
      required bool apart,
      required bool pressed,
      bool settle = false,
    }) => _host(
      SizedBox(
        width: 232,
        height: 48,
        child: DropletTabsOpticalLens(
          target: apart ? press : rest,
          selectedTarget: rest,
          trackColor: const Color(0xffdddddd),
          surfaceColor: const Color(0xffffffff),
          restingColor: const Color(0x14000000),
          material: DropletMaterial.clear,
          pressed: pressed,
          apart: apart,
          settle: settle,
          child: const SizedBox(
            width: 232,
            height: 48,
            child: ColoredBox(color: Color(0xff802080)),
          ),
        ),
      ),
    );
    await tester.pumpWidget(build(apart: false, pressed: false));
    await tester.pumpAndSettle();
    for (var i = 0; i < 12; i++) {
      await tester.runAsync<void>(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pumpWidget(build(apart: true, pressed: true));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 300));
    final lens = find.byWidgetPredicate(
      (w) => w is DropletSurface && !w.material!.isSolid && w.source != null,
    );
    final grown = tester.getRect(lens);
    // Release back on the already-selected option: settle=true keeps the
    // lens whole while it glides back instead of shrinking on the press spring.
    await tester.pumpWidget(build(apart: false, pressed: false, settle: true));
    await tester.pump(const Duration(milliseconds: 16));
    expect(lens, findsOneWidget);
    final moving = tester.getRect(lens);
    expect(moving.width, greaterThan(grown.width * 0.85));
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    final origin = tester.getTopLeft(find.byType(DropletTabsOpticalLens));
    final solid = find.byWidgetPredicate(
      (w) => w is DropletSurface && w.material!.isSolid,
    );
    expect(solid, findsOneWidget);
    expect(
      tester.getRect(solid).center.dx - origin.dx,
      closeTo(rest.center.dx, 1.0),
    );
  });

  testWidgets(
    'tall vertical track at DPR 2 keeps optical capture under budget',
    (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 2),
            child: Center(
              child: SizedBox(
                width: 170,
                height: 320,
                child: DropletTabsOpticalLens(
                  target: const Rect.fromLTWH(15, 20, 140, 48),
                  selectedTarget: const Rect.fromLTWH(15, 20, 140, 48),
                  axis: Axis.vertical,
                  trackColor: const Color(0xfff3f3f5),
                  surfaceColor: const Color(0xffececee),
                  restingColor: const Color(0x14000000),
                  material: DropletMaterial.clear,
                  pressed: true,
                  paintTrack: false,
                  trackInset: EdgeInsets.zero,
                  trackRadius: 24,
                  child: const SizedBox(
                    width: 170,
                    height: 320,
                    child: ColoredBox(color: Color(0xff2060c0)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      // The hybrid path samples the unpadded real foreground directly.
      // Require a loaded shader and assert the actual retained pixel budget.
      expect(await _waitLabels(tester), const Size(340, 640));
      expect(DropletTabsOpticalLens.debugCaptureCount, 1);
    },
    variant: TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.macOS,
    }),
  );

  testWidgets(
    'hybrid selection paints every tick without widget builds, then returns the pill',
    (tester) async {
      const start = Rect.fromLTWH(4, 4, 100, 40);
      const end = Rect.fromLTWH(4, 92, 100, 40);
      Widget host(
        Rect target, {
        bool reduced = false,
        Color track = const Color(0xff25272b),
        double radius = 24,
        Color ink = const Color(0xff123456),
      }) => _host(
        DropletTabsOpticalLens(
          target: target,
          selectedTarget: target,
          axis: Axis.vertical,
          trackColor: track,
          surfaceColor: const Color(0xff121315),
          restingColor: const Color(0x57000000),
          material: DropletMaterial.clear,
          motion: reduced ? DropletMotion.none : DropletMotion.elastic,
          paintTrack: false,
          trackInset: EdgeInsets.zero,
          trackRadius: radius,
          child: SizedBox(
            width: 108,
            height: 180,
            child: Center(
              child: SizedBox(
                width: 8,
                height: 8,
                child: ColoredBox(color: ink),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(host(start));
      await _waitLabels(tester);
      await tester.pumpAndSettle();
      DropletTabsOpticalLens.resetDebugCounters();
      List<CustomPainter> painters() => tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(DropletTabsOpticalLens),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((paint) => paint.painter!)
          .toList();
      final initial = painters();
      expect(initial, hasLength(2));
      await tester.pumpWidget(host(start));
      final rebuilt = painters();
      for (var i = 0; i < 2; i++) {
        expect(rebuilt[i].shouldRepaint(initial[i]), isFalse);
      }
      await tester.pumpWidget(
        host(start, track: const Color(0xff123456), radius: 18),
      );
      expect(painters().last.shouldRepaint(rebuilt.last), isTrue);
      await tester.pump(const Duration(milliseconds: 96));
      expect(DropletTabsOpticalLens.debugCaptureCount, 0);
      await tester.pumpWidget(host(end));
      double y() => _lensProperty(tester, 'lensY')! as double;
      double glow() => _lensProperty(tester, 'landingGlow')! as double;
      expect(y(), greaterThan(start.center.dy));
      expect(glow(), 0);
      final counts = await _countRebuilds(() async {
        for (var i = 0; i < 18; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      });
      expect(y(), closeTo(end.center.dy, 3));
      expect(glow(), greaterThan(1));
      expect(DropletTabsOpticalLens.debugTickCount, 18);
      expect(DropletTabsOpticalLens.debugCaptureCount, 0);
      expect(counts, isEmpty);
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(glow(), 0);
      expect(y(), end.center.dy);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(host(start, ink: const Color(0xff405060)));
      await tester.pump(const Duration(milliseconds: 16));
      expect(DropletTabsOpticalLens.debugCaptureCount, 1);
      await tester.pumpWidget(host(end, reduced: true));
      expect(_lensProperty(tester, 'labelPixels'), isNull);
      expect(glow(), 0);
      expect(y(), end.center.dy);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'segmented control drops pressed during the 80 ms apart grace window',
    (tester) async {
      String selected = 'a';
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) =>
                DropletSlidingSegmentedControl<String>(
                  groupValue: selected,
                  onValueChanged: (value) {
                    if (value != null) setState(() => selected = value);
                  },
                  children: const {
                    'a': Text('One'),
                    'b': Text('Two'),
                    'c': Text('Three'),
                  },
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Hold on unselected 'c' past the 100 ms apart timer with a parent that
      // does not immediately commit the selection on release, exercising the
      // 80 ms grace window directly.
      await tester.pumpWidget(
        _host(
          DropletSlidingSegmentedControl<String>(
            groupValue: selected,
            onValueChanged: (_) {},
            children: const {
              'a': Text('One'),
              'b': Text('Two'),
              'c': Text('Three'),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Three')),
      );
      await tester.pump(const Duration(milliseconds: 120));
      var lens = tester.widget<DropletTabsOpticalLens>(
        find.byType(DropletTabsOpticalLens),
      );
      expect(lens.apart, isTrue);
      expect(lens.pressed, isTrue);
      // Release without dragging or committing a click: grace keeps apart=true
      // while pressed must drop immediately to false.
      await gesture.up();
      await tester.pump();
      lens = tester.widget<DropletTabsOpticalLens>(
        find.byType(DropletTabsOpticalLens),
      );
      expect(lens.apart, isTrue);
      expect(
        lens.pressed,
        isFalse,
        reason: 'pressed must drop immediately when entering the 80 ms grace',
      );
      // After the 80 ms grace expires, apart clears as well.
      await tester.pump(const Duration(milliseconds: 100));
      lens = tester.widget<DropletTabsOpticalLens>(
        find.byType(DropletTabsOpticalLens),
      );
      expect(lens.apart, isFalse);
      expect(lens.pressed, isFalse);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  group('DropletAnimatedLens externalRect/externalOpen contract', () {
    const baseTarget = Rect.fromLTWH(10, 8, 80, 32);
    const extRect = Rect.fromLTWH(120, 4, 96, 40);

    Widget buildLens({
      Rect target = baseTarget,
      Rect? externalRect,
      double? externalOpen,
      bool snap = false,
      bool tickerEnabled = true,
      void Function(bool traveling)? onTravel,
    }) => _host(
      TickerMode(
        enabled: tickerEnabled,
        child: SizedBox(
          width: 240,
          height: 56,
          child: DropletAnimatedLens<String>(
            target: target,
            externalRect: externalRect,
            externalOpen: externalOpen,
            material: DropletMaterial.clear,
            restingColor: const Color(0x14000000),
            snap: snap,
            child: Builder(
              builder: (context) {
                onTravel?.call(DropletAnimatedLens.isTravelingOf(context));
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );

    Rect surfacePositionedRect(WidgetTester tester) {
      final surface = find.descendant(
        of: find.byType(DropletAnimatedLens<String>),
        matching: find.byType(DropletSurface),
      );
      final positioned = find.ancestor(
        of: surface.first,
        matching: find.byType(Positioned),
      );
      final widget = tester.widget<Positioned>(positioned.first);
      return Rect.fromLTWH(
        widget.left!,
        widget.top!,
        widget.width!,
        widget.height!,
      );
    }

    testWidgets('rejects unpaired and non-finite/empty external inputs', (
      tester,
    ) async {
      await tester.pumpWidget(buildLens(externalRect: extRect));
      expect(tester.takeException(), isA<ArgumentError>());

      await tester.pumpWidget(buildLens(externalOpen: 0.5));
      expect(tester.takeException(), isA<ArgumentError>());

      await tester.pumpWidget(
        buildLens(
          externalRect: const Rect.fromLTWH(double.nan, 0, 20, 20),
          externalOpen: 0.5,
        ),
      );
      expect(tester.takeException(), isA<ArgumentError>());

      await tester.pumpWidget(
        buildLens(externalRect: Rect.zero, externalOpen: 0.5),
      );
      expect(tester.takeException(), isA<ArgumentError>());

      await tester.pumpWidget(
        buildLens(externalRect: extRect, externalOpen: double.nan),
      );
      expect(tester.takeException(), isA<ArgumentError>());

      await tester.pumpWidget(
        buildLens(externalRect: extRect, externalOpen: double.infinity),
      );
      expect(tester.takeException(), isA<ArgumentError>());
    });

    testWidgets('external <-> internal didUpdate transitions cleanly', (
      tester,
    ) async {
      bool? traveling;
      await tester.pumpWidget(
        buildLens(
          externalRect: extRect,
          externalOpen: 0.6,
          onTravel: (v) => traveling = v,
        ),
      );
      await tester.pump();
      expect(surfacePositionedRect(tester), extRect);
      expect(traveling, isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse);

      // Leave external mode -> internal spring resumes toward moved target.
      const moved = Rect.fromLTWH(40, 8, 80, 32);
      await tester.pumpWidget(
        buildLens(target: moved, onTravel: (v) => traveling = v),
      );
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.pumpAndSettle();
      expect(surfacePositionedRect(tester).center.dx, closeTo(80, 0.5));
      expect(traveling, isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('TickerMode off and snap render canonical target rect', (
      tester,
    ) async {
      bool? traveling;
      await tester.pumpWidget(
        buildLens(
          externalRect: extRect,
          externalOpen: 1.0,
          tickerEnabled: false,
          onTravel: (v) => traveling = v,
        ),
      );
      await tester.pump();
      expect(surfacePositionedRect(tester), baseTarget);
      expect(traveling, isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.pumpWidget(
        buildLens(
          externalRect: extRect,
          externalOpen: 1.0,
          snap: true,
          onTravel: (v) => traveling = v,
        ),
      );
      await tester.pump();
      expect(surfacePositionedRect(tester), baseTarget);
      expect(traveling, isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });
}

class _ProbeForeground extends StatelessWidget {
  const _ProbeForeground();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 220,
    height: 48,
    child: Text('foreground', style: TextStyle(fontSize: 14)),
  );
}
