// Opt in with CATALOG_CAPTURE_DIR=/absolute/path flutter test --no-pub tool/capture_catalog_snippet_test.dart.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui_example/docs_main.dart';

class _Sources extends CachingAssetBundle {
  _Sources(this.source);
  final String source;
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);
  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      key == 'lib/catalog_demos/range_demo.dart'
      ? SynchronousFuture(source)
      : rootBundle.loadString(key, cache: cache);
}

void main() {
  final dir = Platform.environment['CATALOG_CAPTURE_DIR'];
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (dir == null) return;
    for (final (name, file) in [
      ('Geist', 'Geist.ttf'),
      ('Geist Mono', 'GeistMono.ttf'),
      ('Cal Sans', 'CalSans.ttf'),
    ]) {
      await (FontLoader(
        name,
      )..addFont(rootBundle.load('assets/fonts/$file'))).load();
    }
  });
  for (final brightness in Brightness.values) {
    testWidgets('actual range article Code tab; ${brightness.name}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final src = File('lib/catalog_demos/range_demo.dart').readAsStringSync();
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: DefaultAssetBundle(
            bundle: _Sources(src),
            child: const LiquidDocsApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('catalog-search')),
        'range',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final open = find.byKey(const ValueKey('catalog-open-range_demo'));
      await tester.ensureVisible(open);
      await tester.pump();
      await tester.tap(open);
      await tester.pumpAndSettle();
      final sourceTab = find.text('Source');
      await tester.ensureVisible(sourceTab);
      await tester.pump();
      await tester.tap(sourceTab);
      await tester.pumpAndSettle();
      final text = find.byKey(const ValueKey('catalog-demo-source'));
      final actual = tester.widget<Text>(text);
      expect(actual.data ?? actual.textSpan?.toPlainText(), src);
      final detail = find
          .descendant(
            of: find.byKey(const ValueKey('catalog-detail-scroll')),
            matching: find.byType(Scrollable),
          )
          .first;
      final scroll = tester.state<ScrollableState>(detail).position;
      scroll.jumpTo(
        (scroll.pixels + tester.getTopLeft(text).dy - 148).clamp(
          scroll.minScrollExtent,
          scroll.maxScrollExtent,
        ),
      );
      await tester.pumpAndSettle();
      final rect = tester.getRect(text);
      expect(rect.top, closeTo(148, 2));
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final folder = Directory(dir!)..createSync(recursive: true);
        final img = await boundary.toImage();
        try {
          final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
          File('${folder.path}/${brightness.name}-full.png')
              .writeAsBytesSync(bytes.buffer.asUint8List());
          final recorder = ui.PictureRecorder();
          final cv = ui.Canvas(recorder);
          final crop = Rect.fromLTWH(
            rect.left - 8,
            rect.top - 8,
            rect.width + 16,
            534,
          );
          cv.drawImageRect(img, crop, Offset.zero & crop.size, Paint());
          final pic = recorder.endRecording(),
              clip = await pic.toImage(crop.width.round(), crop.height.round());
          final cb = (await clip.toByteData(format: ui.ImageByteFormat.png))!;
          File('${folder.path}/${brightness.name}-source.png')
              .writeAsBytesSync(cb.buffer.asUint8List());
          clip.dispose();
          pic.dispose();
        } finally {
          img.dispose();
        }
      });
    }, skip: dir == null);
  }
}
