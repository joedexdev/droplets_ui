import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_button_shadow.dart';
import 'package:droplets_ui/src/controls/droplet_checkbox_cap.dart';
import 'package:droplets_ui/src/controls/droplet_reference_track.dart';
import 'package:material_ui/material_ui.dart';

enum _Policy { normal, disableAnimations, accessibleNavigation, themeNone }

Widget _host(Widget child, _Policy policy) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: policy == _Policy.disableAnimations,
            accessibleNavigation: policy == _Policy.accessibleNavigation,
          ),
          child: DropletTheme(
            data: DropletThemeData(
              motion: policy == _Policy.themeNone
                  ? DropletMotion.none
                  : DropletMotion.elastic,
            ),
            child: child,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('lens foreground rebuilds only on travel phase changes', (
    tester,
  ) async {
    final phases = <bool>[];
    final child = Builder(
      builder: (context) {
        phases.add(DropletAnimatedLens.isTravelingOf(context));
        return const SizedBox(width: 240, height: 48);
      },
    );
    Widget lens(double x, {_Policy policy = _Policy.normal}) => _host(
      DropletAnimatedLens<dynamic>(
        target: Rect.fromLTWH(x, 4, 90, 40),
        child: child,
      ),
      policy,
    );
    await tester.pumpWidget(lens(0));
    await tester.pumpAndSettle();
    expect(phases, [false]);
    await tester.pumpWidget(lens(125));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(phases.last, isTrue);
    await tester.pumpAndSettle();
    expect(phases, [false, true, false]);
    await tester.pumpWidget(lens(0));
    await tester.pump();
    expect(phases.last, isTrue);
    await tester.pumpWidget(lens(0, policy: _Policy.disableAnimations));
    await tester.pumpAndSettle();
    expect(phases.last, isFalse);
  });

  for (final policy in _Policy.values.where((p) => p != _Policy.normal)) {
    testWidgets('group reveal snaps without layout re-entry under $policy', (
      tester,
    ) async {
      final focus = FocusNode();
      final nextFocus = FocusNode();
      addTearDown(focus.dispose);
      addTearDown(nextFocus.dispose);
      final calls = <String>[];
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _host(
            DropletButtonGroup(
              children: [
                DropletButtonGroupItem(
                  focusNode: focus,
                  reveal: 'Archive',
                  onPressed: () => calls.add('archive'),
                  child: const Icon(Icons.archive),
                ),
                DropletButtonGroupItem(
                  focusNode: nextFocus,
                  reveal: 'Report',
                  onPressed: () => calls.add('report'),
                  child: const Icon(Icons.flag),
                ),
              ],
            ),
            policy,
          ),
        );
        await tester.pumpAndSettle();
        final buttons = find.byType(DropletActionTarget);
        expect(find.bySemanticsLabel('Archive'), findsOneWidget);
        expect(find.bySemanticsLabel('Report'), findsOneWidget);
        final rest = tester.getSize(buttons.first).width;
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(buttons.first));
        await tester.pump();
        expect(find.text('Archive'), findsOneWidget);
        expect(tester.getSize(buttons.first).width, greaterThan(rest));
        expect(tester.takeException(), isNull);
        await tester.tap(buttons.first, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(calls, ['archive']);
        expect(focus.hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(nextFocus.hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(calls, ['archive', 'report']);
        expect(find.text('Report'), findsOneWidget);
        await mouse.removePointer();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('controlled values snap when $policy interrupts travel', (
      tester,
    ) async {
      final toggles = <bool>[];
      final values = <double>[];
      final checks = <bool?>[];
      Widget controls(bool value, _Policy mode) => _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropletSwitch(value: value, onChanged: toggles.add),
            SizedBox(
              width: 240,
              child: DropletSlider(
                value: value ? .8 : .2,
                onChanged: values.add,
              ),
            ),
            DropletCheckbox(
              value: value,
              tristate: true,
              onChanged: checks.add,
            ),
          ],
        ),
        mode,
      );
      ReferenceControlGlass track(Type owner) =>
          tester.widget<ReferenceControlGlass>(
            find.descendant(
              of: find.byType(owner),
              matching: find.byType(ReferenceControlGlass),
            ),
          );
      ReferenceCheckboxCap cap() => tester.widget<ReferenceCheckboxCap>(
        find.byType(ReferenceCheckboxCap),
      );

      await tester.pumpWidget(controls(false, _Policy.normal));
      await tester.pumpAndSettle();
      await tester.pumpWidget(controls(true, _Policy.normal));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(track(DropletSwitch).track.progress, inExclusiveRange(0, 1));
      expect(track(DropletSlider).track.progress, inExclusiveRange(.2, .8));
      expect(cap().frame.fill, inExclusiveRange(0, 1));

      await tester.pumpWidget(controls(true, policy));
      expect(track(DropletSwitch).track.progress, 1);
      expect(track(DropletSlider).track.progress, .8);
      expect(cap().frame.fill, 1);
      expect(track(DropletSwitch).press, 0);
      expect(track(DropletSlider).press, 0);
      expect(cap().press, 0);

      // The controlled state still belongs to the parent.
      await tester.tap(find.byType(DropletSwitch));
      await tester.tap(find.byType(DropletCheckbox));
      await tester.tapAt(
        tester.getRect(find.byType(DropletSlider)).centerLeft +
            const Offset(30, 0),
      );
      await tester.pumpAndSettle();
      expect(toggles, [false]);
      expect(checks, [null]);
      expect(values, isNotEmpty);
      expect(track(DropletSwitch).track.progress, 1);
      expect(track(DropletSlider).track.progress, .8);
      expect(cap().frame.fill, 1);

      await tester.pumpWidget(controls(false, policy));
      expect(track(DropletSwitch).track.progress, 0);
      expect(track(DropletSlider).track.progress, .2);
      expect(cap().frame.fill, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('lens cancels its active ticker under $policy', (tester) async {
      const first = Rect.fromLTWH(10, 20, 48, 40);
      const second = Rect.fromLTWH(140, 20, 70, 40);
      Widget lens(Rect target, _Policy mode) => _host(
        DropletAnimatedLens<dynamic>(
          target: target,
          material: const DropletMaterial.solid(Colors.blueGrey),
          child: const SizedBox(width: 240, height: 100),
        ),
        mode,
      );
      Rect rect() => tester
          .getRect(find.byType(DropletSurface))
          .shift(-tester.getTopLeft(find.byType(DropletAnimatedLens)));
      await tester.pumpWidget(lens(first, _Policy.normal));
      await tester.pumpAndSettle();
      await tester.pumpWidget(lens(second, _Policy.normal));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        rect().center.dx,
        inExclusiveRange(first.center.dx, second.center.dx),
      );
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(lens(second, policy));
      expect(rect(), second);
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pump(const Duration(milliseconds: 80));
      expect(rect(), second);
      // A later normal retarget can start a fresh spring from the snap.
      await tester.pumpWidget(lens(first, _Policy.normal));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        rect().center.dx,
        inExclusiveRange(first.center.dx, second.center.dx),
      );
      await tester.pumpAndSettle();
      expect(rect(), first);
    });

    testWidgets('button resets held optical motion under $policy', (
      tester,
    ) async {
      var presses = 0;
      Widget button(_Policy mode) => _host(
        DropletButton(
          onPressed: () => presses++,
          material: const DropletMaterial.solid(Colors.blueGrey),
          child: const Text('Activate'),
        ),
        mode,
      );
      DropletButtonShadow shadow() =>
          tester.widget<DropletButtonShadow>(find.byType(DropletButtonShadow));
      await tester.pumpWidget(button(_Policy.normal));
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(DropletActionTarget)),
      );
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 80));
      expect(shadow().press, greaterThan(0));
      expect(shadow().bodySize.height, greaterThan(shadow().restSize.height));
      await tester.pumpWidget(button(policy));
      expect(shadow().press, 0);
      expect(shadow().bodySize, shadow().restSize);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(presses, 1);
      await tester.tap(find.byType(DropletActionTarget));
      await tester.pumpAndSettle();
      expect(presses, 2);
      expect(shadow().bodySize, shadow().restSize);
      expect(tester.takeException(), isNull);
    });

    testWidgets('popup route defaults to no animation under $policy', (
      tester,
    ) async {
      final selections = <int>[];
      Widget popup({AnimationStyle? style}) => _host(
        DropletPopupMenuButton<int>(
          popUpAnimationStyle: style,
          onSelected: selections.add,
          itemBuilder: (context) => const [
            DropletPopupMenuItem(value: 7, child: Text('Choose')),
          ],
          child: const Text('Open'),
        ),
        policy,
      );
      await tester.pumpWidget(popup());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final route = ModalRoute.of(tester.element(find.text('Choose')))!;
      expect(route.transitionDuration, Duration.zero);
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      expect(selections, [7]);
      const explicit = AnimationStyle(duration: Duration(milliseconds: 200));
      await tester.pumpWidget(popup(style: explicit));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        ModalRoute.of(tester.element(find.text('Choose')))!.transitionDuration,
        explicit.duration,
      );
    });
  }
}
