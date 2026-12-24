import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui_example/main.dart' as gallery;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const saveImages = bool.fromEnvironment('LIQUID_CAPTURE');
  final output = saveImages
      ? Directory.systemTemp.createTempSync('liquid-integrated-gallery-')
      : null;
  testWidgets(
    'normal Gallery opens; shipped source, highlighted tokens and private CLI guide',
    (tester) async {
      const size = Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);

      Future<void> capture(String name) async {
        if (output == null) return;
        final layer =
            tester.binding.renderViews.single.debugLayer! as OffsetLayer;
        await tester.runAsync(() async {
          final frame = await layer.toImage(Offset.zero & size);
          try {
            final bytes = (await frame.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await File('${output.path}/$name.png').writeAsBytes(
              bytes.buffer.asUint8List(
                bytes.offsetInBytes,
                bytes.lengthInBytes,
              ),
            );
          } finally {
            frame.dispose();
          }
        });
      }

      void recordColors(InlineSpan span, Set<Color> colors) {
        if (span.style?.color case final color?) colors.add(color);
        if (span is TextSpan) {
          for (final child in span.children ?? const <InlineSpan>[]) {
            recordColors(child, colors);
          }
        }
      }

      Future<void> topAt(
        Finder target,
        double desiredY,
        String container,
      ) async {
        final scroll = find
            .descendant(
              of: find.byKey(ValueKey(container)),
              matching: find.byType(Scrollable),
            )
            .first;
        final pos = tester.state<ScrollableState>(scroll).position;
        if (target.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            target,
            200,
            scrollable: scroll,
            maxScrolls: 35,
          );
        }
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        pos.jumpTo(
          (pos.pixels + tester.getTopLeft(target).dy - desiredY).clamp(
            pos.minScrollExtent,
            pos.maxScrollExtent,
          ),
        );
        await tester.pumpAndSettle();
      }

      gallery.main();
      await tester.pumpAndSettle();
      final search = find.byKey(const ValueKey('catalog-search'));
      expect(search, findsOneWidget);
      await capture('01-gallery');
      final install = find.text('Installation').first;
      await tester.ensureVisible(install);
      await tester.tap(install);
      await tester.pumpAndSettle();
      final cliHeading = find.text('Install the source CLI (optional)');
      await topAt(cliHeading, 125, 'catalog-guide-scroll');
      expect(
        find.text('liquid add button date-reel', findRichText: true),
        findsWidgets,
      );
      await capture('02-source-install');
      Navigator.of(tester.element(cliHeading)).pop();
      await tester.pumpAndSettle();
      await tester.enterText(search, 'range');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final open = find.byKey(const ValueKey('catalog-open-range_demo'));
      await tester.ensureVisible(open);
      await tester.pump();
      await tester.tap(open);
      await tester.pumpAndSettle();
      final src = find.text('Source');
      await tester.ensureVisible(src);
      await tester.pump();
      await tester.tap(src);
      await tester.pumpAndSettle();
      final code = find.byKey(const ValueKey('catalog-demo-source'));
      final raw = await tester.runAsync(
        () => rootBundle.loadString('lib/catalog_demos/range_demo.dart'),
      );
      await topAt(code, 145, 'catalog-detail-scroll');
      final colors = <Color>{};
      for (var i = 0; i < 100 && colors.length < 3; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 12)),
        );
        if (code.evaluate().isNotEmpty) {
          final span = tester.widget<Text>(code).textSpan;
          colors.clear();
          if (span != null) recordColors(span, colors);
        }
      }
      expect(tester.widget<Text>(code).textSpan!.toPlainText(), raw);
      expect(colors.length, greaterThanOrEqualTo(3));
      await topAt(code, 145, 'catalog-detail-scroll');
      await capture('03-shiki-range');
      debugPrint(
        'LIQUID_GALLERY_CAPTURE=${output?.path}; Shiki distinct span colors: ${colors.length}',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
