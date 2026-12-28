import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

const _solid = DropletMaterial.solid(Colors.white);

Widget _host(
  Widget child, {
  bool reduced = false,
  TextDirection direction = TextDirection.ltr,
}) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: Directionality(
          textDirection: direction,
          child: Center(child: SizedBox(width: 400, child: child)),
        ),
      ),
    ),
  ),
);

const _items = [
  DropletAccordionItem(
    value: 'a',
    title: Text('Alpha'),
    content: SizedBox(width: 240, height: 100, child: Text('Answer A')),
  ),
  DropletAccordionItem(
    value: 'b',
    title: Text('Beta'),
    content: SizedBox(width: 220, height: 100, child: Text('Answer B')),
  ),
  DropletAccordionItem(
    value: 'c',
    title: Text('Gamma'),
    content: SizedBox(width: 200, height: 100, child: Text('Answer C')),
  ),
];

Finder _item(String value) => find.byKey(ValueKey(value));
Rect _rect(WidgetTester tester, String value) => tester.getRect(_item(value));
BorderRadius _corners(WidgetTester tester, String value) =>
    (tester.widget<DropletSurface>(_item(value)).shape
            as RoundedRectangleBorder)
        .borderRadius
        .resolve(TextDirection.ltr);

Future<void> _frames(WidgetTester tester, int count) async {
  await tester.pump();
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets(
    'controlled pill grows actual width and height only when accepted',
    (tester) async {
      final requests = <Set<String>>[];
      Widget host(Set<String> value) => _host(
        DropletAccordion<String>(
          items: _items,
          material: _solid,
          showControls: false,
          value: value,
          onValueChanged: requests.add,
        ),
      );
      await tester.pumpWidget(host(const {}));
      await tester.pumpAndSettle();
      final closed = _rect(tester, 'a');
      final separation = _rect(tester, 'b').top - closed.bottom;
      expect(separation, closeTo(12, .01));
      await tester.tap(find.text('Alpha'));
      await tester.pumpAndSettle();
      expect(requests, [
        const {'a'},
      ]);
      expect(() => requests.single.add('c'), throwsUnsupportedError);
      expect(_rect(tester, 'a').size, closed.size);
      expect(find.text('Answer A'), findsNothing);
      await tester.pumpWidget(host(const {'a'}));
      await _frames(tester, 12);
      final middle = _rect(tester, 'a');
      expect(middle.width, greaterThan(closed.width));
      expect(middle.height, greaterThan(closed.height));
      expect(_rect(tester, 'b').top - middle.bottom, closeTo(12, .01));
      await tester.pumpAndSettle();
      final opened = _rect(tester, 'a');
      expect(opened.width, closeTo(296, .01));
      expect(opened.height, closeTo(156, .01));
      expect(middle.width, lessThan(opened.width));
      expect(middle.height, lessThan(opened.height));
      expect(find.text('Answer A'), findsOneWidget);
      await tester.pumpWidget(host(const {}));
      await _frames(tester, 7);
      final shrinking = _rect(tester, 'a');
      expect(shrinking.width, lessThan(opened.width));
      expect(shrinking.width, greaterThan(closed.width));
      // Reversal begins at the actual in-flight geometry, not an endpoint.
      await tester.pumpWidget(host(const {'a'}));
      expect(_rect(tester, 'a').size, shrinking.size);
      await tester.pumpAndSettle();
      expect(_rect(tester, 'a').size, opened.size);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tiles spring past natural height and coordinate neighbor corners',
    (tester) async {
      await tester.pumpWidget(
        _host(
          const DropletAccordion<String>(
            items: _items,
            variant: DropletAccordionVariant.tiles,
            material: _solid,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final closed = _rect(tester, 'b');
      expect(
        _rect(tester, 'b').top - _rect(tester, 'a').bottom,
        closeTo(-1, .01),
      );
      expect(_corners(tester, 'a').topLeft.x, 18);
      expect(_corners(tester, 'a').bottomLeft.x, 0);
      expect(_corners(tester, 'b').topLeft.x, 0);
      expect(_corners(tester, 'b').bottomLeft.x, 0);
      await tester.tap(find.text('Beta'));
      await _frames(tester, 15);
      final peak = _rect(tester, 'b');
      await tester.pumpAndSettle();
      final open = _rect(tester, 'b');
      expect(open.width, closed.width);
      expect(open.height, closeTo(closed.height + 110, .01));
      expect(peak.height, greaterThan(open.height + 2));
      expect(open.top - _rect(tester, 'a').bottom, closeTo(10, .01));
      expect(_rect(tester, 'c').top - open.bottom, closeTo(10, .01));
      expect(_corners(tester, 'a').bottomLeft.x, 18);
      expect(_corners(tester, 'b').topLeft.x, 18);
      expect(_corners(tester, 'b').bottomLeft.x, 18);
      expect(_corners(tester, 'c').topLeft.x, 18);
      await tester.tap(find.text('Alpha'));
      await _frames(tester, 8);
      expect(_rect(tester, 'a').height, greaterThan(closed.height));
      expect(_rect(tester, 'b').height, lessThan(open.height));
      await tester.pumpAndSettle();
      expect(find.text('Answer A'), findsOneWidget);
      expect(find.text('Answer B'), findsNothing);
      expect(_corners(tester, 'b').topLeft.x, 18);
      expect(_corners(tester, 'b').bottomLeft.x, 0);
      expect(_corners(tester, 'c').topLeft.x, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'native heading keys skip disabled items, hand off focus and Escape',
    (tester) async {
      final selections = <Set<String>>[];
      await tester.pumpWidget(
        _host(
          DropletAccordion<String>(
            material: _solid,
            showControls: false,
            onValueChanged: selections.add,
            items: [
              _items[0],
              const DropletAccordionItem(
                value: 'disabled',
                title: Text('Disabled'),
                content: Text('Hidden'),
                enabled: false,
              ),
              _items[2],
            ],
          ),
          direction: TextDirection.rtl,
        ),
      );
      await tester.pumpAndSettle();
      final first = tester
          .widget<DropletActionTarget>(
            find.widgetWithText(DropletActionTarget, 'Alpha'),
          )
          .focusNode!;
      final last = tester
          .widget<DropletActionTarget>(
            find.widgetWithText(DropletActionTarget, 'Gamma'),
          )
          .focusNode!;
      first.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(last.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.home);
      await tester.pump();
      expect(first.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(selections, [
        const {'a'},
      ]);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'Accordion panel');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(selections.last, isEmpty);
      expect(first.hasFocus, isTrue);
      await tester.tap(find.text('Disabled'));
      await tester.pumpAndSettle();
      expect(selections.length, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'reduced-motion tiles snap and preserve maintained native editor',
    (tester) async {
      final editor = TextEditingController();
      try {
        await tester.pumpWidget(
          _host(
            DropletAccordion<String>(
              variant: DropletAccordionVariant.tiles,
              material: _solid,
              maintainState: true,
              collapsible: true,
              items: [
                DropletAccordionItem(
                  value: 'a',
                  title: const Text('Edit'),
                  content: TextField(controller: editor),
                ),
                _items[1],
              ],
            ),
            reduced: true,
          ),
        );
        await tester.pumpAndSettle();
        final closed = _rect(tester, 'a');
        await tester.tap(find.text('Edit'));
        await tester.pump();
        final open = _rect(tester, 'a');
        expect(open.height, greaterThan(closed.height));
        await tester.enterText(find.byType(TextField), 'retained');
        final element = tester.element(find.byType(TextField));
        await tester.tap(find.text('Edit'));
        await tester.pump();
        expect(_rect(tester, 'a').height, closed.height);
        expect(find.byType(TextField), findsNothing);
        expect(find.byType(TextField, skipOffstage: false), findsOneWidget);
        await tester.tap(find.text('Edit'));
        await tester.pump();
        expect(_rect(tester, 'a').height, open.height);
        expect(tester.element(find.byType(TextField)), same(element));
        expect(editor.text, 'retained');
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        editor.dispose();
      }
    },
  );

  testWidgets(
    'single noncollapsible and multiple controlled selection contracts',
    (tester) async {
      final requests = <Set<String>>[];
      await tester.pumpWidget(
        _host(
          DropletAccordion<String>(
            items: _items,
            variant: DropletAccordionVariant.tiles,
            material: _solid,
            collapsible: false,
            onValueChanged: requests.add,
          ),
          reduced: true,
        ),
      );
      await tester.pump();
      expect(find.text('Answer A'), findsOneWidget);
      await tester.tap(find.text('Alpha'));
      await tester.pump();
      expect(requests, isEmpty);
      await tester.tap(find.text('Beta'));
      await tester.pump();
      expect(requests, [
        const {'b'},
      ]);
      expect(find.text('Answer A'), findsNothing);
      expect(find.text('Answer B'), findsOneWidget);
      await tester.pumpWidget(
        _host(
          DropletAccordion<String>(
            items: _items,
            variant: DropletAccordionVariant.tiles,
            material: _solid,
            multiple: true,
            value: const {'a', 'b'},
            onValueChanged: requests.add,
          ),
          reduced: true,
        ),
      );
      await tester.pump();
      expect(find.text('Answer A'), findsOneWidget);
      expect(find.text('Answer B'), findsOneWidget);
      await tester.tap(find.text('Gamma'));
      await tester.pump();
      expect(requests.last, {'a', 'b', 'c'});
      expect(find.text('Answer C'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
