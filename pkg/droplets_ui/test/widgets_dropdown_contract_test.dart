import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

Widget _host(Widget child) => WidgetsApp(
  color: const Color(0xff181818),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: Center(child: child),
);

void main() {
  testWidgets(
    'select-only: skip disabled when using keyboard and retain typed selection on reopen',
    (tester) async {
      final focus = FocusNode();
      final text = TextEditingController();
      final menu = MenuController();
      final calls = <String?>[];
      try {
        await tester.pumpWidget(
          _host(
            DropletDropdownMenu<String>(
              selectOnly: true,
              focusNode: focus,
              controller: text,
              menuController: menu,
              initialSelection: 'one',
              onSelected: calls.add,
              dropdownMenuEntries: const [
                DropletDropdownMenuEntry(value: 'one', label: 'One'),
                DropletDropdownMenuEntry(
                  value: 'two',
                  label: 'Two',
                  enabled: false,
                ),
                DropletDropdownMenuEntry(value: 'three', label: 'Three'),
              ],
            ),
          ),
        );
        focus.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(menu.isOpen, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(calls, isEmpty);
        expect(text.text, 'One');
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(menu.isOpen, isFalse);
        expect(calls, ['three']);
        expect(text.text, 'Three');
        menu.open();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(menu.isOpen, isFalse);
        expect(calls, ['three']);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
        text.dispose();
      }
    },
  );
  testWidgets(
    'editable dropdown filters and submits a real match; replacing controller detaches the old editor',
    (tester) async {
      final a = TextEditingController(), b = TextEditingController();
      final values = <int?>[];
      Widget sample(TextEditingController c) => _host(
        DropletDropdownMenu<int>(
          controller: c,
          enableFilter: true,
          onSelected: values.add,
          dropdownMenuEntries: const [
            DropletDropdownMenuEntry(value: 2, label: 'North'),
            DropletDropdownMenuEntry(value: 4, label: 'South'),
          ],
        ),
      );
      try {
        await tester.pumpWidget(sample(a));
        await tester.enterText(find.byType(EditableText), 'Sou');
        await tester.pumpAndSettle();
        expect(find.text('South'), findsOneWidget);
        expect(find.text('North'), findsNothing);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(values, [4]);
        expect(a.text, 'South');
        await tester.pumpWidget(sample(b));
        a.text = 'old';
        await tester.pumpAndSettle();
        expect(
          tester.widget<EditableText>(find.byType(EditableText)).controller,
          same(b),
        );
        expect(b.text, isEmpty);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        a.dispose();
        b.dispose();
      }
    },
  );
}
