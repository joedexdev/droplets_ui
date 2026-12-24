import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_auto_merge.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'responsive Flex slots preserve native layout and input without a source',
    (tester) async {
      final focus = FocusNode();
      var creates = 0;
      var adds = 0;
      Widget tree(double width, FlexFit fit) => MaterialApp(
        theme: ThemeData(visualDensity: VisualDensity.standard),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: LiquidGroup.merge(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 4,
                  children: [
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 48,
                        child: LiquidButton(
                          glassId: 'create',
                          focusNode: focus,
                          shadows: false,
                          onPressed: () => creates++,
                          child: const Text('Create'),
                        ),
                      ),
                    ),
                    Flexible(
                      fit: fit,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: LiquidIconButton(
                          glassId: 'add',
                          shadows: false,
                          semanticLabel: 'Add',
                          onPressed: () => adds++,
                          icon: const Icon(Icons.add),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      try {
        await tester.pumpWidget(tree(244, FlexFit.tight));
        final left = find.byType(LiquidActionTarget).first;
        final right = find.byType(LiquidActionTarget).last;
        final nativeLeft = tester.element(left);
        final nativeRight = tester.element(right);
        expect(
          tester
              .widget<LiquidAutoMergeHost>(find.byType(LiquidAutoMergeHost))
              .owners
              .length,
          2,
        );
        expect(tester.getSize(left), const Size(160, 48));
        expect(tester.getSize(right), const Size(80, 48));
        await tester.pumpWidget(tree(304, FlexFit.loose));
        expect(tester.getSize(left), const Size(200, 48));
        expect(tester.getSize(right), const Size(48, 48));
        expect(tester.element(left), same(nativeLeft));
        expect(tester.element(right), same(nativeRight));
        final a = tester.getRect(left);
        final b = tester.getRect(right);
        expect(b.left - a.right, 4);
        final paint = tester.renderObject<LiquidAutoMergeRenderBox>(
          find.byType(LiquidAutoMergeHost),
        );
        expect(paint.lastDrawGeometry, isNull);
        expect(paint.lastSuppressedMembers, 0);
        await tester.tapAt(Offset((a.right + b.left) / 2, a.center.dy));
        expect([creates, adds], [0, 0]);
        await tester.tap(right);
        expect(adds, 1);
        focus.requestFocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(creates, 1);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
      }
    },
  );
}
