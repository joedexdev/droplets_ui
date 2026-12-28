import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_auto_merge.dart';
import 'package:droplets_ui_example/catalog_variants/button_pull_demo.dart';
import 'package:material_ui/material_ui.dart';

const _background = Color(0xFF203040);

// Native integration tests deliberately inspect internal draw/suppression
// witnesses rather than exporting implementation types as public API.
// ignore: invalid_use_of_internal_member
DropletAutoMergeRenderBox _paint(WidgetTester tester) =>
    tester
    // ignore: invalid_use_of_internal_member
    .renderObject<DropletAutoMergeRenderBox>(find.byType(DropletAutoMergeHost));

Future<void> _waitForMerge(WidgetTester tester, {int count = 2}) async {
  for (
    var i = 0;
    i < 80 &&
        (_paint(tester).lastDrawGeometry == null ||
            _paint(tester).lastSuppressedMembers != count);
    i++
  ) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
  }
  expect(_paint(tester).lastDrawGeometry, isNotNull);
  expect(_paint(tester).lastSuppressedMembers, count);
}

Rect _drawnBody(WidgetTester tester, int slot) {
  final paint = _paint(tester);
  final rect = paint.lastDrawGeometry!.shapes[slot].bounds.shift(
    paint.lastDrawCanvas!.topLeft,
  );
  return Rect.fromPoints(
    paint.localToGlobal(rect.topLeft),
    paint.localToGlobal(rect.bottomRight),
  );
}

// Native integration pumps use a real clock. Sample actual rendered
// geometry, not a presumed spring phase at a fixed wall-clock delay.
Future<Rect> _waitForIntermediate(
  WidgetTester tester, {
  required Rect from,
  required Rect target,
  required double Function(Rect) measure,
  required int count,
}) async {
  final start = measure(from);
  final delta = measure(target) - start;
  expect(delta, isNot(0));
  var body = _drawnBody(tester, 0);
  var progress = (measure(body) - start) / delta;
  final watch = Stopwatch()..start();
  while (progress < .2 && watch.elapsed < const Duration(seconds: 8)) {
    await tester.pump(const Duration(milliseconds: 16));
    expect(_paint(tester).lastSuppressedMembers, count);
    body = _drawnBody(tester, 0);
    progress = (measure(body) - start) / delta;
  }
  expect(
    progress,
    inInclusiveRange(.2, .8),
    reason: 'actual retained intermediate geometry, not the destination',
  );
  return body;
}

Future<Color> _pixel(WidgetTester tester, GlobalKey key, Offset global) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final local = boundary.globalToLocal(global);
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final index = (local.dy.floor() * image.width + local.dx.floor()) * 4;
      return Color.fromARGB(
        bytes.getUint8(index + 3),
        bytes.getUint8(index),
        bytes.getUint8(index + 1),
        bytes.getUint8(index + 2),
      );
    } finally {
      image.dispose();
    }
  }))!;
}

