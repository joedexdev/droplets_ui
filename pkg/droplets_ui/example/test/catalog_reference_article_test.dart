import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_reference_content.dart';
import 'package:droplets_ui_example/component_catalog.dart';
import 'package:droplets_ui_example/catalog_actions.dart';
import 'package:material_ui/material_ui.dart';

class _SourceBundle extends CachingAssetBundle {
  _SourceBundle(this.source);
  final String source;

  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      key == 'lib/catalog_demos/range_demo.dart'
      ? SynchronousFuture(source)
      : rootBundle.loadString(key, cache: cache);
}

Finder _copyAction(String label) => find.byWidgetPredicate(
  (widget) => widget is CatalogChromeIconButton && widget.tooltip == label,
);

Finder _scrollable(String key) => find
    .descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> _reveal(
  WidgetTester tester,
  Finder finder,
  String scrollKey,
) async {
  await tester.scrollUntilVisible(
    finder,
    220,
    scrollable: _scrollable(scrollKey),
  );
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  test('audited articles cover every pinned page and Flutter range', () {
    const expected = <String, String?>{
      'press_demo': 'button',
      'action_demo': 'action-button',
      'selection_demo': 'tabs',
      'badge_demo': 'badge',
      'slide_demo': 'slide-to-confirm',
      'card_demo': 'card',
      'slider_demo': 'slider',
      'switch_demo': 'switch',
      'checkbox_demo': 'checkbox',
      'select_demo': 'select',
      'group_demo': 'button-group',
      'dropdown_demo': 'dropdown-menu',
      'popover_demo': 'popover',
      'menu_demo': 'menu',
      'search_demo': 'search',
      'input_demo': 'input',
      'dialog_demo': 'dialog',
      'accordion_demo': 'accordion',
      'toast_demo': 'toast',
      'date_reel_demo': 'date-reel',
      'optical_page_demo': 'sweep',
      'range_demo': null,
      'surface_demo': null,
      'animated_counter_demo': null,
      'animated_swap_demo': null,
      'animated_reveal_demo': null,
      'animated_lens_demo': null,
      'settings_card_demo': null,
      'media_toolbar_demo': null,
      'checkout_confirmation_demo': null,
      'gallery_carousel_demo': null,
      'carousel_basic_demo': 'carousel',
      'tab_bar_basic_demo': 'tab-bar',
    };
    expect(
      catalogReferenceContent.map(
        (key, value) => MapEntry(key, value.upstreamSlug),
      ),
      expected,
    );
    for (final article in catalogReferenceContent.values) {
      expect(article.description, isNotEmpty);
      expect(article.useFor, isNotEmpty);
      expect(article.notFor, isNotEmpty);
      expect(article.usage, isNotEmpty);
      expect(article.notes, isNotEmpty);
      expect(article.properties, isNotEmpty);
      expect(article.accessibility, isNotEmpty);
      expect(article.limitations, isNotEmpty);
      expect(
        article.properties.map((p) => p.name).toSet().length,
        article.properties.length,
      );
    }
    expect(
      catalogReferenceGuides.map(
        (key, value) => MapEntry(key, value.upstreamSlug),
      ),
      {
        'Introduction': 'introduction',
        'Installation': 'installation',
        'Source CLI': 'source-cli',
        'Credits': 'credits',
        'Building a screen': 'layout',
        'For AI agents': 'ai',
      },
    );
    expect(catalogReferenceDependency, contains('droplets_ui:'));
    expect(catalogReferenceDependency, isNot(contains('material_ui:')));
    expect(
      catalogReferenceGuides['For AI agents']!.sections.first.code,
      'https://droplets.makerr.site/llms.txt',
    );
    final installation = catalogReferenceGuides['Installation']!;
    expect(
      installation.sections
          .singleWhere((s) => s.title == 'Add editable widgets')
          .code,
      'droplet add button date-reel',
    );
    expect(
      installation.sections
          .singleWhere((s) => s.title == 'Install the source CLI (optional)')
          .code,
      'dart install droplets_ui_cli@0.2.0-dev.5',
    );
    expect(
      installation.sections
          .singleWhere((s) => s.title == 'Get the GitHub checkout')
          .code,
      contains(
        'git clone '
        'https://github.com/joedexdev/droplets_ui.git',
      ),
    );
    expect(
      installation.sections
          .singleWhere((s) => s.title == 'Set up a scene and quality')
          .code,
      allOf(contains('DropletScene'), contains('DropletThemeData')),
    );
    expect(
      installation.sections
          .singleWhere((s) => s.title == 'Run an editable workflow')
          .code,
      contains('droplet add settings-card --example'),
    );
    expect(
      installation.sections.last.code,
      contains('flutter run -d macos -t lib/main.dart'),
    );
    expect(catalogReferencePackageNote, contains('Dart ^3.14.4'));
    expect(catalogReferencePackageNote, contains('Flutter >=3.50.4'));
    expect(catalogReferencePackageNote, contains('development prerelease'));
    expect(
      catalogReferenceDependency,
      'dependencies:\n  droplets_ui: ^0.2.0-dev.5',
    );
    expect(
      catalogReferenceGuides['Source CLI']!.sections.first.code,
      'dart install droplets_ui_cli@0.2.0-dev.5',
    );

    final introduction = catalogReferenceGuides['Introduction']!;
    expect(
      introduction.sections.map((s) => s.title),
      containsAll([
        'How it works',
        'Render a scene',
        'Materials and backdrops',
        'Quality and motion',
      ]),
    );
    expect(
      introduction.sections
          .singleWhere((s) => s.title == 'Render a scene')
          .code,
      contains('DropletScene'),
    );
    final screen = catalogReferenceGuides['Building a screen']!;
    expect(
      screen.sections.map((s) => s.title),
      containsAll([
        'Choose surfaces and panels',
        'Give clear glass a backdrop',
        'Set up a shared scene',
        'Pick quality',
        'Sections and composition',
        'Anchors and popup motion',
        'New motion and transitions',
        'Editable workflows and shared state',
      ]),
    );
    final cli = catalogReferenceGuides['Source CLI']!;
    expect(
      cli.sections.map((s) => s.title),
      containsAll(['Add motion and blocks', 'Preview, compare and update']),
    );
    // Current docs describe 0.2 directly; migration history belongs in the
    // repository migration guide, not in the Gallery reference.
    final displayed = <String>[
      for (final article in catalogReferenceContent.values) ...[
        article.description,
        article.apiName,
        ...article.useFor,
        ...article.notFor,
        ...article.accessibility,
        ...article.limitations,
        ?article.usage,
        for (final note in article.notes)
          '${note.title}\n${note.body}\n${note.code ?? ''}',
        for (final property in article.properties)
          '${property.name} ${property.type} ${property.description}',
      ],
      for (final guide in catalogReferenceGuides.values) ...[
        guide.description,
        for (final section in guide.sections)
          '${section.title}\n${section.body}\n${section.code ?? ''}',
      ],
    ].join('\n');
    expect(RegExp(r'\b0\.1\b').hasMatch(displayed), isFalse);
    for (final word in ['migration', 'migrate', 'deprecated', 'legacy']) {
      expect(displayed.toLowerCase(), isNot(contains(word)));
    }
  });

  for (final size in [const Size(1200, 900), const Size(393, 852)]) {
    testWidgets('real range article and clipboard at $size', (tester) async {
      final semantics = tester.ensureSemantics();
      // Flutter checks live semantics handles before registered test tearDown
      // callbacks. Own the handle inside the test body, even on assertion failure.
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final source = (await tester.runAsync(
          () => rootBundle.loadString('lib/catalog_demos/range_demo.dart'),
        ))!;
        final copied = <String>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.pumpWidget(
          DefaultAssetBundle(
            bundle: _SourceBundle(source),
            child: const MaterialApp(home: ComponentCatalog()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('33 live demonstrations'), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('catalog-search')),
          'range',
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        expect(find.text('1 live demonstration'), findsOneWidget);
        final open = find.byKey(const ValueKey('catalog-open-range_demo'));
        await tester.ensureVisible(open);
        await tester.pump();
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(find.byType(DropletRangeSlider), findsOneWidget);

        const detail = 'catalog-detail-scroll';
        final article = catalogReferenceContent['range_demo']!;
        final articleBounds = tester.getRect(
          find.byKey(const ValueKey(detail)),
        );
        expect(
          articleBounds.width,
          closeTo(size.width == 1200 ? 760 : 327, .01),
        );
        expect(articleBounds.top, closeTo(64, .01));
        if (size.width == 393) expect(articleBounds.left, closeTo(33, .01));
        if (size.width == 1200) expect(articleBounds.left, closeTo(345, 1.5));
        expect(find.text('Development preview'), findsOneWidget);

        final title = find.descendant(
          of: find.byKey(const ValueKey(detail)),
          matching: find.text('Range slider'),
        );
        expect(title, findsOneWidget);
        expect(tester.getSemantics(title).label, 'Range slider');
        final titleBoundary = find.ancestor(
          of: title,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.container &&
                widget.properties.header == true,
          ),
        );
        expect(titleBoundary, findsOneWidget);

        // The header's Markdown action displays the actual generated article,
        // including the exact bundled source; the Source action opens the
        // same real preview Code tab, not a separate synthetic code panel.
        await tester.ensureVisible(find.text('Markdown'));
        await tester.pump();
        await tester.tap(find.text('Markdown'));
        await tester.pumpAndSettle();
        expect(find.text('Range slider · Markdown'), findsOneWidget);
        final markdownView = tester
            .widgetList<Text>(
              find.descendant(
                of: find.byType(SelectableRegion),
                matching: find.byType(Text),
              ),
            )
            .map((text) => text.data ?? '')
            .singleWhere((text) => text.contains('## API reference'));
        expect(markdownView, contains(source));
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Source'));
        await tester.pumpAndSettle();
        final code = find.byKey(const ValueKey('catalog-demo-source'));
        expect(tester.widget<Text>(code).textSpan?.toPlainText(), source);
        const stageLabel = 'Live preview: lib/catalog_demos/range_demo.dart';
        expect(find.bySemanticsLabel(stageLabel), findsNothing);
        await tester.ensureVisible(find.text('Preview'));
        await tester.pump();
        await tester.tap(find.text('Preview'));
        await tester.pumpAndSettle();
        expect(find.byType(DropletRangeSlider), findsOneWidget);
        final stage = find.byKey(
          const ValueKey('catalog-live-stage-range_demo'),
        );
        await tester.ensureVisible(stage);
        await tester.pump();
        await tester.pumpAndSettle();
        expect(stage, findsOneWidget);
        expect(find.bySemanticsLabel(stageLabel), findsOneWidget);
        final stageNode = tester.getSemantics(stage);
        final stageBounds = tester.getRect(stage);
        expect(stageNode.label, stageLabel);
        expect(stageNode.rect.width, closeTo(stageBounds.width, .01));
        expect(stageNode.rect.height, closeTo(stageBounds.height, .01));
        expect(tester.widget<Semantics>(stage).explicitChildNodes, isTrue);
        var nativeChildren = 0;
        stageNode.visitChildren((node) {
          nativeChildren++;
          return true;
        });
        expect(nativeChildren, greaterThan(0));
        await _reveal(tester, find.text('Use it for'), detail);
        await _reveal(tester, find.text('Not for'), detail);
        expect(find.text(article.useFor.first), findsOneWidget);
        await _reveal(tester, _copyAction('Copy installation'), detail);
        expect(
          tester.getSemantics(_copyAction('Copy installation')).label,
          contains('Copy installation'),
        );
        await tester.tap(_copyAction('Copy installation'));
        await tester.pumpAndSettle();
        expect(copied.last, catalogReferenceDependency);
        await _reveal(tester, _copyAction('Copy usage'), detail);
        expect(
          tester.getSemantics(_copyAction('Copy usage')).label,
          contains('Copy usage'),
        );
        await tester.tap(_copyAction('Copy usage'));
        await tester.pumpAndSettle();
        expect(copied.last, article.usage);
        await _reveal(tester, find.text('Current limitations'), detail);
        await _reveal(tester, find.text(article.limitations.single), detail);
        await _reveal(tester, find.text('API reference'), detail);
        await _reveal(tester, find.text(article.properties.first.name), detail);
        await _reveal(tester, find.text('Accessibility'), detail);
        await _reveal(tester, find.text(article.accessibility.last), detail);

        tester.state<ScrollableState>(_scrollable(detail)).position.jumpTo(0);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy page'));
        await tester.pumpAndSettle();
        final markdown = copied.last;
        expect(markdown, contains(source));
        expect(markdown, contains(article.usage!));
        expect(markdown, contains('## API reference'));
        expect(markdown, contains('## Accessibility'));
        expect(markdown, contains('## Current limitations'));
        expect(markdown, contains(article.limitations.single));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        semantics.dispose();
      }
    });
  }

  testWidgets(
    'desktop dock opens real docs and returns to the original catalog',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: ComponentCatalog()));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('catalog-search')),
        'range',
      );
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final dock = find.byKey(const ValueKey('catalog-primary-navigation'));
      Finder nav(String label) =>
          find.descendant(of: dock, matching: find.text(label));
      expect(dock, findsOneWidget);
      await tester.tap(nav('Docs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Introduction').last);
      await tester.pumpAndSettle();
      expect(
        find.text(catalogReferenceGuides['Introduction']!.description),
        findsOneWidget,
      );
      await tester.tap(nav('For AI'));
      await tester.pumpAndSettle();
      expect(
        find.text(catalogReferenceGuides['For AI agents']!.description),
        findsOneWidget,
      );
      await tester.tap(nav('Components'));
      await tester.pumpAndSettle();
      expect(find.text('Component catalog'), findsOneWidget);
      expect(find.text('1 live demonstration'), findsOneWidget);
      expect(find.byKey(const ValueKey('catalog-guide-scroll')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('all guide routes render audited sections and copy actual text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final copied = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(const MaterialApp(home: ComponentCatalog()));
    await tester.pumpAndSettle();
    for (final entry in catalogReferenceGuides.entries) {
      final route = find.widgetWithText(CatalogIndexLink, entry.key);
      await tester.ensureVisible(route);
      await tester.pump();
      await tester.tap(route);
      await tester.pumpAndSettle();
      expect(find.text(entry.value.description), findsOneWidget);
      const guide = 'catalog-guide-scroll';
      await _reveal(tester, find.text(entry.value.sections.first.title), guide);
      await _reveal(tester, find.text(entry.value.sections.last.title), guide);
      tester.state<ScrollableState>(_scrollable(guide)).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy page'));
      await tester.pumpAndSettle();
      expect(copied.last, startsWith('# ${entry.key}\n'));
      expect(copied.last, contains(entry.value.sections.last.body));
      for (final section in entry.value.sections) {
        expect(copied.last, contains('## ${section.title}'));
        if (section.code case final code?) {
          expect(copied.last, contains(code));
        }
      }
      expect(tester.takeException(), isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
