import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_tabs_optical_lens.dart';

Widget _host(Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(devicePixelRatio: 1),
    child: Center(child: child),
  ),
);

Future<Map<String, int>> _countRebuilds(Future<void> Function() action) async {
  final counts = <String, int>{};
  final previous = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, _) {
    final name = element.widget.runtimeType.toString();
    counts[name] = (counts[name] ?? 0) + 1;
  };
  try {
    await action();
  } finally {
    debugOnRebuildDirtyWidget = previous;
  }
  return counts;
}

void main() {
  testWidgets('resting disabled buttons ignore callback-only rebuilds', (
    tester,
  ) async {
    Widget button({DropletMotion? motion}) => _host(
      DropletButton(
        key: const ValueKey('disabled-button'),
        onPressed: null,
        motion: motion,
        child: const Text('Disabled'),
      ),
    );

    for (final motion in [DropletMotion.elastic, DropletMotion.none]) {
      await tester.pumpWidget(button(motion: motion));
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(button(motion: motion));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });

  testWidgets(
    'selection-only button state updates do not start spring tickers',
    (tester) async {
      final states = WidgetStatesController();
      addTearDown(states.dispose);
      await tester.pumpWidget(
        _host(
          DropletButton(
            onPressed: () {},
            statesController: states,
            child: const Text('Action'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      states.update(WidgetState.selected, true);
      // Static state needs one frame to update style. A running spring
      // would schedule another frame after this one.
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sliding segmented drag preview skips rebuilding option subtrees',
    (tester) async {
      final calls = <int?>[];
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: DropletSlidingSegmentedControl<int>(
              children: const {
                0: Text('One'),
                1: Text('Two'),
                2: Text('Three'),
              },
              groupValue: 0,
              onValueChanged: calls.add,
              material: const DropletMaterial.solid(Color(0xFFFFFFFF)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('One')),
      );
      await tester.pump();
      final counts = await _countRebuilds(() async {
        await gesture.moveBy(const Offset(96, 0));
        await tester.pump();
      });
      expect(counts['_Segment<int>'] ?? 0, 0);
      expect(counts['RawRadio<int>'] ?? 0, 0);
      expect(counts['Container'] ?? 0, 0);
      expect(counts['DefaultTextStyle'] ?? 0, 0);
      expect(counts['IconTheme'] ?? 0, 0);
      expect(counts['DropletSlidingSegmentedControl<int>'] ?? 0, 1);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(calls, [1]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('resting slide-to-confirm ignores callback-only rebuilds', (
    tester,
  ) async {
    Widget control() => _host(
      SizedBox(
        width: 300,
        child: DropletSlideToConfirm(
          key: const ValueKey('slide'),
          onConfirm: () async {},
          hint: false,
          shimmer: false,
          child: const Text('Slide'),
        ),
      ),
    );
    await tester.pumpWidget(control());
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(control());
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tabs lens ignores unrelated inherited dependency rebuilds', (
    tester,
  ) async {
    Widget host(DropletQuality quality, double dpr) => _host(
      DropletTheme(
        data: DropletThemeData(quality: quality),
        child: MediaQuery(
          data: MediaQueryData(devicePixelRatio: dpr),
          child: const SizedBox(
            width: 300,
            height: 48,
            child: DropletTabsOpticalLens(
              target: Rect.fromLTWH(0, 0, 100, 48),
              selectedTarget: Rect.fromLTWH(0, 0, 100, 48),
              trackColor: Color(0xffaaaaaa),
              surfaceColor: Color(0xff555555),
              restingColor: Color(0xffeeeeee),
              child: Text('One'),
            ),
          ),
        ),
      ),
    );
    int revision() =>
        tester
                .state(find.byType(DropletTabsOpticalLens))
                .toDiagnosticsNode()
                .getProperties()
                .singleWhere((property) => property.name == 'captureRevision')
                .value!
            as int;
    await tester.pumpWidget(host(.high, 1));
    final initial = revision();
    // Quality changes the optical sampling policy, leaving the source alone.
    await tester.pumpWidget(host(.balanced, 1));
    expect(revision(), initial);
    await tester.pumpWidget(host(.balanced, 2));
    expect(revision(), greaterThan(initial));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('group press animation keeps foreground and observer stable', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(
        DropletButtonGroup(
          children: [
            DropletButtonGroupItem(
              onPressed: () => calls++,
              child: const SizedBox(width: 80, height: 48, child: Text('One')),
            ),
            DropletButtonGroupItem(
              onPressed: () => calls++,
              child: const SizedBox(width: 80, height: 48, child: Text('Two')),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('One')),
    );
    await tester.pump();
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    final counts = await _countRebuilds(() async {
      await tester.pump(const Duration(milliseconds: 32));
    });
    expect(counts['DropletButtonGroupBody'] ?? 0, 0);
    expect(counts['KeyedSubtree'] ?? 0, 0);
    expect(counts['DropletSurface'] ?? 0, 1);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });
}
