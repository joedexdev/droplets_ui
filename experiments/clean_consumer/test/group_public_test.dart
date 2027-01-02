import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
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
      DropletGroup(
        child: expanded
            ? DropletSearchBar(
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
            : DropletIconButton(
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
      expect(find.byType(DropletSurface), findsOneWidget);
      expect(
        tester
            .widget<DropletIconButton>(find.byType(DropletIconButton))
            .glassId,
        'search',
      );
      await tester.tap(find.byType(DropletActionTarget));
      expect(expansions, 1);
      await tester.pumpWidget(tree(true));
      expect(find.byType(DropletActionTarget), findsNothing);
      expect(find.byType(DropletSurface), findsOneWidget);
      final search = find.byType(DropletSearchBar);
      expect(tester.getSize(search), const Size(180, 56));
      expect(
        tester.widget<DropletSearchBar>(find.byType(DropletSearchBar)).glassId,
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
      expect(find.byType(DropletSearchBar), findsNothing);
      expect(find.byType(DropletSurface), findsOneWidget);
      expect(controller.text, 'Dahab');
      await tester.tap(find.byType(DropletActionTarget));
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
          DropletGroup.merge(
            cohesion: 18,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                SizedBox(
                  width: 120,
                  height: 48,
                  child: DropletButton(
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
                  child: DropletIconButton(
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
      final top = find.byType(DropletActionTarget).first;
      final bottom = find.byType(DropletActionTarget).last;
      final upper = tester.getRect(top);
      final lower = tester.getRect(bottom);
      expect(upper.size, const Size(120, 48));
      expect(lower.size, const Size(48, 48));
      expect(upper.center.dx, lower.center.dx);
      expect(lower.top - upper.bottom, 4);
      expect(find.byType(DropletSurface), findsNWidgets(2));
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
