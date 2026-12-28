import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_button_group_geometry.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'leaf group is one continuous SDF pill, including the inter-item gap',
    () {
      const geometry = DropletButtonGroupGeometry(
        size: Size(168, 56),
        axis: Axis.horizontal,
      );
      final sdf = geometry.geometry();
      expect(sdf.shapes, hasLength(1));
      expect(sdf.shapes.single.bounds, const Rect.fromLTWH(0, 0, 168, 56));
      expect(geometry.radius, 28);
      for (var x = 1.0; x < 168; x += 1) {
        expect(
          sdf.contains(Offset(x, 28)),
          isTrue,
          reason: 'No internal seam or gap between native actions.',
        );
      }
      expect(sdf.contains(const Offset(1, 1)), isFalse);
      expect(sdf.contains(const Offset(-1, 28)), isFalse);
    },
  );

  test(
    'whole-body spring swell follows the pinned scale and remains bounded',
    () {
      const size = Size(240, 56);
      const pressed = DropletButtonGroupGeometry(
        size: size,
        axis: Axis.horizontal,
        press: 1,
      );
      expect(pressed.body.width, closeTo(240 * 1.08, 1e-9));
      expect(pressed.body.height, closeTo(56 * 1.08, 1e-9));
      const hovered = DropletButtonGroupGeometry(
        size: size,
        axis: Axis.horizontal,
        hoverX: 1,
        hoverY: 1,
      );
      expect(hovered.body.width, closeTo(240 + 2 * .08 * 56, 1e-9));
      expect(hovered.body.height, closeTo(56 + 2 * .08 * 56, 1e-9));

      for (final axis in Axis.values) {
        final extent = axis == Axis.horizontal ? size : const Size(100, 224);
        final envelope = DropletButtonGroupGeometry.envelope(extent, axis);
        for (final p in [-.12, 0.0, .5, 1.0, 1.15, 1.5]) {
          final current = DropletButtonGroupGeometry(
            size: extent,
            axis: axis,
            press: p,
            hoverX: p,
            hoverY: p,
          );
          final sdf = current.geometry(origin: envelope.topLeft);
          expect(sdf.shapes, hasLength(1));
          expect(sdf.bounds.left, greaterThanOrEqualTo(0));
          expect(sdf.bounds.top, greaterThanOrEqualTo(0));
          expect(sdf.bounds.right, lessThanOrEqualTo(envelope.width));
          expect(sdf.bounds.bottom, lessThanOrEqualTo(envelope.height));
        }
      }
    },
  );

  test('vertical stack uses fixed concentric corners and a shorter shadow', () {
    const geometry = DropletButtonGroupGeometry(
      size: Size(100, 168),
      axis: Axis.vertical,
    );
    const horizontal = DropletButtonGroupGeometry(
      size: Size(100, 168),
      axis: Axis.horizontal,
    );
    expect(geometry.radius, 24);
    expect(
      geometry.shadow.softness / horizontal.shadow.softness,
      closeTo(.35, 1e-9),
    );
    expect(
      geometry.shadow.offset / horizontal.shadow.offset,
      closeTo(.35, 1e-9),
    );
  });

  test(
    'fractional scene mapping preserves sample scale and clips only envelope',
    () {
      const size = Size(160.25, 56.5);
      const scene = Size(400.5, 300.75);
      const image = Size(801, 602);
      const shift = Offset(11.375, 92.625);
      final mapped = DropletButtonGroupGeometry.sceneMapping(
        size: size,
        axis: Axis.horizontal,
        sceneSize: scene,
        imageSize: image,
        sceneOffset: shift,
      )!;
      expect(mapped.bounds.left, -shift.dx);
      expect(mapped.region.left, 0);
      expect(
        mapped.region.top,
        closeTo(
          (mapped.bounds.top + shift.dy) * image.height / scene.height,
          1e-9,
        ),
      );
      expect(
        mapped.region.width / mapped.bounds.width,
        closeTo(image.width / scene.width, 1e-9),
      );
      expect(
        mapped.region.height / mapped.bounds.height,
        closeTo(image.height / scene.height, 1e-9),
      );
      final moved = DropletButtonGroupGeometry.sceneMapping(
        size: size,
        axis: Axis.horizontal,
        sceneSize: scene,
        imageSize: image,
        sceneOffset: shift + const Offset(.125, .375),
      )!;
      expect(
        moved.region.top - mapped.region.top,
        closeTo(.375 * image.height / scene.height, 1e-9),
      );
      expect(
        DropletButtonGroupGeometry.sceneMapping(
          size: size,
          axis: Axis.horizontal,
          sceneSize: scene,
          imageSize: image,
          sceneOffset: const Offset(-.125, 90),
        ),
        isNull,
        reason: 'A partially off-scene resting body must fall back.',
      );
    },
  );

  testWidgets(
    'native RTL focus and activation survive fallback profile changes',
    (tester) async {
      final first = FocusNode();
      final last = FocusNode();
      final key = GlobalKey();
      final calls = <String>[];
      Widget host(DropletMaterial material) => MaterialApp(
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: Center(
              child: DropletButtonGroup(
                material: material,
                motion: DropletMotion.none,
                children: [
                  DropletButtonGroupItem(
                    key: key,
                    focusNode: first,
                    onPressed: () => calls.add('first'),
                    child: const Text('First'),
                  ),
                  const DropletButtonGroupSeparator(),
                  const DropletButtonGroupItem(
                    onPressed: null,
                    child: Text('Disabled'),
                  ),
                  DropletButtonGroupItem(
                    focusNode: last,
                    onPressed: () => calls.add('last'),
                    child: const Text('Last'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      try {
        await tester.pumpWidget(
          host(const DropletMaterial.solid(Colors.white)),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DropletSurface), findsOneWidget);
        first.requestFocus();
        await tester.pumpAndSettle();
        final original = key.currentContext;
        await tester.pumpWidget(
          host(const DropletMaterial.solid(Colors.blueGrey)),
        );
        await tester.pumpAndSettle();
        expect(key.currentContext, same(original));
        expect(first.hasFocus, isTrue);
        expect(find.byType(DropletCohesionSurface), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(last.hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(calls, ['last']);
        await tester.tap(find.text('Disabled'));
        expect(calls, ['last']);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        first.dispose();
        last.dispose();
      }
    },
  );
}
