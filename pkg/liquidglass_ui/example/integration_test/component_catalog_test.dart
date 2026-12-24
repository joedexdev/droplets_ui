import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/main.dart';
import 'package:material_ui/material_ui.dart';

const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
// A sandboxed macOS app may write its own temporary capture directory but
// must not be granted broad access to the host source tree just for PNGs.
final _captureDirectory = _output == '@app-temp'
    ? Directory.systemTemp.createTempSync('liquid-ui-native-catalog-')
    : Directory(_output);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final (name, size, dpr) in [
    ('desktop', const Size(1200, 900), 1.0),
    ('mobile', const Size(393, 852), 2.0),
  ]) {
    testWidgets('native catalog $name interaction and rendered captures', (
      tester,
    ) async {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = size * dpr;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final root = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: root, child: const MyApp()));
      await tester.runAsync(() async {
        await LiquidSurface.precache(LiquidMaterial.clear);
        await LiquidSurface.precache(LiquidMaterial.frosted);
      });
      final browse = find.text('Browse component catalog');
      await tester.ensureVisible(browse);
      await tester.pump();
      await tester.tap(browse);
      await tester.pumpAndSettle();

      Future<void> capture(String phase) async {
        await tester.runAsync(() async {
          final boundary =
              root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: dpr);
          try {
            expect(image.width, (size.width * dpr).round());
            expect(image.height, (size.height * dpr).round());
            final raw = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            final colors = <int>{};
            for (var y = 0; y < 32; y++) {
              for (var x = 0; x < 32; x++) {
                final px = ((x + .5) * image.width / 32).floor();
                final py = ((y + .5) * image.height / 32).floor();
                colors.add(raw.getUint32((py * image.width + px) * 4));
              }
            }
            expect(colors.length, greaterThan(12));
            if (_output.isNotEmpty) {
              final png = (await image.toByteData(
                format: ui.ImageByteFormat.png,
              ))!;
              await _captureDirectory.create(recursive: true);
              if (phase == 'initial') {
                debugPrint('CATALOG_CAPTURE_DIR=${_captureDirectory.path}');
              }
              await File(
                '${_captureDirectory.path}/catalog-$name-$phase.png',
              ).writeAsBytes(
                png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
              );
            }
          } finally {
            image.dispose();
          }
        });
      }

      expect(find.text('22 live demonstrations'), findsOneWidget);
      await capture('initial');
      final clear = find.widgetWithText(LiquidButton, 'Play');
      await tester.ensureVisible(clear);
      await tester.pump();
      await tester.tap(clear);
      await tester.pumpAndSettle();
      expect(find.text('Pause'), findsOneWidget);
      final scroll = find
          .descendant(
            of: find.byKey(const ValueKey('catalog-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('catalog-search')),
        'range',
      );
      await tester.pumpAndSettle();
      expect(find.text('1 live demonstration'), findsOneWidget);
      await capture('filtered');
      final detail = find.byKey(const ValueKey('catalog-open-range_demo'));
      await tester.ensureVisible(detail);
      await tester.pump();
      await tester.tap(detail);
      // The native route uses real asynchronous asset I/O, no test bundle.
      await tester.pumpAndSettle();
      final expected = await tester.runAsync(
        () => rootBundle.loadString('lib/catalog_demos/range_demo.dart'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LiquidRangeSlider), findsOneWidget);
      await capture('detail');
      await tester.tap(find.byKey(const ValueKey('catalog-show-code')));
      await tester.pumpAndSettle();
      final source = find.byKey(const ValueKey('catalog-demo-source'));
      await tester.scrollUntilVisible(
        source,
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('catalog-detail-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.widget<Text>(source).textSpan?.toPlainText(), expected);
      await capture('source');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
