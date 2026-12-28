import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';
import 'package:droplets_ui_example/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('gallery renders controls and supports renderer selection', (
    tester,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: const MyApp()));
    await tester.runAsync(() async {
      await DropletShaderPrograms.load(DropletMaterial.clear, explicit: false);
      await DropletShaderPrograms.load(
        DropletMaterial.frosted,
        explicit: false,
      );
    });
    await tester.pumpAndSettle();
    expect(find.text('Light, motion, depth'), findsOneWidget);
    expect(find.text('Coastal escape'), findsOneWidget);
    const output = String.fromEnvironment('LIQUID_RESULT_DIR');
    Future<void> capture(String name) async {
      if (output.isEmpty) return;
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        try {
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          await Directory(output).create(recursive: true);
          await File('$output/$name.png').writeAsBytes(
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
        } finally {
          image.dispose();
        }
      });
    }

    await capture('gallery-milestone-auto');
    await tester.ensureVisible(find.text('Shared scene'));
    await tester.tap(find.text('Shared scene'));
    await tester.pump();
    final scene = tester.widget<DropletScene>(find.byType(DropletScene));
    final controller = scene.controller!;
    await tester.pumpAndSettle();
    final wallpaper = find.descendant(
      of: find.byType(DropletScene),
      matching: find.byType(RawImage),
    );
    final image = tester.widget<RawImage>(wallpaper.first).image!;
    final display = tester.getRect(wallpaper.first);
    final dpr = tester.view.devicePixelRatio;
    debugPrint(
      'SHARED_TEXTURE ${image.width}x${image.height} '
      'display=${display.size} dpr=$dpr',
    );
    expect(image.width, closeTo(display.width * dpr, 1));
    expect(image.height, closeTo(display.height * dpr, 1));
    expect(controller.captureCount, 0);
    await tester.ensureVisible(find.text('Light, motion, depth'));
    await tester.pumpAndSettle();
    await capture('gallery-milestone-shared');
    await tester.ensureVisible(find.text('Blur fallback'));
    await tester.tap(find.text('Blur fallback'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Light, motion, depth'));
    await tester.pumpAndSettle();
    await capture('gallery-milestone-fallback');
    await tester.ensureVisible(find.text('Trip planner'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Saved'));
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.text('Saint Catherine'), findsNothing);
    await tester.ensureVisible(find.byType(EditableText));
    await tester.enterText(find.byType(EditableText), 'Nuweiba');
    await tester.pumpAndSettle();
    expect(find.text('Dahab'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == 'Nuweiba',
      ),
      findsOneWidget,
    );
    final viewDestination = find.byWidgetPredicate(
      (widget) =>
          widget is DropletIconButton && widget.tooltip == 'View Nuweiba',
    );
    await tester.ensureVisible(viewDestination);
    await tester.tap(viewDestination);
    await tester.pumpAndSettle();
    expect(find.text('Close'), findsOneWidget);
    await capture('gallery-milestone-dialog');
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Trip planner'));
    await tester.pumpAndSettle();
    await capture('gallery-milestone-planner');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
