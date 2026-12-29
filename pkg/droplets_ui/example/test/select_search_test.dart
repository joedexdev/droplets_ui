import 'package:droplets_ui/droplets_ui.dart';
// Internal render marker lets geometry assertions measure the painted panel
// instead of a row or animation wrapper.
// ignore: implementation_imports
import 'package:droplets_ui/src/controls/droplet_popup_route.dart'
    show DropletPopupPanelMarker;
import 'package:droplets_ui_example/catalog_variants/select_search_demo.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _auditHost() => WidgetsApp(
  color: const Color(0xffececee),
  textStyle: const TextStyle(
    fontFamily: 'Geist',
    fontSize: 15,
    height: 1.7,
    color: Color(0xff0b0b0c),
  ),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: Center(
    child: SingleChildScrollView(
      child: SizedBox(
        width: double.infinity,
        child: const Center(child: SelectSearchDemo()),
      ),
    ),
  ),
);

Future<void> _pump(WidgetTester tester, {bool open = false}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(680, 520);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_auditHost());
  await tester.pumpAndSettle();
  if (open) {
    await tester.tap(find.byKey(const ValueKey('select-search-trigger')));
    await tester.pumpAndSettle();
  }
}

Finder get _trigger => find.byKey(const ValueKey('select-search-trigger'));
Finder get _field => find.byType(EditableText);
Finder get _list => find.byKey(const ValueKey('select-search-list'));
Finder get _panel => find.byType(DropletPopupPanelMarker);
Finder _row(String city) => find.byKey(ValueKey('city-$city'));

EditableText _editable(WidgetTester tester) =>
    tester.widget<EditableText>(_field);

DropletButton _triggerButton(WidgetTester tester) =>
    tester.widget<DropletButton>(_trigger);

List<String> _citiesVisible(WidgetTester tester) {
  final list = tester.widget<ListView>(_list);
  final delegate = list.childrenDelegate as SliverChildListDelegate;
  return [
    for (final child in delegate.children)
      if (child.key case ValueKey<String>(value: final key)
          when key.startsWith('city-'))
        key.substring(5),
  ];
}

List<String> _headingsVisible(WidgetTester tester) {
  final list = tester.widget<ListView>(_list);
  final delegate = list.childrenDelegate as SliverChildListDelegate;
  return [
    for (final child in delegate.children)
      if (child.key case ValueKey<String>(value: final key)
          when key.startsWith('select-heading-'))
        key.substring(15),
  ];
}

Color? _rowBackground(WidgetTester tester, String city) {
  final box = tester.widget<DecoratedBox>(
    find.descendant(of: _row(city), matching: find.byType(DecoratedBox)).first,
  );
  final decoration = box.decoration as BoxDecoration;
  return decoration.color;
}

