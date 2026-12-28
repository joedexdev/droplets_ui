import 'package:droplets_ui/widgets.dart' show DropletActionTarget;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_dropdown_menu.dart';
import 'package:droplets_ui/src/controls/droplet_expansion_tile.dart';
import 'package:droplets_ui/src/controls/droplet_menu_anchor.dart';
import 'package:droplets_ui/src/controls/droplet_popup_menu_button.dart';
import 'package:droplets_ui/src/controls/droplet_search_anchor.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_surface.dart';
import 'package:material_ui/material_ui.dart';

const _solid = DropletMaterial.solid(Colors.blueGrey);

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
          DropletMenuAnchor(
            controller: controller,
            childFocusNode: anchor,
            material: _solid,
            onOpen: () => lifecycle.add('open'),
            onClose: () => lifecycle.add('close'),
            menuChildren: [
              DropletMenuItemButton(
                focusNode: first,
                onPressed: () => values.add('first'),
                child: const Text('First action'),
              ),
              const DropletMenuItemButton(
                onPressed: null,
                child: Text('Unavailable action'),
              ),
              DropletMenuItemButton(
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
      expect(find.byType(DropletSurface), findsOneWidget);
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
            child: DropletPopover(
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
    final panel = find.byType(DropletSurface);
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
            DropletDropdownMenu<int>(
              dropdownMenuEntries: const [
                DropletDropdownMenuEntry(value: 1, label: 'One'),
                DropletDropdownMenuEntry(
                  value: 2,
                  label: 'Two',
                  enabled: false,
                ),
                DropletDropdownMenuEntry(value: 3, label: 'Three'),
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
        expect(find.byType(DropletDropdownMenu<int>), findsOneWidget);
        expect(find.byType(DropletSurface), findsOneWidget);
        menu.open();
        await tester.pumpAndSettle();
        Finder entry(String label) => find
            .descendant(
              of: find.byType(DropletMenuItemButton),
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
      DropletPopupMenuButton<int>(
        tooltip: 'Options',
        material: _solid,
        enabled: enabled,
        itemBuilder: (context) => const [
          DropletPopupMenuItem(value: 7, child: Text('Seven')),
          DropletPopupMenuItem(value: 9, child: Text('Nine')),
        ],
        onOpened: () => opened++,
        onSelected: selected.add,
        onCanceled: () => canceled++,
      ),
    );
    await tester.pumpWidget(control());
    await tester.tap(find.byType(DropletPopupMenuButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nine'));
    await tester.pumpAndSettle();
    expect(selected, [9]);
    expect(opened, 1);
    expect(canceled, 0);
    await tester.tap(find.byType(DropletPopupMenuButton<int>));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(canceled, 1);
    expect(selected, [9]);
    await tester.pumpWidget(control(enabled: false));
    await tester.tap(find.byType(DropletPopupMenuButton<int>));
    await tester.pumpAndSettle();
    expect(opened, 2);
  });

  testWidgets(
    'search anchor owns a local route, editing and async suggestions',
    (tester) async {
      final controller = DropletSearchController();
      final lifecycle = <String>[];
      try {
        await tester.pumpWidget(
          _host(
            SizedBox(
              width: 300,
              child: DropletSearchAnchor.bar(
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
                      DropletActionTarget(
                        child: Text(city),
                        onPressed: () => controller.closeView(city),
                      ),
                ],
              ),
            ),
          ),
        );
        expect(find.byType(DropletSearchAnchor), findsOneWidget);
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
            child: DropletExpansionTile(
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
      expect(find.byType(DropletSurface), findsOneWidget);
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
      expect(find.byType(DropletSurface), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      text.dispose();
    }
  });
}
