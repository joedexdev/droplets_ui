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
  testWidgets('responsive native flex search toolbar merges measured bodies', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(760, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final scene = DropletSceneController();
    final boundary = GlobalKey();
    final editor = TextEditingController();
    final searchFocus = FocusNode();
    final buttonFocus = FocusNode();
    var calls = 0;
    Widget tree({
      double width = 244,
      FlexFit fit = FlexFit.tight,
      double buttonHeight = 56,
      Clip clip = Clip.none,
      bool foreignWrapper = false,
    }) {
      final button = SizedBox(
        width: 56,
        height: buttonHeight,
        child: DropletIconButton(
          glassId: 'go',
          shadows: false,
          focusNode: buttonFocus,
          semanticLabel: 'Go',
          onPressed: () => calls++,
          icon: const Icon(Icons.arrow_forward),
        ),
      );
      return MaterialApp(
        theme: ThemeData(visualDensity: VisualDensity.standard),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: boundary,
              child: SizedBox(
                width: 480,
                height: 300,
                child: DropletScene(
                  controller: scene,
                  pixelRatio: 1,
                  background: const ColoredBox(color: _background),
                  child: Center(
                    child: SizedBox(
                      width: width,
                      child: DropletGroup.merge(
                        child: Flex(
                          direction: Axis.horizontal,
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: 4,
                          clipBehavior: clip,
                          children: [
                            Expanded(
                              flex: 2,
                              child: DropletSearchBar(
                                glassId: 'search',
                                focusNode: searchFocus,
                                controller: editor,
                                constraints: const BoxConstraints.tightFor(
                                  height: 56,
                                ),
                                hintText: 'Find',
                              ),
                            ),
                            Flexible(
                              fit: fit,
                              child: foreignWrapper
                                  ? DecoratedBox(
                                      decoration: const BoxDecoration(
                                        color: Colors.red,
                                      ),
                                      child: button,
                                    )
                                  : button,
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
    }

    void independent() {
      expect(_paint(tester).lastDrawGeometry, isNull);
      expect(_paint(tester).lastSuppressedMembers, 0);
      expect(find.byType(DropletSurface), findsNWidgets(2));
    }

    try {
      await tester.runAsync(
        () => DropletCohesionSurface.precache(DropletMaterial.clear),
      );
      await tester.pumpWidget(tree());
      final search = find.byType(DropletSearchBar);
      final button = find.byType(DropletActionTarget);
      final nativeSearch = tester.state(find.byType(EditableText));
      final nativeButton = tester.element(button);
      await _waitForMerge(tester);
      final captures = scene.captureCount;
      expect(captures, greaterThan(0));

      Future<void> verifyBodies(Size left, Size right) async {
        await _waitForMerge(tester);
        final a = tester.getRect(search);
        final b = tester.getRect(button);
        expect(a.size, left);
        expect(b.size, right);
        expect(b.left - a.right, 4);
        final paint = _paint(tester);
        final geometry = paint.lastDrawGeometry!;
        final canvas = paint.lastDrawCanvas!;
        Rect body(int slot) {
          final rect = geometry.shapes[slot].bounds.shift(canvas.topLeft);
          return Rect.fromPoints(
            paint.localToGlobal(rect.topLeft),
            paint.localToGlobal(rect.bottomRight),
          );
        }

        expect(body(0), a);
        expect(body(1), b);
        expect(geometry.opticalFrame.height, 56);
        final gap = Offset((a.right + b.left) / 2, a.center.dy);
        final local = paint.globalToLocal(gap) - canvas.topLeft;
        expect(geometry.shapes.every((s) => s.distanceTo(local) > 0), isTrue);
        expect(geometry.contains(local), isTrue);
        expect(
          (await _pixel(tester, boundary, gap)).r,
          greaterThan(_background.r + .02),
        );
        await tester.tapAt(gap);
        expect(calls, 0);
        expect(searchFocus.hasFocus, isFalse);
        expect(scene.captureCount, captures);
      }

      await verifyBodies(const Size(160, 56), const Size(80, 56));
      await tester.pumpWidget(tree(width: 304));
      await verifyBodies(const Size(200, 56), const Size(100, 56));
      await tester.pumpWidget(tree(width: 304, fit: FlexFit.loose));
      await verifyBodies(const Size(200, 56), const Size(56, 56));
      expect(tester.state(find.byType(EditableText)), same(nativeSearch));
      expect(tester.element(button), same(nativeButton));

      await tester.enterText(find.byType(EditableText), 'query');
      await tester.pumpAndSettle();
      expect(editor.text, 'query');
      independent();
      searchFocus.unfocus();
      await tester.pumpAndSettle();
      await _waitForMerge(tester);
      buttonFocus.requestFocus();
      await tester.pumpAndSettle();
      independent();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(calls, 1);
      buttonFocus.unfocus();
      await tester.pumpAndSettle();
      await _waitForMerge(tester);

      await tester.pumpWidget(tree(buttonHeight: 48));
      independent();
      await tester.pumpWidget(tree());
      await _waitForMerge(tester);
      // The actual source cannot cover the padded sampling envelope.
      await tester.pumpWidget(tree(width: 470));
      independent();
      await tester.pumpWidget(tree());
      await _waitForMerge(tester);
      await tester.pumpWidget(tree(clip: Clip.hardEdge));
      independent();
      await tester.pumpWidget(tree());
      await _waitForMerge(tester);
      expect(tester.state(find.byType(EditableText)), same(nativeSearch));
      expect(tester.element(button), same(nativeButton));
      await tester.pumpWidget(tree(foreignWrapper: true));
      independent();
      expect(scene.captureCount, captures);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      editor.dispose();
      searchFocus.dispose();
      buttonFocus.dispose();
      scene.dispose();
    }
  });
}
