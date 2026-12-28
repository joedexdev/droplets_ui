import 'dart:ui' show PointerDeviceKind;

import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => WidgetsApp(
  color: const Color(0xff224466),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  builder: (context, navigator) => MediaQuery(
    data: const MediaQueryData(disableAnimations: true),
    child: navigator!,
  ),
  home: Center(child: child),
);

void main() {
  testWidgets(
    'builder composes a custom face inside the stable native action target',
    (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      var taps = 0;
      var longPresses = 0;
      final focusChanges = <bool>[];
      final hoverChanges = <bool>[];
      final seenStates = <Set<WidgetState>>[];
      var faceBuilds = 0;

      Widget target({VoidCallback? onPressed, VoidCallback? onLongPress}) =>
          _host(
            DropletActionTarget.builder(
              focusNode: focus,
              onPressed: onPressed,
              onLongPress: onLongPress,
              onFocusChange: focusChanges.add,
              onHover: hoverChanges.add,
              builder: (context, states, child) {
                faceBuilds++;
                seenStates.add(states);
                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: states.contains(WidgetState.pressed)
                        ? const Color(0xffff0000)
                        : const Color(0xff00ff00),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      states.contains(WidgetState.pressed) ? 'pressed' : 'idle',
                      key: const ValueKey('face-state'),
                    ),
                  ),
                );
              },
              child: const Text('Stable child'),
            ),
          );

      await tester.pumpWidget(
        target(onPressed: () => taps++, onLongPress: () => longPresses++),
      );
      expect(find.text('Stable child', skipOffstage: false), findsNothing);
      expect(find.byKey(const ValueKey('face-state')), findsOneWidget);
      expect(seenStates.last.contains(WidgetState.disabled), isFalse);
      expect(seenStates.last, isNot(contains(WidgetState.pressed)));
      // The snapshot handed to the builder is read-only and detached from
      // later controller mutations.
      final initialSnapshot = seenStates.last;
      expect(
        () => initialSnapshot.add(WidgetState.hovered),
        throwsUnsupportedError,
      );

      final targetFinder = find.byType(DropletActionTarget);
      final rect = tester.getRect(targetFinder);
      final buildsBefore = faceBuilds;

      // Pointer press and release update the builder and preserve hit bounds.
      final gesture = await tester.startGesture(rect.center);
      await tester.pump();
      expect(seenStates.last, contains(WidgetState.pressed));
      await gesture.up();
      await tester.pump();
      expect(seenStates.last, isNot(contains(WidgetState.pressed)));
      expect(initialSnapshot, isNot(contains(WidgetState.pressed)));
      expect(taps, 1);
      expect(tester.getRect(targetFinder), rect);

      // Hover keeps the native callbacks and updates hovered state.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(rect.center);
      await tester.pump();
      expect(seenStates.last, contains(WidgetState.hovered));
      expect(hoverChanges, [true]);
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(seenStates.last, isNot(contains(WidgetState.hovered)));
      expect(hoverChanges, [true, false]);

      // Native focus and keyboard activation still work through the builder.
      focus.requestFocus();
      await tester.pumpAndSettle();
      expect(seenStates.last, contains(WidgetState.focused));
      expect(focusChanges, [true]);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(taps, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(taps, 3);

      // Long press activation and pressed state.
      final long = await tester.startGesture(rect.center);
      await tester.pump(const Duration(milliseconds: 600));
      expect(seenStates.last, contains(WidgetState.pressed));
      await long.up();
      await tester.pump();
      expect(seenStates.last, isNot(contains(WidgetState.pressed)));
      expect(longPresses, 1);

      // Static rest frames do not rebuild the face.
      await tester.pumpAndSettle();
      final restingBuilds = faceBuilds;
      await tester.pump(const Duration(milliseconds: 300));
      expect(faceBuilds, restingBuilds);
      expect(restingBuilds, greaterThan(buildsBefore));

      // Disabling clears interaction state and blocks activation.
      await tester.pumpWidget(target());
      expect(seenStates.last, contains(WidgetState.disabled));
      expect(seenStates.last, isNot(contains(WidgetState.focused)));
      expect(seenStates.last, isNot(contains(WidgetState.pressed)));
      await tester.tap(targetFinder);
      await tester.pump();
      expect(taps, 3);
      expect(longPresses, 1);
      expect(tester.takeException(), isNull);

      final semantics = tester.ensureSemantics();
      try {
        final node = tester.getSemantics(
          find.byKey(const ValueKey('face-state')),
        );
        expect(node.getSemanticsData().flagsCollection.isButton, isTrue);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets('builder cancellation clears pressed without activating', (
    tester,
  ) async {
    var taps = 0;
    var longPresses = 0;
    final seen = <Set<WidgetState>>[];
    await tester.pumpWidget(
      _host(
        DropletActionTarget.builder(
          onPressed: () => taps++,
          onLongPress: () => longPresses++,
          builder: (context, states, child) {
            seen.add(states);
            return child!;
          },
          child: const SizedBox(width: 64, height: 48, child: Text('Cancel')),
        ),
      ),
    );
    final target = find.byType(DropletActionTarget);
    final gesture = await tester.startGesture(tester.getCenter(target));
    await tester.pump();
    expect(seen.last, contains(WidgetState.pressed));
    await gesture.moveBy(const Offset(200, 0));
    await tester.pump();
    await gesture.cancel();
    await tester.pump();
    expect(seen.last, isNot(contains(WidgetState.pressed)));
    expect(taps, 0);
    expect(longPresses, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('builder states clear stale selection from a previous value', (
    tester,
  ) async {
    final sets = <Set<WidgetState>>[];
    Widget target({bool? selected, WidgetStatesController? controller}) =>
        _host(
          DropletActionTarget.builder(
            onPressed: () {},
            selected: selected,
            statesController: controller,
            builder: (context, states, child) {
              sets.add(states);
              return child!;
            },
            child: const Text('Target'),
          ),
        );

    await tester.pumpWidget(target(selected: true));
    expect(sets.last, contains(WidgetState.selected));
    await tester.pumpWidget(target(selected: false));
    expect(sets.last, isNot(contains(WidgetState.selected)));
    await tester.pumpWidget(target(selected: true));
    expect(sets.last, contains(WidgetState.selected));
    // Becomes uncontrolled: the selection this widget pushed is removed.
    await tester.pumpWidget(target());
    expect(sets.last, isNot(contains(WidgetState.selected)));

    // An externally owned controller also loses the widget's stale selected
    // state, but a selection the widget never controlled is preserved.
    final states = WidgetStatesController();
    addTearDown(states.dispose);
    await tester.pumpWidget(target(selected: true, controller: states));
    expect(states.value, contains(WidgetState.selected));
    await tester.pumpWidget(target(controller: states));
    expect(states.value, isNot(contains(WidgetState.selected)));
    expect(sets.last, isNot(contains(WidgetState.selected)));
    states.update(WidgetState.selected, true);
    await tester.pumpWidget(target(controller: states));
    expect(states.value, contains(WidgetState.selected));
    expect(sets.last, contains(WidgetState.selected));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'replacing the controller does not clear the new controller selection',
    (tester) async {
      final replacement = WidgetStatesController();
      addTearDown(replacement.dispose);
      replacement.update(WidgetState.selected, true);
      Widget target({WidgetStatesController? controller}) => _host(
        DropletActionTarget.builder(
          onPressed: () {},
          selected: true,
          statesController: controller,
          builder: (context, states, child) => child!,
          child: const Text('Target'),
        ),
      );

      await tester.pumpWidget(target());
      // selected is still true here; then drop the controlled selection while
      // switching to a caller-owned controller that already has its own value.
      Widget uncontrolled({required WidgetStatesController controller}) =>
          _host(
            DropletActionTarget.builder(
              onPressed: () {},
              statesController: controller,
              builder: (context, states, child) => child!,
              child: const Text('Target'),
            ),
          );
      await tester.pumpWidget(uncontrolled(controller: replacement));
      expect(replacement.value, contains(WidgetState.selected));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('builder replacement and plain constructor remain compatible', (
    tester,
  ) async {
    var mode = 0;
    Widget target({required int face}) => _host(
      face == 0
          ? DropletActionTarget(onPressed: () {}, child: const Text('Built-in'))
          : DropletActionTarget.builder(
              onPressed: () {},
              builder: (context, states, child) => Text('Builder $mode'),
              child: const Text('Unused'),
            ),
    );

    await tester.pumpWidget(target(face: 0));
    expect(find.text('Built-in'), findsOneWidget);
    expect(find.byType(DropletActionTarget), findsOneWidget);
    await tester.pumpWidget(target(face: 1));
    expect(find.text('Builder 0'), findsOneWidget);
    mode = 1;
    await tester.pumpWidget(target(face: 1));
    expect(find.text('Builder 1'), findsOneWidget);
    expect(find.text('Unused', skipOffstage: false), findsNothing);
  });
}
