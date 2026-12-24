import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/widgets.dart';
import 'package:liquidglass_ui_example/catalog_code_text.dart';
import 'package:liquidglass_ui_example/catalog_reference_content.dart';
import 'package:liquidglass_ui_example/docs_main.dart';

const _key = ValueKey('native-code');
Text _text(WidgetTester t) => t.widget<Text>(find.byKey(_key));
Iterable<TextSpan> _leaves(TextSpan span) sync* {
  if (span.text != null) yield span;
  for (final child in span.children ?? const <InlineSpan>[]) {
    if (child is TextSpan) yield* _leaves(child);
  }
}

Widget _host(String raw, CatalogCodeLanguage lang, Brightness b) => WidgetsApp(
  color: const Color(0xff414142),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: LiquidBrightness(
    brightness: b,
    child: Center(
      child: SelectableRegion(
        selectionControls: LiquidSelectionControls.instance,
        child: CatalogCodeText(raw, textKey: _key, language: lang),
      ),
    ),
  ),
);

class _Bundle extends CachingAssetBundle {
  _Bundle(this.main, this.helper);
  final String main;
  final Completer<String> helper;
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);
  @override
  Future<String> loadString(String key, {bool cache = true}) => switch (key) {
    'lib/catalog_demos/range_demo.dart' => SynchronousFuture(main),
    'lib/catalog_demos/range_helper.dart' => helper.future,
    _ => rootBundle.loadString(key, cache: cache),
  };
}

void main() {
  testWidgets(
    'long native source is available before tokens finish, then paints or switches safely',
    (tester) async {
      final longSource = List.generate(
        150,
        (i) => "const label$i = 'fox'; // long test $i",
      ).join('\r\n');
      await tester.pumpWidget(
        _host(longSource, CatalogCodeLanguage.dart, Brightness.dark),
      );
      expect(_text(tester).textSpan?.toPlainText(), longSource);
      // Widget tests freeze the UI clock. The package uses an actual Dart worker on native.
      for (
        var i = 0;
        i < 60 && (_text(tester).textSpan! as TextSpan).children == null;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect((_text(tester).textSpan! as TextSpan).children, isNotEmpty);
      expect(_text(tester).textSpan?.toPlainText(), longSource);
      await tester.pumpWidget(
        _host(
          '$longSource\n// queued',
          CatalogCodeLanguage.dart,
          Brightness.dark,
        ),
      );
      await tester.pumpWidget(
        _host(
          "Prompt: do not color me.",
          CatalogCodeLanguage.plain,
          Brightness.light,
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pump();
      expect(_text(tester).textSpan?.toPlainText(), 'Prompt: do not color me.');
      expect((_text(tester).textSpan! as TextSpan).children, isNull);
    },
  );

  testWidgets(
    'adaptive Dart token colors, comments, exact selection and CRLF clipboard',
    (tester) async {
      const raw = "const label = '🦊';\r\n  // hint\r\n\r\n";
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      for (final b in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(_host(raw, CatalogCodeLanguage.dart, b));
        final text = _text(tester);
        expect(text.textSpan!.toPlainText(), raw);
        final leaves = _leaves(text.textSpan! as TextSpan).toList();
        Color? colorOf(String part) =>
            leaves.firstWhere((s) => s.text!.contains(part)).style?.color;
        expect(
          colorOf('const'),
          b == Brightness.dark
              ? const Color(0xfff37ac2)
              : const Color(0xffb4237e),
        );
        expect(
          colorOf('🦊'),
          b == Brightness.dark
              ? const Color(0xff6fd3a3)
              : const Color(0xff0a7d55),
        );
        expect(
          leaves.firstWhere((s) => s.text!.contains('hint')).style?.fontStyle,
          FontStyle.italic,
        );
        final region = tester.state<SelectableRegionState>(
          find.byType(SelectableRegion),
        );
        region.selectAll(SelectionChangedCause.keyboard);
        await tester.pump();
        region.contextMenuButtonItems
            .singleWhere((i) => i.type == ContextMenuButtonType.copy)
            .onPressed!();
        await tester.pump();
        expect(copied.last, raw);
      }
    },
  );
  testWidgets(
    'YAML, shell and unstyled plain text keep distinct grammar and foreground',
    (tester) async {
      for (final (lang, raw, fragment, expected) in [
        (
          CatalogCodeLanguage.yaml,
          'name: "sample"\n# a comment\n',
          'name',
          const Color(0xff8a4f00),
        ),
        (
          CatalogCodeLanguage.shell,
          'flutter pub get\necho "ready"\n# keep\n',
          'ready',
          const Color(0xff0a7d55),
        ),
        (
          CatalogCodeLanguage.plain,
          'Type "flutter pub get"\n',
          'flutter',
          null,
        ),
      ]) {
        await tester.pumpWidget(_host(raw, lang, Brightness.light));
        final span = _text(tester).textSpan! as TextSpan;
        expect(span.toPlainText(), raw);
        final selected = _leaves(span)
            .firstWhere((s) => s.text!.contains(fragment));
        expect(selected.style?.color, expected);
        if (lang == CatalogCodeLanguage.shell) {
          expect(
            _leaves(span)
                .firstWhere((s) => s.text!.contains('flutter'))
                .style
                ?.color,
            const Color(0xffb4237e),
            reason: 'The pinned Bash formatter highlights the command word',
          );
        }
      }
    },
  );
  testWidgets(
    'real catalog source switch never copies stale file under a new name',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.reset);
      const main = "import 'range_helper.dart';\nclass Demo {}\n";
      const helper = "const helper = '🦊';\r\n// helper\r\n";
      final pending = Completer<String>(), copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: _Bundle(main, pending),
          child: const LiquidDocsApp(),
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
      await tester.ensureVisible(find.text('Source'));
      await tester.pump();
      await tester.tap(find.text('Source'));
      await tester.pumpAndSettle();
      final code = find.byKey(const ValueKey('catalog-demo-source'));
      expect(tester.widget<Text>(code).textSpan?.toPlainText(), main);
      final related = find.text('range_helper.dart');
      await tester.ensureVisible(related);
      await tester.pump();
      await tester.tap(related);
      await tester.pump();
      expect(code, findsNothing);
      expect(find.text('Copy source'), findsNothing);
      pending.complete(helper);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(code).textSpan?.toPlainText(), helper);
      expect(tester.getSemantics(code).label, helper);
      await tester.ensureVisible(find.text('Copy source'));
      await tester.pump();
      await tester.tap(find.text('Copy source'));
      await tester.pump();
      expect(copied.single, helper);
    },
  );
}
