import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child) => MaterialApp(
  theme: ThemeData(visualDensity: VisualDensity.standard),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(highContrast: true),
    child: child!,
  ),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('ordinary scoped glassId preserves caller-owned native input', (
    tester,
  ) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    var expansions = 0;
    final submitted = <String>[];

    Widget tree(bool expanded) => _host(
      LiquidGroup(
        child: expanded
            ? LiquidSearchBar(
                glassId: 'search',
                controller: controller,
                focusNode: focus,
                hintText: 'Find a place',
                textInputAction: TextInputAction.done,
                constraints: const BoxConstraints.tightFor(
                  width: 180,
                  height: 56,
                ),
                onSubmitted: submitted.add,
              )
            : LiquidIconButton(
                glassId: 'search',
                shadows: false,
                semanticLabel: 'Expand search',
                onPressed: () => expansions++,
                icon: const Icon(Icons.search),
              ),
      ),
    );

    try {
      await tester.pumpWidget(tree(false));
      expect(find.byType(LiquidSurface), findsOneWidget);
      expect(
        tester.widget<LiquidIconButton>(find.byType(LiquidIconButton)).glassId,
        'search',
      );
      await tester.tap(find.byType(LiquidActionTarget));
      expect(expansions, 1);
      await tester.pumpWidget(tree(true));
      expect(find.byType(LiquidActionTarget), findsNothing);
      expect(find.byType(LiquidSurface), findsOneWidget);
      final search = find.byType(LiquidSearchBar);
      expect(tester.getSize(search), const Size(180, 56));
      expect(
        tester.widget<LiquidSearchBar>(find.byType(LiquidSearchBar)).glassId,
        'search',
      );
      final native = tester.state(find.byType(EditableText));
      await tester.tap(search);
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      await tester.enterText(find.byType(EditableText), 'Dahab');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(controller.text, 'Dahab');
      expect(submitted, ['Dahab']);
      expect(tester.state(find.byType(EditableText)), same(native));
      await tester.pumpWidget(tree(false));
      expect(find.byType(LiquidSearchBar), findsNothing);
      expect(find.byType(LiquidSurface), findsOneWidget);
      expect(controller.text, 'Dahab');
      await tester.tap(find.byType(LiquidActionTarget));
      expect(expansions, 2);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      focus.dispose();
    }
  });

  testWidgets('shadow-free vertical ordinary group keeps independent actions', (
    tester,
  ) async {
    final focus = FocusNode();
    final semantics = tester.ensureSemantics();
    var creates = 0;
    var adds = 0;

    try {
      await tester.pumpWidget(
        _host(
          LiquidGroup.merge(
            cohesion: 18,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                SizedBox(
                  width: 120,
                  height: 48,
                  child: LiquidButton(
                    glassId: 'create',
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
                    glassId: 'add',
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
      );
      final top = find.byType(LiquidActionTarget).first;
      final bottom = find.byType(LiquidActionTarget).last;
      final upper = tester.getRect(top);
      final lower = tester.getRect(bottom);
      expect(upper.size, const Size(120, 48));
      expect(lower.size, const Size(48, 48));
      expect(upper.center.dx, lower.center.dx);
      expect(lower.top - upper.bottom, 4);
      expect(find.byType(LiquidSurface), findsNWidgets(2));
      expect(find.bySemanticsLabel('Create'), findsOneWidget);
      expect(find.bySemanticsLabel('Add'), findsOneWidget);
      await tester.tapAt(
        Offset(upper.center.dx, (upper.bottom + lower.top) / 2),
      );
      expect([creates, adds], [0, 0]);
      await tester.tap(top);
      await tester.pumpAndSettle();
      await tester.tap(bottom);
      await tester.pumpAndSettle();
      expect([creates, adds], [1, 1]);
      focus.requestFocus();
      await tester.pumpAndSettle();
      expect(focus.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect([creates, adds], [2, 1]);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
      focus.dispose();
    }
  });
}
