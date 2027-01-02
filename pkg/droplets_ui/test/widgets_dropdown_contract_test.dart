import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

class _CountingEntries extends ListBase<DropletDropdownMenuEntry<int>> {
  _CountingEntries(int count)
    : _items = List.generate(
        count,
        (i) => DropletDropdownMenuEntry(value: i, label: 'City $i'),
      );

  _CountingEntries.of(List<DropletDropdownMenuEntry<int>> items)
    : _items = List.of(items);

  final List<DropletDropdownMenuEntry<int>> _items;
  int reads = 0;

  @override
  int get length => _items.length;

  @override
  set length(int newLength) => throw UnsupportedError('Read-only');

  @override
  DropletDropdownMenuEntry<int> operator [](int index) {
    reads++;
    return _items[index];
  }

  @override
  void operator []=(int index, DropletDropdownMenuEntry<int> value) =>
      throw UnsupportedError('Read-only');
}

ui.Image _solidTestImage() {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 64, 64),
    Paint()..color = const Color(0xff2b4c7e),
  );
  final picture = recorder.endRecording();
  final image = picture.toImageSync(64, 64);
  picture.dispose();
  return image;
}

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
  testWidgets(
    'closed rebuilds skip panel entry reads; open and selection build and select',
    (tester) async {
      final entries = _CountingEntries(12);
      final menu = MenuController();
      final text = TextEditingController();
      final rebuild = ValueNotifier(0);
      final selected = <int?>[];
      try {
        await tester.pumpWidget(
          _host(
            ValueListenableBuilder<int>(
              valueListenable: rebuild,
              builder: (_, _, _) => DropletDropdownMenu<int>(
                selectOnly: true,
                width: 240,
                initialSelection: 0,
                controller: text,
                menuController: menu,
                onSelected: selected.add,
                dropdownMenuEntries: entries,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (var i = 1; i <= 5; i++) {
          entries.reads = 0;
          rebuild.value = i;
          await tester.pump();
          expect(entries.reads, 0);
          expect(find.text('City 0'), findsOneWidget);
          expect(find.text('City 1'), findsNothing);
        }

        entries.reads = 0;
        menu.open();
        await tester.pumpAndSettle();
        expect(menu.isOpen, isTrue);
        expect(entries.reads, greaterThanOrEqualTo(entries.length));
        expect(find.text('City 3'), findsOneWidget);

        await tester.tap(
          find
              .descendant(
                of: find.byType(DropletMenuItemButton),
                matching: find.text('City 3'),
              )
              .hitTestable(),
        );
        await tester.pumpAndSettle();
        expect(menu.isOpen, isFalse);
        expect(selected, [3]);
        expect(text.text, 'City 3');
        expect(find.text('City 1'), findsNothing);

        entries.reads = 0;
        rebuild.value++;
        await tester.pump();
        expect(entries.reads, 0);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        text.dispose();
        rebuild.dispose();
      }
    },
  );
  testWidgets(
    'deferred panel updates with inherited brightness and filters when opened via controller',
    (tester) async {
      final entries = _CountingEntries(6);
      final menu = MenuController();
      final text = TextEditingController();
      final brightness = ValueNotifier(Brightness.light);
      try {
        await tester.pumpWidget(
          _host(
            ValueListenableBuilder<Brightness>(
              valueListenable: brightness,
              builder: (_, value, _) => DropletBrightness(
                brightness: value,
                child: DropletDropdownMenu<int>(
                  enableFilter: true,
                  width: 240,
                  controller: text,
                  menuController: menu,
                  dropdownMenuEntries: entries,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        text.text = 'City 4';
        entries.reads = 0;
        brightness.value = Brightness.dark;
        await tester.pump();
        expect(entries.reads, 0);
        expect(menu.isOpen, isFalse);

        brightness.value = Brightness.light;
        await tester.pump();
        menu.open();
        await tester.pumpAndSettle();
        expect(menu.isOpen, isTrue);
        expect(
          find.descendant(
            of: find.byType(DropletMenuItemButton),
            matching: find.text('City 4'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(DropletMenuItemButton),
            matching: find.text('City 1'),
          ),
          findsNothing,
        );

        ShapeDecoration panelDecoration() {
          final menuItem = find.byType(DropletMenuItemButton).first;
          return tester
                  .widget<DecoratedBox>(
                    find
                        .ancestor(
                          of: menuItem,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as ShapeDecoration;
        }

        expect(panelDecoration().color, const Color(0xe8ffffff));
        brightness.value = Brightness.dark;
        await tester.pumpAndSettle();
        expect(panelDecoration().color, const Color(0xd90e0f11));

        menu.close();
        await tester.pumpAndSettle();
        expect(menu.isOpen, isFalse);
        entries.reads = 0;
        brightness.value = Brightness.light;
        await tester.pump();
        expect(entries.reads, 0);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        text.dispose();
        brightness.dispose();
      }
    },
  );
  testWidgets(
    'deferred optical select-only panel mounts cohesion probes and selects',
    (tester) async {
      final image = _solidTestImage();
      final menu = MenuController();
      final entries = _CountingEntries(4);
      final selected = <int?>[];
      final rebuild = ValueNotifier(0);
      try {
        await tester.pumpWidget(
          _host(
            ValueListenableBuilder<int>(
              valueListenable: rebuild,
              builder: (_, _, _) => DropletDropdownMenu<int>(
                selectOnly: true,
                width: 240,
                initialSelection: 0,
                menuController: menu,
                source: DropletImageSource(image),
                onSelected: selected.add,
                dropdownMenuEntries: entries,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        entries.reads = 0;
        rebuild.value++;
        await tester.pump();
        expect(entries.reads, 0);

        menu.open();
        await tester.pump();
        await tester.pump();
        await tester.pumpAndSettle();
        expect(menu.isOpen, isTrue);
        expect(find.byType(DropletCohesionSurface), findsOneWidget);

        await tester.tap(
          find
              .descendant(
                of: find.byType(DropletMenuItemButton),
                matching: find.text('City 2'),
              )
              .hitTestable(),
        );
        await tester.pumpAndSettle();
        expect(selected, [2]);
        expect(menu.isOpen, isFalse);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        rebuild.dispose();
        image.dispose();
      }
    },
  );
  testWidgets('fixed widths skip label layout even with fresh entries', (
    tester,
  ) async {
    var firstMount = true;
    Future<void> check(
      double max,
      double expected, {
      double min = 0,
      double? width,
      bool expanded = false,
    }) async {
      final entries = _CountingEntries(2000);
      await tester.pumpWidget(
        _host(
          OverflowBox(
            minWidth: min,
            maxWidth: max,
            child: DropletDropdownMenu<int>(
              selectOnly: true,
              initialSelection: 0,
              width: width,
              expandedInsets: expanded
                  ? const EdgeInsets.symmetric(horizontal: 16)
                  : null,
              dropdownMenuEntries: entries,
            ),
          ),
        ),
      );
      expect(find.text('City 0'), findsOneWidget);
      expect(
        tester.getSize(find.byType(DropletDropdownMenu<int>)).width,
        expected,
      );
      // Only the first mount looks up initialSelection.
      expect(entries.reads, firstMount ? 1 : 0);
      firstMount = false;
    }

    await check(402, 402, min: 402);
    await check(402, 402, min: 402);
    await check(120, 120);
    await check(152, 152);
    await check(402, 240, width: 240);
    await check(402, 402, width: 240, expanded: true);
    await check(double.infinity, 240, width: 240);
  });

  testWidgets('measured width resumes on widening and resets for new inputs', (
    tester,
  ) async {
    var entries = _CountingEntries.of([
      const DropletDropdownMenuEntry(value: 0, label: 'A'),
      DropletDropdownMenuEntry(value: 1, label: 'M' * 12),
      DropletDropdownMenuEntry(value: 2, label: 'W' * 30),
      const DropletDropdownMenuEntry(value: 3, label: 'B'),
    ]);
    Future<void> check(
      double max,
      double expected,
      int reads, {
      double font = 15,
      double scale = 1,
      TextDirection direction = TextDirection.ltr,
    }) async {
      entries.reads = 0;
      await tester.pumpWidget(
        _host(
          Directionality(
            textDirection: direction,
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: OverflowBox(
                minWidth: 0,
                maxWidth: max,
                child: DropletDropdownMenu<int>(
                  selectOnly: true,
                  initialSelection: 0,
                  textStyle: TextStyle(fontSize: font),
                  dropdownMenuEntries: entries,
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(DropletDropdownMenu<int>)).width,
        expected,
      );
      expect(entries.reads, reads);
    }

    // The test font is square. The 12 and 30 glyph labels need 248 and 518
    // pixels including 68 pixels reserved for controls and padding.
    await check(200, 200, 3);
    await check(180, 180, 0);
    await check(248, 248, 0);
    await check(402, 402, 1);
    await check(double.infinity, 518, 1);
    await check(600, 518, 0);
    entries = _CountingEntries.of([
      const DropletDropdownMenuEntry(value: 0, label: 'A'),
    ]);
    await check(600, 152, 1);
    await check(600, 168, 1, font: 100);
    await check(600, 268, 1, font: 100, scale: 2);
    await check(600, 268, 1, font: 100, scale: 2, direction: TextDirection.rtl);
    entries = _CountingEntries(0);
    await check(600, 152, 0);
  });
}
