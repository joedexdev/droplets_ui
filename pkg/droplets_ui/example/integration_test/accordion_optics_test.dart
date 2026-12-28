import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart'
    show DropletSceneFrame;
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';
import 'package:material_ui/material_ui.dart';

const _stageSize = Size(440, 430);
const _pixelBudget = 200000;
const _keys = ['a', 'b', 'c'];
const _items = [
  DropletAccordionItem(
    value: 'a',
    title: Text('Alpha'),
    content: SizedBox(width: 236, height: 100, child: Text('Answer A')),
  ),
  DropletAccordionItem(
    value: 'b',
    title: Text('Beta'),
    content: SizedBox(width: 240, height: 100, child: Text('Answer B')),
  ),
  DropletAccordionItem(
    value: 'c',
    title: Text('Gamma'),
    content: SizedBox(width: 218, height: 100, child: Text('Answer C')),
  ),
];

class _Grid extends CustomPainter {
  const _Grid();

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      Color(0xFF102F77),
      Color(0xFFFFCE38),
      Color(0xFF06755F),
      Color(0xFFF04651),
      Color(0xFF101820),
      Color(0xFFB0E6FF),
    ];
    final paint = Paint();
    for (var x = 0; x < size.width; x += 18) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), 0, 18, size.height),
        paint..color = colors[(x ~/ 18) % colors.length],
      );
    }
    for (var y = 8; y < size.height; y += 28) {
      canvas.drawRect(
        Rect.fromLTWH(0, y.toDouble(), size.width, 4),
        paint..color = const Color(0xFFF7F7F7),
      );
    }
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => false;
}

Finder _item(String id) => find.byKey(ValueKey(id));

Finder _scenePaint(String id) => find.descendant(
  of: _item(id),
  matching: find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == '_ScenePaint',
  ),
);

DropletSceneFrame? _frame(WidgetTester tester, String id) =>
    DropletSceneFrame.maybeOf(tester.element(_item(id)))?.value;

Future<void> _untilReady(WidgetTester tester) async {
  final watch = Stopwatch()..start();
  for (var i = 0; i < 600; i++) {
    expect(tester.takeException(), isNull);
    if (_keys.every(
      (id) =>
          _scenePaint(id).evaluate().length == 1 && _frame(tester, id) != null,
    )) {
      return;
    }
    if (watch.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail('Every accordion body must use the actual inherited scene shader');
}

Rect _mapped(WidgetTester tester, String id) {
  final render = tester.renderObject<RenderBox>(_scenePaint(id));
  final frame = _frame(tester, id)!;
  return MatrixUtils.transformRect(
    render.getTransformTo(frame.boundary),
    Offset.zero & render.size,
  );
}

void _expectOptical(
  WidgetTester tester,
  DropletSceneFrame initial,
  Map<String, RenderObject> identities,
) {
  for (final id in _keys) {
    final surface = tester.widget<DropletSurface>(_item(id));
    expect(surface.source, isNull);
    final material = surface.material!;
    expect(material.optics.bendMode, DropletBendMode.radial);
    expect(material.blurSigma, 10.25);
    expect(
      DropletShaderPrograms.assetFor(material, explicit: true),
      'packages/droplets_ui/shaders/surface_radial_frost.frag',
    );
    expect(_scenePaint(id), findsOneWidget);
    final render = tester.renderObject(_scenePaint(id));
    expect(render.runtimeType.toString(), '_RenderScenePaint');
    expect(render, same(identities[id]));
    expect(_frame(tester, id), same(initial));
    expect(
      find.descendant(of: _item(id), matching: find.byType(BackdropFilter)),
      findsNothing,
    );
    final mapped = _mapped(tester, id);
    expect(mapped.isFinite, isTrue);
    expect(mapped.left, greaterThanOrEqualTo(-.01));
    expect(mapped.top, greaterThanOrEqualTo(-.01));
    expect(mapped.right, lessThanOrEqualTo(_stageSize.width + .01));
    expect(mapped.bottom, lessThanOrEqualTo(_stageSize.height + .01));
  }
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        expect(image.width, _stageSize.width);
        expect(image.height, _stageSize.height);
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    }))!;

