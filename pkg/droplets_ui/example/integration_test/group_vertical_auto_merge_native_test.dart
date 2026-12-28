import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_auto_merge.dart';
import 'package:material_ui/material_ui.dart';

const _background = Color(0xFF203040);

// ignore: invalid_use_of_internal_member
DropletAutoMergeRenderBox _paint(WidgetTester tester) =>
    tester
    // ignore: invalid_use_of_internal_member
    .renderObject<DropletAutoMergeRenderBox>(find.byType(DropletAutoMergeHost));

Future<void> _waitForMerge(WidgetTester tester) async {
  for (var i = 0; i < 80 && _paint(tester).lastDrawGeometry == null; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(_paint(tester).lastDrawGeometry, isNotNull);
  expect(_paint(tester).lastSuppressedMembers, 2);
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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('vertical retained Flex uses common body-scale optical union '
      'and independent native actions', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(760, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final scene = DropletSceneController();
    final boundary = GlobalKey();
    final topFocus = FocusNode();
    final bottomFocus = FocusNode();
    final semantics = tester.ensureSemantics();
    var creates = 0;
    var adds = 0;

    Widget tree({
      bool topShadow = false,
      bool bottomShadow = false,
      double bottomHeight = 48,
      double bottomInset = 0,
      Clip clip = Clip.none,
      bool hasScene = true,
    }) {
      final group = Center(
        child: DropletGroup.merge(
          cohesion: 18,
          child: Flex(
            direction: Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            clipBehavior: clip,
            children: [
              SizedBox(
                width: 120,
                height: 48,
                child: DropletButton(
                  glassId: 'create',
                  shadows: topShadow,
                  focusNode: topFocus,
                  onPressed: () => creates++,
                  child: const Text('Create'),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(left: bottomInset),
                child: SizedBox(
                  width: 48,
                  height: bottomHeight,
                  child: DropletIconButton(
                    glassId: 'add',
                    shadows: bottomShadow,
                    focusNode: bottomFocus,
                    semanticLabel: 'Add',
                    onPressed: () => adds++,
                    icon: const Icon(Icons.add),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      return MaterialApp(
        theme: ThemeData(visualDensity: VisualDensity.standard),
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
                        child: group,
                      )
                    : group,
              ),
            ),
          ),
        ),
      );
    }

    void expectIndependent() {
      expect(_paint(tester).lastDrawGeometry, isNull);
      expect(_paint(tester).lastSuppressedMembers, 0);
      expect(find.byType(DropletSurface), findsNWidgets(2));
    }

    try {
      await tester.runAsync(
        () => DropletCohesionSurface.precache(DropletMaterial.clear),
      );
      await tester.pumpWidget(tree());
      final top = find.byType(DropletActionTarget).first;
      final bottom = find.byType(DropletActionTarget).last;
      final upper = tester.getRect(top);
      final lower = tester.getRect(bottom);
      expect(upper.size, const Size(120, 48));
      expect(lower.size, const Size(48, 48));
      expect(upper.center.dx, lower.center.dx);
      expect(lower.top - upper.bottom, 4);
      await _waitForMerge(tester);
      expect(scene.captureCount, greaterThan(0));
      final captures = scene.captureCount;
      final paint = _paint(tester);
      final geometry = paint.lastDrawGeometry!;
      final canvas = paint.lastDrawCanvas!;
      Rect globalBody(int slot) {
        final rect = geometry.shapes[slot].bounds.shift(canvas.topLeft);
        return Rect.fromPoints(
          paint.localToGlobal(rect.topLeft),
          paint.localToGlobal(rect.bottomRight),
        );
      }

      expect(globalBody(0), upper);
      expect(globalBody(1), lower);
      expect(geometry.rawBounds.height, 100);
      expect(geometry.opticalFrame.height, 48);
      expect(geometry.opticalFrame.center, geometry.rawBounds.center);
      final gap = Offset(upper.center.dx, (upper.bottom + lower.top) / 2);
      final local = paint.globalToLocal(gap) - canvas.topLeft;
      expect(
        geometry.shapes.every((shape) => shape.distanceTo(local) > 0),
        isTrue,
      );
      expect(geometry.contains(local), isTrue);
      expect(
        (await _pixel(tester, boundary, gap)).r,
        greaterThan(_background.r + .02),
      );
      expect(find.bySemanticsLabel('Create'), findsOneWidget);
      expect(find.bySemanticsLabel('Add'), findsOneWidget);
      final topElement = tester.element(top);
      final bottomElement = tester.element(bottom);
      await tester.tapAt(gap);
      expect([creates, adds], [0, 0]);

      final gesture = await tester.startGesture(upper.center);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      expectIndependent();
      await gesture.up();
      expect(creates, 1);
      await tester.pumpAndSettle();
      topFocus.unfocus();
      await tester.pumpAndSettle();
      await _waitForMerge(tester);

      bottomFocus.requestFocus();
      await tester.pumpAndSettle();
      expect(bottomFocus.hasFocus, isTrue);
      expectIndependent();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(adds, 1);
      bottomFocus.unfocus();
      await tester.pumpAndSettle();
      await _waitForMerge(tester);
      expect(scene.captureCount, captures);

      // Every negative case starts from a genuinely drawn union. A
      // shared vertical shadow has not been calibrated; never discard it.
      await tester.pumpWidget(tree(topShadow: true, bottomShadow: true));
      expectIndependent();
      await tester.pumpWidget(tree());
      await _waitForMerge(tester);
      await tester.pumpWidget(tree(bottomShadow: true));
      expectIndependent();
      await tester.pumpWidget(tree());
      await _waitForMerge(tester);
      await tester.pumpWidget(tree(bottomHeight: 56));
      expect(tester.getSize(bottom).height, 56);
      expectIndependent();
      await tester.pumpWidget(tree());
      await _waitForMerge(tester);
      await tester.pumpWidget(tree(bottomInset: 12));
      expect(
        tester.getRect(top).center.dx,
        isNot(tester.getRect(bottom).center.dx),
      );
      expectIndependent();
      await tester.pumpWidget(tree());
      await _waitForMerge(tester);
      await tester.pumpWidget(tree(clip: Clip.hardEdge));
      expectIndependent();
      expect(tester.element(top), same(topElement));
      expect(tester.element(bottom), same(bottomElement));
      expect(scene.captureCount, captures);

      await tester.pumpWidget(tree(hasScene: false));
      expectIndependent();
      await tester.tap(bottom);
      expect(adds, 2);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
      topFocus.dispose();
      bottomFocus.dispose();
      scene.dispose();
    }
  });
}
