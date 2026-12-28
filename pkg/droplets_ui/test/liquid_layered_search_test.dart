import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_search_geometry.dart';
import 'package:material_ui/material_ui.dart';

const _layers = [
  DropletSearchLayer(
    value: 'apps',
    label: 'Apps',
    icon: Icon(Icons.apps),
    items: [
      DropletSearchItem(value: 'notes', label: 'Notes'),
      DropletSearchItem(
        value: 'blocked',
        label: 'Notes locked',
        disabled: true,
      ),
      DropletSearchItem(
        value: 'calendar',
        label: 'Calendar',
        keywords: ['hijri'],
      ),
    ],
  ),
  DropletSearchLayer(
    value: 'files',
    label: 'Files',
    icon: Icon(Icons.folder),
    items: [
      DropletSearchItem(
        value: 'file',
        label: 'Friday notes',
        description: 'Document',
      ),
    ],
  ),
  DropletSearchLayer(
    value: 'people',
    label: 'People',
    icon: Icon(Icons.people),
    items: [DropletSearchItem(value: 'person', label: 'Şikâyet')],
  ),
  DropletSearchLayer(
    value: 'actions',
    label: 'Actions',
    icon: Icon(Icons.bolt),
    items: [
      DropletSearchItem(
        value: 'action',
        label: 'New note',
        keywords: ['write'],
      ),
    ],
  ),
];

Widget _host(Widget child, {bool reduced = true, double width = 320}) =>
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
            child: Center(
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ),
    );

const _editorKey = ValueKey('liquid-layered-search-editor');
Finder _result(String layer, String value) =>
    find.byKey(ValueKey((layer, value)));

