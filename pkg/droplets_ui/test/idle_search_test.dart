import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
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

const _frame = Duration(microseconds: 16667);
const _editorKey = ValueKey('liquid-layered-search-editor');
Finder _result(String layer, String value) =>
    find.byKey(ValueKey((layer, value)));

Widget _host(
  Widget child, {
  bool reduced = false,
  double width = 320,
  TextDirection direction = TextDirection.ltr,
}) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: Directionality(
          textDirection: direction,
          child: Center(
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    ),
  ),
);

typedef _IdleCapture = ({List<int> frames, int transient, bool scheduled});

class _PanelBuilds {
  final frames = <int>[];
  int tick = 0;
  bool recording = true;
  late final void Function() _restore;

  void start() {
    final previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, built) {
      if (recording &&
          element.widget.runtimeType.toString() == '_LayeredSearchPanel') {
        frames.add(tick);
      }
    };
    _restore = () => debugOnRebuildDirtyWidget = previous;
  }

  void stop() => _restore();

  void clear() {
    frames.clear();
    tick = 0;
  }
}

Future<_IdleCapture> _idleFrames(
  WidgetTester tester, {
  required Widget first,
  Widget? next,
  int settle = 30,
}) async {
  final builds = _PanelBuilds()..start();
  try {
    builds.tick = 0;
    await tester.pumpWidget(first);
    if (next != null) {
      for (builds.tick = 1; builds.tick <= settle; builds.tick++) {
        await tester.pump(_frame);
      }
      builds.clear();
      builds.recording = true;
      await tester.pumpWidget(next);
      builds.tick = 0;
    }
    for (builds.tick = 1; builds.tick <= 60; builds.tick++) {
      await tester.pump(_frame);
    }
    return (
      frames: List<int>.of(builds.frames),
      transient: tester.binding.transientCallbackCount,
      scheduled: tester.binding.hasScheduledFrame,
    );
  } finally {
    builds.stop();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }
}

void _expectIdle(_IdleCapture capture, String reason) {
  expect(capture.frames, [0], reason: reason);
  expect(capture.transient, 0, reason: reason);
  expect(capture.scheduled, isFalse, reason: reason);
}

