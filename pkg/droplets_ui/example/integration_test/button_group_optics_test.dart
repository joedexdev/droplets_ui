import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/cohesion_painter_probe.dart';
import 'package:droplets_ui_example/catalog_variants/button_group_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_group_vertical_demo.dart';
import 'package:material_ui/material_ui.dart';

const _stageSize = Size(400, 320);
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
    canvas.drawColor(const Color(0xFFE6E6E6), BlendMode.src);
    for (var x = 0; x < size.width; x += 8) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), 0, 4, size.height),
        Paint()
          ..color = x % 16 == 0
              ? const Color(0xFF163A85)
              : const Color(0xFFE48A2A),
      );
    }
    for (var y = 0; y < size.height; y += 10) {
      canvas.drawRect(
        Rect.fromLTWH(0, y.toDouble(), size.width, 2),
        Paint()..color = const Color(0xFF14765F),
      );
    }
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => false;
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync<Uint8List>(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        expect(image.width, _stageSize.width);
        expect(image.height, _stageSize.height);
        final raw = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          raw.buffer.asUint8List(raw.offsetInBytes, raw.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    }))!;

final _lens = find.byType(DropletCohesionSurface);

DropletCohesionSurface _surface(WidgetTester tester) =>
    tester.widget<DropletCohesionSurface>(_lens);

bool _actualShader() =>
    _lens.evaluate().length == 1 &&
    find
            .descendant(
              of: _lens,
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is CustomPaint &&
                    isActualCohesionPainter(widget.painter),
              ),
            )
            .evaluate()
            .length ==
        1;

Finder _demoLens(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is DropletButtonGroup && w.semanticLabel == label,
  ),
  matching: _lens,
);

bool _demoShader(Finder lens) =>
    lens.evaluate().length == 1 &&
    find
            .descendant(
              of: lens,
              matching: find.byWidgetPredicate(
                (w) => w is CustomPaint && isActualCohesionPainter(w.painter),
              ),
            )
            .evaluate()
            .length ==
        1;