void main() {
  testWidgets(
    'rank buckets keep ties, layer chips and the global result limit',
    (tester) async {
      const layers = [
        DropletSearchLayer(
          value: 'a',
          label: 'Files',
          icon: Icon(Icons.folder),
          items: [
            DropletSearchItem(
              value: 'keyword',
              label: 'Folder',
              keywords: ['note'],
            ),
            DropletSearchItem(value: 'inside', label: 'Keynote'),
            DropletSearchItem(value: 'word', label: 'Voice-nóte'),
            DropletSearchItem(value: 'first', label: 'Note 1'),
            DropletSearchItem(value: 'second', label: 'Nóte 2'),
          ],
        ),
        DropletSearchLayer(
          value: 'b',
          label: 'People',
          icon: Icon(Icons.people),
          items: [
            DropletSearchItem(value: 'third', label: 'Note 3'),
            DropletSearchItem(value: 'fourth', label: 'Note 4'),
            DropletSearchItem(value: 'fifth', label: 'Note 5'),
          ],
        ),
      ];
      final controller = TextEditingController(text: 'note');
      Widget host(int limit) => _host(
        DropletSearchBar.layered(
          layers: layers,
          controller: controller,
          limit: limit,
          maxResultsHeight: 510,
        ),
      );
      try {
        await tester.pumpWidget(host(3));
        await tester.pumpAndSettle();
        double top(String layer, String id) =>
            tester.getTopLeft(_result(layer, id)).dy;
        expect(top('a', 'first'), lessThan(top('a', 'second')));
        expect(top('a', 'second'), lessThan(top('b', 'third')));
        expect(_result('b', 'fourth'), findsNothing);
        expect(_result('a', 'word'), findsNothing);
        await tester.pumpWidget(host(2));
        await tester.pumpAndSettle();
        expect(_result('b', 'third'), findsNothing);
        expect(find.text('People'), findsOneWidget);
        await tester.pumpWidget(host(8));
        await tester.pumpAndSettle();
        expect(top('a', 'word'), lessThan(top('a', 'inside')));
        expect(top('a', 'inside'), lessThan(top('a', 'keyword')));
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );

  test(
    'bounded pinned bud geometry, gap, shared neck, and mirrored centers',
    () {
      expect(DropletSearchGeometry.fit(231, 4), 0);
      expect(DropletSearchGeometry.fit(232, 4), 2);
      expect(DropletSearchGeometry.fit(288, 4), 3);
      expect(DropletSearchGeometry.fit(343, 4), 3);
      expect(DropletSearchGeometry.fit(344, 4), 4);
      expect(DropletSearchGeometry.fit(448, 4), 4);
      expect(DropletSearchGeometry.fit(448, 8), 4);
      final four = DropletSearchGeometry(
        size: const Size(344, 48),
        count: 4,
        bodyProgress: 1,
        drops: const [1, 1, 1, 1],
        closing: 0,
        rtl: false,
      );
      expect(four.bodyWidth, 120);
      expect(four.geometry.shapes.length, 5);
      expect(four.droplets.map((d) => d.center.dx), [152, 208, 264, 320]);
      expect(four.geometry.contains(const Offset(320, 24)), isTrue);
      expect(four.geometry.contains(const Offset(292, 24)), isFalse);
      expect(DropletSearchGeometry.fit(448, 1), 0);
      final full = DropletSearchGeometry(
        size: const Size(320, 48),
        count: 3,
        bodyProgress: 1,
        drops: const [1, 1, 1],
        closing: 0,
        rtl: false,
      );
      expect(full.bodyWidth, 152);
      expect(full.geometry.shapes.length, 4);
      expect(full.geometry.smoothness, 0);
      expect(full.droplets.map((d) => d.center.dx), [184, 240, 296]);
      expect(full.geometry.contains(const Offset(156, 24)), isFalse);
      expect(full.geometry.contains(const Offset(184, 24)), isTrue);
      final budding = DropletSearchGeometry(
        size: const Size(320, 48),
        count: 3,
        bodyProgress: .8,
        drops: const [.4, .2, .1],
        closing: 0,
        rtl: false,
      );
      expect(budding.geometry.shapes.length, 4);
      expect(budding.geometry.smoothness, greaterThan(0));
      expect(budding.contour().contains(const Offset(180, 24)), isTrue);
      final rtl = DropletSearchGeometry(
        size: const Size(320, 48),
        count: 3,
        bodyProgress: 1,
        drops: const [1, 1, 1],
        closing: 0,
        rtl: true,
      );
      expect(rtl.droplets.map((d) => d.center.dx), [136, 80, 24]);
      expect(rtl.geometry.shapes.first.bounds.left, 168);
      expect(DropletSearchGeometry.delay(0), closeTo(.117, 1e-12));
      expect(DropletSearchGeometry.delay(1), closeTo(.167, 1e-12));
      expect(DropletSearchGeometry.delay(2), closeTo(.187, 1e-12));
      expect(DropletSearchGeometry.meltSeconds, .091);
      expect(
        DropletSearchGeometry.meltDuration,
        const Duration(milliseconds: 91),
      );
    },
  );

  testWidgets('idle layers and results preserve native editor and focus', (
    tester,
  ) async {
    final editor = TextEditingController(), focus = FocusNode();
    final chosen = <String?>[];
    try {
      await tester.pumpWidget(
        _host(
          DropletSearchBar.layered(
            controller: editor,
            focusNode: focus,
            layers: _layers,
            layersAfter: const Duration(milliseconds: 20),
            onLayerChanged: chosen.add,
          ),
        ),
      );
      final field = find.byKey(_editorKey);
      final identity = tester.element(field);
      expect(find.byType(EditableText), findsOneWidget);
      expect(find.byTooltip('Apps'), findsNothing);
      focus.requestFocus();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 21));
      expect(find.byTooltip('Apps'), findsOneWidget);
      expect(find.byTooltip('Files'), findsOneWidget);
      expect(find.byTooltip('People'), findsOneWidget);
      expect(find.byTooltip('Actions'), findsNothing);
      await tester.tap(find.byTooltip('Apps'));
      await tester.pump();
      expect(chosen, ['apps']);
      expect(_result('apps', 'notes'), findsOneWidget);
      expect(_result('files', 'file'), findsNothing);
      expect(tester.element(field), same(identity));
      expect(focus.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(chosen, ['apps', null]);
      await tester.enterText(field, 'No');
      await tester.pump();
      expect(_result('apps', 'notes'), findsOneWidget);
      expect(_result('actions', 'action'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(editor.text, 'Notes');
      expect(tester.element(field), same(identity));
      expect(focus.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      editor.dispose();
      focus.dispose();
    }
  });

  testWidgets(
    'late providers and old action completion cannot overwrite a new query',
    (tester) async {
      final editor = TextEditingController();
      final requested = <String, Completer<List<DropletSearchItem>>>{};
      final tokens = <String, DropletSearchCancellation>{};
      final action = Completer<void>();
      final actions = <String>[];
      final layers = [
        _layers.first,
        DropletSearchLayer(
          value: 'remote',
          label: 'Remote',
          icon: const Icon(Icons.cloud),
          search: (query, token) {
            tokens[query] = token;
            return (requested[query] = Completer<List<DropletSearchItem>>())
                .future;
          },
        ),
      ];
      try {
        await tester.pumpWidget(
          _host(
            DropletSearchBar.layered(
              controller: editor,
              layers: layers,
              onAction: (item, layer) {
                actions.add(item.value);
                return action.future;
              },
            ),
          ),
        );
        final field = find.byKey(_editorKey);
        await tester.enterText(field, 'n');
        await tester.pump();
        expect(requested.containsKey('n'), isTrue);
        await tester.enterText(field, 'no');
        await tester.pump();
        expect(tokens['n']!.isCancelled, isTrue);
        requested['n']!.complete(const [
          DropletSearchItem(value: 'stale', label: 'Stale'),
        ]);
        await tester.pump();
        expect(_result('remote', 'stale'), findsNothing);
        requested['no']!.complete(const [
          DropletSearchItem(value: 'matched', label: 'Provider matched'),
        ]);
        // Flush the provider before drawing. Reduced motion leaves no spinner
        // frames scheduled while this future is pending.
        await tester.idle();
        await tester.pump();
        expect(_result('remote', 'matched'), findsOneWidget);
        await tester.tap(_result('apps', 'notes'));
        await tester.pump();
        expect(actions, ['notes']);
        await tester.tap(_result('apps', 'notes'), warnIfMissed: false);
        await tester.pump();
        expect(actions, [
          'notes',
        ], reason: 'An outstanding action blocks a second activation');
        await tester.enterText(field, 'calendar');
        await tester.pump();
        expect(tokens['no']!.isCancelled, isTrue);
        action.complete();
        await tester.pump();
        expect(editor.text, 'calendar');
        expect(_result('apps', 'calendar'), findsOneWidget);
        expect(actions, ['notes']);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tokens['calendar']!.isCancelled, isTrue);
        requested['calendar']!.complete(const []);
        await tester.pump();
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        editor.dispose();
      }
    },
  );

  testWidgets(
    'idle delay and melt-before-height motion; closing keeps editor',
    (tester) async {
      final editor = TextEditingController(), focus = FocusNode();
      try {
        await tester.pumpWidget(
          _host(
            DropletSearchBar.layered(
              layers: _layers,
              controller: editor,
              focusNode: focus,
              layersAfter: const Duration(milliseconds: 20),
              limit: 3,
            ),
            reduced: false,
          ),
        );
        final field = find.byKey(_editorKey);
        final identity = tester.element(field);
        final bar = find.byType(DropletSearchBar);
        focus.requestFocus();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 21));
        for (var i = 0; i < 90; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(find.byTooltip('Apps'), findsOneWidget);
        expect(tester.getSize(bar).height, closeTo(48, .1));
        await tester.enterText(field, 'n');
        await tester.pump();
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          expect(tester.getSize(bar).height, closeTo(48, .1));
        }
        // Fake time is exact here, unlike a native integration-test pump.
        await tester.pump(const Duration(milliseconds: 10));
        expect(tester.getSize(bar).height, closeTo(48, .1)); // 90ms
        await tester.pump(const Duration(milliseconds: 1));
        expect(tester.getSize(bar).height, closeTo(48, .1));
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getSize(bar).height, greaterThan(48.1));
        for (var i = 0; i < 50; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(tester.getSize(bar).height, greaterThan(100));
        expect(tester.element(field), same(identity));
        expect(find.byTooltip('Apps'), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(editor.text, isEmpty);
        expect(tester.getSize(bar).height, greaterThan(48));
        expect(tester.element(field), same(identity));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        editor.dispose();
        focus.dispose();
      }
    },
  );

  testWidgets(
    'melt deadline is elapsed time, not the capped spring frame budget',
    (tester) async {
      final editor = TextEditingController(), focus = FocusNode();
      try {
        await tester.pumpWidget(
          _host(
            DropletSearchBar.layered(
              layers: _layers,
              controller: editor,
              focusNode: focus,
              layersAfter: Duration.zero,
              limit: 3,
            ),
            reduced: false,
          ),
        );
        final bar = find.byType(DropletSearchBar);
        focus.requestFocus();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1));
        // Interrupt the still-active budding ticker, not a settled field.
        for (var i = 0; i < 26; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(find.byTooltip('Apps'), findsOneWidget);
        expect(tester.getSize(bar).height, closeTo(48, .1));
        editor.value = const TextEditingValue(
          text: 'n',
          selection: TextSelection.collapsed(offset: 1),
        );
        // A 90ms frame gap is capped to 33ms for spring integration, but
        // must NOT extend the separate pinned 91ms melt timeout.
        await tester.pump(const Duration(milliseconds: 90));
        expect(tester.getSize(bar).height, closeTo(48, .1));
        await tester.pump(const Duration(milliseconds: 1));
        expect(tester.getSize(bar).height, closeTo(48, .1));
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getSize(bar).height, greaterThan(48.1));
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        editor.dispose();
        focus.dispose();
      }
    },
  );
}
