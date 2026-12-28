import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

const _output = Size(240, 160);

DropletCohesionGeometry _geometry(double shift, {int count = 2}) =>
    DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.roundedRect(
          Rect.fromLTWH(12 + shift, 24, 52 + shift / 2, 48),
          corners: BorderRadius.circular(8 + shift / 4),
        ),
        if (count == 2)
          DropletCohesionShape.circle(
            center: Offset(150 - shift, 55),
            radius: 20,
          ),
      ],
      smoothness: 8 + shift / 4,
      opticalFrame: const Rect.fromLTWH(0, 0, 240, 160),
    );

Future<ui.Image> _image(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(const Color(0xFF345678), BlendMode.src);
      final picture = recorder.endRecording();
      try {
        return await picture.toImage(240, 160);
      } finally {
        picture.dispose();
      }
    }))!;

DropletCohesionGeometry _displayed(WidgetTester tester) => tester
    .widget<DropletCohesionSurface>(find.byType(DropletCohesionSurface))
    .geometry;

Widget _tree(
  ui.Image image,
  DropletCohesionGeometry geometry, {
  Object? morphId,
  bool reduced = false,
  bool accessible = false,
  bool snap = false,
  DropletMotion motion = DropletMotion.elastic,
  Size output = _output,
  DropletMaterial material = DropletMaterial.clear,
  Widget? child,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(
      devicePixelRatio: 1,
      disableAnimations: reduced,
      accessibleNavigation: accessible,
    ),
    child: DropletTheme(
      data: DropletThemeData(motion: motion),
      child: Center(
        child: DropletAnimatedMorph(
          geometry: geometry,
          outputSize: output,
          source: DropletImageSource(image),
          morphId: morphId,
          material: material,
          snap: snap,
          child: child,
        ),
      ),
    ),
  ),
);

void main() {
  test('ordered cohesion slots interpolate bounds, radii and smoothness', () {
    final a = _geometry(0);
    final b = _geometry(40);
    final middle = DropletCohesionGeometry.lerp(a, b, .5);
    expect(middle, _geometry(20));
    expect(middle.opticalFrame, a.opticalFrame);
    expect(middle.shapes.length, 2);
    expect(DropletCohesionGeometry.lerp(a, b, 0), same(a));
    expect(DropletCohesionGeometry.lerp(a, b, 1), same(b));
    expect(
      () => DropletCohesionGeometry.lerp(a, _geometry(0, count: 1), .5),
      throwsArgumentError,
    );
    expect(
      () => DropletCohesionGeometry(
        shapes: List.filled(6, a.shapes.first),
        smoothness: 4,
      ),
      throwsArgumentError,
    );
    expect(
      DropletCohesionGeometry(
        shapes: List.filled(5, a.shapes.first),
        smoothness: 4,
      ).shapes.length,
      5,
    );
  });

  testWidgets('controlled morph retargets from displayed geometry', (
    tester,
  ) async {
    final image = await _image(tester);
    final a = _geometry(0);
    final b = _geometry(40);
    final c = _geometry(10);
    try {
      await tester.pumpWidget(_tree(image, a));
      expect(_displayed(tester), a);
      await tester.pumpWidget(_tree(image, b));
      expect(_displayed(tester), a);
      await tester.pump(const Duration(milliseconds: 60));
      final interrupted = _displayed(tester);
      expect(interrupted, isNot(a));
      expect(interrupted, isNot(b));
      expect(interrupted.shapes.first.bounds.left, inExclusiveRange(12, 52));
      await tester.pumpWidget(_tree(image, c));
      expect(_displayed(tester), interrupted);
      await tester.pumpAndSettle();
      expect(_displayed(tester), c);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      image.dispose();
    }
  });

  testWidgets('scope, slot count, output and reduced motion snap', (
    tester,
  ) async {
    final image = await _image(tester);
    final a = _geometry(0);
    final b = _geometry(40);
    final one = _geometry(20, count: 1);
    try {
      await tester.pumpWidget(_tree(image, a));
      await tester.pumpWidget(_tree(image, b));
      await tester.pump(const Duration(milliseconds: 40));
      expect(_displayed(tester), isNot(b));
      await tester.pumpWidget(_tree(image, b, reduced: true));
      expect(_displayed(tester), b);
      await tester.pumpWidget(_tree(image, a, accessible: true));
      expect(_displayed(tester), a);
      await tester.pumpWidget(_tree(image, b, motion: DropletMotion.none));
      expect(_displayed(tester), b);
      await tester.pumpWidget(_tree(image, a, snap: true));
      expect(_displayed(tester), a);
      await tester.pumpWidget(_tree(image, one));
      expect(_displayed(tester), one);
      await tester.pumpWidget(_tree(image, a));
      expect(_displayed(tester), a);
      await tester.pumpWidget(_tree(image, b, morphId: 'different'));
      expect(_displayed(tester), b);
      await tester.pumpWidget(
        _tree(image, a, morphId: 'different', output: const Size(250, 160)),
      );
      expect(_displayed(tester), a);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      image.dispose();
    }
  });

  testWidgets(
    'foreground element, focus and activation survive morph and profile changes',
    (tester) async {
      final image = await _image(tester);
      final focus = FocusNode();
      final foregroundKey = GlobalKey();
      var taps = 0;
      final foreground = Focus(
        focusNode: focus,
        child: Center(
          child: Semantics(
            label: 'Open',
            button: true,
            child: GestureDetector(
              key: foregroundKey,
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox(width: 80, height: 48),
            ),
          ),
        ),
      );
      try {
        await tester.pumpWidget(_tree(image, _geometry(0), child: foreground));
        focus.requestFocus();
        await tester.pump();
        final element = foregroundKey.currentContext;
        expect(focus.hasFocus, isTrue);
        await tester.pumpWidget(
          _tree(
            image,
            _geometry(40),
            material: DropletMaterial.frosted,
            child: foreground,
          ),
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(foregroundKey.currentContext, same(element));
        expect(focus.hasFocus, isTrue);
        await tester.tap(find.byKey(foregroundKey));
        expect(taps, 1);
        await tester.pumpAndSettle();
        expect(foregroundKey.currentContext, same(element));
        expect(focus.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
        image.dispose();
      }
    },
  );

  testWidgets(
    'cohesion preserves direct child across fallback and profile changes',
    (tester) async {
      final image = await _image(tester);
      final focus = FocusNode();
      final key = GlobalKey();
      var taps = 0;
      final child = Focus(
        focusNode: focus,
        child: Center(
          child: GestureDetector(
            key: key,
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
            child: const SizedBox(width: 80, height: 48),
          ),
        ),
      );
      Widget tree(DropletMaterial material, {bool contrast = false}) =>
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(highContrast: contrast, devicePixelRatio: 1),
              child: Center(
                child: DropletCohesionSurface(
                  outputSize: _output,
                  geometry: _geometry(0),
                  source: DropletImageSource(image),
                  material: material,
                  child: child,
                ),
              ),
            ),
          );
      try {
        await tester.pumpWidget(tree(.clear));
        focus.requestFocus();
        await tester.pumpAndSettle();
        final element = key.currentContext;
        expect(focus.hasFocus, isTrue);
        await tester.pumpWidget(tree(.frosted));
        await tester.pumpAndSettle();
        expect(key.currentContext, same(element));
        await tester.pumpWidget(tree(.clear, contrast: true));
        await tester.pumpAndSettle();
        expect(key.currentContext, same(element));
        expect(focus.hasFocus, isTrue);
        await tester.tap(find.byKey(key));
        expect(taps, 1);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
        image.dispose();
      }
    },
  );
}
