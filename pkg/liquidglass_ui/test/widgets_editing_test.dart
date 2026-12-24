import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/widgets.dart';

void main() {
  testWidgets(
    'Widgets form preserves composing text and controller ownership',
    (tester) async {
      final external = TextEditingController(text: 'seed');
      final next = TextEditingController(text: 'other');
      final form = GlobalKey<FormState>();
      final field = GlobalKey<FormFieldState<String>>();
      final edits = <String>[];
      Widget host(TextEditingController controller) => WidgetsApp(
        color: const Color(0xff000000),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
        home: Center(
          child: SizedBox(
            width: 280,
            child: Form(
              key: form,
              child: LiquidTextFormField(
                controller: controller,
                fieldKey: field,
                onChanged: edits.add,
                decoration: const LiquidInputDecoration(labelText: 'Name'),
              ),
            ),
          ),
        ),
      );
      try {
        await tester.pumpWidget(host(external));
        await tester.showKeyboard(find.byType(EditableText));
        const composition = TextEditingValue(
          text: 'ni',
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange(start: 0, end: 2),
        );
        tester.testTextInput.updateEditingValue(composition);
        await tester.pump();
        expect(external.value, composition);
        expect(field.currentState!.value, 'ni');
        expect(edits, ['ni']);
        await tester.pumpWidget(host(next));
        expect(field.currentState!.value, 'other');
        external.text = 'unrelated';
        expect(field.currentState!.value, 'other');
        next.text = 'programmatic';
        expect(field.currentState!.value, 'programmatic');
        form.currentState!.reset();
        await tester.pump();
        expect(next.text, 'other');
        expect(edits, ['ni', 'other']);
        await tester.pumpWidget(const SizedBox.shrink());
        next.clear();
      } finally {
        external.dispose();
        next.dispose();
      }
    },
  );
}
