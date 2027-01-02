import 'dart:async';
import 'dart:ui' as ui;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_lens_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_support.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_vertical_demo.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../test/support/rebuild_counts.dart';

const _accentItems = <DropletFloatingTabBarItem>[
  DropletFloatingTabBarItem(
    value: 'music',
    label: 'Music',
    glyph: TabBarGlyphIcon.musicNote03,
  ),
  DropletFloatingTabBarItem(
    value: 'library',
    label: 'Library',
    glyph: TabBarGlyphIcon.library,
  ),
  DropletFloatingTabBarItem(
    value: 'saved',
    label: 'Saved',
    glyph: TabBarGlyphIcon.favourite,
  ),
  DropletFloatingTabBarItem(
    value: 'profile',
    label: 'Profile',
    glyph: TabBarGlyphIcon.user,
  ),
];

Widget _accentTestHost(
  GlobalKey probeKey, {
  Brightness brightness = Brightness.light,
  bool disableAnimations = false,
  bool accessibleNavigation = false,
  bool tickerEnabled = true,
  String selected = 'music',
  int rebuildTick = 0,
}) => MaterialApp(
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      platformBrightness: brightness,
      disableAnimations: disableAnimations,
      accessibleNavigation: accessibleNavigation,
      devicePixelRatio: 1,
    ),
    child: child!,
  ),
  home: Scaffold(
    body: Center(
      child: TickerMode(
        enabled: tickerEnabled,
        child: RepaintBoundary(
          key: probeKey,
          child: MetaData(
            metaData: rebuildTick,
            child: DropletFloatingTabBar(
              items: _accentItems,
              selected: selected,
              onChanged: (_) {},
              semanticLabel: 'Navigation',
            ),
          ),
        ),
      ),
    ),
  ),
);

Future<ui.Image> _makeTestImage() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 1, 1),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(1, 1);
  } finally {
    picture.dispose();
  }
}

