import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/catalog_reference_content.dart';
import 'package:liquidglass_ui_example/catalog_actions.dart';
import 'package:liquidglass_ui_example/main.dart' as gallery;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('plain docs actions, exact copies, and real LiquidToast', (
    tester,
  ) async {
    const size = Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    var semanticsDisposed = false;
    addTearDown(() {
      if (!semanticsDisposed) semantics.dispose();
    });
    // Intercept only clipboard messages so testing won't overwrite whatever
    // Youssef has copied while using the Mac. Production uses Clipboard.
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
    final output = const bool.fromEnvironment('LIQUID_CAPTURE')
        ? Directory.systemTemp.createTempSync('liquid-gallery-plain-chrome-')
        : null;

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
            bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          );
        } finally {
          frame.dispose();
        }
      });
    }

    Finder plainLabel(String text) => find
        .ancestor(
          of: find.text(text),
          matching: find.byWidgetPredicate(
            (widget) => widget.runtimeType == CatalogChromeButton,
          ),
        )
        .first;

    void checkPlain(Finder button) {
      expect(button, findsOneWidget);
      expect(tester.widget(button), isA<CatalogChromeButton>());
      expect(
        find.descendant(of: button, matching: find.byType(LiquidSurface)),
        findsNothing,
      );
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
          180,
          scrollable: scroll,
          maxScrolls: 35,
        );
      }
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
    }

    Future<void> verifyToast(String message, String shot) async {
      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      final notice = find.text(message);
      expect(notice, findsOneWidget);
      expect(tester.getCenter(notice).dy, greaterThan(size.height * .75));
      final scope = tester.widget<LiquidToastScope>(
        find.byKey(const ValueKey('catalog-copy-toasts')),
      );
      expect(scope.side, LiquidToastSide.bottom);
      expect(scope.align, LiquidToastAlign.center);
      expect(scope.gather && scope.useOverlay, isTrue);
      await capture(shot);
      expect(tester.takeException(), isNull);
      LiquidToastScope.of(
        tester.element(
          find
                  .byKey(const ValueKey('catalog-guide-scroll'))
                  .evaluate()
                  .isNotEmpty
              ? find.byKey(const ValueKey('catalog-guide-scroll'))
              : find.byKey(const ValueKey('catalog-detail-scroll')),
        ),
      ).clear();
      await tester.pumpAndSettle();
    }

    gallery.main();
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('catalog-search'));
    expect(
      tester.widget<LiquidTextField>(search).shape,
      isA<RoundedRectangleBorder>(),
    );
    final install = find.text('Installation').first;
    await tester.ensureVisible(install);
    await tester.tap(install);
    await tester.pumpAndSettle();
    final page = plainLabel('Copy page');
    checkPlain(page);
    await capture('01-install-copy-action');
    final hold = await tester.startGesture(tester.getCenter(page));
    await tester.pump(const Duration(milliseconds: 160));
    await capture('02-copy-page-pressed');
    await hold.up();
    await tester.pump();
    expect(copied.single, startsWith('# Installation\n'));
    expect(copied.single, contains('liquid add button date-reel'));
    await verifyToast('Documentation copied', '03-page-toast');

    final snippet = find.byWidgetPredicate(
      (widget) =>
          widget is CatalogChromeIconButton &&
          widget.tooltip == 'Copy add the package',
    );
    await reveal(snippet, 'catalog-guide-scroll');
    checkPlain(snippet);
    expect(
      tester.getSemantics(snippet).label,
      contains('Copy add the package'),
    );
    await tester.tap(snippet);
    await tester.pump();
    expect(copied.last, catalogReferenceDependency);
    await verifyToast('Copied to clipboard', '04-snippet-toast');
    Navigator.of(tester.element(snippet)).pop();
    await tester.pumpAndSettle();
    expect(find.text('Copied to clipboard'), findsNothing);

    await tester.enterText(search, 'range');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final open = find.byKey(const ValueKey('catalog-open-range_demo'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    await reveal(plainLabel('Preview'), 'catalog-detail-scroll');
    checkPlain(plainLabel('Preview'));
    checkPlain(plainLabel('Code'));
    await capture('05-preview-tabs');
    await tester.tap(plainLabel('Code'));
    debugPrint('Gallery chrome: Code tapped');
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    debugPrint('Gallery chrome: Code settled');
    final copySource = plainLabel('Copy source');
    await reveal(copySource, 'catalog-detail-scroll');
    checkPlain(copySource);
    debugPrint('Gallery chrome: Source copy button visible');
    final raw = await tester.runAsync(
      () => rootBundle
          .loadString('lib/catalog_demos/range_demo.dart', cache: false)
          .timeout(const Duration(seconds: 5)),
    );
    debugPrint('Gallery chrome: Independent source loaded');
    await capture('06-code-tabs');
    Focus.of(tester.element(find.text('Copy source'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(copied.last, raw);
    await verifyToast('Demo source copied', '07-source-toast');
    final code = find.byKey(const ValueKey('catalog-demo-source'));
    expect(tester.widget<Text>(code).textSpan!.toPlainText(), raw);
    debugPrint('LIQUID_CHROME_CAPTURE=${output?.path}');
    semantics.dispose();
    semanticsDisposed = true;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
