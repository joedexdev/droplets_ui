import 'dart:async';
import 'dart:collection';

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

class _CountedItems extends ListBase<DropletSearchItem> {
  _CountedItems(this._items);
  final List<DropletSearchItem> _items;
  int reads = 0;

  @override
  int get length => _items.length;

  @override
  set length(int value) => throw UnsupportedError('read-only');

  @override
  DropletSearchItem operator [](int index) {
    reads++;
    return _items[index];
  }

  @override
  void operator []=(int index, DropletSearchItem value) =>
      throw UnsupportedError('read-only');
}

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

  testWidgets(
    'top bucket stops tail reads for full prefix and empty folded queries',
    (tester) async {
      final items = _CountedItems([
        for (var i = 0; i < 200; i++)
          DropletSearchItem(value: '$i', label: i < 3 ? 'Note $i' : 'Other $i'),
      ]);
      final controller = TextEditingController();
      try {
        await tester.pumpWidget(
          _host(
            DropletSearchBar.layered(
              controller: controller,
              layers: [
                DropletSearchLayer(
                  value: 'files',
                  label: 'Files',
                  icon: const Icon(Icons.folder),
                  items: items,
                ),
              ],
              limit: 3,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final field = find.byKey(_editorKey);
        await tester.enterText(field, 'note');
        await tester.pump();
        expect(items.reads, 3);
        expect(_result('files', '0'), findsOneWidget);
        expect(_result('files', '2'), findsOneWidget);
        items.reads = 0;
        await tester.enterText(field, '   ');
        await tester.pump();
        expect(
          items.reads,
          3,
          reason: 'Empty folded queries only reach score 1',
        );
        expect(_result('files', '0'), findsOneWidget);
        items.reads = 0;
        await tester.enterText(field, 'other 199');
        await tester.pump();
        expect(
          items.reads,
          200,
          reason: 'A sparse top bucket must scan it all',
        );
        expect(_result('files', '199'), findsOneWidget);
        items.reads = 0;
        await tester.enterText(field, 'zzz');
        await tester.pump();
        expect(items.reads, 200);
        expect(find.text('No results'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );

  testWidgets('later chips are still found after the top bucket is full', (
    tester,
  ) async {
    final first = _CountedItems([
      for (var i = 0; i < 100; i++)
        DropletSearchItem(value: 'a$i', label: 'Note $i'),
    ]);
    final second = _CountedItems([
      for (var i = 0; i < 100; i++)
        DropletSearchItem(
          value: 'b$i',
          label: i == 5 ? 'Note late' : 'Other $i',
        ),
    ]);
    final third = _CountedItems([
      for (var i = 0; i < 100; i++)
        DropletSearchItem(value: 'c$i', label: 'Other $i'),
    ]);
    final controller = TextEditingController();
    try {
      await tester.pumpWidget(
        _host(
          DropletSearchBar.layered(
            controller: controller,
            layers: [
              DropletSearchLayer(
                value: 'a',
                label: 'Files',
                icon: const Icon(Icons.folder),
                items: first,
              ),
              DropletSearchLayer(
                value: 'b',
                label: 'People',
                icon: const Icon(Icons.people),
                items: second,
              ),
              DropletSearchLayer(
                value: 'c',
                label: 'Nothing',
                icon: const Icon(Icons.inbox),
                items: third,
              ),
            ],
            limit: 3,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(_editorKey), 'note');
      await tester.pump();
      expect(first.reads, 3);
      expect(second.reads, 6, reason: 'Stop after the first chip match');
      expect(third.reads, 100, reason: 'Unanswered layers must scan fully');
      expect(_result('a', 'a0'), findsOneWidget);
      expect(_result('b', 'b5'), findsNothing);
      expect(find.text('People'), findsOneWidget);
      expect(find.text('Nothing'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });

  testWidgets(
    'remote duplicates keep local precedence and late providers still chip',
    (tester) async {
      final local = _CountedItems([
        for (var i = 0; i < 50; i++)
          DropletSearchItem(
            value: 'x$i',
            label: i == 0 ? 'Note local' : 'Other $i',
          ),
      ]);
      final completion = Completer<List<DropletSearchItem>>();
      final controller = TextEditingController();
      try {
        await tester.pumpWidget(
          _host(
            DropletSearchBar.layered(
              controller: controller,
              layers: [
                DropletSearchLayer(
                  value: 'local',
                  label: 'Local',
                  icon: const Icon(Icons.folder),
                  items: local,
                  search: (query, token) => [
                    const DropletSearchItem(
                      value: 'x0',
                      label: 'Note remote duplicate',
                    ),
                    const DropletSearchItem(value: 'r1', label: 'Note remote'),
                  ],
                ),
                DropletSearchLayer(
                  value: 'cloud',
                  label: 'Cloud',
                  icon: const Icon(Icons.cloud),
                  search: (query, token) => completion.future,
                ),
              ],
              limit: 2,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(_editorKey), 'note');
        await tester.idle();
        await tester.pump();
        expect(find.text('Note local'), findsOneWidget);
        expect(find.text('Note remote duplicate'), findsNothing);
        expect(find.text('Note remote'), findsOneWidget);
        expect(find.text('Cloud'), findsNothing);
        completion.complete(const [
          DropletSearchItem(value: 'r2', label: 'Note cloud'),
        ]);
        await tester.idle();
        await tester.pump();
        expect(find.text('Note local'), findsOneWidget);
        expect(find.text('Note remote duplicate'), findsNothing);
        expect(find.text('Note remote'), findsOneWidget);
        expect(find.text('Cloud'), findsOneWidget);
        expect(_result('cloud', 'r2'), findsNothing);
        expect(local.reads, 150);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );

  testWidgets(
    'local-only rows scan once per generation across 16 delayed replies',
    (tester) async {
      const rows = 30000;
      const providers = 16;
      final local = _CountedItems([
        for (var i = 0; i < rows; i++)
          DropletSearchItem(value: '$i', label: 'Row $i'),
      ]);
      final pending = <Completer<List<DropletSearchItem>>>[];
      final errors = <String>[];
      final controller = TextEditingController();
      try {
        await tester.pumpWidget(
          _host(
            DropletSearchBar.layered(
              controller: controller,
              limit: 8,
              layers: [
                DropletSearchLayer(
                  value: 'local',
                  label: 'Local',
                  icon: const Icon(Icons.folder),
                  items: local,
                ),
                for (var i = 0; i < providers; i++)
                  DropletSearchLayer(
                    value: 'remote$i',
                    label: 'Remote $i',
                    icon: const Icon(Icons.cloud),
                    search: (query, token) {
                      final completer = Completer<List<DropletSearchItem>>();
                      pending.add(completer);
                      return completer.future;
                    },
                  ),
              ],
              onSearchError: (layer, error, stack) => errors.add(layer.value),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final field = find.byKey(_editorKey);
        for (var generation = 0; generation < 2; generation++) {
          local.reads = 0;
          pending.clear();
          await tester.enterText(field, 'miss$generation');
          await tester.pump();
          await tester.idle();
          expect(pending, hasLength(providers));
          for (var i = 0; i < pending.length; i++) {
            if (i == 0) {
              pending[i].completeError(StateError('provider failed'));
            } else {
              pending[i].complete(const []);
            }
            await tester.idle();
            await tester.pump();
          }
          expect(local.reads, rows);
          expect(errors, hasLength(generation + 1));
          expect(find.text('No results'), findsOneWidget);
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );

  testWidgets(
    'mixed local and async layers keep duplicate precedence and order',
    (tester) async {
      final localOnly = _CountedItems([
        for (var i = 0; i < 60; i++)
          DropletSearchItem(
            value: 'local$i',
            label: i == 59 ? 'Note local only' : 'Other $i',
          ),
      ]);
      final mixed = _CountedItems([
        const DropletSearchItem(value: 'shared', label: 'Note mixed local'),
        for (var i = 0; i < 40; i++)
          DropletSearchItem(value: 'm$i', label: 'Other $i'),
      ]);
      final remote = Completer<List<DropletSearchItem>>();
      final controller = TextEditingController();
      try {
        await tester.pumpWidget(
          _host(
            DropletSearchBar.layered(
              controller: controller,
              limit: 3,
              layers: [
                DropletSearchLayer(
                  value: 'local',
                  label: 'Local',
                  icon: const Icon(Icons.folder),
                  items: localOnly,
                ),
                DropletSearchLayer(
                  value: 'mixed',
                  label: 'Mixed',
                  icon: const Icon(Icons.inbox),
                  items: mixed,
                  search: (query, token) => [
                    const DropletSearchItem(
                      value: 'shared',
                      label: 'Note mixed remote duplicate',
                    ),
                    const DropletSearchItem(
                      value: 'fresh',
                      label: 'Note remote fresh',
                    ),
                  ],
                ),
                DropletSearchLayer(
                  value: 'remote',
                  label: 'Remote',
                  icon: const Icon(Icons.cloud),
                  search: (query, token) => remote.future,
                ),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(_editorKey), 'note');
        await tester.idle();
        await tester.pump();
        expect(localOnly.reads, 60);
        expect(_result('local', 'local59'), findsOneWidget);
        expect(_result('mixed', 'shared'), findsOneWidget);
        expect(_result('mixed', 'fresh'), findsOneWidget);
        expect(find.text('Note mixed local'), findsOneWidget);
        expect(find.text('Note remote fresh'), findsOneWidget);
        expect(find.text('Note mixed remote duplicate'), findsNothing);
        expect(find.text('Remote'), findsNothing);
        remote.complete(const [
          DropletSearchItem(value: 'r0', label: 'Note remote one'),
        ]);
        await tester.idle();
        await tester.pump();
        expect(localOnly.reads, 60);
        expect(_result('remote', 'r0'), findsNothing);
        expect(find.text('Remote'), findsOneWidget);
        expect(_result('local', 'local59'), findsOneWidget);
        expect(_result('mixed', 'shared'), findsOneWidget);
        expect(_result('mixed', 'fresh'), findsOneWidget);
        expect(find.text('Note mixed remote duplicate'), findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );

  testWidgets(
    'refresh and cancellation discard cached local work and stale replies',
    (tester) async {
      final local = _CountedItems([
        for (var i = 0; i < 80; i++)
          DropletSearchItem(
            value: 'x$i',
            label: i == 0
                ? 'Note first'
                : (i == 79 ? 'Nóte second' : 'Other $i'),
          ),
      ]);
      final pending = <String, Completer<List<DropletSearchItem>>>{};
      final tokens = <String, DropletSearchCancellation>{};
      final controller = TextEditingController();
      Widget panel(List<DropletSearchItem> items) => _host(
        DropletSearchBar.layered(
          controller: controller,
          limit: 4,
          layers: [
            DropletSearchLayer(
              value: 'local',
              label: 'Local',
              icon: const Icon(Icons.folder),
              items: items,
            ),
            DropletSearchLayer(
              value: 'remote',
              label: 'Remote',
              icon: const Icon(Icons.cloud),
              search: (query, token) {
                tokens[query] = token;
                return (pending[query] = Completer<List<DropletSearchItem>>())
                    .future;
              },
            ),
          ],
        ),
      );
      try {
        await tester.pumpWidget(panel(local));
        await tester.pumpAndSettle();
        final field = find.byKey(_editorKey);
        await tester.enterText(field, 'first');
        await tester.pump();
        await tester.idle();
        expect(local.reads, 80);
        expect(tokens['first']!.isCancelled, isFalse);
        await tester.enterText(field, 'second');
        await tester.pump();
        await tester.idle();
        expect(tokens['first']!.isCancelled, isTrue);
        expect(local.reads, 160);
        pending['first']!.complete(const [
          DropletSearchItem(value: 'stale', label: 'Note stale'),
        ]);
        await tester.idle();
        await tester.pump();
        expect(local.reads, 160);
        expect(_result('local', 'x0'), findsNothing);
        expect(_result('local', 'x79'), findsOneWidget);
        expect(_result('remote', 'stale'), findsNothing);
        pending['second']!.complete(const [
          DropletSearchItem(value: 'fresh', label: 'Note fresh'),
        ]);
        await tester.idle();
        await tester.pump();
        expect(local.reads, 160);
        expect(_result('local', 'x79'), findsOneWidget);
        expect(_result('remote', 'fresh'), findsOneWidget);
        expect(_result('remote', 'stale'), findsNothing);
        expect(tokens['second']!.isCancelled, isFalse);
        final previous = tokens['second']!;
        await tester.pumpWidget(
          panel(const [
            DropletSearchItem(value: 'updated', label: 'Second edition'),
          ]),
        );
        await tester.idle();
        expect(previous.isCancelled, isTrue);
        expect(tokens['second'], isNot(same(previous)));
        pending['second']!.complete(const []);
        await tester.idle();
        await tester.pump();
        expect(_result('local', 'x79'), findsNothing);
        expect(_result('local', 'updated'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        expect(tokens['second']!.isCancelled, isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );

  testWidgets(
    'empty selected layer ignores other layers and shows no results',
    (tester) async {
      final other = _CountedItems([
        for (var i = 0; i < 100; i++)
          DropletSearchItem(value: '$i', label: 'Note $i'),
      ]);
      final selected = _CountedItems([]);
      final controller = TextEditingController();
      try {
        await tester.pumpWidget(
          _host(
            DropletSearchBar.layered(
              controller: controller,
              initialLayer: 'empty',
              layers: [
                DropletSearchLayer(
                  value: 'files',
                  label: 'Files',
                  icon: const Icon(Icons.folder),
                  items: other,
                ),
                DropletSearchLayer(
                  value: 'empty',
                  label: 'Empty',
                  icon: const Icon(Icons.inbox),
                  items: selected,
                ),
              ],
              limit: 2,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No results'), findsOneWidget);
        expect(other.reads, 0);
        expect(selected.reads, 0);
        expect(find.text('Files'), findsNothing);
        await tester.enterText(find.byKey(_editorKey), 'note');
        await tester.pump();
        expect(find.text('No results'), findsOneWidget);
        expect(other.reads, 0);
        expect(selected.reads, 0);
        expect(find.text('Files'), findsNothing);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );
}