void main() {
  testWidgets('floating bar hold frames do not rebuild tabs or glass', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
    );
    await tester.pumpAndSettle();
    final bar = find.byType(DropletFloatingTabBar);
    final rect = tester.getRect(bar);
    final gesture = await tester.startGesture(
      Offset(rect.left + 50, rect.center.dy),
    );
    // Let press swell finish, then sample the held frames.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final counts = await countRebuilds(() async {
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    });
    expect(
      counts['DropletFloatingTabBar'] ?? 0,
      0,
      reason: 'held frames update only the transform layer',
    );
    expect(counts['Text'] ?? 0, 0);
    expect(counts['TabBarGlyph'] ?? 0, 0);
    expect(counts['TabBarGlassSurface'] ?? 0, 0);
    expect(tester.binding.hasScheduledFrame, isTrue);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('floating bar drag frames keep tab subtrees untouched', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TabBarLensDemo())),
    );
    await tester.pumpAndSettle();
    final bar = find.byType(DropletFloatingTabBar).first;
    final rect = tester.getRect(bar);
    final gesture = await tester.startGesture(
      Offset(rect.left + 50, rect.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 16));
    final counts = await countRebuilds(() async {
      await gesture.moveBy(const Offset(30, 0));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    });
    expect(
      counts['Text'] ?? 0,
      lessThanOrEqualTo(1),
      reason: 'only the single COVERS=0.25 ink flip updates the selected tab',
    );
    expect(counts['TabBarGlyph'] ?? 0, lessThanOrEqualTo(1));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    'floating bar fast drag renders authoritative lift, flex lengthen+thin '
    'and drift, then settles cleanly',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
      );
      await tester.pumpAndSettle();
      final bar = find.byType(DropletFloatingTabBar);
      final rect = tester.getRect(bar);
      final lensFinder = find.byType(DropletAnimatedLens<String>);
      final dynamic state = tester.state(bar);
      final restLens = tester.widget<DropletAnimatedLens<String>>(lensFinder);
      final restWidth = restLens.target!.width;
      final restHeight = restLens.target!.height;

      Rect renderedLensRect() {
        final surface = find.descendant(
          of: lensFinder,
          matching: find.byType(DropletSurface),
        );
        final positioned = find.ancestor(
          of: surface.first,
          matching: find.byType(Positioned),
        );
        return Rect.fromLTWH(
          tester.widget<Positioned>(positioned.first).left!,
          tester.widget<Positioned>(positioned.first).top!,
          tester.widget<Positioned>(positioned.first).width!,
          tester.widget<Positioned>(positioned.first).height!,
        );
      }

      void expectRectMatchesState() {
        final drawn = renderedLensRect();
        final lensX = state.debugLensX as double;
        final lensW = state.debugLensW as double;
        final lift = state.debugLift as double;
        final fw = state.debugFlexWidth as double;
        final fh = state.debugFlexHeight as double;
        final drift = state.debugFlexDrift as double;
        expect(drawn.center.dx, closeTo(lensX + drift * fw, 1e-6));
        expect(drawn.width, closeTo((lensW + 16 * lift) * fw, 1e-6));
        expect(drawn.height, closeTo((restHeight + 16 * lift) * fh, 1e-6));
      }

      expectRectMatchesState();
      final gesture = await tester.startGesture(
        Offset(rect.left + 44, rect.center.dy),
      );

      var sawPartialLift = false;
      var maxFlexW = 1.0;
      var minFlexH = 1.0;
      var minFlexW = 1.0;
      var minDriftRight = 0.0;
      var sawRenderedLengthen = false;
      var sawRenderedThin = false;
      var sawRenderedDriftBehind = false;

      final dragCounts = await countRebuilds(() async {
        // Fast rightward sweep (6 × 45 px at 16 ms).
        for (var i = 0; i < 6; i++) {
          await gesture.moveBy(const Offset(45, 0));
          await tester.pump(const Duration(milliseconds: 16));
          expectRectMatchesState();
          final drawn = renderedLensRect();
          final lensX = state.debugLensX as double;
          final lift = state.debugLift as double;
          final fw = state.debugFlexWidth as double;
          final fh = state.debugFlexHeight as double;
          final drift = state.debugFlexDrift as double;
          if (lift > 0.05 && lift < 0.95) sawPartialLift = true;
          if (fw > maxFlexW) maxFlexW = fw;
          if (fw < minFlexW) minFlexW = fw;
          if (fh < minFlexH) minFlexH = fh;
          if (drift < minDriftRight) minDriftRight = drift;
          final unflexedW = (state.debugLensW as double) + 16 * lift;
          final unflexedH = restHeight + 16 * lift;
          if (drawn.width > unflexedW + 0.5) sawRenderedLengthen = true;
          if (drawn.height < unflexedH - 0.5) sawRenderedThin = true;
          if (drawn.center.dx < lensX - 0.1) sawRenderedDriftBehind = true;
          // Target remains undrifted (authoritative logical slot).
          expect(
            tester.widget<DropletAnimatedLens<String>>(lensFinder).externalRect,
            drawn,
          );
        }
      });
      await gesture.up();
      await tester.pump();
      // Immediately after a fast drag, authoritative _lensX still lags >= 8 px
      // from its destination, so _arriving must hold lift until < 8 px.
      var sawArrivingGate = false;
      var sawLoweringAfterArrival = false;
      // Sample the release deceleration / closing tail without rebuilding tabs.
      final settleCounts = await countRebuilds(() async {
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expectRectMatchesState();
          final drawn = renderedLensRect();
          final lift = state.debugLift as double;
          final fw = state.debugFlexWidth as double;
          final fh = state.debugFlexHeight as double;
          final goalX = tester
              .widget<DropletAnimatedLens<String>>(lensFinder)
              .target!
              .center
              .dx;
          if (state.debugArriving == true) {
            sawArrivingGate = true;
            expect(
              ((state.debugLensX as double) - goalX).abs(),
              greaterThanOrEqualTo(8.0),
            );
          }
          if (state.debugLowering == true) {
            sawLoweringAfterArrival = true;
            expect(((state.debugLensX as double) - goalX).abs(), lessThan(8.0));
          }
          if (fw > maxFlexW) maxFlexW = fw;
          if (fw < minFlexW) minFlexW = fw;
          if (fh < minFlexH) minFlexH = fh;
          final unflexedH = restHeight + 16 * lift;
          if (drawn.height < unflexedH - 0.5) sawRenderedThin = true;
        }
      });

      expect(
        sawArrivingGate,
        isTrue,
        reason: 'release must gate on _lensX < 8 px',
      );
      expect(sawLoweringAfterArrival, isTrue);
      expect(sawPartialLift, isTrue, reason: 'lift spring must interpolate');
      expect(
        maxFlexW,
        greaterThan(1.005),
        reason: 'fast rightward sweep must lengthen flex width',
      );
      expect(
        minFlexH,
        lessThan(0.995),
        reason: 'fast rightward sweep must thin flex height',
      );
      expect(
        minDriftRight,
        lessThan(-0.1),
        reason: 'rightward acceleration must produce negative trailing drift',
      );
      expect(sawRenderedLengthen, isTrue);
      expect(sawRenderedThin, isTrue);
      expect(sawRenderedDriftBehind, isTrue);
      expect(dragCounts['DropletFloatingTabBar'] ?? 0, 0);
      expect(dragCounts['Text'] ?? 0, lessThanOrEqualTo(1));
      expect(dragCounts['TabBarGlyph'] ?? 0, lessThanOrEqualTo(1));
      expect(dragCounts['TabBarGlassSurface'] ?? 0, 0);
      expect(settleCounts['DropletFloatingTabBar'] ?? 0, 0);
      expect(settleCounts['Text'] ?? 0, lessThanOrEqualTo(1));
      expect(settleCounts['TabBarGlyph'] ?? 0, lessThanOrEqualTo(1));
      expect(settleCounts['TabBarGlassSurface'] ?? 0, 0);

      await tester.pumpAndSettle();
      final settled = renderedLensRect();
      expect(state.debugLift as double, 0);
      expect(state.debugClear as double, 0);
      expect(state.debugFlexWidth as double, 1);
      expect(state.debugFlexHeight as double, 1);
      expect(state.debugFlexDrift as double, 0);
      expect(state.debugArriving, isFalse);
      expect(state.debugLowering, isFalse);
      expect(settled.width, closeTo(restWidth, 1e-6));
      expect(settled.height, closeTo(restHeight, 1e-6));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'simple tap on selected tab delivers terminal snap tick to lens layer',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
      );
      await tester.pumpAndSettle();
      final bar = find.byType(DropletFloatingTabBar);
      final rect = tester.getRect(bar);
      final lensFinder = find.byType(DropletAnimatedLens<String>);
      final restTarget = tester
          .widget<DropletAnimatedLens<String>>(lensFinder)
          .target!;

      // Press and release on the already-selected tab (no drag, no flex).
      final tap = await tester.startGesture(
        Offset(rect.left + 50, rect.center.dy),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await tap.up();
      await tester.pumpAndSettle();

      final lens = tester.widget<DropletAnimatedLens<String>>(lensFinder);
      expect(lens.externalOpen, 0);
      expect(lens.externalRect, restTarget);
      expect(lens.pressed, isFalse);
      final tabContext = tester.element(find.text('Music'));
      expect(DropletAnimatedLens.isTravelingOf(tabContext), isFalse);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'vertical tabs drag does not rebuild option rows, focus scopes or track glass',
    (tester) async {
      DropletTabsOpticalLens.resetDebugCounters();
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: TabsVerticalDemo())),
        ),
      );
      await tester.pumpAndSettle();
      for (var i = 0; i < 15; i++) {
        await tester.runAsync<void>(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump();
      }
      DropletTabsOpticalLens.resetDebugCounters();
      final track = find.byType(TabBarGlassSurface);
      final rect = tester.getRect(track);
      final gesture = await tester.startGesture(
        Offset(rect.center.dx, rect.top + 24),
      );
      final counts = await countRebuilds(() async {
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(0, 14));
          await tester.pump(const Duration(milliseconds: 16));
        }
        for (var i = 0; i < 10; i++) {
          await gesture.moveBy(const Offset(0, -14));
          await tester.pump(const Duration(milliseconds: 16));
        }
      });
      await gesture.up();
      await tester.pumpAndSettle();

      expect(
        DropletTabsOpticalLens.debugCaptureCount,
        0,
        reason: 'dragging must reuse the cached foreground snapshot',
      );
      expect(counts['TabBarGlassSurface'] ?? 0, 0);
      expect(counts['DropletActionTarget'] ?? 0, 0);
      expect(counts['TabBarGlyph'] ?? 0, 0);
      expect(counts['Text'] ?? 0, 0);
      expect(counts['Focus'] ?? 0, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'vertical tabs apart hold opens after 100 ms and cancel clears without rebuilding option rows',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: TabsVerticalDemo())),
        ),
      );
      await tester.pumpAndSettle();
      final crop = tester.getCenter(find.text('Crop'));
      final counts = await countRebuilds(() async {
        final gesture = await tester.startGesture(crop);
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          tester
              .widget<DropletTabsOpticalLens>(
                find.byType(DropletTabsOpticalLens),
              )
              .apart,
          isFalse,
        );
        await tester.pump(const Duration(milliseconds: 50));
        expect(
          tester
              .widget<DropletTabsOpticalLens>(
                find.byType(DropletTabsOpticalLens),
              )
              .apart,
          isTrue,
        );
        // Cancel leaves selection on Select and clears apart without
        // rebuilding the static option rows or track glass.
        await gesture.cancel();
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester
              .widget<DropletTabsOpticalLens>(
                find.byType(DropletTabsOpticalLens),
              )
              .apart,
          isFalse,
        );
      });
      await tester.pumpAndSettle();
      expect(find.text('Move, align and resize layers'), findsOneWidget);
      expect(counts['TabBarGlassSurface'] ?? 0, 0);
      expect(counts['DropletActionTarget'] ?? 0, 0);
      expect(counts['TabBarGlyph'] ?? 0, 0);
      expect(counts['Text'] ?? 0, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'floating bar shadows reuse canonical lists and isolate background blur',
    (tester) async {
      expect(
        identical(
          tabBarShadow(Brightness.light, floating: true),
          tabBarShadow(Brightness.light, floating: true),
        ),
        isTrue,
      );
      expect(
        identical(
          tabBarShadow(Brightness.dark, floating: true),
          tabBarShadow(Brightness.dark, floating: true),
        ),
        isTrue,
      );
      expect(
        identical(
          tabBarShadow(Brightness.light, floating: false),
          tabBarShadow(Brightness.dark, floating: false),
        ),
        isTrue,
      );
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
      );
      await tester.pumpAndSettle();
      final backgroundSurface = find.descendant(
        of: find.byType(TabBarGlassSurface),
        matching: find.byType(DropletSurface),
      );
      expect(
        find.ancestor(
          of: backgroundSurface.first,
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );
    },
  );

  testWidgets(
    'floating bar switches selected foreground ink to base ink at COVERS 0.25',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: TabBarBasicDemo())),
      );
      await tester.pumpAndSettle();
      final bar = find.byType(DropletFloatingTabBar);
      final dynamic state = tester.state(bar);
      Color musicColor() =>
          tester.widget<Text>(find.text('Music')).style!.color!;
      // At rest, selected label uses accent ink (#0055B3 light).
      expect(state.debugCovers, isFalse);
      expect(musicColor(), const Color(0xFF0055B3));

      final rect = tester.getRect(bar);
      final gesture = await tester.startGesture(
        Offset(rect.left + 50, rect.center.dy),
      );
      var sawCovered = false;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final clear = state.debugClear as double;
        final covered = state.debugCovers as bool;
        expect(covered, clear >= 0.25);
        if (covered) {
          sawCovered = true;
          expect(musicColor(), const Color(0xFF171717));
        } else {
          expect(musicColor(), const Color(0xFF0055B3));
        }
      }
      expect(sawCovered, isTrue);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(state.debugCovers, isFalse);
      expect(musicColor(), const Color(0xFF0055B3));
    },
  );

  testWidgets(
    'TabBarGlassSurface RepaintBoundary still updates when live DropletScene backdrop changes',
    (tester) async {
      final probeKey = GlobalKey();
      Widget scene(Color color) => MaterialApp(
        home: Scaffold(
          body: RepaintBoundary(
            key: probeKey,
            child: SizedBox(
              width: 240,
              height: 100,
              child: DropletScene.painted(
                painter: _SolidStagePainter(color),
                child: Center(
                  child: SizedBox(
                    width: 180,
                    height: 52,
                    child: TabBarGlassSurface(
                      material: tabBarSurfaceMaterial(Brightness.light),
                      shape: const StadiumBorder(),
                      shadows: tabBarShadow(Brightness.light, floating: true),
                      rim: tabBarRim(Brightness.light),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      Future<(int, int, int)> centerRgb() async {
        final boundary =
            probeKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final result = await tester.runAsync<(int, int, int)>(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          try {
            final data = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            final offset =
                ((image.height ~/ 2) * image.width + (image.width ~/ 2)) * 4;
            return (
              data.getUint8(offset),
              data.getUint8(offset + 1),
              data.getUint8(offset + 2),
            );
          } finally {
            image.dispose();
          }
        });
        return result!;
      }

      await tester.pumpWidget(scene(const Color(0xFFFF0000)));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync<void>(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      final redSample = await centerRgb();
      expect(
        redSample.$1,
        greaterThan(redSample.$3 + 20),
        reason: 'glass surface must reflect initial red scene backdrop',
      );

      await tester.pumpWidget(scene(const Color(0xFF0000FF)));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync<void>(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      final blueSample = await centerRgb();
      expect(
        blueSample.$3,
        greaterThan(blueSample.$1 + 20),
        reason:
            'RepaintBoundary must not freeze stale pixels when scene changes',
      );
    },
  );

  testWidgets(
    'floating bar caches accent front label layer, clips/magnifies inside lens, preserves semantics',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final probeKey = GlobalKey();
      Widget app(Brightness brightness, {bool reduceMotion = false}) =>
          _accentTestHost(
            probeKey,
            brightness: brightness,
            disableAnimations: reduceMotion,
          );

      try {
        await tester.pumpWidget(app(Brightness.light));
        await _pumpAsyncFrames(tester);
        final bar = find.byType(DropletFloatingTabBar);
        final dynamic state = tester.state(bar);
        expect(state.debugHasAccentSnapshot, isTrue);
        expect(state.debugAccentCaptureCount, 1);

        // Exactly 4 interactive tab semantics nodes (overlay adds none).
        for (final label in ['Music', 'Library', 'Saved', 'Profile']) {
          expect(find.bySemanticsLabel(label), findsOneWidget);
        }

        // Hold & drag to Library: lens covers slot 1 (base ink underneath),
        // cached accent snapshot is reused with zero extra captures.
        final probeOrigin = tester.getTopLeft(find.byKey(probeKey));
        final barRect = tester.getRect(bar);
        final gesture = await tester.startGesture(
          Offset(barRect.left + 50, barRect.center.dy),
        );
        await tester.pump(const Duration(milliseconds: 16));
        await gesture.moveBy(const Offset(86, 0));
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(state.debugCovers, isTrue);
        expect(state.debugAccentCaptureCount, 1);

        final localBar = barRect.shift(-probeOrigin);
        final libraryClip = Rect.fromLTWH(
          localBar.left + 8 + 86,
          localBar.top,
          86,
          localBar.height,
        );
        final profileClip = Rect.fromLTWH(
          localBar.left + 8 + 86 * 3,
          localBar.top,
          86,
          localBar.height,
        );
        expect(
          await _countBlueAccentPixels(tester, probeKey, libraryClip),
          greaterThan(15),
          reason: 'lifted lens must render clipped/magnified accent ink over the covered tab',
        );
        expect(
          await _countBlueAccentPixels(tester, probeKey, profileClip),
          0,
          reason: 'uncovered tab outside the lens must remain neutral base ink',
        );

        await gesture.up();
        await tester.pumpAndSettle();
        expect(state.debugAccentCaptureCount, 1);

        // Switching brightness invalidates and re-captures once.
        await tester.pumpWidget(app(Brightness.dark));
        await _pumpAsyncFrames(tester);
        expect(state.debugAccentCaptureCount, 2);

        // Reduced motion clears and skips the accent overlay snapshot.
        await tester.pumpWidget(app(Brightness.light, reduceMotion: true));
        await tester.pumpAndSettle();
        expect(state.debugHasAccentSnapshot, isFalse);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'floating bar stops retrying persistent accent capture failures, keeps live fallback, and recovers on key change',
    (tester) async {
      final probeKey = GlobalKey();
      await tester.pumpWidget(
        _accentTestHost(probeKey, disableAnimations: true),
      );
      await tester.pump();
      final bar = find.byType(DropletFloatingTabBar);
      final dynamic state = tester.state(bar);
      state.debugCaptureAccentImage = (RenderRepaintBoundary _, double _) =>
          Future<ui.Image>.error(StateError('capture unsupported'));

      await tester.pumpWidget(_accentTestHost(probeKey));
      await _pumpAsyncFrames(tester, 1);
      final afterInitial = state.debugAccentCaptureAttempts as int;
      final idleHasScheduledFrame = tester.binding.hasScheduledFrame;

      await _pumpAsyncFrames(tester, 10);
      final afterFrames = state.debugAccentCaptureAttempts as int;

      final barRect = tester.getRect(bar);
      final gesture = await tester.startGesture(
        Offset(barRect.left + 50, barRect.center.dy),
      );
      await _pumpAsyncFrames(tester, 10);
      expect(state.debugCovers, isTrue);
      expect(
        tester.widget<Text>(find.text('Music')).style!.color,
        const Color(0xFF171717),
        reason: 'live COVERS ink cut stays active during capture fallback',
      );
      await gesture.up();
      await tester.pumpAndSettle();
      final afterGesture = state.debugAccentCaptureAttempts as int;

      for (var i = 1; i <= 5; i++) {
        await tester.pumpWidget(_accentTestHost(probeKey, rebuildTick: i));
        await _pumpAsyncFrames(tester, 1);
      }
      final afterRebuilds = state.debugAccentCaptureAttempts as int;
      expect(idleHasScheduledFrame, isFalse);
      expect(state.debugAccentCaptureCount, 0);
      expect(state.debugHasAccentSnapshot, isFalse);
      expect(afterInitial, 1);
      expect(afterFrames, 1);
      expect(afterGesture, 1);
      expect(afterRebuilds, 1);

      // Switching to a new key recovers when capture works again.
      state.debugCaptureAccentImage = null;
      await tester.pumpWidget(
        _accentTestHost(probeKey, brightness: Brightness.dark),
      );
      await _pumpAsyncFrames(tester);
      expect(state.debugAccentCaptureAttempts, 2);
      expect(state.debugAccentCaptureCount, 1);
      expect(state.debugHasAccentSnapshot, isTrue);

      // A failing new key drops the stale snapshot from the prior key.
      state.debugCaptureAccentImage = (RenderRepaintBoundary _, double _) =>
          Future<ui.Image>.error(StateError('dark->light failed'));
      await tester.pumpWidget(_accentTestHost(probeKey));
      await _pumpAsyncFrames(tester, 5);
      expect(state.debugAccentCaptureAttempts, 3);
      expect(state.debugAccentCaptureCount, 1);
      expect(state.debugHasAccentSnapshot, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'floating bar recovers from mid-capture failure on key change and disposes in-flight capture on unmount',
    (tester) async {
      final probeKey = GlobalKey();
      await tester.pumpWidget(
        _accentTestHost(probeKey, disableAnimations: true),
      );
      await tester.pump();
      final bar = find.byType(DropletFloatingTabBar);
      final dynamic state = tester.state(bar);

      final pendingFail = Completer<ui.Image>();
      state.debugCaptureAccentImage = (RenderRepaintBoundary _, double _) =>
          pendingFail.future;
      await tester.pumpWidget(_accentTestHost(probeKey));
      await tester.pump();
      expect(state.debugAccentCaptureAttempts, 1);

      // Key changes while first capture is in flight, then first capture throws.
      state.debugCaptureAccentImage = null;
      await tester.pumpWidget(
        _accentTestHost(probeKey, brightness: Brightness.dark),
      );
      await tester.pump();
      pendingFail.completeError(StateError('stale capture failed'));
      await _pumpAsyncFrames(tester);
      expect(state.debugAccentCaptureAttempts, 2);
      expect(state.debugAccentCaptureCount, 1);
      expect(state.debugHasAccentSnapshot, isTrue);

      // In-flight capture resolving after dispose releases the ui.Image.
      final pendingImage = Completer<ui.Image>();
      final leakedCheck = await tester.runAsync<ui.Image>(_makeTestImage);
      state.debugCaptureAccentImage = (RenderRepaintBoundary _, double _) =>
          pendingImage.future;
      await tester.pumpWidget(_accentTestHost(probeKey));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      pendingImage.complete(leakedCheck!);
      await _pumpAsyncFrames(tester, 2);
      expect(leakedCheck.debugDisposed, isTrue);
      expect(tester.takeException(), isNull);

      // In-flight capture failing after dispose does not reschedule or throw.
      final probeKey2 = GlobalKey();
      await tester.pumpWidget(
        _accentTestHost(probeKey2, disableAnimations: true),
      );
      await tester.pump();
      final dynamic state2 = tester.state(find.byType(DropletFloatingTabBar));
      final pendingDisposeFail = Completer<ui.Image>();
      state2.debugCaptureAccentImage = (RenderRepaintBoundary _, double _) =>
          pendingDisposeFail.future;
      await tester.pumpWidget(_accentTestHost(probeKey2));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      pendingDisposeFail.completeError(StateError('late failure'));
      await _pumpAsyncFrames(tester, 2);
      expect(tester.takeException(), isNull);
    },
  );

  for (final trigger in [
    'disableAnimations',
    'accessibleNavigation',
    'tickerMode',
    'selectedUpdate',
  ]) {
    testWidgets('floating bar clears stale accent overlay on $trigger snap', (
      tester,
    ) async {
      final probeKey = GlobalKey();
      final snap = ValueNotifier<bool>(false);
      await tester.pumpWidget(
        ValueListenableBuilder<bool>(
          valueListenable: snap,
          builder: (context, snapped, _) => _accentTestHost(
            probeKey,
            disableAnimations: snapped && trigger == 'disableAnimations',
            accessibleNavigation: snapped && trigger == 'accessibleNavigation',
            tickerEnabled: !(snapped && trigger == 'tickerMode'),
            selected: snapped && trigger == 'selectedUpdate'
                ? 'profile'
                : 'music',
          ),
        ),
      );
      await _pumpAsyncFrames(tester);
      final bar = find.byType(DropletFloatingTabBar);
      final probeOrigin = tester.getTopLeft(find.byKey(probeKey));
      final barRect = tester.getRect(bar);
      final localBar = barRect.shift(-probeOrigin);
      final libraryClip = Rect.fromLTWH(
        localBar.left + 8 + 86,
        localBar.top,
        86,
        localBar.height,
      );

      final gesture = await tester.startGesture(
        Offset(barRect.left + 50, barRect.center.dy),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await gesture.moveBy(const Offset(86, 0));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final beforeBlue = await _countBlueAccentPixels(
        tester,
        probeKey,
        libraryClip,
      );
      expect(beforeBlue, greaterThan(15));

      final dynamic state = tester.state(bar);
      final painterBefore = state.debugLensFrameCount;
      // Rebuild/paint directly in-frame without advancing transient ticker
      // callbacks so _lensFrame stays unchanged while _snapLens runs.
      snap.value = true;
      tester.binding.drawFrame();
      final painterAfter = state.debugLensFrameCount;
      final afterBlue = await _countBlueAccentPixels(
        tester,
        probeKey,
        libraryClip,
      );
      expect(painterAfter, painterBefore);
      expect(afterBlue, 0);

      await gesture.cancel();
      await tester.pumpAndSettle();
      snap.dispose();
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _pumpAsyncFrames(WidgetTester tester, [int count = 8]) async {
  for (var i = 0; i < count; i++) {
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<int> _countBlueAccentPixels(
  WidgetTester tester,
  GlobalKey probeKey,
  Rect clip,
) async {
  final boundary =
      probeKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final count = await tester.runAsync<int>(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final x0 = clip.left.floor().clamp(0, image.width - 1);
      final x1 = clip.right.ceil().clamp(0, image.width);
      final y0 = clip.top.floor().clamp(0, image.height - 1);
      final y1 = clip.bottom.ceil().clamp(0, image.height);
      var hits = 0;
      for (var y = y0; y < y1; y++) {
        for (var x = x0; x < x1; x++) {
          final i = (y * image.width + x) * 4;
          final r = data.getUint8(i);
          final g = data.getUint8(i + 1);
          final b = data.getUint8(i + 2);
          if (b - r > 35 && b > g) hits++;
        }
      }
      return hits;
    } finally {
      image.dispose();
    }
  });
  return count!;
}

class _SolidStagePainter extends CustomPainter {
  const _SolidStagePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(color, BlendMode.src);
  }

  @override
  bool shouldRepaint(_SolidStagePainter oldDelegate) =>
      color != oldDelegate.color;
}
