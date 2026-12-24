import 'package:liquidglass_ui/src/controls/liquid_action_target.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:liquidglass_ui/src/controls/liquid_button.dart';
import 'package:liquidglass_ui/src/controls/liquid_switch.dart';
import 'package:liquidglass_ui/src/foundation/liquid_material.dart';
import 'package:liquidglass_ui/src/foundation/liquid_surface.dart';
import 'package:liquidglass_ui/src/physics/liquid_motion.dart';
import 'package:liquidglass_ui/src/theme/liquid_theme.dart';

Widget host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: Directionality(textDirection: direction, child: child),
        ),
      ),
    );

void main() {
  testWidgets('button uses native action, disabled state and keyboard', (
    tester,
  ) async {
    var taps = 0;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      host(
        LiquidButton(
          onPressed: () => taps++,
          focusNode: focus,
          motion: .none,
          child: const Text('Save'),
        ),
      ),
    );
    await tester.tap(find.text('Save'));
    expect(taps, 1);
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(taps, 2);
    await tester.pumpWidget(
      host(const LiquidButton(onPressed: null, child: Text('Save'))),
    );
    await tester.tap(find.text('Save'));
    expect(taps, 2);
  });

  testWidgets('button does not alter hit bounds on press', (tester) async {
    await tester.pumpWidget(
      host(LiquidButton(onPressed: () {}, child: const Text('Hold'))),
    );
    final target = find.byType(LiquidActionTarget);
    final before = tester.getRect(target);
    final gesture = await tester.startGesture(before.center);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getRect(target), before);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(tester.getRect(target), before);
  });

  testWidgets('pull holds the flash at its origin and sleeps until release', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(LiquidButton(onPressed: () {}, child: const Text('Hold and drag'))),
    );
    final target = tester.getRect(find.byType(LiquidActionTarget));
    const offset = Offset(6, 0);
    final gesture = await tester.startGesture(target.center + offset);
    await gesture.moveBy(const Offset(-200, 0));
    await tester.pumpAndSettle();
    LiquidLightSpot glow() => tester
        .widget<LiquidSurface>(find.byType(LiquidSurface))
        .material!
        .optics
        .pressLight!
        .glow;
    expect(glow().center, offset);
    expect(glow().amount, closeTo(3.55, .001));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(glow().amount, 0);
    expect(tester.getRect(find.byType(LiquidActionTarget)), target);
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'held glass follows moving layout with a stationary pointer: $brightness',
      (tester) async {
        late StateSetter change;
        var shift = Offset.zero;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: Center(
                child: StatefulBuilder(
                  builder: (context, setState) {
                    change = setState;
                    return Transform.translate(
                      offset: shift,
                      child: LiquidIconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.add),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
        final target = find.byType(LiquidActionTarget);
        final initial = tester.getRect(target);
        final gesture = await tester.startGesture(initial.center);
        await tester.pumpAndSettle();
        expect(tester.binding.hasScheduledFrame, isFalse);
        change(() => shift = const Offset(80, 0));
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pumpAndSettle();
        final hit = tester.getRect(target);
        final glass = tester.getRect(find.byType(LiquidSurface));
        expect(hit.center.dx, initial.center.dx + 80);
        expect(glass.center.dx, lessThan(hit.center.dx - 3));
        expect(tester.binding.hasScheduledFrame, isFalse);
        await gesture.cancel();
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byType(LiquidSurface)).center.dx,
          closeTo(hit.center.dx, .01),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('switch is controlled, keyboard accessible and disabled', (
    tester,
  ) async {
    final calls = <bool>[];
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        host(
          LiquidSwitch(
            value: false,
            onChanged: calls.add,
            focusNode: focus,
            semanticLabel: 'Notifications',
            motion: .none,
          ),
        ),
      );
      final target = find.byType(LiquidSwitch);
      await tester.tap(target);
      await tester.tap(target);
      expect(calls, [true, true]); // Parent refused the change; still false.
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(calls, [true, true, true]);
      expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
      await tester.pumpWidget(
        host(
          const LiquidSwitch(
            value: true,
            onChanged: null,
            semanticLabel: 'Notifications',
          ),
        ),
      );
      await tester.tap(target);
      expect(calls.length, 3);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('RTL drag commits a logical on value', (tester) async {
    final calls = <bool>[];
    await tester.pumpWidget(
      host(
        LiquidSwitch(value: false, onChanged: calls.add, motion: .none),
        direction: TextDirection.rtl,
      ),
    );
    await tester.drag(find.byType(LiquidSwitch), const Offset(-50, 0));
    await tester.pumpAndSettle();
    expect(calls, [true]);
  });

  testWidgets('theme nearest scope, overlay capture and value equality', (
    tester,
  ) async {
    final outer = const LiquidThemeData(material: LiquidMaterial.frosted);
    final inner = outer.copyWith(motion: LiquidMotion.none);
    expect(inner, outer.copyWith(motion: .none));
    expect(inner.hashCode, outer.copyWith(motion: .none).hashCode);
    LiquidThemeData? captured;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => LiquidTheme(data: outer, child: child!),
        home: LiquidTheme(
          data: inner,
          child: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (context) {
                        captured = LiquidTheme.of(context);
                        return const AlertDialog(content: Text('Dialog'));
                      },
                    );
                  },
                  child: const Text('Open'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(captured, inner);
  });
}
