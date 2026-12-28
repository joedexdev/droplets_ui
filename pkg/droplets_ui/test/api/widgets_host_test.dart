import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/widgets.dart';

void main() {
  testWidgets('search preserves composing text and blocks disabled input', (
    tester,
  ) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    var taps = 0;
    final changes = <String>[];
    Widget host(bool enabled) => WidgetsApp(
      color: const Color(0xff222222),
      builder: (_, _) => Overlay.wrap(
        child: Center(
          child: SizedBox(
            width: 260,
            child: DropletSearchBar(
              hintText: 'Query',
              enabled: enabled,
              focusNode: focus,
              controller: controller,
              onTap: () => taps++,
              onChanged: changes.add,
            ),
          ),
        ),
      ),
    );
    try {
      await tester.pumpWidget(host(true));
      final editor = find.byType(EditableText);
      await tester.tap(editor);
      await tester.pump();
      expect(taps, 1);
      expect(focus.hasFocus, isTrue);
      const composing = TextEditingValue(
        text: '你好',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      tester.testTextInput.updateEditingValue(composing);
      await tester.pump();
      expect(controller.value, composing);
      expect(changes, ['你好']);
      tester.testTextInput.updateEditingValue(
        composing.copyWith(composing: TextRange.empty),
      );
      await tester.pump();
      final state = tester.state<EditableTextState>(editor);
      expect(state.showToolbar(), isTrue);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select all'));
      await tester.pump();
      expect(controller.selection.textInside(controller.text), '你好');
      state.hideToolbar();
      await tester.pumpWidget(host(false));
      await tester.pump();
      await tester.tap(editor, warnIfMissed: false);
      await tester.pump();
      expect(focus.hasFocus, isFalse);
      expect(taps, 1);
      expect(controller.text, composing.text);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      focus.dispose();
    }
  });

  testWidgets('raw editor clears once and retains selection ownership', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'hello');
    final focus = FocusNode();
    final changes = <String>[];
    try {
      await tester.pumpWidget(
        WidgetsApp(
          color: const Color(0xff222222),
          builder: (context, _) => Overlay(
            initialEntries: [
              OverlayEntry(
                builder: (_) => Center(
                  child: SizedBox(
                    width: 260,
                    child: DropletEditableText(
                      hint: const Text('Email'),
                      editor: EditableText(
                        controller: controller,
                        focusNode: focus,
                        onChanged: changes.add,
                        style: const TextStyle(fontSize: 16),
                        cursorColor: const Color(0xff007aff),
                        backgroundCursorColor: const Color(0xff111111),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final editor = tester.state(find.byType(EditableText));
      expect(find.text('Email'), findsNothing);
      await tester.tap(find.byTooltip('Clear'));
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
      expect(focus.hasFocus, isTrue);
      expect(find.text('Email'), findsOneWidget);
      expect(find.byTooltip('Clear'), findsNothing);
      await tester.enterText(find.byType(EditableText), 'new');
      await tester.pumpAndSettle();
      expect(changes, ['', 'new']);
      expect(tester.state(find.byType(EditableText)), same(editor));
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      focus.dispose();
    }
  });

  testWidgets('widgets-only optics follow the host and local overrides', (
    tester,
  ) async {
    late Brightness actual;
    final content = Builder(
      builder: (context) {
        actual = DropletTheme.brightnessOf(context);
        return const Center(
          child: DropletCard(
            child: DropletSwitch(value: true, onChanged: null),
          ),
        );
      },
    );
    Widget app(Brightness system, [Brightness? forced]) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(platformBrightness: system, highContrast: true),
        child: forced == null
            ? content
            : DropletBrightness(brightness: forced, child: content),
      ),
    );
    await tester.pumpWidget(app(Brightness.light));
    expect(actual, Brightness.light);
    await tester.pumpWidget(app(Brightness.dark));
    expect(actual, Brightness.dark);
    await tester.pumpWidget(app(Brightness.dark, Brightness.light));
    expect(actual, Brightness.light);
    await tester.pumpWidget(app(Brightness.light, Brightness.dark));
    expect(actual, Brightness.dark);
  });

  test('button style interpolation retains widget states', () {
    const small = DropletButtonStyle(iconSize: WidgetStatePropertyAll(16));
    final large = DropletButtonStyle(
      iconSize: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.pressed) ? 32 : 24,
      ),
    );
    final mid = DropletButtonStyle.lerp(small, large, .5)!;
    expect(mid.iconSize!.resolve({}), 20);
    expect(mid.iconSize!.resolve({WidgetState.pressed}), 24);
    expect(mid.foregroundColor, isNull);
  });
}
