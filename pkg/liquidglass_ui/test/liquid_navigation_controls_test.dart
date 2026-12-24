import 'package:liquidglass_ui/widgets.dart' show LiquidActionTarget;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/src/controls/liquid_dropdown_menu.dart';
import 'package:liquidglass_ui/src/controls/liquid_expansion_tile.dart';
import 'package:liquidglass_ui/src/controls/liquid_menu_anchor.dart';
import 'package:liquidglass_ui/src/controls/liquid_popup_menu_button.dart';
import 'package:liquidglass_ui/src/controls/liquid_search_anchor.dart';
import 'package:liquidglass_ui/src/foundation/liquid_material.dart';
import 'package:liquidglass_ui/src/foundation/liquid_surface.dart';
import 'package:material_ui/material_ui.dart';

const _solid = LiquidMaterial.solid(Colors.blueGrey);

Widget _host(Widget child, {TextDirection direction = TextDirection.ltr}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: Directionality(textDirection: direction, child: child),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('anchored glass menu retains keyboard traversal and selection', (
    tester,
  ) async {
    final controller = MenuController();
    final anchor = FocusNode();
    final first = FocusNode();
    final second = FocusNode();
    final values = <String>[];
    final lifecycle = <String>[];
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        _host(
          LiquidMenuAnchor(
            controller: controller,
            childFocusNode: anchor,
            material: _solid,
            onOpen: () => lifecycle.add('open'),
            onClose: () => lifecycle.add('close'),
            menuChildren: [
              LiquidMenuItemButton(
                focusNode: first,
                onPressed: () => values.add('first'),
                child: const Text('First action'),
              ),
              const LiquidMenuItemButton(
                onPressed: null,
                child: Text('Unavailable action'),
              ),
              LiquidMenuItemButton(
                focusNode: second,
                onPressed: () => values.add('second'),
                child: const Text('Second action'),
              ),
            ],
            builder: (context, controller, child) => TextButton(
              focusNode: anchor,
              onPressed: controller.open,
              child: const Text('Open menu'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open menu'));
      await tester.pumpAndSettle();
      expect(controller.isOpen, isTrue);
      expect(find.byType(LiquidSurface), findsOneWidget);
      expect(find.bySemanticsLabel('First action'), findsOneWidget);
      first.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(second.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(values, ['second']);
      expect(controller.isOpen, isFalse);
      expect(lifecycle, ['open', 'close']);

      await tester.tap(find.text('Open menu'));
      await tester.pumpAndSettle();
      first.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.isOpen, isFalse);
      expect(anchor.hasFocus, isTrue);
      expect(values, ['second']);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      anchor.dispose();
      first.dispose();
      second.dispose();
      semantics.dispose();
    }
  });

  testWidgets('popover stays viewport-bound and dismisses outside', (
    tester,
  ) async {
    final controller = MenuController();
    var closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomRight,
            child: LiquidPopover(
              controller: controller,
              material: _solid,
              onClose: () => closed++,
              constraints: const BoxConstraints(maxWidth: 240),
              content: const Text('A bounded popover with wrapped content.'),
              builder: (context, controller, child) => TextButton(
                onPressed: controller.open,
                child: const Text('Open popover'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open popover'));
    await tester.pumpAndSettle();
    final panel = find.byType(LiquidSurface);
    expect(panel, findsOneWidget);
    final bounds = tester.getRect(panel);
    final screen = tester.getRect(find.byType(Scaffold));
    expect(bounds.left, greaterThanOrEqualTo(screen.left));
    expect(bounds.right, lessThanOrEqualTo(screen.right));
    expect(bounds.bottom, lessThanOrEqualTo(screen.bottom));
    await tester.tapAt(screen.topLeft + const Offset(12, 12));
    await tester.pumpAndSettle();
    expect(controller.isOpen, isFalse);
    expect(panel, findsNothing);
    expect(closed, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dropdown preserves typed selection, controller and disabled entries',
    (tester) async {
      final text = TextEditingController();
      final menu = MenuController();
      final values = <int?>[];
      try {
        await tester.pumpWidget(
          _host(
            LiquidDropdownMenu<int>(
              dropdownMenuEntries: const [
                LiquidDropdownMenuEntry(value: 1, label: 'One'),
                LiquidDropdownMenuEntry(value: 2, label: 'Two', enabled: false),
                LiquidDropdownMenuEntry(value: 3, label: 'Three'),
              ],
              initialSelection: 1,
              width: 220,
              selectOnly: true,
              controller: text,
              menuController: menu,
              material: _solid,
              onSelected: values.add,
            ),
            direction: TextDirection.rtl,
          ),
        );
        await tester.pumpAndSettle();
        expect(text.text, 'One');
        expect(find.byType(LiquidDropdownMenu<int>), findsOneWidget);
        expect(find.byType(LiquidSurface), findsOneWidget);
        menu.open();
        await tester.pumpAndSettle();
        Finder entry(String label) => find
            .descendant(
              of: find.byType(LiquidMenuItemButton),
              matching: find.text(label),
            )
            .hitTestable();
        await tester.tap(entry('Two'));
        await tester.pumpAndSettle();
        expect(values, isEmpty);
        expect(menu.isOpen, isTrue);
        await tester.tap(entry('Three'));
        await tester.pumpAndSettle();
        expect(values, [3]);
        expect(text.text, 'Three');
        expect(menu.isOpen, isFalse);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        text.dispose();
      }
    },
  );

  testWidgets('popup routes return typed selection or cancellation', (
    tester,
  ) async {
    final selected = <int>[];
    var opened = 0;
    var canceled = 0;
    Widget control({bool enabled = true}) => _host(
      LiquidPopupMenuButton<int>(
        tooltip: 'Options',
        material: _solid,
        enabled: enabled,
        itemBuilder: (context) => const [
          LiquidPopupMenuItem(value: 7, child: Text('Seven')),
          LiquidPopupMenuItem(value: 9, child: Text('Nine')),
        ],
        onOpened: () => opened++,
        onSelected: selected.add,
        onCanceled: () => canceled++,
      ),
    );
    await tester.pumpWidget(control());
    await tester.tap(find.byType(LiquidPopupMenuButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nine'));
    await tester.pumpAndSettle();
    expect(selected, [9]);
    expect(opened, 1);
    expect(canceled, 0);
    await tester.tap(find.byType(LiquidPopupMenuButton<int>));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(canceled, 1);
    expect(selected, [9]);
    await tester.pumpWidget(control(enabled: false));
    await tester.tap(find.byType(LiquidPopupMenuButton<int>));
    await tester.pumpAndSettle();
    expect(opened, 2);
  });

  testWidgets(
    'search anchor owns a local route, editing and async suggestions',
    (tester) async {
      final controller = LiquidSearchController();
      final lifecycle = <String>[];
      try {
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: 300,
              child: LiquidSearchAnchor.bar(
                searchController: controller,
                barHintText: 'Find place',
                isFullScreen: true,
                material: _solid,
                viewOnOpen: () => lifecycle.add('open'),
                viewOnClose: () => lifecycle.add('close'),
                suggestionsBuilder: (context, controller) async => [
                  for (final city in ['Dahab', 'Nuweiba'])
                    if (city.toLowerCase().contains(
                      controller.text.toLowerCase(),
                    ))
                      LiquidActionTarget(
                        child: Text(city),
                        onPressed: () => controller.closeView(city),
                      ),
                ],
              ),
            ),
          ),
        );
        expect(find.byType(LiquidSearchAnchor), findsOneWidget);
        await tester.tap(find.byType(EditableText));
        await tester.pumpAndSettle();
        expect(controller.isOpen, isTrue);
        final input = find.byType(EditableText).last;
        await tester.enterText(input, 'nuw');
        await tester.pumpAndSettle();
        expect(find.text('Dahab'), findsNothing);
        expect(find.text('Nuweiba'), findsOneWidget);
        await tester.tap(find.text('Nuweiba'));
        await tester.pumpAndSettle();
        expect(controller.isOpen, isFalse);
        expect(controller.text, 'Nuweiba');
        expect(lifecycle, ['open', 'close']);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );

  testWidgets('expansion tile keeps native controller and child state', (
    tester,
  ) async {
    final controller = ExpansibleController();
    final text = TextEditingController();
    final expanded = <bool>[];
    try {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 300,
            child: LiquidExpansionTile(
              controller: controller,
              maintainState: true,
              material: _solid,
              title: const Text('Advanced'),
              onExpansionChanged: expanded.add,
              children: [TextField(controller: text)],
            ),
          ),
        ),
      );
      expect(find.byType(LiquidSurface), findsOneWidget);
      expect(controller.isExpanded, isFalse);
      controller.expand();
      await tester.pumpAndSettle();
      expect(controller.isExpanded, isTrue);
      await tester.enterText(find.byType(TextField), 'retained');
      controller.collapse();
      await tester.pumpAndSettle();
      expect(controller.isExpanded, isFalse);
      controller.expand();
      await tester.pumpAndSettle();
      expect(text.text, 'retained');
      expect(find.text('retained'), findsOneWidget);
      expect(expanded, [true, false, true]);
      expect(find.byType(LiquidSurface), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      text.dispose();
    }
  });
}