void main() {
  void expectIdleMount(
    String name, {
    double width = 320,
    bool reduced = false,
    TextDirection direction = TextDirection.ltr,
    Widget bar = const DropletSearchBar.layered(layers: _layers),
  }) {
    testWidgets('empty unfocused layered search builds once at 60Hz: $name', (
      tester,
    ) async {
      final capture = await _idleFrames(
        tester,
        first: _host(bar, reduced: reduced, width: width, direction: direction),
      );
      _expectIdle(
        capture,
        'Closed, unfocused search must not retarget the ticker on mount.',
      );
    });
  }

  const disabled = DropletSearchBar.layered(layers: _layers, enabled: false);
  expectIdleMount('normal');
  expectIdleMount('responsive wide', width: 400);
  expectIdleMount('responsive narrow', width: 232);
  expectIdleMount('no room for droplets', width: 220);
  expectIdleMount(
    'quick motion',
    bar: const DropletSearchBar.layered(layers: _layers, quick: true),
  );
  expectIdleMount('disabled', bar: disabled);
  expectIdleMount(
    'read only',
    bar: const DropletSearchBar.layered(layers: _layers, readOnly: true),
  );
  expectIdleMount('RTL', direction: TextDirection.rtl);
  expectIdleMount('disabled RTL', direction: TextDirection.rtl, bar: disabled);
  expectIdleMount('reduced motion', reduced: true);
  expectIdleMount(
    'RTL reduced motion',
    direction: TextDirection.rtl,
    reduced: true,
  );
  expectIdleMount(
    'disabled reduced RTL',
    direction: TextDirection.rtl,
    reduced: true,
    bar: disabled,
  );

  const alternateLayers = [
    DropletSearchLayer(
      value: 'apps',
      label: 'Apps',
      icon: Icon(Icons.apps),
      items: [DropletSearchItem(value: 'notes', label: 'Notes changed')],
    ),
    DropletSearchLayer(
      value: 'files',
      label: 'Files',
      icon: Icon(Icons.folder),
    ),
  ];

  final resetCases = <({String name, Widget Function(bool reset) host})>[
    (
      name: 'width',
      host: (reset) => _host(
        const DropletSearchBar.layered(layers: _layers),
        width: reset ? 400 : 320,
      ),
    ),
    (
      name: 'layersAfter',
      host: (reset) => _host(
        DropletSearchBar.layered(
          layers: _layers,
          layersAfter: Duration(milliseconds: reset ? 40 : 20),
        ),
      ),
    ),
    (
      name: 'layers',
      host: (reset) => _host(
        DropletSearchBar.layered(layers: reset ? alternateLayers : _layers),
      ),
    ),
    (
      name: 'reduced motion width',
      host: (reset) => _host(
        const DropletSearchBar.layered(layers: _layers),
        width: reset ? 400 : 320,
        reduced: true,
      ),
    ),
  ];

  for (final c in resetCases) {
    testWidgets('closed reset settles without idle ticks: ${c.name}', (
      tester,
    ) async {
      final capture = await _idleFrames(
        tester,
        first: c.host(false),
        next: c.host(true),
      );
      _expectIdle(
        capture,
        'A changed width/layersAfter/layers reset must not start a room clock '
        'when droplets are already snapped shut.',
      );
    });
  }

  testWidgets('width change while results are open keeps results and settles', (
    tester,
  ) async {
    final controller = TextEditingController();
    try {
      Widget host(double width) => _host(
        DropletSearchBar.layered(
          layers: _layers,
          controller: controller,
          limit: 3,
        ),
        width: width,
      );
      final builds = _PanelBuilds()..start();
      try {
        builds.tick = 0;
        await tester.pumpWidget(host(320));
        for (builds.tick = 1; builds.tick <= 120; builds.tick++) {
          await tester.pump(_frame);
        }
        await tester.enterText(find.byKey(_editorKey), 'n');
        await tester.pump();
        for (builds.tick = 121; builds.tick <= 320; builds.tick++) {
          await tester.pump(_frame);
        }
        expect(_result('apps', 'notes'), findsOneWidget);
        expect(
          tester.getSize(find.byType(DropletSearchBar)).height,
          greaterThan(48),
        );
        builds.clear();
        await tester.pumpWidget(host(400));
        for (builds.tick = 1; builds.tick <= 60; builds.tick++) {
          await tester.pump(_frame);
        }
        expect(_result('apps', 'notes'), findsOneWidget);
        expect(
          tester.getSize(find.byType(DropletSearchBar)).height,
          greaterThan(48),
        );
        expect(builds.frames, [0]);
        expect(tester.binding.transientCallbackCount, 0);
        expect(tester.binding.hasScheduledFrame, isFalse);
      } finally {
        builds.stop();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    } finally {
      controller.dispose();
    }
  });

  testWidgets('remote layer is not queried or ticked while idle', (
    tester,
  ) async {
    var requests = 0;
    final layers = [
      _layers.first,
      DropletSearchLayer(
        value: 'remote',
        label: 'Remote',
        icon: const Icon(Icons.cloud),
        search: (query, token) {
          requests++;
          return const [];
        },
      ),
    ];
    final capture = await _idleFrames(
      tester,
      first: _host(DropletSearchBar.layered(layers: layers)),
    );
    expect(requests, 0);
    _expectIdle(capture, 'Idle mount must not query providers or tick.');
  });

  testWidgets(
    'true interaction awakens animation and returns to idle through query, action and closing',
    (tester) async {
      final controller = TextEditingController();
      final focus = FocusNode();
      final actions = <String>[];
      final builds = _PanelBuilds()..start();
      try {
        Widget host() => _host(
          DropletSearchBar.layered(
            layers: _layers,
            controller: controller,
            focusNode: focus,
            layersAfter: const Duration(milliseconds: 20),
            limit: 3,
            onAction: (item, layer) async {
              actions.add('${layer.value}/${item.value}');
            },
          ),
        );
        builds.tick = 0;
        await tester.pumpWidget(host());
        for (builds.tick = 1; builds.tick <= 60; builds.tick++) {
          await tester.pump(_frame);
        }
        expect(builds.frames, [0]);

        builds.clear();
        await tester.tap(find.byKey(_editorKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 21));
        await tester.pumpAndSettle(_frame);
        expect(focus.hasFocus, isTrue);
        expect(find.byTooltip('Apps'), findsOneWidget);
        expect(find.byTooltip('Files'), findsOneWidget);
        expect(
          builds.frames.length,
          greaterThan(1),
          reason: 'Real idle budding must still animate frames.',
        );
        Future<void> expectSettled() async {
          expect(tester.binding.transientCallbackCount, 0);
          expect(tester.binding.hasScheduledFrame, isFalse);
          builds.clear();
          for (var i = 0; i < 60; i++) {
            builds.tick++;
            await tester.pump(_frame);
          }
          expect(builds.frames, isEmpty);
        }

        await expectSettled();

        builds.clear();
        await tester.enterText(find.byKey(_editorKey), 'n');
        await tester.pump();
        await tester.pumpAndSettle(_frame);
        expect(_result('apps', 'notes'), findsOneWidget);
        expect(_result('actions', 'action'), findsOneWidget);
        await expectSettled();

        await tester.tap(_result('apps', 'notes'));
        await tester.pump();
        await tester.pump();
        expect(actions, ['apps/notes']);
        expect(controller.text, isEmpty);

        focus.unfocus();
        await tester.pump();
        await tester.pumpAndSettle(_frame);
        expect(
          tester.getSize(find.byType(DropletSearchBar)).height,
          closeTo(48, .1),
        );
        expect(find.byTooltip('Apps'), findsNothing);
        await expectSettled();
        expect(tester.takeException(), isNull);
      } finally {
        builds.stop();
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
        focus.dispose();
      }
    },
  );
}
