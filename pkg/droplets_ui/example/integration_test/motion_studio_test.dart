import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/main.dart';

const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
const _case = String.fromEnvironment(
  'LIQUID_GALLERY_CASE',
  defaultValue: 'all',
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final (name, logicalSize, dpr) in [
    ('desktop', const Size(1200, 900), 1.0),
    ('mobile', const Size(393, 852), 2.0),
  ]) {
    if (_case != 'all' && _case != name) continue;
    testWidgets('motion studio $name interaction and viewport captures', (
      tester,
    ) async {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = Size(
        logicalSize.width * dpr,
        logicalSize.height * dpr,
      );
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final root = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: root, child: const MyApp()));
      await tester.tap(find.text('Motion studio'));
      await tester.pump();

      // Both surface and cohesion programs are actual package assets. The
      // studio itself prepares its bounded explicit image asynchronously.
      await tester.runAsync(() async {
        await DropletSurface.precache(
          DropletMaterial.clear,
          explicitSource: true,
        );
        await DropletSurface.precache(
          DropletMaterial.clear.copyWith(
            optics: DropletMaterial.clear.optics.copyWith(
              pressLight: DropletPressLight.none,
            ),
          ),
          explicitSource: true,
        );
        await DropletCohesionSurface.precache(DropletMaterial.clear);
      });

      final cohesion = find.byKey(const ValueKey('studio-cohesion-stage'));
      final scene = find.byType(DropletScene);
      final segments = find.byKey(const ValueKey('studio-segments'));
      final lens = find.byKey(const ValueKey('studio-lens'));
      final toolbar = find.byKey(const ValueKey('studio-toolbar'));
      for (var i = 0; i < 80; i++) {
        await tester.pump();
        final controller = tester.widget<DropletScene>(scene).controller!;
        if (cohesion.evaluate().isNotEmpty && controller.captureCount > 0) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      await tester.pumpAndSettle();
      expect(cohesion, findsOneWidget);
      final controller = tester.widget<DropletScene>(scene).controller!;
      expect(controller.captureCount, greaterThan(0));
      expect(toolbar, findsOneWidget);
      expect(find.byType(DropletButtonGroupItem), findsNWidgets(3));
      expect(find.text('Glass in motion'), findsOneWidget);
      expect(
        tester.widget<DropletSlidingSegmentedControl<int>>(segments).groupValue,
        1,
      );

      Future<void> capture(String phase) async {
        if (_output.isEmpty) return;
        await tester.runAsync(() async {
          final boundary =
              root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: dpr);
          try {
            expect(image.width, (logicalSize.width * dpr).round());
            expect(image.height, (logicalSize.height * dpr).round());
            final data = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await Directory(_output).create(recursive: true);
            await File('$_output/motion-studio-$name-$phase.png').writeAsBytes(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            );
          } finally {
            image.dispose();
          }
        });
      }

      await capture('initial');
      final oldTarget = tester
          .widget<DropletAnimatedLens<dynamic>>(lens)
          .target!;
      final optical = find.descendant(
        of: lens,
        matching: find.byType(DropletSurface),
      );
      await tester.ensureVisible(find.text('Far'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Far'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final newTarget = tester
          .widget<DropletAnimatedLens<dynamic>>(lens)
          .target!;
      expect(newTarget.center.dx, greaterThan(oldTarget.center.dx));
      expect(
        tester.widget<DropletSlidingSegmentedControl<int>>(segments).groupValue,
        2,
      );
      // Capture the real moving surface, not just a changed selection label.
      final localCenter = tester.getCenter(optical) - tester.getTopLeft(lens);
      expect(localCenter.dx, greaterThan(oldTarget.center.dx));
      expect(localCenter.dx, lessThan(newTarget.center.dx));
      await capture('travel');
      await tester.pumpAndSettle();
      expect(find.text('Position 3 / 3'), findsOneWidget);

      final previous = find.byWidgetPredicate(
        (widget) =>
            widget is DropletButtonGroupItem &&
            widget.semanticLabel == 'Previous lens',
      );
      await tester.ensureVisible(previous);
      await tester.pumpAndSettle();
      await tester.tap(previous);
      await tester.pumpAndSettle();
      expect(
        tester.widget<DropletSlidingSegmentedControl<int>>(segments).groupValue,
        1,
      );
      expect(find.text('Position 2 / 3'), findsOneWidget);

      final separator = find.byKey(const ValueKey('studio-separation'));
      await tester.ensureVisible(separator);
      await tester.pumpAndSettle();
      final before = tester.widget<DropletCohesionSurface>(cohesion);
      expect(before.geometry.shapes, hasLength(3));
      final bounds = tester.getRect(separator);
      await tester.tapAt(Offset(bounds.right - 28, bounds.center.dy));
      await tester.pumpAndSettle();
      final after = tester.widget<DropletCohesionSurface>(cohesion);
      expect(
        after.geometry.shapes[1].bounds.center.dx,
        greaterThan(before.geometry.shapes[1].bounds.center.dx),
      );
      expect(identical(after.source.image, before.source.image), isTrue);
      await tester.ensureVisible(cohesion);
      await tester.pumpAndSettle();
      await capture('cohesion');

      // The selected policy is read from the real scoped resolver.
      final quality = find.byKey(const ValueKey('studio-quality'));
      await tester.ensureVisible(quality);
      await tester.pumpAndSettle();
      await tester.tap(quality);
      await tester.pumpAndSettle();
      await tester.tap(find.text('efficient').last);
      await tester.pumpAndSettle();
      expect(find.text('Quality: efficient to efficient'), findsOneWidget);
      expect(
        tester.widget<DropletCohesionSurface>(cohesion).quality,
        DropletQuality.efficient,
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }
}
