import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: Directionality(textDirection: direction, child: child),
        ),
      ),
    );

void main() {
  testWidgets('stretched glass buttons retain their full native hit area', (
    tester,
  ) async {
    for (final direction in TextDirection.values) {
      var taps = 0;
      const key = Key('stretched');
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropletFilledButton(
                  key: key,
                  style: const DropletButtonStyle(
                    padding: WidgetStatePropertyAll(EdgeInsets.all(8)),
                    shape: WidgetStatePropertyAll(StadiumBorder()),
                  ),
                  onPressed: () => taps++,
                  motion: .none,
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
          direction: direction,
        ),
      );
      await tester.pumpAndSettle();
      final outer = tester.getRect(find.byKey(key));
      final native = tester.getRect(find.byType(DropletActionTarget));
      expect(outer.width, 300);
      expect(native, outer);
      for (final x in [outer.left + 30, outer.center.dx, outer.right - 30]) {
        await tester.tapAt(Offset(x, outer.center.dy));
        await tester.pumpAndSettle();
      }
      expect(taps, 3);
    }
  });

  testWidgets('button variants use shared native behavior and distinct style', (
    tester,
  ) async {
    final calls = <String>[];
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropletFilledButton.icon(
                onPressed: () => calls.add('filled'),
                icon: const Icon(Icons.add),
                label: const Text('Create'),
                motion: .none,
              ),
              DropletOutlinedButton(
                onPressed: () => calls.add('outline'),
                onLongPress: () => calls.add('long'),
                motion: .none,
                child: const Text('Edit'),
              ),
              const DropletTextButton(
                onPressed: null,
                child: Text('Unavailable'),
              ),
              DropletIconButton(
                onPressed: () => calls.add('icon'),
                icon: const Icon(Icons.close),
                tooltip: 'Close',
                motion: .none,
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Create'));
      await tester.tap(find.text('Edit'));
      await tester.longPress(find.text('Edit'));
      await tester.tap(find.text('Unavailable'));
      await tester.tap(find.byType(DropletIconButton));
      expect(calls, ['filled', 'outline', 'long', 'icon']);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      final filled = tester.widget<DropletActionTarget>(
        find.descendant(
          of: find.byType(DropletFilledButton),
          matching: find.byType(DropletActionTarget),
        ),
      );
      final outlined = tester.widget<DropletActionTarget>(
        find.descendant(
          of: find.byType(DropletOutlinedButton),
          matching: find.byType(DropletActionTarget),
        ),
      );
      expect(filled.style.foregroundColor!.resolve({}), isNotNull);
      expect(outlined.style.side!.resolve({}), isNotNull);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'slider preserves controlled RTL keyboard and gesture callbacks',
    (tester) async {
      final focus = FocusNode();
      final changes = <double>[];
      final starts = <double>[];
      final ends = <double>[];
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: 240,
              child: DropletSlider(
                value: 5,
                min: 0,
                max: 10,
                divisions: 10,
                label: '5',
                semanticFormatterCallback: (value) => '${value.round()} units',
                onChanged: changes.add,
                onChangeStart: starts.add,
                onChangeEnd: ends.add,
                focusNode: focus,
              ),
            ),
            direction: TextDirection.rtl,
          ),
        );
        focus.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        expect(changes.last, greaterThan(5));
        final target = find.byType(DropletSlider);
        expect(tester.widget<DropletSlider>(target).value, 5);
        final rect = tester.getRect(target);
        await tester.tapAt(rect.centerLeft + const Offset(20, 0));
        expect(changes.last, greaterThan(5));
        expect(starts, isNotEmpty);
        expect(ends, isNotEmpty);
        expect(tester.widget<DropletSlider>(target).value, 5);
        final count = changes.length;
        await tester.pumpWidget(
          _host(const DropletSlider(value: 5, max: 10, onChanged: null)),
        );
        await tester.tap(target);
        expect(changes.length, count);
        expect(tester.widget<DropletSlider>(target).onChanged, isNull);
      } finally {
        semantics.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
      }
    },
  );

  testWidgets('checkbox exposes mixed state and native keyboard activation', (
    tester,
  ) async {
    final focus = FocusNode();
    final changes = <bool?>[];
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _host(
          DropletCheckbox(
            value: null,
            tristate: true,
            onChanged: changes.add,
            semanticLabel: 'Select all',
            focusNode: focus,
          ),
        ),
      );
      expect(find.bySemanticsLabel('Select all'), findsOneWidget);
      final target = find.byType(DropletCheckbox);
      await tester.tap(target);
      expect(changes, [false]);
      expect(tester.widget<DropletCheckbox>(target).value, isNull);
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(changes, [false, false]);
      await tester.pumpWidget(
        _host(const DropletCheckbox(value: true, onChanged: null)),
      );
      await tester.tap(target);
      expect(changes, [false, false]);
      expect(tester.widget<DropletCheckbox>(target).onChanged, isNull);
    } finally {
      semantics.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      focus.dispose();
    }
  });

  testWidgets('text field uses external controller, formatter and IME submit', (
    tester,
  ) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    final changes = <String>[];
    final submitted = <String>[];
    try {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 240,
            child: DropletTextField(
              controller: controller,
              focusNode: focus,
              decoration: const DropletInputDecoration(labelText: 'Code'),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.done,
              onChanged: changes.add,
              onSubmitted: submitted.add,
            ),
          ),
        ),
      );
      final target = find.byType(EditableText);
      await tester.enterText(target, '12a3');
      expect(controller.text, '123');
      expect(changes, ['123']);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(submitted, ['123']);
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 240,
            child: DropletTextField(controller: controller, enabled: false),
          ),
        ),
      );
      expect(tester.widget<EditableText>(target).readOnly, isTrue);
      expect(controller.text, '123');
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      focus.dispose();
      controller.dispose();
    }
  });

  testWidgets(
    'segmented selection stays controlled and honors disabled items',
    (tester) async {
      final calls = <Set<String>>[];
      const segments = [
        DropletButtonSegment(value: 'a', label: Text('Alpha')),
        DropletButtonSegment(value: 'b', label: Text('Beta')),
        DropletButtonSegment(value: 'c', label: Text('Gamma'), enabled: false),
      ];
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _host(
            DropletSegmentedButton<String>(
              segments: segments,
              selected: const {'a'},
              onSelectionChanged: calls.add,
              showSelectedIcon: false,
            ),
            direction: TextDirection.rtl,
          ),
        );
        expect(
          tester.getCenter(find.text('Alpha')).dx,
          greaterThan(tester.getCenter(find.text('Beta')).dx),
        );
        await tester.tap(find.text('Beta'));
        await tester.tap(find.text('Beta'));
        await tester.tap(find.text('Gamma'));
        expect(calls, [
          {'b'},
          {'b'},
        ]);
        expect(
          tester
              .widget<DropletSegmentedButton<String>>(
                find.byType(DropletSegmentedButton<String>),
              )
              .selected,
          {'a'},
        );
        await tester.pumpWidget(
          _host(
            const DropletSegmentedButton<String>(
              segments: segments,
              selected: {'a'},
              onSelectionChanged: null,
              showSelectedIcon: false,
            ),
          ),
        );
        await tester.tap(find.text('Beta'));
        expect(calls.length, 2);
      } finally {
        semantics.dispose();
      }
    },
  );
}
