import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui_example/component_catalog.dart';
import 'package:liquidglass_ui_example/main.dart' as gallery;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native Source CLI guide, editable recipe and exact browsable demo helper',
    (tester) async {
      const size = Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final output = const bool.fromEnvironment('LIQUID_CAPTURE')
          ? Directory.systemTemp.createTempSync('liquid-gallery-source-audit-')
          : null;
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

      Future<void> capture(String name, [Size viewport = size]) async {
        if (output == null) return;
        final layer =
            tester.binding.renderViews.single.debugLayer! as OffsetLayer;
        await tester.runAsync(() async {
          final image = await layer.toImage(Offset.zero & viewport);
          try {
            final png = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await File('${output.path}/$name.png').writeAsBytes(
              png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
            );
          } finally {
            image.dispose();
          }
        });
      }

      Future<void> reveal(Finder target, String key) async {
        final scroll = find
            .descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byType(Scrollable),
            )
            .first;
        if (target.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            target,
            220,
            scrollable: scroll,
            maxScrolls: 45,
          );
        }
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
      }

      gallery.main();
      await tester.pumpAndSettle();
      final credits = find.text('Credits').first;
      await tester.ensureVisible(credits);
      await tester.tap(credits);
      await tester.pumpAndSettle();
      expect(
        find.text('Original Liquid Glass — Bilal Abdullah Gürşen'),
        findsOneWidget,
      );
      await capture('00-credits-top');
      final lueReference = find.text(
        'Lué Studio — validation motion reference',
      );
      await reveal(lueReference, 'catalog-guide-scroll');
      expect(lueReference, findsOneWidget);
      await capture('00b-credits-provenance');
      Navigator.of(tester.element(lueReference)).pop();
      await tester.pumpAndSettle();
      // Start the existing CLI walkthrough from a fresh home; the Credits
      // guide may have left the virtualized index at a different scroll offset.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      gallery.main();
      await tester.pumpAndSettle();
      final guide = find.text('Source CLI').first;
      await tester.ensureVisible(guide);
      await tester.tap(guide);
      await tester.pumpAndSettle();
      expect(find.text('Install once'), findsOneWidget);
      await capture('01-source-cli-guide');
      Navigator.of(tester.element(find.text('Install once'))).pop();
      await tester.pumpAndSettle();
      final open = find.byKey(const ValueKey('catalog-open-press_demo'));
      await tester.ensureVisible(open);
      await tester.tap(open);
      await tester.pumpAndSettle();
      final btn = find.byKey(const ValueKey('catalog-copy-cli-press_demo'));
      expect(
        find.byKey(const ValueKey('catalog-cli-text-press_demo')),
        findsOneWidget,
      );
      await tester.tap(btn);
      await tester.pumpAndSettle();
      expect(copied.single, 'liquid add button');
      expect(find.text('CLI command copied'), findsOneWidget);
      expect(find.text('liquid add button'), findsNWidgets(2));
      await capture('02-button-cli-and-preview');

      await tester.tap(find.text('Source').first);
      await tester.pumpAndSettle();
      final helper = find.text('catalog_appearance.dart').first;
      await reveal(helper, 'catalog-detail-scroll');
      await tester.tap(helper);
      await tester.pumpAndSettle();
      final source = find.byKey(const ValueKey('catalog-demo-source'));
      await reveal(source, 'catalog-detail-scroll');
      final expected = await tester.runAsync(
        () => rootBundle
            .loadString('lib/catalog_appearance.dart', cache: false)
            .timeout(const Duration(seconds: 5)),
      );
      expect(tester.widget<Text>(source).textSpan!.toPlainText(), expected);
      // Align to the top of the code panel rather than the bottom of a long source file.
      await Scrollable.ensureVisible(tester.element(helper), alignment: .15);
      await tester.pumpAndSettle();
      await capture('03-real-helper-code');
      final nav = Navigator.of(tester.element(helper));
      nav.pop();
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(393, 852);
      await tester.pumpAndSettle();
      final r = catalogPreviewInventory.singleWhere(
        (e) => e.id == 'sweep_options_demo',
      );
      nav.push(catalogArticleRouteFor(r.family, r.id));
      await tester.pumpAndSettle();
      final command = find.byKey(ValueKey('catalog-cli-text-${r.id}'));
      expect(tester.widget<Text>(command).data, r.command);
      final copyCommand = find.byKey(ValueKey('catalog-copy-cli-${r.id}'));
      await reveal(copyCommand, 'catalog-detail-scroll');
      await tester.tap(copyCommand);
      await tester.pumpAndSettle();
      expect(
        copied.last,
        'liquid add sweep dialog action-button input tabs button',
      );
      expect(find.text('CLI command copied'), findsOneWidget);
      expect(find.text(r.command), findsNWidgets(2));
      await capture('04-phone-sweep-composite-cli', const Size(393, 852));
      expect(tester.takeException(), isNull);
      debugPrint('LIQUID_SOURCE_AUDIT_CAPTURE=${output?.path}');
      // Dispose the mounted catalog and its native notification overlay.
      // Do not wait indefinitely for unrelated renderer work after teardown.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 32));
    },
  );
}
