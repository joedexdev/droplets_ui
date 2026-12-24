import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_auto_merge.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'vertical group without scene preserves independent native input',
    (tester) async {
      final focus = FocusNode();
      final semantics = tester.ensureSemantics();
      var creates = 0;
      var adds = 0;
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(visualDensity: VisualDensity.standard),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(highContrast: true),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: LiquidGroup.merge(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      SizedBox(
                        width: 120,
                        height: 48,
                        child: LiquidButton(
                          shadows: false,
                          focusNode: focus,
                          onPressed: () => creates++,
                          child: const Text('Create'),
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: LiquidIconButton(
                          shadows: false,
                          semanticLabel: 'Add',
                          onPressed: () => adds++,
                          icon: const Icon(Icons.add),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        final paint = tester.renderObject<LiquidAutoMergeRenderBox>(
          find.byType(LiquidAutoMergeHost),
        );
        final top = find.byType(LiquidActionTarget).first;
        final bottom = find.byType(LiquidActionTarget).last;
        final a = tester.getRect(top);
        final b = tester.getRect(bottom);
        expect(a.size, const Size(120, 48));
        expect(b.size, const Size(48, 48));
        expect(b.top - a.bottom, 4);
        expect(paint.lastDrawGeometry, isNull);
        expect(paint.lastSuppressedMembers, 0);
        expect(find.byType(LiquidSurface), findsNWidgets(2));
        expect(find.bySemanticsLabel('Create'), findsOneWidget);
        expect(find.bySemanticsLabel('Add'), findsOneWidget);
        await tester.tapAt(Offset(a.center.dx, (a.bottom + b.top) / 2));
        expect([creates, adds], [0, 0]);
        await tester.tap(top);
        await tester.tap(bottom);
        expect([creates, adds], [1, 1]);
        focus.requestFocus();
        await tester.pumpAndSettle();
        expect(focus.hasFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect([creates, adds], [2, 1]);
        expect(paint.lastDrawGeometry, isNull);
        expect(paint.lastSuppressedMembers, 0);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
        focus.dispose();
      }
    },
  );
}
