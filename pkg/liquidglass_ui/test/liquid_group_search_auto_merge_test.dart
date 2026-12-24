import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_auto_merge.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'mixed group fallback keeps native editor and button independent',
    (tester) async {
      final searchFocus = FocusNode();
      final buttonFocus = FocusNode();
      final editor = TextEditingController();
      var calls = 0;
      final changes = <String>[];
      Widget tree({bool shadows = false}) => MaterialApp(
        theme: ThemeData(visualDensity: VisualDensity.standard),
        home: Scaffold(
          body: Center(
            child: LiquidGroup.merge(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  LiquidSearchBar(
                    glassId: 'search',
                    focusNode: searchFocus,
                    controller: editor,
                    constraints: const BoxConstraints.tightFor(
                      width: 180,
                      height: 56,
                    ),
                    hintText: 'Find item',
                    onChanged: changes.add,
                  ),
                  SizedBox(
                    width: 80,
                    height: 56,
                    child: LiquidButton(
                      glassId: 'go',
                      shadows: shadows,
                      focusNode: buttonFocus,
                      onPressed: () => calls++,
                      child: const Text('Go'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      try {
        await tester.pumpWidget(tree());
        final search = find.byType(LiquidSearchBar);
        final button = find.byType(LiquidActionTarget);
        final nativeSearch = tester.state(find.byType(EditableText));
        final nativeButton = tester.element(button);
        final paint = tester.renderObject<LiquidAutoMergeRenderBox>(
          find.byType(LiquidAutoMergeHost),
        );
        final a = tester.getRect(search);
        final b = tester.getRect(button);
        expect(a.size, const Size(180, 56));
        expect(b.size, const Size(80, 56));
        expect(b.left - a.right, 4);
        expect(paint.lastDrawGeometry, isNull);
        expect(paint.lastSuppressedMembers, 0);
        await tester.tapAt(Offset((a.right + b.left) / 2, a.center.dy));
        expect(calls, 0);
        expect(searchFocus.hasFocus, isFalse);
        await tester.enterText(find.byType(EditableText), 'native query');
        expect(editor.text, 'native query');
        expect(changes, ['native query']);
        expect(searchFocus.hasFocus, isTrue);
        // Ineligibility must not replace the existing native editor subtree.
        await tester.pumpWidget(tree(shadows: true));
        expect(tester.state(find.byType(EditableText)), same(nativeSearch));
        expect(tester.element(button), same(nativeButton));
        expect(searchFocus.hasFocus, isTrue);
        expect(editor.text, 'native query');
        buttonFocus.requestFocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(calls, 1);
        expect(paint.lastSuppressedMembers, 0);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        editor.dispose();
        searchFocus.dispose();
        buttonFocus.dispose();
      }
    },
  );
}
