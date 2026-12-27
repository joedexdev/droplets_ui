import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/liquid_auto_merge.dart';
import 'package:material_ui/material_ui.dart';

const _background = Color(0xFF203040);
const _capsuleWidth = 84.0;
const _capsuleHeight = 48.0;
const _gap = 2.0;
const _labels = ['A', 'B', 'C', 'D', 'E'];

// Flutter bundles the tested package's own assets unprefixed, while
// LiquidShaderPrograms addresses them by package key. Mirror the package
// namespace in the generated test asset directory before loading shaders.
void _exposePackageShaderAssets() {
  final assets = Directory('build/unit_test_assets');
  final source = Directory('${assets.path}/shaders');
  final packageDir = Directory('${assets.path}/packages/droplets_ui');
  final target = Directory('${packageDir.path}/shaders');
  if (!source.existsSync() || target.existsSync()) return;
  packageDir.createSync(recursive: true);
  try {
    Link(target.path).createSync('../../shaders');
  } on FileSystemException {
    for (final entity in source.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relative = entity.path.substring(source.path.length + 1);
      final copy = File('${target.path}/$relative');
      copy.parent.createSync(recursive: true);
      entity.copySync(copy.path);
    }
  }
}

Future<void> _prepare(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(760, 720);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.runAsync(
    () => LiquidCohesionSurface.precache(LiquidMaterial.clear),
  );
}

Widget _sceneShell({
  required GlobalKey boundary,
  required LiquidSceneController controller,
  required Widget child,
  bool buttonCohesion = true,
  double width = 520,
  double height = 320,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: RepaintBoundary(
        key: boundary,
        child: SizedBox(
          width: width,
          height: height,
          child: LiquidScene(
            controller: controller,
            pixelRatio: 1,
            buttonCohesion: buttonCohesion,
            background: const ColoredBox(color: _background),
            child: child,
          ),
        ),
      ),
    ),
  ),
);

List<Widget> _capsules({
  required List<LiquidMaterial> materials,
  required List<int> taps,
  double Function(int index)? widthOf,
  double Function(int index)? heightOf,
}) => [
  for (var i = 0; i < materials.length; i++)
    SizedBox(
      key: ValueKey('slot-$i'),
      width: widthOf?.call(i) ?? _capsuleWidth,
      height: heightOf?.call(i) ?? _capsuleHeight,
      child: LiquidButton(
        key: ValueKey('button-$i'),
        material: materials[i],
        onPressed: () => taps[i]++,
        child: Text(_labels[i]),
      ),
    ),
];

LiquidAutoMergeRenderBox _paint(WidgetTester tester) => tester
    .renderObject<LiquidAutoMergeRenderBox>(find.byType(LiquidAutoMergeHost));

Future<void> _waitForMerge(WidgetTester tester, {required int count}) async {
  final paint = _paint(tester);
  for (
    var i = 0;
    i < 120 &&
        (paint.lastDrawGeometry == null ||
            paint.lastSuppressedMembers != count);
    i++
  ) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
  }
  expect(
    paint.lastDrawGeometry,
    isNotNull,
    reason: 'The optimized cohesion shader should paint $count capsules.',
  );
  expect(paint.lastSuppressedMembers, count);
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

void _expectRectClose(Rect actual, Rect expected) {
  expect(actual.left, closeTo(expected.left, 1e-6));
  expect(actual.top, closeTo(expected.top, 1e-6));
  expect(actual.right, closeTo(expected.right, 1e-6));
  expect(actual.bottom, closeTo(expected.bottom, 1e-6));
}

Offset _gapBetween(WidgetTester tester, int leftIndex) {
  final buttons = find.byType(LiquidActionTarget);
  final left = tester.getRect(buttons.at(leftIndex));
  final right = tester.getRect(buttons.at(leftIndex + 1));
  return Offset((left.right + right.left) / 2, left.center.dy);
}

