import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/cohesion_painter_probe.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dropdown_menu_group_demo.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(440, 420);
const _material = DropletMaterial(
  tint: Colors.transparent,
  optics: DropletOptics(
    refraction: 1.6,
    dispersion: 0,
    magnify: 0,
    thickness: 20.16,
    light: 0,
  ),
);

class _Grid extends CustomPainter {
  const _Grid();

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      Color(0xFF163A85),
      Color(0xFFF5D549),
      Color(0xFFFAFAFA),
      Color(0xFF14765F),
      Color(0xFFB72637),
    ];
    final paint = Paint();
    for (var y = 0; y * 11 < size.height; y++) {
      for (var x = 0; x * 8 < size.width; x++) {
        canvas.drawRect(
          Rect.fromLTWH(x * 8.0, y * 11.0, 8, 11),
          paint..color = colors[(x + y * 3 + x ~/ 4) % colors.length],
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => false;
}

/// Only the detached optical decoration in the route overlay. The real
/// group's retained body may remain mounted under its zero-opacity wrapper.
final _overlay = find.byElementPredicate((element) {
  if (element.widget is! DropletCohesionSurface) return false;
  var inGroup = false;
  element.visitAncestorElements((ancestor) {
    if (ancestor.widget is DropletButtonGroup) {
      inGroup = true;
      return false;
    }
    return true;
  });
  return !inGroup;
});

Finder _shader(Finder parent) => find.descendant(
  of: parent,
  matching: find.byWidgetPredicate(
    (w) => w is CustomPaint && isActualCohesionPainter(w.painter),
  ),
);

bool _actual(Finder parent) =>
    parent.evaluate().length == 1 && _shader(parent).evaluate().length == 1;

Finder _group(String label) => find.byWidgetPredicate(
  (w) => w is DropletButtonGroup && w.semanticLabel == label,
);

Finder _groupItem(String label) => find.byWidgetPredicate(
  (w) => w is DropletButtonGroupItem && w.semanticLabel == label,
);

DropletCohesionSurface _surface(WidgetTester tester) =>
    tester.widget<DropletCohesionSurface>(_overlay);

Rect _body(WidgetTester tester) =>
    _surface(tester).geometry.shapes.first.bounds
        .shift(tester.getTopLeft(_overlay));

double _error(Rect a, Rect b) => math.max(
  math.max((a.left - b.left).abs(), (a.right - b.right).abs()),
  math.max((a.top - b.top).abs(), (a.bottom - b.bottom).abs()),
);

// During the initial MORPH hold only the vertical throw moves the body.
// Check both dimensions and horizontal alignment at the original precision.
void _expectThrow(Rect body, Rect group) {
  final dy = body.center.dy - group.center.dy;
  expect(dy, inInclusiveRange(0, 6.875));
  expect(_error(body.translate(0, -dy), group), lessThan(.5));
}

Finder _hiddenGroup(Finder group) => find.ancestor(
  of: group,
  matching: find.byWidgetPredicate(
    (w) => w is Opacity && w.opacity == 0 && w.alwaysIncludeSemantics,
  ),
);

Future<void> _until(
  WidgetTester tester,
  bool Function() predicate,
  String reason, {
  Duration step = const Duration(milliseconds: 8),
}) async {
  final watch = Stopwatch()..start();
  for (var i = 0; i < 1500; i++) {
    expect(tester.takeException(), isNull);
    if (predicate()) return;
    if (watch.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(step);
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 3)),
    );
  }
  fail(reason);
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync<Uint8List>(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        expect((image.width, image.height), (440, 420));
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    }))!;

int _delta(Uint8List a, Uint8List b, int i) => math.max(
  (a[i] - b[i]).abs(),
  math.max((a[i + 1] - b[i + 1]).abs(), (a[i + 2] - b[i + 2]).abs()),
);

Widget _host(Widget child, {bool reduced = false}) => MaterialApp(
  theme: ThemeData.light(),
  home: Scaffold(
    body: MediaQuery(
      data: MediaQueryData(
        size: const Size(800, 800),
        devicePixelRatio: 1,
        disableAnimations: reduced,
      ),
      child: Center(child: child),
    ),
  ),
);

