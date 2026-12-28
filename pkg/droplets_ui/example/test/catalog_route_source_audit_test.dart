import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui_example/component_catalog.dart';
import 'package:droplets_ui_example/docs_main.dart';
import 'package:droplets_ui_example/catalog_reference_content.dart';

// Widget tests run on a fake clock. Read the same raw files that the
// separate asset check compares byte-for-byte to Flutter's built bundle.
class _AuditedBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);
  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      key.startsWith('lib/') && key.endsWith('.dart')
      ? SynchronousFuture(File(key).readAsStringSync())
      : rootBundle.loadString(key, cache: cache);
}

void main() {
  test(
    'current docs routes and older bookmarks resolve to the Droplets path',
    () {
      const current = '/droplets-ui/local-documentation';
      expect(catalogGuideRouteFor('Source CLI').settings.name, current);
      for (final name in [current, '/liquid-ui/local-documentation']) {
        final route = catalogInboundDocsRoute(RouteSettings(name: name));
        expect(route?.settings.name, current);
      }
      expect(
        catalogInboundDocsRoute(const RouteSettings(name: '/other')),
        isNull,
      );
    },
  );
  testWidgets(
    'each actual route displays its own compiled preview source and copyable CLI command',
    (tester) async {
      final entries = catalogPreviewInventory.toList();
      expect(
        entries.map((r) => r.family).toSet(),
        catalogReferenceContent.keys.toSet(),
      );
      expect(entries.length, 86);
      expect(entries.map((r) => r.source).toSet().length, 65);
      final manifest = await tester.runAsync(
        () => AssetManifest.loadFromAssetBundle(rootBundle),
      );
      final assets = manifest!.listAssets().toSet();
      await tester.runAsync(() async {
        for (final (family, file) in const [
          ('Geist', 'Geist.ttf'),
          ('Geist Mono', 'GeistMono.ttf'),
          ('Cal Sans', 'CalSans.ttf'),
        ]) {
          await (FontLoader(
            family,
          )..addFont(rootBundle.load('assets/fonts/$file'))).load();
        }
      });
      final out = <Map<String, Object?>>[];
      final clipboard = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      tester.view.devicePixelRatio = 1;
      const narrow = bool.fromEnvironment('LIQUID_AUDIT_NARROW');
      tester.view.physicalSize = narrow
          ? const Size(393, 852)
          : const Size(1200, 900);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final auditedBundle = _AuditedBundle();
      final allFiles = <String>{};
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: auditedBundle,
          child: DropletDocsApp(
            homeBuilder: (_) => const SizedBox(key: ValueKey('audit-home')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final nav = Navigator.of(
        tester.element(find.byKey(const ValueKey('audit-home'))),
      );
      for (final guide in catalogReferenceGuides.entries) {
        nav.push(catalogGuideRouteFor(guide.key));
        await tester.pumpAndSettle();
        final copy = find.text('Copy page');
        await tester.ensureVisible(copy);
        await tester.tap(copy);
        await tester.pump();
        final pageText = clipboard.last;
        expect(pageText, startsWith('# ${guide.key}\n'));
        final scroll = find
            .descendant(
              of: find.byKey(const ValueKey('catalog-guide-scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        for (final section in guide.value.sections) {
          expect(pageText, contains(section.body));
          final heading = find.text(section.title);
          if (heading.evaluate().isEmpty) {
            await tester.scrollUntilVisible(
              heading,
              185,
              scrollable: scroll,
              maxScrolls: 60,
            );
          }
          await tester.ensureVisible(heading);
          await tester.pumpAndSettle();
          if (section.code case final code?) {
            expect(pageText, contains(code));
            final displayed = find.text(code, findRichText: true);
            if (displayed.evaluate().isEmpty) {
              await tester.scrollUntilVisible(
                displayed,
                135,
                scrollable: scroll,
                maxScrolls: 40,
              );
            }
            expect(displayed, findsWidgets, reason: section.title);
          }
        }
        expect(tester.takeException(), isNull, reason: guide.key);
        nav.pop();
        await tester.pumpAndSettle();
      }
      for (final r in entries) {
        final visited = <String>{};
        // The source tab can expose every reachable local Dart dependency.
        Future<void> visit(String path) async {
          if (!visited.add(path)) return;
          expect(
            assets,
            contains(path),
            reason: '${r.title}: unbundled helper $path',
          );
          final bytes = File(path).readAsBytesSync();
          final disk = utf8.decode(bytes);
          final bundle = await rootBundle.loadString(path);
          expect(
            bundle,
            disk,
            reason: '${r.title}: asset differs from compiled file $path',
          );
          for (final m in RegExp(
            r'''(?:import|export|part)\s+['"]([^'"]+)['"]''',
          ).allMatches(disk)) {
            final uri = m.group(1)!;
            if (Uri.parse(uri).hasScheme) continue;
            final relative = Uri.parse(path).resolve(uri).path;
            expect(
              relative.startsWith('lib/catalog_'),
              isTrue,
              reason: relative,
            );
            await visit(relative);
          }
        }

        await tester.runAsync(() => visit(r.source));
        allFiles.addAll(visited);
        final raw = File(r.source).readAsStringSync();
        expect(raw, contains('class ${r.demo.runtimeType} '), reason: r.title);
        nav.push(catalogArticleRouteFor(r.family, r.id));
        await tester.pumpAndSettle();
        expect(find.byType(WidgetsApp), findsOneWidget);
        expect(find.byType(r.demo.runtimeType), findsWidgets, reason: r.title);
        final pageCopy = find.text('Copy page');
        await tester.ensureVisible(pageCopy);
        await tester.tap(pageCopy);
        await tester.pump();
        final markdown = clipboard.last;
        expect(markdown, startsWith('# ${r.title}\n'));
        expect(markdown, contains(raw));
        expect(markdown, contains(r.command));
        if (catalogReferenceContent[r.id] case final article?) {
          for (final item in [
            ...article.useFor,
            ...article.notFor,
            ...article.accessibility,
            ...article.limitations,
            for (final section in article.notes) section.body,
            for (final property in article.properties) property.description,
          ]) {
            expect(markdown, contains(item), reason: r.title);
          }
          expect(markdown, contains(article.usage));
        }
        final command = find.byKey(ValueKey('catalog-cli-text-${r.id}'));
        final copyCommand = find.byKey(ValueKey('catalog-copy-cli-${r.id}'));
        // Independent of the data used to render and copy: every route must
        // advertise our real, installed executable (including compound recipes).
        expect(
          r.command,
          matches(RegExp(r'^droplet add [a-z0-9-]+(?: [a-z0-9-]+)*$')),
          reason: r.title,
        );
        expect(command, findsOneWidget, reason: r.title);
        expect(tester.widget<Text>(command).data, r.command, reason: r.title);
        // Use the adjacent real action; exact clipboard, not only the visible command.
        await Scrollable.ensureVisible(
          tester.element(copyCommand),
          alignment: .4,
        );
        await tester.pumpAndSettle();
        await tester.tap(copyCommand);
        await tester.pump();
        expect(clipboard.last, r.command, reason: r.title);
        final sourceAction = find.text('Source').first;
        await Scrollable.ensureVisible(
          tester.element(sourceAction),
          alignment: .4,
        );
        await tester.pumpAndSettle();
        await tester.tap(sourceAction);
        await tester.pumpAndSettle();
        final code = find.byKey(const ValueKey('catalog-demo-source'));
        final scroll = find
            .descendant(
              of: find.byKey(const ValueKey('catalog-detail-scroll')),
              matching: find.byType(Scrollable),
            )
            .first;
        if (code.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            code,
            250,
            scrollable: scroll,
            maxScrolls: 45,
          );
        }
        await tester.ensureVisible(code);
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(code).textSpan!.toPlainText(),
          raw,
          reason: r.title,
        );
        expect(tester.takeException(), isNull, reason: r.title);
        out.add({
          'family': r.family,
          'route': r.id,
          'title': r.title,
          'cliId': r.cliId,
          'command': r.command,
          'widget': r.demo.runtimeType.toString(),
          'source': r.source,
          'files': visited.toList()..sort(),
        });
        nav.pop();
        await tester.pumpAndSettle();
      }
      if (Platform.environment['LIQUID_CATALOG_REPORT'] case final file?) {
        File(file).writeAsStringSync(
          '${const JsonEncoder.withIndent('  ').convert({'guides': catalogReferenceGuides.keys.toList(), 'articles': catalogReferenceContent.length, 'placements': out.length, 'distinctEntrySources': entries.map((r) => r.source).toSet().length, 'distinctBundledDartFiles': allFiles.length, 'routes': out})}\n',
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