({int changed, int maximum}) _difference(
  Uint8List a,
  Uint8List b,
  bool Function(Offset) mask,
) {
  var changed = 0, maximum = 0, count = 0;
  final width = _stageSize.width.toInt();
  for (var y = 0; y < _stageSize.height; y++) {
    for (var x = 0; x < width; x++) {
      if (!mask(Offset(x + .5, y + .5))) continue;
      count++;
      final i = (y * width + x) * 4;
      var delta = 0;
      for (var c = 0; c < 3; c++) {
        delta = math.max(delta, (a[i + c] - b[i + c]).abs());
      }
      if (delta > 4) changed++;
      maximum = math.max(maximum, delta);
    }
  }
  expect(count, greaterThan(0), reason: 'Nonempty independent pixel mask');
  return (changed: changed, maximum: maximum);
}

Future<void> _frames(
  WidgetTester tester,
  int count, {
  VoidCallback? sample,
}) async {
  await tester.pump();
  sample?.call();
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    sample?.call();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final variant in DropletAccordionVariant.values) {
    testWidgets(
      'radial scene accordion reuses real source throughout $variant',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(640, 640);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final controller = DropletSceneController();
        final stage = GlobalKey();
        final requests = <Set<String>>[];
        const background = CustomPaint(
          painter: _Grid(),
          child: SizedBox.expand(),
        );
        Widget host(Set<String> value, {DropletMaterial? material}) =>
            MaterialApp(
              theme: ThemeData.light(),
              home: Scaffold(
                body: Center(
                  child: RepaintBoundary(
                    key: stage,
                    child: SizedBox.fromSize(
                      size: _stageSize,
                      child: DropletScene(
                        controller: controller,
                        background: background,
                        pixelRatio: 1,
                        maxPixels: _pixelBudget,
                        child: Stack(
                          children: [
                            Positioned(
                              left: 44.375,
                              top: 28.625,
                              width: 320,
                              child: DropletAccordion<String>(
                                variant: variant,
                                value: value,
                                onValueChanged: requests.add,
                                showControls: false,
                                material: material,
                                items: _items,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
        try {
          await tester.pumpWidget(host(const {}));
          await _untilReady(tester);
          await tester.pumpAndSettle();
          final initial = _frame(tester, 'a')!;
          expect(
            initial.image.width * initial.image.height,
            lessThanOrEqualTo(_pixelBudget),
          );
          expect(controller.captureCount, 1);
          final identities = {
            for (final id in _keys) id: tester.renderObject(_scenePaint(id)),
          };
          _expectOptical(tester, initial, identities);
          final material = tester.widget<DropletSurface>(_item('b')).material!;
          expect(material.optics.refraction, 1);
          final resting = _mapped(tester, 'b');
          final sibling = _mapped(tester, 'c');
          final closed = await _capture(tester, stage);

          // Controlled tap requests change but must not alter geometry until
          // the caller accepts it. Record the true animation after acceptance.
          await tester.tap(find.text('Beta'));
          await tester.pumpAndSettle();
          expect(requests, [
            const {'b'},
          ]);
          expect(_mapped(tester, 'b'), resting);
          var peakHeight = resting.height;
          void sampleHeight() {
            peakHeight = math.max(peakHeight, _mapped(tester, 'b').height);
          }

          await tester.pumpWidget(host(const {'b'}));
          await _frames(tester, 8, sample: sampleHeight);
          final mid = _mapped(tester, 'b');
          final movingSibling = _mapped(tester, 'c');
          expect(mid.height, greaterThan(resting.height + 4));
          expect(movingSibling.top, greaterThan(sibling.top + 4));
          if (variant == DropletAccordionVariant.pills) {
            expect(mid.width, greaterThan(resting.width + 4));
          } else {
            expect(mid.width, resting.width);
            expect(mid.top - _mapped(tester, 'a').bottom, greaterThan(0));
            final corners =
                (tester.widget<DropletSurface>(_item('a')).shape
                        as RoundedRectangleBorder)
                    .borderRadius
                    .resolve(TextDirection.ltr);
            expect(corners.bottomLeft.x, greaterThan(0));
          }
          _expectOptical(tester, initial, identities);
          expect(controller.captureCount, 1);
          final moving = await _capture(tester, stage);
          final animated = _difference(closed, moving, mid.deflate(4).contains);
          expect(
            animated.changed,
            greaterThan(20),
            reason: 'The in-flight body must actually change rendered pixels',
          );
          if (variant == DropletAccordionVariant.tiles) {
            // Pinned glass-accordion.tsx:102–120: k=300, c=20,
            // approximately 11% panel-height overshoot around 220–240ms.
            // A live native pump also includes raster/host timing, so the
            // eighth sample may already be above the settled height.
            // Sample the trajectory, rather than assuming a monotone tween.
            await _frames(tester, 16, sample: sampleHeight);
          }
          await tester.pumpAndSettle();

          final opened = _mapped(tester, 'b');
          if (variant == DropletAccordionVariant.pills) {
            expect(opened.height, greaterThan(mid.height));
            expect(opened.width, greaterThan(mid.width));
          } else {
            // Fixture answer is 100px tall plus 10px bottom padding.
            final panelHeight = opened.height - resting.height;
            expect(panelHeight, closeTo(110, .01));
            final overshoot = (peakHeight - opened.height) / panelHeight;
            debugPrint(
              'ACCORDION_TILE_SPRING peak=$peakHeight settled=${opened.height} '
              'panel=$panelHeight overshoot=$overshoot',
            );
            expect(
              overshoot,
              greaterThan(.02),
              reason:
                  'The reference bouncy tile must overshoot its natural height',
            );
            expect(
              overshoot,
              lessThan(.15),
              reason: 'The reference spring overshoots about 11%, not an unstable expansion',
            );
            expect(opened.top - _mapped(tester, 'a').bottom, closeTo(10, .01));
            expect(_mapped(tester, 'c').top - opened.bottom, closeTo(10, .01));
          }
          _expectOptical(tester, initial, identities);
          expect(controller.captureCount, 1);
          final bent = await _capture(tester, stage);
          final zero = material.copyWith(
            optics: material.optics.copyWith(refraction: 0),
          );
          // Same source, geometry, tint, frost and content. Only refraction
          // changes, so a normal backdrop blur cannot pass this comparison.
          await tester.pumpWidget(host(const {'b'}, material: zero));
          await tester.pumpAndSettle();
          _expectOptical(tester, initial, identities);
          expect(_mapped(tester, 'b'), opened);
          final flat = await _capture(tester, stage);
          final shape =
              tester.widget<DropletSurface>(_item('b')).shape
                  as RoundedRectangleBorder;
          final radius = shape.borderRadius.resolve(TextDirection.ltr);
          final actual = radius.toRRect(opened);
          final optical = _difference(
            bent,
            flat,
            (p) => actual.contains(p) && !opened.deflate(16).contains(p),
          );
          final bounds = [
            for (final id in _keys) _mapped(tester, id).inflate(2),
          ];
          final outside = _difference(
            bent,
            flat,
            (p) => !bounds.any((rect) => rect.contains(p)),
          );
          debugPrint(
            'ACCORDION_OPTICS $variant mid=$mid opened=$opened '
            'animated=$animated refracted=$optical exterior=$outside',
          );
          expect(
            optical.changed,
            greaterThan(20),
            reason: 'Actual radial refraction changes near-rim source pixels',
          );
          expect(optical.maximum, greaterThan(8));
          expect(outside.maximum, lessThanOrEqualTo(1));
          expect(controller.captureCount, 1);

          // Switch directly to the next item: both measured bodies and their
          // neighbors move over the same capture, including during reversal.
          await tester.pumpWidget(host(const {'c'}));
          await _frames(tester, 8);
          expect(_mapped(tester, 'b').height, lessThan(opened.height));
          expect(_mapped(tester, 'c').height, greaterThan(sibling.height));
          _expectOptical(tester, initial, identities);
          expect(controller.captureCount, 1);
          await tester.pumpAndSettle();
          expect(_mapped(tester, 'b').height, closeTo(resting.height, .01));
          expect(find.text('Answer B'), findsNothing);
          expect(find.text('Answer C'), findsOneWidget);
          _expectOptical(tester, initial, identities);
          expect(controller.captureCount, 1);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          controller.dispose();
        }
      },
    );
  }
}
