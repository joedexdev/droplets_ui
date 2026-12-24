import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/controls/liquid_input_geometry.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('input droplet pinches with a shared neck and mirrors in RTL', () {
    LiquidInputGeometry at(double t, TextDirection direction) =>
        LiquidInputGeometry(
          size: const Size(240, 40),
          apart: t,
          closing: 0,
          direction: direction,
          shape: const StadiumBorder(),
        );
    final rest = at(0, TextDirection.ltr);
    expect(rest.geometry.shapes, hasLength(1));
    expect(rest.reserve, 0);
    final apart = at(1, TextDirection.ltr);
    expect(apart.reserve, 50);
    expect(apart.drop.width, 40);
    expect(apart.drop.left - apart.geometry.shapes.first.bounds.right, 10);
    final mid = at(.83, TextDirection.ltr).geometry;
    final a = mid.shapes.first, b = mid.shapes.last;
    final gap = Offset((a.bounds.right + b.bounds.left) / 2, 20);
    expect(a.distanceTo(gap), greaterThan(0));
    expect(b.distanceTo(gap), greaterThan(0));
    expect(mid.distanceTo(gap), lessThan(0));
    final rtl = at(.83, TextDirection.rtl).geometry;
    expect(
      rtl.distanceTo(Offset(240 - gap.dx, gap.dy)),
      closeTo(mid.distanceTo(gap), 1e-8),
    );
  });

  testWidgets('clear keeps native editor and focus and respects readOnly', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'hello');
    final focus = FocusNode();
    final changes = <String>[];
    Widget host({bool readOnly = false}) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 260,
            child: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: LiquidTextField(
                controller: controller,
                focusNode: focus,
                readOnly: readOnly,
                onChanged: changes.add,
              ),
            ),
          ),
        ),
      ),
    );
    try {
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      final editor = tester.state(find.byType(EditableText));
      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      expect(controller.text, '');
      expect(changes, ['']);
      expect(focus.hasFocus, isTrue);
      expect(tester.state(find.byType(EditableText)), same(editor));
      expect(find.byTooltip('Clear'), findsNothing);
      controller.text = 'new value';
      await tester.pumpAndSettle();
      expect(find.byTooltip('Clear'), findsOneWidget);
      await tester.pumpWidget(host(readOnly: true));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Clear'), findsNothing);
      expect(controller.text, 'new value');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      focus.dispose();
      controller.dispose();
    }
  });

  testWidgets('internal form controller clears and resets to native baseline', (
    tester,
  ) async {
    final form = GlobalKey<FormState>();
    final field = GlobalKey<FormFieldState<String>>();
    final changes = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 260,
              child: MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: Form(
                  key: form,
                  child: LiquidTextFormField(
                    fieldKey: field,
                    initialValue: 'abc',
                    onChanged: changes.add,
                    validator: (value) => value!.isEmpty ? 'Required' : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(field.currentState!.value, '');
    expect(changes, ['']);
    expect(form.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(field.currentState!.errorText, 'Required');
    form.currentState!.reset();
    await tester.pumpAndSettle();
    expect(field.currentState!.value, 'abc');
    expect(find.byTooltip('Clear'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
