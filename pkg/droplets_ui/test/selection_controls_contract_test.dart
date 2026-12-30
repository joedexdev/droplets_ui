import 'package:droplets_ui/src/controls/droplet_selection.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Widgets-only selection menu copies the selected range through Flutter',
    (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.hasStrings') return {'value': false};
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final controller = TextEditingController(text: 'copy selected text');
      final focus = FocusNode();
      final editor = GlobalKey<EditableTextState>();
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xffffffff),
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
            settings: settings,
            pageBuilder: (context, _, _) => builder(context),
          ),
          home: Center(
            child: SizedBox(
              width: 280,
              child: EditableText(
                key: editor,
                controller: controller,
                focusNode: focus,
                style: const TextStyle(fontSize: 18),
                cursorColor: const Color(0xff3291ff),
                backgroundCursorColor: const Color(0xff808080),
                selectionControls: DropletSelectionControls.instance,
                contextMenuBuilder: DropletSelectionControls.menu,
              ),
            ),
          ),
        ),
      );
      focus.requestFocus();
      await tester.pumpAndSettle();
      editor.currentState!.userUpdateTextEditingValue(
        controller.value.copyWith(
          selection: const TextSelection(baseOffset: 5, extentOffset: 13),
        ),
        SelectionChangedCause.longPress,
      );
      await tester.pumpAndSettle();
      expect(editor.currentState!.showToolbar(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Copy'), findsOneWidget);
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copied, 'selected');
      expect(controller.text, 'copy selected text');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      focus.dispose();
    },
  );
}
