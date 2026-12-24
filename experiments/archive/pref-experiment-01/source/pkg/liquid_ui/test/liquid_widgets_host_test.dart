import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_ui/liquid_ui.dart';

void main() {
  testWidgets(
    'checkbox uses a widgets-only host with one semantic tap target',
    (tester) async {
      final focus = FocusNode();
      final calls = <bool?>[];
      final semantics = tester.ensureSemantics();
      Widget host(bool? value, bool enabled) => WidgetsApp(
        color: const Color(0xffffffff),
        builder: (context, child) => Center(
          child: LiquidCheckbox(
            value: value,
            tristate: true,
            motion: LiquidMotion.none,
            onChanged: enabled ? calls.add : null,
            focusNode: focus,
            semanticLabel: 'Select all',
          ),
        ),
      );
      try {
        await tester.pumpWidget(host(null, true));
        await tester.pumpAndSettle();
        final target = find.bySemanticsLabel('Select all');
        expect(target, findsOneWidget);
        final node = tester.getSemantics(target);
        expect(
          node.getSemanticsData().hasAction(ui.SemanticsAction.tap),
          isTrue,
        );
        expect(
          tester.getSize(find.byType(LiquidCheckbox)),
          const Size.square(48),
        );
        // Near-edge hit proves the full padded native gesture target is active.
        await tester.tapAt(
          tester.getTopLeft(find.byType(LiquidCheckbox)) + const Offset(2, 2),
        );
        expect(calls, [false]);
        node.owner!.performAction(node.id, ui.SemanticsAction.tap);
        await tester.pump();
        expect(calls, [false, false]);
        focus.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        expect(calls, [false, false, false]);
        await tester.pumpWidget(host(true, true));
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        expect(calls.last, isNull);
        await tester.pumpWidget(host(true, false));
        await tester.pump();
        expect(
          tester
              .getSemantics(target)
              .getSemanticsData()
              .hasAction(ui.SemanticsAction.tap),
          isFalse,
        );
        expect(tester.binding.transientCallbackCount, 0);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
        focus.dispose();
      }
    },
  );

  testWidgets('passive surfaces and switch work in a widgets-only host', (
    tester,
  ) async {
    final focus = FocusNode();
    final changes = <bool>[];
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: FocusScope(
              child: LiquidTheme(
                data: const LiquidThemeData(),
                child: Center(
                  child: LiquidCard(
                    shadows: false,
                    material: const LiquidMaterial.solid(Color(0xffffffff)),
                    child: LiquidSurface(
                      material: const LiquidMaterial.solid(Color(0xff112233)),
                      child: LiquidSwitch(
                        value: false,
                        onChanged: changes.add,
                        focusNode: focus,
                        semanticLabel: 'Notifications',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(LiquidSwitch));
      await tester.pump();
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(changes, [true, true]);
      expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(tester.binding.transientCallbackCount, 0);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
      focus.dispose();
    }
  });
}