Future<Uint8List> _sourceBytes(WidgetTester tester, ui.Image image) async =>
    (await tester.runAsync<Uint8List>(() async {
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return Uint8List.fromList(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
    }))!;

Future<void> _until(
  WidgetTester tester,
  bool Function() predicate,
  String reason,
) async {
  final watch = Stopwatch()..start();
  for (var i = 0; i < 700; i++) {
    expect(tester.takeException(), isNull);
    if (predicate()) return;
    if (watch.elapsed > const Duration(seconds: 25)) break;
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync<void>(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
  fail(reason);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final axis in Axis.values) {
    testWidgets('one scene-backed optical group body ($axis)', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(600, 700);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final stage = GlobalKey();
      final controller = DropletSceneController();
      final first = GlobalKey();
      var calls = 0;
      Widget host(DropletMaterial material) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: stage,
              child: SizedBox.fromSize(
                size: _stageSize,
                child: DropletScene(
                  controller: controller,
                  background: const CustomPaint(
                    painter: _Grid(),
                    child: SizedBox.expand(),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        left: 84.375,
                        top: 70.625,
                        child: DropletButtonGroup(
                          direction: axis,
                          material: material,
                          children: [
                            DropletButtonGroupItem(
                              key: first,
                              onPressed: () => calls++,
                              child: const Text('One'),
                            ),
                            DropletButtonGroupItem(
                              onPressed: () => calls++,
                              child: const Text('Two'),
                            ),
                            DropletButtonGroupItem(
                              onPressed: () => calls++,
                              child: const Text('Three'),
                            ),
                          ],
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
        await tester.runAsync<void>(
          () => DropletCohesionSurface.precache(_material),
        );
        await tester.pumpWidget(host(_material));
        await _until(tester, _actualShader, 'real shared group shader');
        final initial = _surface(tester);
        expect(initial.geometry.shapes, hasLength(1));
        final identity = first.currentContext;
        final hitRect = tester.getRect(find.byKey(first));
        final captures = controller.captureCount;
        expect(captures, greaterThan(0));
        final image = initial.source.image;
        final local = tester
            .getRect(_lens)
            .shift(-tester.getTopLeft(find.byKey(stage)));
        final sx = image.width / _stageSize.width;
        final sy = image.height / _stageSize.height;
        expect(initial.source.region.left, closeTo(local.left * sx, .05));
        expect(initial.source.region.top, closeTo(local.top * sy, .05));
        expect(initial.source.region.width, closeTo(local.width * sx, .05));
        expect(initial.source.region.height, closeTo(local.height * sy, .05));
        final bent = await _capture(tester, stage);

        final flatMaterial = _material.copyWith(
          optics: _material.optics.copyWith(refraction: 0),
        );
        await tester.pumpWidget(host(flatMaterial));
        await _until(
          tester,
          () =>
              _actualShader() &&
              _surface(tester).material.optics.refraction == 0,
          'zero-refraction counterfactual',
        );
        expect(_surface(tester).geometry, initial.geometry);
        expect(identical(_surface(tester).source.image, image), isTrue);
        expect(controller.captureCount, captures);
        final flat = await _capture(tester, stage);
        var interior = 0;
        var exteriorMax = 0;
        for (var y = 0; y < _stageSize.height; y++) {
          for (var x = 0; x < _stageSize.width; x++) {
            final p = Offset(x + .5, y + .5) - local.topLeft;
            final d = initial.geometry.distanceTo(p);
            final index = (y * _stageSize.width.toInt() + x) * 4;
            var delta = 0;
            for (var c = 0; c < 4; c++) {
              final v = (bent[index + c] - flat[index + c]).abs();
              if (d > 2 && v > exteriorMax) exteriorMax = v;
              if (c < 3) delta += v;
            }
            if (d < -2 && delta > 30) interior++;
          }
        }
        debugPrint(
          'GROUP_OPTICS $axis changed=$interior exterior=$exteriorMax',
        );
        expect(interior, greaterThan(30));
        expect(exteriorMax, 0);

        await tester.pumpWidget(host(_material));
        await _until(
          tester,
          () =>
              _actualShader() &&
              _surface(tester).material.optics.refraction == 1.6,
          'restore reference refraction',
        );
        final gesture = await tester.startGesture(hitRect.center);
        var pointerDown = true;
        try {
          await _until(
            tester,
            () =>
                _actualShader() &&
                _surface(tester).geometry.rawBounds.width >
                    initial.geometry.rawBounds.width * 1.03,
            'press enlarges the same shared optical body',
          );
          expect(_surface(tester).geometry.shapes, hasLength(1));
          expect(identical(_surface(tester).source.image, image), isTrue);
          expect(controller.captureCount, captures);
          expect(first.currentContext, same(identity));
          expect(tester.getRect(find.byKey(first)), hitRect);
          expect(calls, 0);
          await gesture.up();
          pointerDown = false;
          await tester.pumpAndSettle();
          expect(calls, 1);
        } finally {
          if (pointerDown) await gesture.cancel();
        }
        expect(controller.captureCount, captures);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    });
  }

  testWidgets('actual message toolbar shares the shader during a real action', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(760, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: ButtonGroupBasicDemo())),
      ),
    );
    final lens = _demoLens('Message actions');
    final item = find.byWidgetPredicate(
      (w) => w is DropletButtonGroupItem && w.semanticLabel == 'Archive',
    );
    try {
      await _until(
        tester,
        () => _demoShader(lens),
        'actual message body shader',
      );
      await tester.pumpAndSettle();
      final before = tester.widget<DropletCohesionSurface>(lens);
      final identity = tester.element(item);
      expect(before.geometry.shapes, hasLength(1));
      expect(before.source.isValid, isTrue);
      final pointer = await tester.startGesture(tester.getCenter(item));
      var held = true;
      try {
        await _until(
          tester,
          () =>
              _demoShader(lens) &&
              tester
                      .widget<DropletCohesionSurface>(lens)
                      .geometry
                      .rawBounds
                      .width >
                  before.geometry.rawBounds.width * 1.03,
          'actual message press grows one optical body',
        );
        final during = tester.widget<DropletCohesionSurface>(lens);
        expect(during.geometry.shapes, hasLength(1));
        expect(during.source.image, same(before.source.image));
        expect(tester.element(item), same(identity));
        await pointer.up();
        held = false;
      } finally {
        if (held) await pointer.cancel();
      }
      await tester.pumpAndSettle();
      expect(find.text('Archived'), findsOneWidget);
      expect(tester.element(item), same(identity));
      await _until(
        tester,
        () => _demoShader(lens),
        'message returns to real shader',
      );
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('actual vertical map refreshes source only for accepted zoom', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(760, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: ButtonGroupVerticalDemo())),
      ),
    );
    final lens = _demoLens('Map zoom');
    final controller = tester
        .widget<DropletScene>(find.byType(DropletScene))
        .controller!;
    try {
      await _until(tester, () => _demoShader(lens), 'actual map body shader');
      await tester.pumpAndSettle();
      final before = tester.widget<DropletCohesionSurface>(lens);
      final pixels = await _sourceBytes(tester, before.source.image);
      final count = controller.captureCount;
      final zoom = find.widgetWithIcon(DropletButtonGroupItem, Icons.add);
      final identity = tester.element(zoom);
      final pointer = await tester.startGesture(tester.getCenter(zoom));
      var held = true;
      try {
        await _until(
          tester,
          () =>
              _demoShader(lens) &&
              tester
                      .widget<DropletCohesionSurface>(lens)
                      .geometry
                      .rawBounds
                      .height >
                  before.geometry.rawBounds.height * 1.03,
          'actual vertical press grows one optical body',
        );
        expect(controller.captureCount, count);
        expect(
          tester.widget<DropletCohesionSurface>(lens).source.image,
          same(before.source.image),
        );
        await pointer.up();
        held = false;
      } finally {
        if (held) await pointer.cancel();
      }
      await _until(
        tester,
        () =>
            _demoShader(lens) &&
            controller.captureCount > count &&
            !identical(
              tester.widget<DropletCohesionSurface>(lens).source.image,
              before.source.image,
            ),
        'new map source after zoom',
      );
      await tester.pumpAndSettle();
      expect(controller.captureCount, count + 1);
      expect(find.text('Zoom 4 of 5'), findsOneWidget);
      expect(tester.element(zoom), same(identity));
      final after = tester.widget<DropletCohesionSurface>(lens);
      expect(after.geometry.shapes, hasLength(1));
      final updated = await _sourceBytes(tester, after.source.image);
      expect(updated.length, pixels.length);
      var changed = 0;
      for (var i = 0; i < updated.length; i += 4) {
        if (updated[i] != pixels[i] ||
            updated[i + 1] != pixels[i + 1] ||
            updated[i + 2] != pixels[i + 2]) {
          changed++;
        }
      }
      debugPrint(
        'GROUP_MAP_SOURCE changed=$changed captures=$count->${controller.captureCount}',
      );
      expect(changed, greaterThan(10));
      await tester.pump(const Duration(milliseconds: 250));
      expect(controller.captureCount, count + 1);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
