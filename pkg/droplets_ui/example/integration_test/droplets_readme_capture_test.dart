import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui_example/main.dart' as gallery;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('actual native Droplets button, source command and toast', (
    tester,
  ) async {
    const size = Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final copied = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    gallery.main();
    await tester.pumpAndSettle();
    final open = find.byKey(const ValueKey('catalog-open-press_demo'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    final btn = find.byKey(const ValueKey('catalog-copy-cli-press_demo'));
    expect(find.text('droplet add button'), findsOneWidget);
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(copied.single, 'droplet add button');
    expect(find.text('CLI command copied'), findsOneWidget);
    final layer = tester.binding.renderViews.single.debugLayer! as OffsetLayer;
    final output = Directory.systemTemp.createTempSync(
      'droplets-gallery-readme-',
    );
    await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & size);
      try {
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('${output.path}/button-preview.png').writeAsBytes(
          png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    });
    debugPrint('DROPLETS_README_CAPTURE=${output.path}');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 32));
  });
}