void _expectMergedRow(WidgetTester tester, {required int count}) {
  final paint = _paint(tester);
  final geometry = paint.lastDrawGeometry!;
  expect(geometry.shapes, hasLength(count));
  expect(geometry.smoothness, greaterThan(0));
  final buttons = find.byType(LiquidActionTarget);
  expect(buttons, findsNWidgets(count));
  for (var i = 0; i < count; i++) {
    _expectRectClose(_drawnBody(tester, i), tester.getRect(buttons.at(i)));
    expect(find.bySemanticsLabel(_labels[i]), findsOneWidget);
  }
  final first = tester.getRect(buttons.at(0));
  final second = tester.getRect(buttons.at(1));
  final gap = Offset((first.right + second.left) / 2, first.center.dy);
  final local = paint.globalToLocal(gap) - paint.lastDrawCanvas!.topLeft;
  expect(geometry.shapes.every((shape) => shape.distanceTo(local) > 0), isTrue);
  expect(geometry.contains(local), isTrue);
  expect(gap.dx, greaterThan(first.right));
}

Future<Color> _pixel(WidgetTester tester, GlobalKey key, Offset global) async {
  // Flush any deferred neighbor-composite repaint before rasterizing.
  await tester.pump();
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final local = boundary.globalToLocal(global);
  final result = await tester.runAsync(() async {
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
  });
  return result!;
}