TextStyle? _rowTextStyle(WidgetTester tester, String city) {
  final text = tester.widget<Text>(
    find.descendant(of: _row(city), matching: find.byType(Text)).first,
  );
  return text.textSpan?.style;
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_field, text);
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Geist',
    )..addFont(rootBundle.load('assets/fonts/Geist.ttf'))).load();
  });

  testWidgets(
    'source geometry: 256x48 field, max-h 288 list only, exact rows',
    (tester) async {
      await _pump(tester);
      expect(tester.getRect(find.text('City')).top, 40);
      expect(tester.getRect(find.text('City')).height, 20);
      final trigger = tester.getRect(_trigger);
      expect(trigger, const Rect.fromLTWH(212, 68, 256, 48));

      await tester.tap(_trigger);
      await tester.pumpAndSettle();
      final panel = tester.getRect(_panel);
      expect(panel, const Rect.fromLTWH(212, 128, 256, 347));
      expect(
        tester.getRect(find.byKey(const ValueKey('select-search-row'))),
        const Rect.fromLTWH(218, 134, 244, 40),
      );
      final divider = find.byKey(const ValueKey('select-search-divider'));
      expect(tester.getRect(divider), const Rect.fromLTWH(218, 174, 244, 7));
      final list = tester.getRect(_list);
      expect(list, const Rect.fromLTWH(218, 181, 244, 288));
      expect(
        tester.getRect(find.byKey(const ValueKey('select-heading-Türkiye'))),
        const Rect.fromLTWH(218, 181, 244, 28),
      );
      expect(
        tester.getRect(_row('Ankara')),
        const Rect.fromLTWH(218, 209, 244, 40),
      );
      expect(
        tester.getRect(_row('İzmir')),
        const Rect.fromLTWH(218, 329, 244, 40),
      );

      // Selected row is semibold, highlighted on open, and shows a check.
      expect(_rowTextStyle(tester, 'İzmir')?.fontWeight, FontWeight.w600);
      expect(_rowTextStyle(tester, 'Ankara')?.fontWeight, FontWeight.w500);
      expect(_rowBackground(tester, 'İzmir'), const Color(0x14000000));
      expect(_rowBackground(tester, 'Ankara'), const Color(0x00000000));
      expect(
        find.descendant(of: _row('İzmir'), matching: find.byType(CustomPaint)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _row('Ankara'), matching: find.byType(CustomPaint)),
        findsNothing,
      );

      // Search row is a bare field: no optical capsule and no clear action.
      expect(find.bySemanticsLabel('Clear'), findsNothing);
      expect(find.byType(DropletTextField), findsNothing);
      expect(find.text('Search cities'), findsOneWidget);
    },
  );

  testWidgets('filter uses folded label/group matching, ranges and no remount', (
    tester,
  ) async {
    await _pump(tester, open: true);
    expect(_citiesVisible(tester), [
      'Ankara',
      'Antalya',
      'İstanbul',
      'İzmir',
      'Berlin',
      'Hamburg',
      'Munich',
      'Barcelona',
      'Madrid',
      'Seville',
      'Kyoto',
      'Osaka',
      'Tokyo',
    ]);
    expect(_headingsVisible(tester), ['Türkiye', 'Germany', 'Spain', 'Japan']);

    final listBefore = tester.element(_list);
    final ankaraBefore = tester.element(_row('Ankara'));

    await _type(tester, 'turkiye');
    expect(_citiesVisible(tester), ['Ankara', 'Antalya', 'İstanbul', 'İzmir']);
    expect(_headingsVisible(tester), ['Türkiye']);
    expect(tester.getRect(_panel), const Rect.fromLTWH(212, 128, 256, 247));

    await _type(tester, 'MÜNICH');
    expect(_citiesVisible(tester), ['Munich']);
    expect(_headingsVisible(tester), ['Germany']);
    expect(tester.getRect(_panel), const Rect.fromLTWH(212, 128, 256, 127));

    await _type(tester, 'münich');
    expect(_citiesVisible(tester), ['Munich']);

    await _type(tester, 'spain');
    expect(_citiesVisible(tester), ['Barcelona', 'Madrid', 'Seville']);
    expect(_headingsVisible(tester), ['Spain']);
    expect(tester.getRect(_panel), const Rect.fromLTWH(212, 128, 256, 207));

    await _type(tester, 'Japan');
    expect(_citiesVisible(tester), ['Kyoto', 'Osaka', 'Tokyo']);
    expect(_headingsVisible(tester), ['Japan']);

    await _type(tester, 'istan');
    expect(_citiesVisible(tester), ['İstanbul']);
    expect(_rowTextStyle(tester, 'İstanbul')?.fontWeight, FontWeight.w500);

    // A lone whitespace query returns the whole list, as source trim does.
    await _type(tester, '   ');
    expect(_citiesVisible(tester).length, 13);
    expect(_headingsVisible(tester).length, 4);
    final ankaraKept = tester.element(_row('Ankara'));

    // Range highlighting: matched 'an' stays full ink, rest is 60% ink.
    await _type(tester, 'an');
    expect(_citiesVisible(tester), [
      'Ankara',
      'Antalya',
      'İstanbul',
      'Berlin',
      'Hamburg',
      'Munich',
      'Kyoto',
      'Osaka',
      'Tokyo',
    ]);
    expect(_headingsVisible(tester), ['Türkiye', 'Germany', 'Japan']);
    final rich = tester.widget<Text>(
      find.descendant(of: _row('Ankara'), matching: find.byType(Text)).first,
    );
    final spans = (rich.textSpan! as TextSpan).children!.cast<TextSpan>();
    expect(spans.map((s) => s.text).join(), 'Ankara');
    expect(spans.first.text, 'An');
    expect(spans.first.style?.color, const Color(0xff171717));
    expect(spans[1].text, 'kara');
    expect(spans[1].style?.color?.a, closeTo(0.6, 0.01));

    // Stable list/row Elements across query edits: no ValueKey(query) remount.
    final listAfter = tester.element(_list);
    final ankaraAfter = tester.element(_row('Ankara'));
    expect(identical(listBefore, listAfter), isTrue);
    expect(identical(ankaraKept, ankaraAfter), isTrue);
    expect(ankaraBefore, isNotNull);

    // Empty state copy, padding and panel shrink to source 127px height.
    await _type(tester, 'zzz');
    expect(_list, findsNothing);
    expect(find.byKey(const ValueKey('select-search-empty')), findsOneWidget);
    expect(find.text('No city found'), findsOneWidget);
    expect(
      tester.getRect(find.text('No city found')),
      const Rect.fromLTWH(234, 205, 212, 20),
    );
    expect(tester.getRect(_panel), const Rect.fromLTWH(212, 128, 256, 127));
    expect(
      tester.getRect(find.byKey(const ValueKey('select-search-row'))),
      const Rect.fromLTWH(218, 134, 244, 40),
    );
  });

  testWidgets(
    'keyboard highlight, wrap, edges, submit, escape and focus return',
    (tester) async {
      await _pump(tester, open: true);
      expect(_editable(tester).focusNode.hasFocus, isTrue);
      expect(_rowBackground(tester, 'İzmir'), const Color(0x14000000));

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_rowBackground(tester, 'Berlin'), const Color(0x14000000));
      expect(_rowBackground(tester, 'İzmir'), const Color(0x00000000));
      expect(_rowTextStyle(tester, 'İzmir')?.fontWeight, FontWeight.w600);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(_rowBackground(tester, 'İzmir'), const Color(0x14000000));

      await _type(tester, 'an');
      expect(_rowBackground(tester, 'Ankara'), const Color(0x14000000));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(_rowBackground(tester, 'Antalya'), const Color(0x14000000));
      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();
      expect(_rowBackground(tester, 'Tokyo'), const Color(0x14000000));
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      await tester.pumpAndSettle();
      expect(_rowBackground(tester, 'Ankara'), const Color(0x14000000));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Antalya'), findsOneWidget);
      expect(_field, findsNothing);
      expect(_triggerButton(tester).focusNode!.hasFocus, isTrue);

      // Reopen starts at the selected value with an empty query.
      await tester.tap(_trigger);
      await tester.pumpAndSettle();
      expect(find.text('Search cities'), findsOneWidget);
      expect(_rowTextStyle(tester, 'Antalya')?.fontWeight, FontWeight.w600);
      expect(_rowBackground(tester, 'Antalya'), const Color(0x14000000));
      expect(_citiesVisible(tester).length, 13);

      // No matches: Enter/arrows do nothing and Escape closes with focus return.
      await _type(tester, 'zzz');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(_field, findsOneWidget);
      expect(find.text('No city found'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_field, findsNothing);
      expect(find.text('Antalya'), findsOneWidget);
      expect(_triggerButton(tester).focusNode!.hasFocus, isTrue);

      // Trigger keyboard opens the menu and focuses the search field.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(_field, findsOneWidget);
      expect(_editable(tester).focusNode.hasFocus, isTrue);
      expect(_citiesVisible(tester).length, 13);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(_field, findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('selected value reveals on reopen and row taps select', (
    tester,
  ) async {
    await _pump(tester, open: true);
    final focus = _editable(tester).focusNode;
    await _type(tester, 'spain');
    await tester.tap(find.text('Madrid'));
    await tester.pumpAndSettle();
    expect(find.text('Madrid'), findsOneWidget);
    expect(_field, findsNothing);
    expect(_triggerButton(tester).focusNode!.hasFocus, isTrue);
    expect(focus.hasFocus, isFalse);

    await tester.tap(_trigger);
    await tester.pumpAndSettle();
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: _list, matching: find.byType(Scrollable)).first,
    );
    // Madrid is at 404..444 in a 288 list viewport -> reveal offset 156.
    expect(scrollable.position.pixels, 156);
    expect(_rowBackground(tester, 'Madrid'), const Color(0x14000000));
    expect(find.text('Search cities'), findsOneWidget);

    await _type(tester, 'Japan');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Tokyo'), findsOneWidget);

    await tester.tap(_trigger);
    await tester.pumpAndSettle();
    final scrollable2 = tester.state<ScrollableState>(
      find.descendant(of: _list, matching: find.byType(Scrollable)).first,
    );
    // Tokyo is last: reveal clamps to the bottom of the 288px viewport.
    expect(scrollable2.position.pixels, greaterThan(320));
    expect(
      scrollable2.position.pixels,
      closeTo(scrollable2.position.maxScrollExtent, 0.01),
    );
    expect(
      tester.getRect(_row('Tokyo')).bottom,
      lessThanOrEqualTo(tester.getRect(_list).bottom + 0.5),
    );
    expect(_rowBackground(tester, 'Tokyo'), const Color(0x14000000));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('idle is quiet and one query edit does bounded rebuild work', (
    tester,
  ) async {
    await _pump(tester, open: true);
    final listElement = tester.element(_list);
    var rebuilds = 0;
    var fieldRebuilds = 0;
    debugOnRebuildDirtyWidget = (element, builtByOwner) {
      rebuilds++;
      if (element.widget is EditableText) fieldRebuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);

    rebuilds = 0;
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
    expect(rebuilds, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);

    rebuilds = 0;
    await tester.enterText(_field, 'a');
    await tester.pump();
    final perEdit = rebuilds;

    rebuilds = 0;
    await tester.enterText(_field, 'an');
    await tester.pump();
    final secondEdit = rebuilds;

    rebuilds = 0;
    fieldRebuilds = 0;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    final arrowMove = rebuilds;
    expect(fieldRebuilds, 0);

    // Deterministic work counts are recorded in the measurement note; guard
    // against accidental unbounded rebuild fan-out.
    debugPrint(
      'select-search rebuilds perEdit=$perEdit second=$secondEdit arrow=$arrowMove',
    );
    expect(perEdit, lessThanOrEqualTo(400));
    expect(secondEdit, lessThanOrEqualTo(400));
    expect(arrowMove, lessThanOrEqualTo(64));
    expect(identical(listElement, tester.element(_list)), isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
