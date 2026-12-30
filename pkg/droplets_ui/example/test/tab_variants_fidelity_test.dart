import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_lens_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_support.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_vertical_demo.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(
  Widget child, {
  ThemeData? theme,
  TextScaler? scaler,
  bool reduceMotion = false,
  Brightness brightness = Brightness.light,
}) => MaterialApp(
  theme: theme,
  builder: (context, inner) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: scaler,
      disableAnimations: reduceMotion,
      platformBrightness: brightness,
    ),
    child: inner!,
  ),
  home: Scaffold(body: Center(child: child)),
);

DropletAnimatedLens<String> _lens(WidgetTester tester) =>
    tester.widget<DropletAnimatedLens<String>>(
      find.byType(DropletAnimatedLens<String>),
    );

DropletTabsOpticalLens _verticalLens(WidgetTester tester) =>
    tester.widget<DropletTabsOpticalLens>(find.byType(DropletTabsOpticalLens));

void main() {
  testWidgets(
    'tab bar uses the shared light hybrid surface, floating shadow and rim',
    (tester) async {
      await tester.pumpWidget(_host(const TabBarBasicDemo()));
      await tester.pumpAndSettle();
      final surface = find.byType(TabBarGlassSurface);
      expect(surface, findsOneWidget);
      final widget = tester.widget<TabBarGlassSurface>(surface);
      expect(widget.material, DropletMaterial.hybrid);
      expect(widget.material.blurSigma, 10);
      expect(widget.rim?.hairline, const Color(0x1A000000));
      expect(widget.shadows.single.offset, const Offset(0, 8));
      expect(widget.shadows.single.color.a, closeTo(0.12, 0.01));
      final stadium = tester.getSize(surface);
      expect(stadium.width, 360);
      expect(stadium.height, 62);
    },
  );

  testWidgets('dark tab bar keeps the dark hybrid surface and shadow', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const TabBarLensDemo(), brightness: Brightness.dark),
    );
    await tester.pumpAndSettle();
    final surfaces = tester
        .widgetList<TabBarGlassSurface>(find.byType(TabBarGlassSurface))
        .toList();
    expect(surfaces, hasLength(2));
    for (final surface in surfaces) {
      expect(surface.material, DropletMaterial.hybridDark);
      expect(surface.shadows.single.color.a, closeTo(0.18, 0.01));
    }
  });

  testWidgets('dragging a floating tab past the end selects the end tab', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TabBarBasicDemo()));
    await tester.pumpAndSettle();
    final bar = find.byType(DropletFloatingTabBar);
    final rect = tester.getRect(bar);
    final gesture = await tester.startGesture(
      Offset(rect.left + 50, rect.center.dy),
    );
    await tester.pump();
    await gesture.moveTo(Offset(rect.right + 60, rect.center.dy));
    await tester.pump(const Duration(milliseconds: 16));
    // The bar has left its rest place while held past the end.
    expect(tester.widget<DropletFloatingTabBar>(bar).selected, 'music');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<DropletFloatingTabBar>(bar).selected, 'profile');
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('floating bar settles to zero pending frames after a tap', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TabBarBasicDemo()));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Library'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropletFloatingTabBar>(find.byType(DropletFloatingTabBar))
          .selected,
      'library',
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.byType(DropletFloatingTabBar), findsOneWidget);
  });

  testWidgets(
    'vertical track uses the shared hybrid surface and panel shadow',
    (tester) async {
      await tester.pumpWidget(_host(const TabsVerticalDemo()));
      await tester.pumpAndSettle();
      final surface = find.byType(TabBarGlassSurface);
      final widget = tester.widget<TabBarGlassSurface>(surface);
      expect(widget.material, DropletMaterial.hybrid);
      expect(widget.rim?.hairline, const Color(0x1A000000));
      expect(widget.shadows.single.color.a, closeTo(0.032, 0.005));
      expect(widget.shadows.single.offset.dy, closeTo(7.4, 0.01));
      final lens = _verticalLens(tester);
      expect(lens.axis, Axis.vertical);
      expect(lens.material, DropletMaterial.clear);
      expect(lens.restingColor, const Color(0x13000000));
      expect(lens.pressed, isFalse);
      expect(lens.paintTrack, isFalse);
    },
  );

  testWidgets('vertical quick click travels without a press timer', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TabsVerticalDemo()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crop'));
    await tester.pump(const Duration(milliseconds: 16));
    // Selection is immediate; the lens is already travelling (opened by the
    // 6% travel rule) while `pressed` stays false like upstream's quick click.
    expect(find.text('Trim frame to 16:9 or 4:5'), findsOneWidget);
    expect(_verticalLens(tester).pressed, isFalse);
    await tester.pumpAndSettle();
    expect(_verticalLens(tester).pressed, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('vertical press-and-hold opens glass apart after 100 ms', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TabsVerticalDemo()));
    await tester.pumpAndSettle();
    final crop = tester.getCenter(find.text('Crop'));
    final gesture = await tester.startGesture(crop);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_verticalLens(tester).pressed, isFalse);
    await tester.pump(const Duration(milliseconds: 50));
    expect(_verticalLens(tester).pressed, isTrue);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Trim frame to 16:9 or 4:5'), findsOneWidget);
    expect(_verticalLens(tester).pressed, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('vertical drag moves the lens and selects the nearest option', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TabsVerticalDemo()));
    await tester.pumpAndSettle();
    final type = tester.getCenter(find.text('Type'));
    final gesture = await tester.startGesture(type);
    await tester.pump();
    await gesture.moveTo(type + const Offset(0, -8));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_verticalLens(tester).pressed, isTrue);
    await gesture.moveTo(type + const Offset(0, -44));
    await tester.pump(const Duration(milliseconds: 16));
    final target = _verticalLens(tester).target!;
    expect(target.center.dy, lessThan(type.dy));
    await gesture.moveTo(type + const Offset(0, -88));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Move, align and resize layers'), findsOneWidget);
    expect(_verticalLens(tester).pressed, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('vertical keyboard selection snaps and keeps one tab stop', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TabsVerticalDemo()));
    await tester.pumpAndSettle();
    final node = Focus.of(tester.element(find.text('Select').first));
    node.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(find.text('Trim frame to 16:9 or 4:5'), findsOneWidget);
    // A key change snaps: the very next frame already targets Crop, with no
    // in-between travel.
    // Option one sits at y = pad(4) + 40 + gap(4) .. +40, so its centre is 68.
    expect(_verticalLens(tester).target!.center.dy, closeTo(68, 0.01));
    expect(_verticalLens(tester).target!.height, 40);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(find.text('Group, mask and reorder'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduced motion snaps both tab surfaces without tickers', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TabBarBasicDemo(), reduceMotion: true));
    await tester.pumpAndSettle();
    final barLens = _lens(tester);
    expect(barLens.snap, isTrue);
    await tester.tap(find.bySemanticsLabel('Saved'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(
      tester
          .widget<DropletFloatingTabBar>(find.byType(DropletFloatingTabBar))
          .selected,
      'saved',
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(
      _host(const TabsVerticalDemo(), reduceMotion: true),
    );
    await tester.pumpAndSettle();
    expect(_verticalLens(tester).snap, isTrue);
    await tester.tap(find.text('Layers'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('Group, mask and reorder'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('held and dragged floating lenses distinguish frosted and liquid', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TabBarLensDemo()));
    await tester.pumpAndSettle();
    final bars = find.byType(DropletFloatingTabBar);
    final lensFinder = find.byType(DropletAnimatedLens<String>);
    expect(lensFinder, findsNWidgets(2));
    var frosted = tester.widget<DropletAnimatedLens<String>>(lensFinder.at(0));
    var liquid = tester.widget<DropletAnimatedLens<String>>(lensFinder.at(1));
    // Both bars rest as flat 7.5% pills, but their lifted materials differ:
    // upstream frosted face vs the kit's clear liquid lens.
    expect(frosted.restingColor, const Color(0x13000000));
    expect(liquid.restingColor, const Color(0x13000000));
    expect(frosted.material!.tint, const Color(0x80FFFFFF));
    expect(frosted.material!.blurSigma, 10);
    expect(frosted.material, DropletMaterial.frosted);
    expect(liquid.material, DropletMaterial.clear);
    // Source-derived lifted geometry: PILL_OVER 4, bar height 62 -> resting
    // pill 94 x 54 (half 47). The lifted lens grows 16 px wider and taller
    // via externalRect driven by the bar's rise + createFlex springs.
    const column = 86.0;
    const pillWidth = 94.0;
    const pillHeight = 54.0;
    expect(frosted.externalRect, const Rect.fromLTWH(8 - 4, 4, 94, 54));
    expect(frosted.target, const Rect.fromLTWH(8 - 4, 4, 94, 54));
    final firstRect = tester.getRect(bars.at(0));
    final firstCenterY = firstRect.center.dy;
    // Press Home on the frosted bar: the lens lifts immediately in place.
    final gesture = await tester.startGesture(
      Offset(firstRect.left + 8 + column / 2, firstCenterY),
    );
    await tester.pump();
    frosted = tester.widget<DropletAnimatedLens<String>>(lensFinder.at(0));
    liquid = tester.widget<DropletAnimatedLens<String>>(lensFinder.at(1));
    expect(frosted.pressed, isTrue);
    expect(frosted.dragging, isFalse);
    expect(frosted.target!.center.dx, closeTo(8 + column / 2, 0.01));
    expect(frosted.target!.width, pillWidth);
    expect(frosted.target!.height, pillHeight);
    expect(liquid.pressed, isFalse);
    expect(liquid.dragging, isFalse);
    expect(liquid.target, const Rect.fromLTWH(8 - 4, 4, 94, 54));
    // Drag 30 px within the first slot: the lens follows the pointer while
    // held, elongated by dragging, and stays above its rest for > TAB_BAR.hang
    // (0.22 s) while the pointer is still down.
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump(const Duration(milliseconds: 16));
    frosted = tester.widget<DropletAnimatedLens<String>>(lensFinder.at(0));
    expect(frosted.pressed, isTrue);
    expect(frosted.dragging, isTrue);
    expect(frosted.target!.center.dx, closeTo(8 + column / 2 + 30, 0.01));
    expect(frosted.material!.tint, const Color(0x80FFFFFF));
    // Pump realistic 16 ms frames past the 0.25 s critically damped rise
    // spring so dt clamping (50 ms max) does not freeze the test mid-rise.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final heldFrosted = tester.widget<DropletAnimatedLens<String>>(
      lensFinder.at(0),
    );
    expect(heldFrosted.pressed, isTrue);
    expect(
      heldFrosted.externalRect!.width,
      closeTo(pillWidth + 16, 0.5),
      reason: 'held lens must lift to +16 px wider via rise spring',
    );
    expect(
      heldFrosted.externalRect!.height,
      closeTo(pillHeight + 16, 0.5),
      reason: 'held lens must lift to +16 px taller via rise spring',
    );
    expect(
      tester.widget<DropletAnimatedLens<String>>(lensFinder.at(1)).pressed,
      isFalse,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.widget<DropletFloatingTabBar>(bars.at(0)).selected, 'home');
    expect(tester.widget<DropletFloatingTabBar>(bars.at(1)).selected, 'home');
    expect(
      tester.widget<DropletAnimatedLens<String>>(lensFinder.at(0)).pressed,
      isFalse,
    );
    // Drag Home onto Search (one column = 86 px): target follows to slot 1
    // (x = 8 + 1.5 * 86 = 137), release selects Search on the frosted bar only.
    final drag = await tester.startGesture(
      Offset(firstRect.left + 8 + column / 2, firstCenterY),
    );
    await tester.pump();
    await drag.moveBy(const Offset(column, 0));
    await tester.pump(const Duration(milliseconds: 16));
    frosted = tester.widget<DropletAnimatedLens<String>>(lensFinder.at(0));
    expect(frosted.pressed, isTrue);
    expect(frosted.dragging, isTrue);
    expect(frosted.target!.center.dx, closeTo(8 + column * 1.5, 0.01));
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.widget<DropletFloatingTabBar>(bars.at(0)).selected, 'search');
    expect(tester.widget<DropletFloatingTabBar>(bars.at(1)).selected, 'home');
    expect(
      tester.widget<DropletAnimatedLens<String>>(lensFinder.at(1)).material,
      DropletMaterial.clear,
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('floating lens keeps its 220 ms hang then lowers', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TabBarBasicDemo()));
    await tester.pumpAndSettle();
    final bar = find.byType(DropletFloatingTabBar);
    final rect = tester.getRect(bar);
    final gesture = await tester.startGesture(
      Offset(rect.left + 50, rect.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(_lens(tester).pressed, isTrue);
    await gesture.up();
    // Advance in 16 ms frames (matching ticker dt clamping): at ~144 ms the
    // 220 ms hang has not elapsed; by ~256 ms it lowers.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_lens(tester).pressed, isTrue);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_lens(tester).pressed, isFalse);
    await tester.pumpAndSettle();
    expect(_lens(tester).externalOpen, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('TickerMode off snaps floating bar lens to selected tab', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(const TickerMode(enabled: false, child: TabBarBasicDemo())),
    );
    await tester.pump();
    final bar = find.byType(DropletFloatingTabBar);
    final before = _lens(tester);
    expect(before.externalRect!.center.dx, closeTo(51, 0.01));
    await tester.tap(find.text('Profile'));
    await tester.pump();
    final after = _lens(tester);
    expect(tester.widget<DropletFloatingTabBar>(bar).selected, 'profile');
    expect(after.externalRect!.center.dx, closeTo(309, 0.01));
    expect(after.externalOpen, 0);
    expect(after.pressed, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('vertical tabs grow with text scaling', (tester) async {
    await tester.pumpWidget(
      _host(const TabsVerticalDemo(), scaler: const TextScaler.linear(1.5)),
    );
    await tester.pumpAndSettle();
    final surface = find.byType(TabBarGlassSurface);
    expect(tester.getSize(surface).width, greaterThan(105));
    expect(tester.getSize(surface).height, 180);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(
      _host(const TabsVerticalDemo(), scaler: const TextScaler.linear(2.5)),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(surface).height, greaterThan(180));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'live glass surface relies on face rim, solid fallback keeps ring',
    (tester) async {
      const rim = TabBarRim(hairline: Color(0x1A000000));
      Widget build(DropletMaterial material) => _host(
        TabBarGlassSurface(
          material: material,
          shape: const StadiumBorder(),
          rim: rim,
          child: const SizedBox(width: 200, height: 48),
        ),
      );
      bool hasRimPainter() => find
          .descendant(
            of: find.byType(TabBarGlassSurface),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is CustomPaint &&
                  w.painter != null &&
                  w.painter.runtimeType.toString().contains('TabRim'),
            ),
          )
          .evaluate()
          .isNotEmpty;
      await tester.pumpWidget(
        build(DropletMaterial.hybridFor(Brightness.light)),
      );
      await tester.pumpAndSettle();
      // Live hybrid face already draws its face hairline in DropletSurface;
      // no second inset ring is painted above it.
      expect(hasRimPainter(), isFalse);
      await tester.pumpWidget(
        build(const DropletMaterial.solid(Color(0xffffffff))),
      );
      await tester.pump();
      // Solid fallback cannot draw a face hairline, so the explicit ring stays.
      expect(hasRimPainter(), isTrue);
    },
  );

  testWidgets(
    'tabs basic uses DropletScene, hybrid surface, 48px lg bar, control shadow and crisp ink',
    (tester) async {
      await tester.pumpWidget(_host(const TabsBasicDemo()));
      await tester.pumpAndSettle();

      expect(find.byType(DropletScene), findsOneWidget);
      final surfaceFinder = find.byType(TabBarGlassSurface);
      final surface = tester.widget<TabBarGlassSurface>(surfaceFinder);
      expect(surface.material, DropletMaterial.hybrid);
      expect(surface.rim?.hairline, const Color(0x1A000000));
      expect(surface.shadows.single.offset, const Offset(0, 7));
      expect(surface.shadows.single.color.a, closeTo(0.012, 0.002));
      expect(
        surface.shadows.single.blurRadius,
        closeTo((2.2 - 0.5) / 0.57735, 0.01),
      );
      expect(tester.getSize(surfaceFinder).height, 48.0);

      final lens = tester.widget<DropletTabsOpticalLens>(
        find.byType(DropletTabsOpticalLens),
      );
      expect(lens.axis, Axis.horizontal);
      expect(lens.material, DropletMaterial.clear);
      expect(lens.restingColor, const Color(0x13000000));
      expect(lens.paintTrack, isFalse);

      for (final label in ['Day', 'Week', 'Month', 'Year']) {
        final text = tester.widget<Text>(find.text(label));
        expect(text.style?.color, const Color(0xFF171717), reason: label);
      }

      // Verify "km" alphabetic baseline aligns with the counter baseline.
      final counterWidget = tester.widget<DropletAnimatedCounter>(
        find.byType(DropletAnimatedCounter),
      );
      final counterRect = tester.getRect(find.byType(DropletAnimatedCounter));
      final counterStyle = counterWidget.style!;
      expect(counterStyle.leadingDistribution, TextLeadingDistribution.even);
      final counterPainter = TextPainter(
        text: TextSpan(text: '0', style: counterStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final counterBaselineY =
          counterRect.top +
          (counterRect.height - counterPainter.height) / 2 +
          counterPainter.computeDistanceToActualBaseline(
            TextBaseline.alphabetic,
          );
      counterPainter.dispose();

      final kmFinder = find.text('km');
      final kmWidget = tester.widget<Text>(kmFinder);
      final kmRect = tester.getRect(kmFinder);
      final kmPainter = TextPainter(
        text: TextSpan(text: 'km', style: kmWidget.style),
        textDirection: TextDirection.ltr,
      )..layout();
      final kmBaselineY =
          kmRect.top +
          kmPainter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      kmPainter.dispose();
      expect(kmBaselineY, closeTo(counterBaselineY, 0.01));

      expect(find.bySemanticsLabel('52.1'), findsOneWidget);
      expect(find.text('Distance this week'), findsOneWidget);
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('214'), findsOneWidget);
      expect(find.text('Distance this month'), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);
    },
  );

  testWidgets(
    'tabs basic uses 36px sm bar at <=359px and dark hybrid ink',
    (tester) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(width: 359, child: TabsBasicDemo()),
          brightness: Brightness.dark,
        ),
      );
      await tester.pumpAndSettle();

      final surfaceFinder = find.byType(TabBarGlassSurface);
      final surface = tester.widget<TabBarGlassSurface>(surfaceFinder);
      expect(surface.material, DropletMaterial.hybridDark);
      expect(surface.rim?.hairline, const Color(0x26FFFFFF));
      expect(tester.getSize(surfaceFinder).height, 36.0);

      final lens = tester.widget<DropletTabsOpticalLens>(
        find.byType(DropletTabsOpticalLens),
      );
      expect(lens.restingColor, const Color(0x57000000));

      for (final label in ['Day', 'Week', 'Month', 'Year']) {
        final text = tester.widget<Text>(find.text(label));
        expect(text.style?.color, const Color(0xFFFFFFFF), reason: label);
      }

      expect(tester.takeException(), isNull);
    },
  );
}