// DropletTheme reads platform brightness independently of MaterialApp.
// Keep the direction of the bridge pixel checks fixed on dark-mode phones.
void _brightness(WidgetTester tester, Brightness brightness) {
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('default scene cohesion follows the pinned layout gap', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    _brightness(tester, Brightness.light);
    tester.view.physicalSize = const Size(760, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final boundary = GlobalKey();
    final controller = DropletSceneController();
    int taps = 0;
    Widget tree(double spacing, {bool enabled = true}) => WidgetsApp(
      color: _background,
      builder: (_, _) => RepaintBoundary(
        key: boundary,
        child: DropletScene(
          buttonCohesion: enabled,
          controller: controller,
          pixelRatio: 1,
          background: const ColoredBox(color: _background),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: spacing,
              children: [
                DropletButton(
                  onPressed: () => taps++,
                  child: const Text('One'),
                ),
                DropletButton(
                  onPressed: () => taps += 10,
                  child: const Text('Two'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    try {
      await tester.runAsync(
        () => DropletCohesionSurface.precache(DropletMaterial.clear),
      );
      await tester.pumpWidget(tree(2));
      await _waitForMerge(tester);
      final first = tester.element(find.byType(DropletActionTarget).first);
      final captures = controller.captureCount;
      final render = _paint(tester);
      final left = tester.getRect(find.byType(DropletActionTarget).first);
      final right = tester.getRect(find.byType(DropletActionTarget).last);
      final midpoint = Offset((left.right + right.left) / 2, left.center.dy);
      final local =
          render.globalToLocal(midpoint) - render.lastDrawCanvas!.topLeft;
      final geometry = render.lastDrawGeometry!;
      expect(geometry.smoothness, 6);
      expect(
        geometry.shapes.every((shape) => shape.distanceTo(local) > 0),
        isTrue,
      );
      expect(geometry.contains(local), isTrue);
      final bridge = await _pixel(tester, boundary, midpoint);
      expect(bridge.r, greaterThan(_background.r + .02));
      await tester.tapAt(midpoint);
      expect(taps, 0);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(left.center);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_paint(tester).lastSuppressedMembers, 2);
      expect(tester.getRect(find.byType(DropletActionTarget).first), left);
      await mouse.moveTo(Offset.zero);
      await mouse.removePointer();
      await tester.pumpAndSettle();
      await tester.pumpWidget(tree(4));
      await _waitForMerge(tester);
      expect(
        _paint(tester).lastDrawGeometry!.smoothness,
        closeTo(40 / 9, .001),
      );
      await tester.pumpWidget(tree(6));
      await tester.pump();
      expect(_paint(tester).lastSuppressedMembers, 0);
      await tester.pumpWidget(tree(2, enabled: false));
      await tester.pump();
      expect(_paint(tester).lastSuppressedMembers, 0);
      expect(
        tester.element(find.byType(DropletActionTarget).first),
        same(first),
      );
      expect(controller.captureCount, captures);
      await tester.tap(find.text('One'));
      await tester.tap(find.text('Two'));
      expect(taps, 11);

      // Dark glass has a black tint and should darken the same source.
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpWidget(tree(2));
      await tester.pumpAndSettle();
      await _waitForMerge(tester);
      final darkBridge = await _pixel(tester, boundary, midpoint);
      expect(darkBridge.r, lessThan(_background.r - .02));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });

  testWidgets('dragging a gallery button joins only its nearest neighbor', (
    tester,
  ) async {
    final oldPolicy = binding.framePolicy;
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
    addTearDown(() => binding.framePolicy = oldPolicy);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(680, 520);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          visualDensity: VisualDensity.standard,
          fontFamily: 'Geist',
        ),
        home: const Scaffold(
          body: Center(child: SizedBox(width: 300, child: ButtonPullDemo())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final buttons = find.byType(DropletActionTarget);
    final hits = [for (var i = 0; i < 3; i++) tester.getRect(buttons.at(i))];
    expect(_paint(tester).lastSuppressedMembers, 0);
    for (final (from, to) in [(1, 0), (1, 2), (0, 1), (2, 1)]) {
      final gesture = await tester.startGesture(hits[from].center);
      await gesture.moveBy(Offset(to < from ? -220 : 220, 0));
      await _waitForMerge(tester);
      await tester.pumpAndSettle(const Duration(milliseconds: 32));
      final paint = _paint(tester);
      expect(paint.lastSuppressedMembers, 2);
      final pulled = _drawnBody(tester, 0);
      final neighbor = _drawnBody(tester, 1);
      expect((neighbor.center - hits[to].center).distance, lessThan(.001));
      expect(neighbor.size.width, closeTo(hits[to].width, .001));
      expect(pulled.center.dx, isNot(hits[from].center.dx));
      expect(tester.getRect(buttons.at(from)), hits[from]);
      final gap = Offset(
        (to < from
                ? pulled.left + neighbor.right
                : pulled.right + neighbor.left) /
            2,
        neighbor.center.dy,
      );
      final geometry = paint.lastDrawGeometry!;
      expect(
        geometry.contains(
          paint.globalToLocal(gap) - paint.lastDrawCanvas!.topLeft,
        ),
        isTrue,
      );
      debugPrint('PULL_BRIDGE $from → $to, k=${geometry.smoothness}');
      await gesture.cancel();
      await tester.pumpAndSettle(const Duration(milliseconds: 32));
      expect(paint.lastSuppressedMembers, 0);
      expect(paint.lastDrawGeometry, isNull);
    }
    expect(tester.takeException(), isNull);
  });

  for (final brightness in Brightness.values) {
    for (final count in [3, 4, 5]) {
      testWidgets(
        'two touches join $count independently lit and tinted buttons: $brightness',
        (tester) async {
          final oldPolicy = binding.framePolicy;
          binding.framePolicy =
              LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
          addTearDown(() => binding.framePolicy = oldPolicy);
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(680, 520);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          _brightness(tester, brightness);
          final capture = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              builder: (context, child) =>
                  RepaintBoundary(key: capture, child: child!),
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 500,
                    height: 300,
                    child: DropletScene(
                      background: ColoredBox(
                        color: brightness == Brightness.dark
                            ? const Color(0xff121315)
                            : const Color(0xffececee),
                      ),
                      child: Center(
                        child: DropletGroup.merge(
                          cohesion: 6,
                          child: Wrap(
                            spacing: 6,
                            children: [
                              for (final material in [
                                const DropletMaterial(tint: Color(0x33ffffff)),
                                const DropletMaterial.tinted(Color(0xff155dfc)),
                                const DropletMaterial.tinted(Color(0xff171717)),
                                const DropletMaterial(tint: Color(0x33ffffff)),
                                const DropletMaterial.tinted(Color(0xffffaa33)),
                              ].take(count))
                                DropletIconButton(
                                  onPressed: () {},
                                  semanticLabel: 'Join',
                                  material: material,
                                  icon: const Icon(Icons.add),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final buttons = find.byType(DropletActionTarget);
          final before = [
            for (var i = 0; i < count; i++) tester.getRect(buttons.at(i)),
          ];
          final left = await tester.startGesture(
            before.first.center,
            pointer: 1,
          );
          final right = await tester.startGesture(
            before.last.center,
            pointer: 2,
          );
          await left.moveBy(const Offset(100, 0));
          await right.moveBy(const Offset(-100, 0));
          await _waitForMerge(tester, count: count == 3 ? 3 : 4);
          await tester.pumpAndSettle();
          expect(
            _paint(tester).lastDrawGeometry!.shapes.length,
            count == 3 ? 3 : 2,
          );
          await tester.runAsync(() async {
            final boundary =
                capture.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 1);
            try {
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                '${Directory.systemTemp.path}/liquid-multitouch-${brightness.name}-$count.png',
              );
              await file.writeAsBytes(data!.buffer.asUint8List());
              debugPrint('MULTITOUCH_CAPTURE ${file.path}');
            } finally {
              image.dispose();
            }
          });
          for (var i = 0; i < count; i++) {
            expect(tester.getRect(buttons.at(i)), before[i]);
          }
          await left.cancel();
          await tester.pumpAndSettle();
          expect(_paint(tester).lastSuppressedMembers, greaterThanOrEqualTo(2));
          await right.cancel();
          await tester.pumpAndSettle();
          expect(_paint(tester).lastSuppressedMembers, 0);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('reflection source follows the moving opaque neighbor', (
    tester,
  ) async {
    ValueListenable<DropletSceneFrame?>? frames;
    final sceneKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 500,
              height: 300,
              child: DropletScene(
                key: sceneKey,
                background: const ColoredBox(color: Color(0xff586575)),
                child: Builder(
                  builder: (context) {
                    frames = DropletSceneFrame.maybeOf(context);
                    return Center(
                      child: DropletIconButton(
                        onPressed: () {},
                        material: const DropletMaterial(
                          tint: Color(0xffff8800),
                        ),
                        icon: const Icon(Icons.add),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final hit = tester.getRect(find.byType(DropletActionTarget));
    final gesture = await tester.startGesture(hit.center);
    await gesture.moveBy(const Offset(150, 0));
    await tester.pumpAndSettle();
    final scene = tester.getRect(find.byKey(sceneKey));
    final point = Offset(hit.right + 3, hit.center.dy) - scene.topLeft;
    final frame = frames!.value!;
    final image = frame.imageWithNeighbors()!;
    final data = await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    final x = (point.dx * image.width / frame.logicalSize.width).floor();
    final y = (point.dy * image.height / frame.logicalSize.height).floor();
    final pixel = (y * image.width + x) * 4;
    expect(data!.getUint8(pixel), 255);
    expect(data.getUint8(pixel + 1), 136);
    expect(tester.getRect(find.byType(DropletActionTarget)), hit);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('retained Wrap with passive wrappers merges actual bodies', (
    tester,
  ) async {
    final oldPolicy = binding.framePolicy;
    final oldDilation = timeDilation;
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
    tester.view.devicePixelRatio = 1;
    _brightness(tester, Brightness.light);
    tester.view.physicalSize = const Size(760, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final scene = DropletSceneController();
    final boundary = GlobalKey();
    final focus = FocusNode();
    var leftCalls = 0;
    var rightCalls = 0;
    Widget tree({
      bool duplicate = false,
      bool multipleRuns = false,
      double iconHeight = 48,
      double spacing = 4,
    }) => MaterialApp(
      theme: ThemeData(visualDensity: VisualDensity.standard),
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            key: boundary,
            child: SizedBox(
              width: 400,
              height: 300,
              child: DropletScene(
                controller: scene,
                pixelRatio: 1,
                background: const ColoredBox(color: _background),
                child: Center(
                  child: SizedBox(
                    width: multipleRuns ? 100 : 300,
                    child: DropletGroup.merge(
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: spacing,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 1),
                            child: DropletButton(
                              glassId: 'create',
                              focusNode: focus,
                              onPressed: () => leftCalls++,
                              child: const Text('Create'),
                            ),
                          ),
                          SizedBox(
                            width: 48,
                            height: iconHeight,
                            child: DropletIconButton(
                              glassId: duplicate ? 'create' : 'add',
                              onPressed: () => rightCalls++,
                              icon: const Icon(Icons.add),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    try {
      await tester.runAsync(
        () => DropletCohesionSurface.precache(DropletMaterial.clear),
      );
      await tester.pumpWidget(tree());
      final initialLeft = tester.getRect(
        find.byType(DropletActionTarget).first,
      );
      final initialRight = tester.getRect(
        find.byType(DropletActionTarget).last,
      );
      expect(initialLeft.height, 48);
      expect(initialRight.height, 48);
      expect(initialLeft.top, initialRight.top);
      await _waitForMerge(tester);
      final left = tester.getRect(find.byType(DropletActionTarget).first);
      final right = tester.getRect(find.byType(DropletActionTarget).last);
      expect(_drawnBody(tester, 0), left);
      expect(_drawnBody(tester, 1), right);
      final gap = Offset((left.right + right.left) / 2, left.center.dy);
      final paint = _paint(tester);
      final local = paint.globalToLocal(gap) - paint.lastDrawCanvas!.topLeft;
      final geometry = paint.lastDrawGeometry!;
      expect(geometry.shapes.every((s) => s.distanceTo(local) > 0), isTrue);
      expect(geometry.contains(local), isTrue);
      expect(
        (await _pixel(tester, boundary, gap)).r,
        greaterThan(_background.r + .02),
      );
      await tester.tapAt(gap);
      expect([leftCalls, rightCalls], [0, 0]);
      final element = tester.element(find.byType(DropletActionTarget).first);
      timeDilation = 8;
      await tester.pumpWidget(tree(spacing: 14));
      final destination = tester.getRect(
        find.byType(DropletActionTarget).first,
      );
      expect(destination.left, lessThan(left.left));
      expect(_drawnBody(tester, 0).left, closeTo(left.left, .01));
      final midway = await _waitForIntermediate(
        tester,
        from: left,
        target: destination,
        measure: (rect) => rect.left,
        count: 2,
      );
      expect(midway.left, lessThan(left.left));
      expect(midway.left, greaterThan(destination.left));
      expect(_paint(tester).lastSuppressedMembers, 2);
      timeDilation = oldDilation;
      await tester.pumpAndSettle();
      expect(_drawnBody(tester, 0), destination);
      focus.requestFocus();
      await tester.pumpAndSettle();
      expect(_paint(tester).lastSuppressedMembers, 0);
      expect(focus.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(leftCalls, 1);
      focus.unfocus();
      await tester.pumpAndSettle();
      await _waitForMerge(tester);

      await tester.pumpWidget(tree(duplicate: true));
      expect(_paint(tester).lastDrawGeometry, isNull);
      expect(_paint(tester).lastSuppressedMembers, 0);
      expect(
        tester.element(find.byType(DropletActionTarget).first),
        same(element),
      );
      // Source-28 measured 48 for the unforced button even after a compact
      // density update. Constrain the actual second slot instead of assuming
      // a theme preference necessarily changes native layout geometry.
      await tester.pumpWidget(tree());
      await _waitForMerge(tester);
      await tester.pumpWidget(tree(iconHeight: 56));
      expect(tester.getSize(find.byType(DropletActionTarget).first).height, 48);
      expect(tester.getSize(find.byType(DropletActionTarget).last).height, 56);
      expect(_paint(tester).lastDrawGeometry, isNull);
      expect(_paint(tester).lastSuppressedMembers, 0);
      await tester.pumpWidget(tree());
      await _waitForMerge(tester);
      await tester.pumpWidget(tree(multipleRuns: true));
      expect(_paint(tester).lastDrawGeometry, isNull);
      expect(_paint(tester).lastSuppressedMembers, 0);
      await tester.tap(find.byType(DropletActionTarget).last);
      expect(rightCalls, 1);
      expect(tester.takeException(), isNull);
    } finally {
      timeDilation = oldDilation;
      binding.framePolicy = oldPolicy;
      await tester.pumpWidget(const SizedBox.shrink());
      focus.dispose();
      scene.dispose();
    }
  });

  testWidgets(
    'scoped glassId moves actual retained geometry, not native state',
    (tester) async {
      final oldPolicy = binding.framePolicy;
      final oldDilation = timeDilation;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      tester.view.devicePixelRatio = 1;
      _brightness(tester, Brightness.light);
      tester.view.physicalSize = const Size(760, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final scene = DropletSceneController();
      final boundary = GlobalKey();
      final focus = FocusNode();
      final controller = TextEditingController();
      var calls = 0;
      Widget tree({
        required bool expanded,
        Object id = 'search',
        Key groupKey = const ValueKey('group'),
        bool reduced = false,
        bool iconShadows = false,
      }) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: 400,
                height: 300,
                child: DropletScene(
                  controller: scene,
                  pixelRatio: 1,
                  background: const ColoredBox(color: _background),
                  child: Center(
                    child: DropletGroup(
                      key: groupKey,
                      child: expanded
                          ? DropletSearchBar(
                              glassId: id,
                              controller: controller,
                              focusNode: focus,
                              constraints: const BoxConstraints.tightFor(
                                width: 180,
                                height: 56,
                              ),
                            )
                          : DropletIconButton(
                              glassId: id,
                              shadows: iconShadows,
                              onPressed: () => calls++,
                              icon: const Icon(Icons.search),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      try {
        await tester.runAsync(
          () => DropletCohesionSurface.precache(DropletMaterial.clear),
        );
        await tester.pumpWidget(tree(expanded: false));
        await _waitForMerge(tester, count: 1);
        final initial = _drawnBody(tester, 0);
        final captures = scene.captureCount;
        // Preserve a wide observation window on slower software/native GPUs.
        // Normal-speed trajectories are checked separately against the source.
        timeDilation = 16;
        await tester.pumpWidget(tree(expanded: true));
        expect(_paint(tester).lastSuppressedMembers, 1);
        expect(_drawnBody(tester, 0), initial);
        final target = tester.getRect(find.byType(DropletSearchBar));
        expect(target.width, greaterThan(initial.width));
        expect(find.byType(DropletActionTarget), findsNothing);
        expect(focus.hasFocus, isFalse);
        final intermediate = await _waitForIntermediate(
          tester,
          from: initial,
          target: target,
          measure: (rect) => rect.width,
          count: 1,
        );
        expect(intermediate.width, greaterThan(initial.width));
        expect(intermediate.width, lessThan(target.width));
        final probe = Offset(
          (initial.right + intermediate.right) / 2,
          intermediate.center.dy,
        );
        expect(
          (await _pixel(tester, boundary, probe)).r,
          greaterThan(_background.r + .02),
        );

        await tester.pumpWidget(tree(expanded: false));
        expect(_drawnBody(tester, 0).width, closeTo(intermediate.width, .01));
        timeDilation = oldDilation;
        await tester.pumpAndSettle();
        expect(_drawnBody(tester, 0), initial);
        expect(scene.captureCount, captures);
        await tester.tap(find.byType(DropletActionTarget));
        expect(calls, 1);
        await tester.pumpAndSettle();

        // Different group and reduced-motion ownership both snap to actual
        // target geometry. No old widget or editing controller is transferred.
        await tester.pumpWidget(
          tree(
            expanded: true,
            groupKey: const ValueKey('other'),
            reduced: true,
          ),
        );
        await _waitForMerge(tester, count: 1);
        expect(
          _drawnBody(tester, 0),
          tester.getRect(find.byType(DropletSearchBar)),
        );
        final native = tester.state(find.byType(EditableText));
        await tester.tap(find.byType(DropletSearchBar));
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
        expect(_paint(tester).lastSuppressedMembers, 0);
        await tester.enterText(find.byType(EditableText), 'actual input');
        expect(controller.text, 'actual input');
        expect(tester.state(find.byType(EditableText)), same(native));
        focus.unfocus();
        await tester.pumpAndSettle();
        await _waitForMerge(tester, count: 1);

        // Shadowed default icon and plain SearchBar are not compatible
        // morph owners, even with identical glassId.
        await tester.pumpWidget(tree(expanded: false, iconShadows: true));
        await _waitForMerge(tester, count: 1);
        await tester.pumpWidget(tree(expanded: true));
        expect(_paint(tester).lastSuppressedMembers, 1);
        expect(
          _drawnBody(tester, 0),
          tester.getRect(find.byType(DropletSearchBar)),
        );
        expect(tester.takeException(), isNull);
      } finally {
        timeDilation = oldDilation;
        binding.framePolicy = oldPolicy;
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
        controller.dispose();
        scene.dispose();
      }
    },
  );

  testWidgets(
    'ordinary retained Row draws a real union and restores individual optics '
    'during native interaction and incompatibility',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      _brightness(tester, Brightness.light);
      tester.view.physicalSize = const Size(760, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final scene = DropletSceneController();
      final focus = FocusNode();
      final boundary = GlobalKey();
      final semantics = tester.ensureSemantics();
      var creates = 0;
      var adds = 0;

      Widget tree({
        bool hasScene = true,
        bool secondShadow = true,
        bool transformed = false,
        double spacing = 6,
      }) {
        final group = DropletGroup.merge(
          cohesion: 18,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: spacing,
            children: [
              DropletButton(
                focusNode: focus,
                onPressed: () => creates++,
                child: const Text('Create'),
              ),
              DropletIconButton(
                semanticLabel: 'Add',
                onPressed: () => adds++,
                icon: const Icon(Icons.add),
                shadows: secondShadow,
              ),
            ],
          ),
        );
        final foreground = Center(
          child: transformed
              ? Transform.rotate(angle: .08, child: group)
              : group,
        );
        return MaterialApp(
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: boundary,
                child: SizedBox(
                  width: 400,
                  height: 300,
                  child: hasScene
                      ? DropletScene(
                          controller: scene,
                          pixelRatio: 1,
                          background: const ColoredBox(color: _background),
                          child: foreground,
                        )
                      : foreground,
                ),
              ),
            ),
          ),
        );
      }

      try {
        // This is a native integration gate, not a portable widget test.
        // Shader compilation/loading failure must fail the fixture.
        await tester.runAsync(
          () => DropletCohesionSurface.precache(DropletMaterial.clear),
        );
        // First exercise the ordinary PRD row with no explicit spacing.
        await tester.pumpWidget(tree(spacing: 0));
        // A pending retained source never causes suppression.
        expect(_paint(tester).lastSuppressedMembers, 0);
        expect(find.byType(DropletSurface), findsNWidgets(2));
        await _waitForMerge(tester);
        expect(scene.captureCount, greaterThan(0));
        final captures = scene.captureCount;
        // A small real gap gives an unambiguous SDF bridge pixel probe.
        await tester.pumpWidget(tree());
        await _waitForMerge(tester);
        final groupPaint = _paint(tester);
        final geometry = groupPaint.lastDrawGeometry!;
        final left = tester.getRect(find.byType(DropletActionTarget).first);
        final right = tester.getRect(find.byType(DropletActionTarget).last);
        final gap = Offset((left.right + right.left) / 2, left.center.dy);
        final local =
            groupPaint.globalToLocal(gap) - groupPaint.lastDrawCanvas!.topLeft;
        expect(
          geometry.shapes.every((shape) => shape.distanceTo(local) > 0),
          isTrue,
        );
        expect(geometry.contains(local), isTrue);
        // A real rasterized optical bridge is lighter than this dark source;
        // the black exterior caster alone cannot produce this witness.
        final bridge = await _pixel(tester, boundary, gap);
        expect(bridge.r, greaterThan(_background.r + .02));
        expect(find.bySemanticsLabel('Create'), findsOneWidget);
        expect(find.bySemanticsLabel('Add'), findsOneWidget);
        final leftElement = tester.element(
          find.byType(DropletActionTarget).first,
        );
        final rightElement = tester.element(
          find.byType(DropletActionTarget).last,
        );
        await tester.tapAt(gap);
        expect([creates, adds], [0, 0]);

        final gesture = await tester.startGesture(left.center);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 45));
        expect(_paint(tester).lastDrawGeometry, isNull);
        expect(_paint(tester).lastSuppressedMembers, 0);
        expect(
          tester.element(find.byType(DropletActionTarget).first),
          same(leftElement),
        );
        await gesture.up();
        expect(creates, 1);
        await tester.pumpAndSettle();
        focus.unfocus();
        await tester.pumpAndSettle();
        await _waitForMerge(tester);
        expect(scene.captureCount, captures);

        focus.requestFocus();
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
        expect(_paint(tester).lastSuppressedMembers, 0);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(creates, 2);
        focus.unfocus();
        await tester.pumpAndSettle();

        await tester.pumpWidget(tree(secondShadow: false));
        expect(_paint(tester).lastDrawGeometry, isNull);
        expect(_paint(tester).lastSuppressedMembers, 0);
        expect(
          tester.element(find.byType(DropletActionTarget).first),
          same(leftElement),
        );
        expect(
          tester.element(find.byType(DropletActionTarget).last),
          same(rightElement),
        );
        expect(find.byType(DropletSurface), findsNWidgets(2));
        await tester.pumpWidget(tree());
        await _waitForMerge(tester);

        // A transform outside the scene's supported alignment path must
        // never hoist its optical bodies, even when a capture already exists.
        await tester.pumpWidget(tree(transformed: true));
        await tester.pumpAndSettle();
        expect(_paint(tester).lastDrawGeometry, isNull);
        expect(_paint(tester).lastSuppressedMembers, 0);

        await tester.pumpWidget(tree(hasScene: false));
        expect(_paint(tester).lastDrawGeometry, isNull);
        expect(_paint(tester).lastSuppressedMembers, 0);
        expect(find.byType(DropletSurface), findsNWidgets(2));
        await tester.tap(find.byType(DropletActionTarget).last);
        expect(adds, 1);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
        focus.dispose();
        scene.dispose();
      }
    },
  );
}