void main() {
  setUpAll(_exposePackageShaderAssets);

  testWidgets('optimized clear cohesion paints 2, 3 and 5 Row capsules', (
    tester,
  ) async {
    await _prepare(tester);
    final controller = LiquidSceneController();
    final boundary = GlobalKey();
    final semantics = tester.ensureSemantics();
    final taps = List<int>.filled(5, 0);
    try {
      for (final count in [2, 3, 5]) {
        final materials = List<LiquidMaterial>.filled(
          count,
          LiquidMaterial.clear,
        );
        await tester.pumpWidget(
          _sceneShell(
            boundary: boundary,
            controller: controller,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: _gap,
                children: _capsules(materials: materials, taps: taps),
              ),
            ),
          ),
        );
        await _waitForMerge(tester, count: count);
        final paint = _paint(tester);
        expect(paint.lastDrawGeometry!.shapes, hasLength(count));
        expect(paint.lastDrawGeometry!.smoothness, 6);
        _expectMergedRow(tester, count: count);
        expect(find.byType(LiquidSurface), findsNWidgets(count));

        final gap = _gapBetween(tester, 0);
        final before = List<int>.from(taps);
        await tester.tapAt(gap);
        expect(taps, before);
        final bridge = await _pixel(tester, boundary, gap);
        expect(
          bridge.r,
          greaterThan(_background.r + .02),
          reason:
              'The optimized shader must rasterize a real bridge '
              'for $count capsules.',
        );

        await tester.tap(find.text(_labels[0]));
        await tester.pumpAndSettle();
        expect(taps[0], before[0] + 1);
        await _waitForMerge(tester, count: count);
        expect(tester.takeException(), isNull);
      }
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
      controller.dispose();
    }
  });

  testWidgets(
    'optimized cohesion paints mixed clear and tinted members for 2, 3 and 5',
    (tester) async {
      await _prepare(tester);
      final controller = LiquidSceneController();
      final boundary = GlobalKey();
      final semantics = tester.ensureSemantics();
      final taps = List<int>.filled(5, 0);
      const tables = <int, List<LiquidMaterial>>{
        2: [LiquidMaterial.clear, LiquidMaterial.tinted(Color(0xff155dfc))],
        3: [
          LiquidMaterial(tint: Color(0x33ffffff)),
          LiquidMaterial.tinted(Color(0xff155dfc)),
          LiquidMaterial.clear,
        ],
        5: [
          LiquidMaterial(tint: Color(0x33ffffff)),
          LiquidMaterial.tinted(Color(0xff155dfc)),
          LiquidMaterial.tinted(Color(0xff171717)),
          LiquidMaterial.clear,
          LiquidMaterial.tinted(Color(0xffffaa33)),
        ],
      };
      try {
        for (final entry in tables.entries) {
          final count = entry.key;
          final materials = entry.value;
          await tester.pumpWidget(
            _sceneShell(
              boundary: boundary,
              controller: controller,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: _gap,
                  children: _capsules(materials: materials, taps: taps),
                ),
              ),
            ),
          );
          await _waitForMerge(tester, count: count);
          final geometry = _paint(tester).lastDrawGeometry!;
          expect(geometry.shapes, hasLength(count));
          expect(geometry.smoothness, 6);
          _expectMergedRow(tester, count: count);

          final tintedIndex = materials.indexWhere(
            (material) => material.isTinted,
          );
          expect(tintedIndex, greaterThanOrEqualTo(0));
          final surface = tester.widget<LiquidSurface>(
            find.descendant(
              of: find.byKey(ValueKey('button-$tintedIndex')),
              matching: find.byType(LiquidSurface),
            ),
          );
          expect(surface.material!.isTinted, isTrue);
          expect(surface.material!.tint, materials[tintedIndex].tint);

          final gap = _gapBetween(tester, 0);
          final bridge = await _pixel(tester, boundary, gap);
          expect(bridge.a, greaterThan(.99));
          final delta =
              (bridge.r - _background.r).abs() +
              (bridge.g - _background.g).abs() +
              (bridge.b - _background.b).abs();
          expect(
            delta,
            greaterThan(.02),
            reason:
                'Tinted members must still paint through the optimized '
                'shader for $count capsules.',
          );
          expect(tester.takeException(), isNull);
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
        controller.dispose();
      }
    },
  );

  testWidgets(
    'press, glow and hover keep optimized cohesion clean in active and '
    'inactive states',
    (tester) async {
      await _prepare(tester);
      final controller = LiquidSceneController();
      final boundary = GlobalKey();
      final semantics = tester.ensureSemantics();
      final taps = List<int>.filled(5, 0);
      const materials = [
        LiquidMaterial.clear,
        LiquidMaterial.tinted(Color(0xff155dfc)),
        LiquidMaterial.clear,
      ];
      Widget tree() => _sceneShell(
        boundary: boundary,
        controller: controller,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: _gap,
            children: _capsules(materials: materials, taps: taps),
          ),
        ),
      );
      LiquidPressLight pressLightOf(int index) => tester
          .widget<LiquidSurface>(
            find.descendant(
              of: find.byKey(ValueKey('button-$index')),
              matching: find.byType(LiquidSurface),
            ),
          )
          .material!
          .optics
          .pressLight!;
      try {
        await tester.pumpWidget(tree());
        await _waitForMerge(tester, count: 3);
        for (var i = 0; i < materials.length; i++) {
          expect(pressLightOf(i).glow.amount, 0);
          expect(pressLightOf(i).directionalMix, 0);
        }
        final elements = [
          for (var i = 0; i < materials.length; i++)
            tester.element(find.byKey(ValueKey('button-$i'))),
        ];
        final targetRects = [
          for (var i = 0; i < materials.length; i++)
            tester.getRect(find.byType(LiquidActionTarget).at(i)),
        ];

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('button-1'))),
        );
        try {
          await tester.pump();
          await gesture.moveBy(const Offset(3, 2));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
          await tester.pump();
          expect(pressLightOf(1).glow.amount, greaterThan(0));
          expect(pressLightOf(1).white.amount, greaterThan(0));
          final paint = _paint(tester);
          expect(paint.lastDrawGeometry, isNotNull);
          expect(paint.lastDrawGeometry!.shapes, hasLength(3));
          expect(paint.lastDrawGeometry!.smoothness, greaterThan(0));
          expect(paint.lastSuppressedMembers, 3);
          for (var i = 0; i < materials.length; i++) {
            expect(
              tester.element(find.byKey(ValueKey('button-$i'))),
              same(elements[i]),
            );
            expect(
              tester.getRect(find.byType(LiquidActionTarget).at(i)),
              targetRects[i],
            );
          }
          final bridge = await _pixel(tester, boundary, _gapBetween(tester, 0));
          expect(bridge.r, greaterThan(_background.r + .02));
          expect(tester.takeException(), isNull);
        } finally {
          await gesture.cancel();
        }
        await tester.pumpAndSettle();
        await _waitForMerge(tester, count: 3);
        expect(pressLightOf(1).glow.amount, 0);
        expect(pressLightOf(1).white.amount, 0);

        final mouse = await tester.createGesture(
          kind: ui.PointerDeviceKind.mouse,
        );
        try {
          await mouse.addPointer(location: Offset.zero);
          await mouse.moveTo(
            tester.getCenter(find.byKey(const ValueKey('button-0'))),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
          await tester.pump();
          expect(pressLightOf(0).directionalMix, greaterThan(0));
          expect(_paint(tester).lastDrawGeometry, isNotNull);
          expect(_paint(tester).lastSuppressedMembers, 3);
          expect(tester.takeException(), isNull);
          await mouse.moveTo(const Offset(1, 1));
        } finally {
          await mouse.removePointer();
        }
        await tester.pumpAndSettle();
        await _waitForMerge(tester, count: 3);
        expect(pressLightOf(0).directionalMix, 0);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
        controller.dispose();
      }
    },
  );

  testWidgets(
    'cohesion tracks layout movement and size changes and falls back safely',
    (tester) async {
      await _prepare(tester);
      final controller = LiquidSceneController();
      final boundary = GlobalKey();
      final semantics = tester.ensureSemantics();
      final taps = List<int>.filled(5, 0);
      const materials = [
        LiquidMaterial.clear,
        LiquidMaterial.clear,
        LiquidMaterial.clear,
      ];
      Widget tree({
        double shiftX = 64,
        double shiftY = 96,
        double width = 84,
        double height = 48,
        double middleHeight = 48,
        double sceneWidth = 520,
        double sceneHeight = 320,
      }) => _sceneShell(
        boundary: boundary,
        controller: controller,
        width: sceneWidth,
        height: sceneHeight,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: EdgeInsets.only(left: shiftX, top: shiftY),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: _gap,
              children: _capsules(
                materials: materials,
                taps: taps,
                widthOf: (_) => width,
                heightOf: (index) => index == 1 ? middleHeight : height,
              ),
            ),
          ),
        ),
      );
      try {
        await tester.pumpWidget(tree());
        await _waitForMerge(tester, count: 3);
        _expectMergedRow(tester, count: 3);
        final initial = [
          for (var i = 0; i < materials.length; i++)
            tester.getRect(find.byType(LiquidActionTarget).at(i)),
        ];

        await tester.pumpWidget(tree(shiftX: 96, shiftY: 128));
        await _waitForMerge(tester, count: 3);
        for (var i = 0; i < materials.length; i++) {
          final moved = tester.getRect(find.byType(LiquidActionTarget).at(i));
          _expectRectClose(moved, initial[i].shift(const Offset(32, 32)));
          _expectRectClose(_drawnBody(tester, i), moved);
        }
        _expectMergedRow(tester, count: 3);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          tree(shiftX: 64, shiftY: 96, width: 96, height: 56, middleHeight: 56),
        );
        await _waitForMerge(tester, count: 3);
        _expectMergedRow(tester, count: 3);
        final resized = _paint(tester).lastDrawGeometry!;
        for (var i = 0; i < materials.length; i++) {
          expect(resized.shapes[i].bounds.width, closeTo(96, 1e-6));
          expect(resized.shapes[i].bounds.height, closeTo(56, 1e-6));
          expect(
            tester.getSize(find.byType(LiquidActionTarget).at(i)),
            const Size(96, 56),
          );
        }
        expect(tester.takeException(), isNull);

        // Unequal capsule heights are an incompatible group and fall back to
        // independent native surfaces without replacing their elements.
        final elements = [
          for (var i = 0; i < materials.length; i++)
            tester.element(find.byKey(ValueKey('button-$i'))),
        ];
        await tester.pumpWidget(
          tree(shiftX: 64, shiftY: 96, width: 96, height: 56, middleHeight: 64),
        );
        await tester.pump();
        final fallback = _paint(tester);
        expect(fallback.lastDrawGeometry, isNull);
        expect(fallback.lastSuppressedMembers, 0);
        expect(find.byType(LiquidSurface), findsNWidgets(3));
        for (var i = 0; i < materials.length; i++) {
          expect(
            tester.element(find.byKey(ValueKey('button-$i'))),
            same(elements[i]),
          );
        }
        await tester.tap(find.text(_labels[0]));
        await tester.pumpAndSettle();
        expect(taps[0], 1);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          tree(shiftX: 64, shiftY: 96, width: 96, height: 56, middleHeight: 56),
        );
        await _waitForMerge(tester, count: 3);
        _expectMergedRow(tester, count: 3);

        final captures = controller.captureCount;
        await tester.pumpWidget(
          tree(
            shiftX: 64,
            shiftY: 96,
            width: 96,
            height: 56,
            middleHeight: 56,
            sceneWidth: 560,
            sceneHeight: 340,
          ),
        );
        await _waitForMerge(tester, count: 3);
        expect(controller.captureCount, greaterThan(captures));
        _expectMergedRow(tester, count: 3);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
        controller.dispose();
      }
    },
  );

  testWidgets('optimized cohesion paints 2, 3 and 5 Wrap capsules', (
    tester,
  ) async {
    await _prepare(tester);
    final controller = LiquidSceneController();
    final boundary = GlobalKey();
    final semantics = tester.ensureSemantics();
    final taps = List<int>.filled(5, 0);
    const tables = <int, List<LiquidMaterial>>{
      2: [LiquidMaterial.clear, LiquidMaterial.clear],
      3: [
        LiquidMaterial.clear,
        LiquidMaterial.tinted(Color(0xff155dfc)),
        LiquidMaterial.clear,
      ],
      5: [
        LiquidMaterial(tint: Color(0x33ffffff)),
        LiquidMaterial.tinted(Color(0xff155dfc)),
        LiquidMaterial.clear,
        LiquidMaterial.tinted(Color(0xff171717)),
        LiquidMaterial.clear,
      ],
    };
    try {
      for (final entry in tables.entries) {
        final count = entry.key;
        await tester.pumpWidget(
          _sceneShell(
            boundary: boundary,
            controller: controller,
            child: Center(
              child: SizedBox(
                width: 460,
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: _gap,
                  runSpacing: _gap,
                  children: _capsules(materials: entry.value, taps: taps),
                ),
              ),
            ),
          ),
        );
        await _waitForMerge(tester, count: count);
        final geometry = _paint(tester).lastDrawGeometry!;
        expect(geometry.shapes, hasLength(count));
        expect(geometry.smoothness, 6);
        _expectMergedRow(tester, count: count);

        final gap = _gapBetween(tester, 0);
        final before = List<int>.from(taps);
        await tester.tapAt(gap);
        expect(taps, before);
        final bridge = await _pixel(tester, boundary, gap);
        expect(bridge.a, greaterThan(.99));
        final delta =
            (bridge.r - _background.r).abs() +
            (bridge.g - _background.g).abs() +
            (bridge.b - _background.b).abs();
        expect(
          delta,
          greaterThan(.02),
          reason: 'Wrap cohesion must rasterize for $count capsules.',
        );
        await tester.tap(find.text(_labels[0]));
        await tester.pumpAndSettle();
        expect(taps[0], before[0] + 1);
        await _waitForMerge(tester, count: count);
        expect(tester.takeException(), isNull);
      }
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
      controller.dispose();
    }
  });

  testWidgets('active press unmounts and disposes scene and cohesion cleanly', (
    tester,
  ) async {
    await _prepare(tester);
    final controller = LiquidSceneController();
    final boundary = GlobalKey();
    final semantics = tester.ensureSemantics();
    final taps = List<int>.filled(5, 0);
    const materials = [
      LiquidMaterial.clear,
      LiquidMaterial.clear,
      LiquidMaterial.clear,
    ];
    var controllerDisposed = false;
    Widget tree({bool enabled = true}) => _sceneShell(
      boundary: boundary,
      controller: controller,
      buttonCohesion: enabled,
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: _gap,
          children: _capsules(materials: materials, taps: taps),
        ),
      ),
    );
    try {
      await tester.pumpWidget(tree());
      await _waitForMerge(tester, count: 3);

      await tester.pumpWidget(tree(enabled: false));
      await tester.pump();
      final disabled = _paint(tester);
      expect(disabled.lastDrawGeometry, isNull);
      expect(disabled.lastSuppressedMembers, 0);
      expect(find.byType(LiquidSurface), findsNWidgets(3));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(tree());
      await _waitForMerge(tester, count: 3);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('button-0'))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_paint(tester).lastDrawGeometry, isNotNull);
      expect(_paint(tester).lastSuppressedMembers, 3);

      await gesture.cancel();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(find.byType(LiquidScene), findsNothing);
      expect(find.byType(LiquidAutoMergeHost), findsNothing);
      expect(find.byType(LiquidSurface), findsNothing);
      controller.dispose();
      controllerDisposed = true;
      await tester.pump();
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
      if (!controllerDisposed) controller.dispose();
    }
  });
}