void _viewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'whole native multi-item group transfers and returns real glass',
    (tester) async {
      _viewport(tester);
      final previousPolicy = binding.framePolicy;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      final stage = GlobalKey();
      final nav = GlobalKey<NavigatorState>();
      final groupKey = GlobalKey();
      final moreKey = GlobalKey();
      final siblingKey = GlobalKey();
      final moreFocus = FocusNode(debugLabel: 'group more');
      final scene = DropletSceneController();
      final values = <int>[];
      var canceled = 0, opened = 0, siblingCalls = 0;
      ui.Image? retained;

      Widget fixture({bool reduced = false}) => _host(
        RepaintBoundary(
          key: stage,
          child: SizedBox.fromSize(
            size: _size,
            child: DropletScene(
              controller: scene,
              pixelRatio: 1,
              background: const CustomPaint(
                painter: _Grid(),
                child: SizedBox.expand(),
              ),
              child: Navigator(
                key: nav,
                pages: [
                  MaterialPage<void>(
                    key: const ValueKey('base'),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Center(
                        child: DropletPopupMenuButton<int>(
                          material: _material,
                          position: DropletPopupMenuPosition.over,
                          offset: const Offset(0, -50),
                          requestFocus: true,
                          onOpened: () => opened++,
                          onSelected: values.add,
                          onCanceled: () => canceled++,
                          groupBuilder: (_, open, material) =>
                              DropletButtonGroup(
                                key: groupKey,
                                material: material,
                                semanticLabel: 'Fixture group',
                                children: [
                                  DropletButtonGroupItem(
                                    key: siblingKey,
                                    semanticLabel: 'Archive sibling',
                                    onPressed: () => siblingCalls++,
                                    child: const Icon(Icons.archive_outlined),
                                  ),
                                  DropletButtonGroupItem(
                                    key: moreKey,
                                    semanticLabel: 'More fixture',
                                    focusNode: moreFocus,
                                    onPressed: open,
                                    child: const Icon(Icons.more_horiz),
                                  ),
                                ],
                              ),
                          itemBuilder: (_) => const [
                            DropletPopupMenuItem(
                              value: 17,
                              child: Text('Read'),
                            ),
                            DropletPopupMenuItem(
                              value: 23,
                              enabled: false,
                              child: Text('Disabled'),
                            ),
                            DropletPopupMenuDivider(),
                            DropletPopupMenuItem(
                              value: 42,
                              child: Text('Move'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                onDidRemovePage: (_) {},
              ),
            ),
          ),
        ),
        reduced: reduced,
      );

      final group = find.byKey(groupKey);
      final groupSurface = find.descendant(
        of: group,
        matching: find.byType(DropletCohesionSurface),
      );

      try {
        await tester.runAsync<void>(
          () => DropletCohesionSurface.precache(_material),
        );
        await tester.pumpWidget(fixture());
        await _until(tester, () => _actual(groupSurface), 'real group shader');
        // Allow the native route's bounded optical portal to become ready.
        await tester.pumpAndSettle();
        final groupRect = tester.getRect(group);
        final triggerRect = tester.getRect(find.byKey(moreKey));
        final siblingRect = tester.getRect(find.byKey(siblingKey));
        final originalGroup = groupKey.currentContext;
        final originalMore = moreKey.currentContext;
        final originalSibling = siblingKey.currentContext;
        final captures = scene.captureCount;
        expect(captures, 1);
        expect(groupRect.width, greaterThan(triggerRect.width * 1.8));
        expect(groupRect.contains(siblingRect.center), isTrue);
        expect(_overlay, findsNothing);

        // Keyboard activation uses the real native group action, not the
        // excluded route launcher. Native popup focus and typed result remain.
        moreFocus.requestFocus();
        await tester.pumpAndSettle();
        expect(moreFocus.hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await _until(
          tester,
          () => _overlay.evaluate().length == 1,
          'whole-group optical transfer',
        );
        expect(opened, 1);
        // A keyboard open goes straight to the panel. A pointer replays
        // the throw and gives us the early optical transfer to sample.
        expect(_body(tester).height, greaterThan(groupRect.height * 2));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(_overlay, findsNothing);
        expect(canceled, 1);
        await tester.tap(find.byKey(moreKey));
        await _until(
          tester,
          () => _overlay.evaluate().length == 1,
          'pointer transfer',
        );
        expect(opened, 2);
        final first = _surface(tester);
        expect(first.geometry.shapes, hasLength(1));
        _expectThrow(_body(tester), groupRect);
        expect(
          first.geometry.shapes.single.corners.topLeft.x,
          closeTo(groupRect.shortestSide / 2, .01),
        );
        expect(_hiddenGroup(group), findsOneWidget);
        expect(first.material, _material);
        expect(groupKey.currentContext, same(originalGroup));
        expect(moreKey.currentContext, same(originalMore));
        expect(siblingKey.currentContext, same(originalSibling));
        expect(tester.getRect(find.byKey(moreKey)), triggerRect);
        expect(tester.getRect(find.byKey(siblingKey)), siblingRect);

        await _until(
          tester,
          () => _actual(_overlay),
          'actual native transferred cohesion shader',
        );
        final sampled = _surface(tester);
        expect(sampled.source.isValid, isTrue);
        retained = sampled.source.image.clone();
        expect((retained.width, retained.height), (440, 420));
        final bounds = tester
            .getRect(_overlay)
            .shift(-tester.getTopLeft(find.byKey(stage)));
        final region = sampled.source.region;
        expect(region.left, closeTo(bounds.left, .05));
        expect(region.top, closeTo(bounds.top, .05));
        expect(region.width, closeTo(bounds.width, .05));
        expect(region.height, closeTo(bounds.height, .05));
        // Sample while the native row content is still invisible. The
        // independent explicit oracle uses the exact retained background and
        // geometry, with zero refraction as the negative control.
        _expectThrow(_body(tester), groupRect);
        final actualPixels = await _capture(tester, stage);
        final geometry = sampled.geometry;
        final outputSize = sampled.outputSize;
        final quality = sampled.quality;
        final sourceImage = retained;
        final originalLease = sampled.source.image;
        await tester.pumpAndSettle();
        expect(_actual(_overlay), isTrue);
        expect(_surface(tester).source.image, same(originalLease));
        expect(_body(tester).height, greaterThan(groupRect.height * 2));
        expect(_hiddenGroup(group), findsOneWidget);
        expect(moreFocus.hasFocus, isFalse);
        expect(nav.currentState!.canPop(), isTrue);
        expect(scene.captureCount, captures);

        await tester.tap(find.text('Disabled'), warnIfMissed: false);
        await tester.pump();
        expect(values, isEmpty);
        expect(nav.currentState!.canPop(), isTrue);
        await tester.tap(find.text('Move'));
        await tester.pump();
        expect(values, [42]);
        expect(nav.currentState!.canPop(), isFalse);
        expect(_overlay, findsOneWidget);
        expect(_hiddenGroup(group), findsOneWidget);
        var nearest = double.infinity;
        await _until(tester, () {
          if (_overlay.evaluate().isEmpty) return true;
          final current = _surface(tester);
          nearest = math.min(nearest, _error(_body(tester), groupRect));
          expect(current.source.image, same(originalLease));
          expect(_hiddenGroup(group), findsOneWidget);
          return false;
        }, 'passive optical return');
        debugPrint('GROUP_TRANSFER return nearest full-group rect=$nearest');
        expect(nearest, lessThan(3));
        expect(_hiddenGroup(group), findsNothing);
        expect(groupKey.currentContext, same(originalGroup));
        expect(moreKey.currentContext, same(originalMore));
        expect(siblingKey.currentContext, same(originalSibling));
        expect(tester.getRect(group), groupRect);
        expect(moreFocus.hasFocus, isTrue);
        expect(scene.captureCount, captures);

        // The sibling remains a real stable action and the route can be
        // opened/canceled repeatedly without producing a second result.
        await tester.tap(find.byKey(siblingKey));
        await tester.pumpAndSettle();
        expect(siblingCalls, 1);
        await tester.tap(find.byKey(moreKey));
        await _until(tester, () => _actual(_overlay), 'replayed transfer');
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(canceled, 2);
        expect(opened, 3);
        expect(values, [42]);
        expect(_overlay, findsNothing);
        expect(groupKey.currentContext, same(originalGroup));
        expect(scene.captureCount, captures);

        Future<Uint8List> oracle(DropletMaterial material) async {
          await tester.pumpWidget(
            _host(
              RepaintBoundary(
                key: stage,
                child: SizedBox.fromSize(
                  size: _size,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RawImage(
                        image: sourceImage,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.none,
                      ),
                      Positioned.fromRect(
                        rect: bounds,
                        child: DropletCohesionSurface(
                          outputSize: outputSize,
                          geometry: geometry,
                          source: DropletImageSource(sourceImage, rect: region),
                          material: material,
                          quality: quality,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await _until(tester, () => _actual(_overlay), 'explicit warp oracle');
          await tester.pump();
          return _capture(tester, stage);
        }

        final expected = await oracle(_material);
        final flat = await oracle(
          _material.copyWith(optics: _material.optics.copyWith(refraction: 0)),
        );
        var witnesses = 0, closer = 0, count = 0, sum = 0;
        for (var y = 0; y < _size.height; y++) {
          for (var x = 0; x < _size.width; x++) {
            final p = Offset(x + .5, y + .5) - bounds.topLeft;
            final distance = geometry.distanceTo(p);
            if (distance >= -2 || distance < -14) continue;
            final i = (y * _size.width.toInt() + x) * 4;
            final error = _delta(actualPixels, expected, i);
            sum += error;
            count++;
            if (_delta(expected, flat, i) > 6) {
              witnesses++;
              if (error < _delta(actualPixels, flat, i)) closer++;
            }
          }
        }
        expect(count, greaterThan(1000));
        debugPrint(
          'GROUP_TRANSFER native source oracle mae=${sum / count} '
          'closer=$closer/$witnesses',
        );
        expect(sum / count, lessThan(2.5));
        expect(witnesses, greaterThan(30));
        expect(closer, greaterThan(witnesses * .65));

        // Reduced motion keeps the actual group and ordinary native menu;
        // no hidden anchor and no optical ownership of the route.
        await tester.pumpWidget(fixture(reduced: true));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(moreKey));
        await tester.pumpAndSettle();
        expect(find.text('Read'), findsOneWidget);
        expect(_overlay, findsNothing);
        expect(_hiddenGroup(group), findsNothing);
        await tester.tap(find.text('Read'));
        await tester.pumpAndSettle();
        expect(values, [42, 17]);
        expect(_overlay, findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        retained?.dispose();
        scene.dispose();
        moreFocus.dispose();
        binding.framePolicy = previousPolicy;
      }
    },
  );

  testWidgets('pinned message demo transfers only the More leaf group', (
    tester,
  ) async {
    _viewport(tester);
    final previousPolicy = binding.framePolicy;
    binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_host(const DropdownMenuGroupDemo()));
      final demo = find.byType(DropdownMenuGroupDemo);
      // The pinned h-72 preview has no extra visible status row. The demo
      // announces the real local action through a non-sizing live region.
      final feedback = find.descendant(
        of: demo,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.liveRegion == true,
        ),
      );
      expect(feedback, findsOneWidget);
      expect(tester.getSemantics(feedback).label, 'Choose a message action');
      final feedbackIdentity = tester.element(feedback);
      final demoRect = tester.getRect(demo);
      expect(demoRect.height, closeTo(288, .01));
      final group = _group('More action group');
      final groupSurface = find.descendant(
        of: group,
        matching: find.byType(DropletCohesionSurface),
      );
      await _until(
        tester,
        () => _actual(groupSurface),
        'real More group shader',
      );
      await tester.pumpAndSettle();
      final groupRect = tester.getRect(group);
      final more = _groupItem('More message actions');
      final moreRect = tester.getRect(more);
      expect(groupRect.width, greaterThan(moreRect.width));
      expect(groupRect.height, greaterThan(moreRect.height));
      final siblings = [
        _group('Back action'),
        _group('Message actions'),
        _group('Snooze action'),
      ];
      final identities = [
        for (final sibling in siblings) tester.element(sibling),
      ];
      final rects = [for (final sibling in siblings) tester.getRect(sibling)];
      final moreIdentity = tester.element(more);
      await tester.tap(more);
      await _until(
        tester,
        () => _overlay.evaluate().length == 1,
        'demo More group transfer',
      );
      _expectThrow(_body(tester), groupRect);
      expect(_hiddenGroup(group), findsOneWidget);
      for (var i = 0; i < siblings.length; i++) {
        expect(_hiddenGroup(siblings[i]), findsNothing);
        expect(tester.element(siblings[i]), same(identities[i]));
        expect(tester.getRect(siblings[i]), rects[i]);
      }
      await tester.pumpAndSettle();
      expect(_actual(_overlay), isTrue);
      expect(find.text('Mark as read'), findsOneWidget);
      await tester.tap(find.text('Mark as read'));
      await tester.pump();
      expect(_overlay, findsOneWidget);
      await tester.pumpAndSettle();
      expect(_overlay, findsNothing);
      expect(_hiddenGroup(group), findsNothing);
      expect(tester.element(more), same(moreIdentity));
      expect(tester.element(feedback), same(feedbackIdentity));
      expect(tester.getSemantics(feedback).label, 'Selected: Mark as read');
      expect(tester.getRect(demo), demoRect);
      await tester.tap(_groupItem('Archive'));
      await tester.pumpAndSettle();
      expect(tester.element(feedback), same(feedbackIdentity));
      expect(tester.getSemantics(feedback).label, 'Selected: Archive');
      expect(tester.getRect(demo), demoRect);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
      binding.framePolicy = previousPolicy;
    }
  });
}
