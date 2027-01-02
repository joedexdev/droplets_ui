import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

const _material = DropletMaterial(tint: Color(0x00FFFFFF));
Future<ui.Image> _source(WidgetTester tester) async {
  return (await tester.runAsync(() async {
    await DropletCohesionSurface.precache(_material);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(const Color(0xff37496d), BlendMode.src);
    for (var x = 0.0; x < 400; x += 12) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 4, 300),
        Paint()..color = const Color(0xffa2c8ff),
      );
    }
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(400, 300);
    } finally {
      picture.dispose();
    }
  }))!;
}

void _viewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _host(Widget child) => MaterialApp(
  theme: ThemeData(splashFactory: InkRipple.splashFactory),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('source-backed native action popup retains typed route result', (
    tester,
  ) async {
    _viewport(tester);
    final image = await _source(tester);
    final values = <int>[];
    var canceled = 0;
    final optical = find.byType(DropletCohesionSurface);
    try {
      await tester.pumpWidget(
        _host(
          DropletPopupMenuButton<int>(
            source: DropletImageSource(image),
            material: _material,
            position: DropletPopupMenuPosition.under,
            initialValue: 1,
            onSelected: values.add,
            onCanceled: () => canceled++,
            child: const Text('Options'),
            itemBuilder: (_) => const [
              DropletCheckedPopupMenuItem(
                value: 1,
                checked: true,
                child: Text('First'),
              ),
              DropletPopupMenuDivider(),
              DropletPopupMenuItem(value: 2, child: Text('Second')),
              DropletPopupMenuItem(
                value: 3,
                enabled: false,
                child: Text('Disabled'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Options'));
      await tester.pumpAndSettle();
      expect(optical, findsOneWidget);
      final g = tester.widget<DropletCohesionSurface>(optical).geometry;
      expect(g.shapes, hasLength(2));
      expect(g.smoothness, 0);
      expect(find.byType(DropletCheckedPopupMenuItem<int>), findsOneWidget);
      await tester.tap(find.text('Second'));
      await tester.pump();
      expect(values, [2]);
      expect(
        optical,
        findsOneWidget,
        reason: 'Passive body returns after route result.',
      );
      await tester.pumpAndSettle();
      expect(optical, findsNothing);
      await tester.tap(find.text('Options'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(canceled, 1);
      expect(values, [2]);
      expect(optical, findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      image.dispose();
    }
  });

  testWidgets(
    'source-backed select keeps native controller and disabled values',
    (tester) async {
      _viewport(tester);
      final image = await _source(tester);
      final menu = MenuController();
      final text = TextEditingController();
      final selected = <int?>[];
      final optical = find.byType(DropletCohesionSurface);
      try {
        await tester.pumpWidget(
          _host(
            DropletDropdownMenu<int>(
              source: DropletImageSource(image),
              material: _material,
              selectOnly: true,
              menuController: menu,
              controller: text,
              width: 220,
              initialSelection: 1,
              onSelected: selected.add,
              dropdownMenuEntries: const [
                DropletDropdownMenuEntry(value: 1, label: 'One'),
                DropletDropdownMenuEntry(
                  value: 2,
                  label: 'Two',
                  enabled: false,
                ),
                DropletDropdownMenuEntry(value: 3, label: 'Three'),
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DropletDropdownMenu<int>), findsOneWidget);
        expect(text.text, 'One');
        menu.open();
        await tester.pumpAndSettle();
        expect(optical, findsOneWidget);
        expect(
          tester.widget<DropletCohesionSurface>(optical).geometry.shapes,
          hasLength(2),
        );
        Finder row(String label) => find
            .descendant(
              of: find.byType(DropletMenuItemButton),
              matching: find.text(label),
            )
            .hitTestable();
        await tester.tap(row('Two'));
        await tester.pumpAndSettle();
        expect(selected, isEmpty);
        expect(menu.isOpen, isTrue);
        await tester.tap(row('Three'));
        await tester.pumpAndSettle();
        expect(selected, [3]);
        expect(text.text, 'Three');
        expect(menu.isOpen, isFalse);
        expect(optical, findsNothing);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        image.dispose();
        text.dispose();
      }
    },
  );

  testWidgets('source-backed MenuAnchor grows while native options stay open', (
    tester,
  ) async {
    _viewport(tester);
    final image = await _source(tester);
    final menu = MenuController();
    final focus = FocusNode();
    final checked = ValueNotifier(false);
    final optical = find.byType(DropletCohesionSurface);
    try {
      await tester.pumpWidget(
        _host(
          DropletMenuAnchor(
            source: DropletImageSource(image),
            material: _material,
            controller: menu,
            childFocusNode: focus,
            builder: (_, controller, _) => TextButton(
              focusNode: focus,
              onPressed: controller.open,
              child: const Text('Menu'),
            ),
            menuChildren: [
              ValueListenableBuilder<bool>(
                valueListenable: checked,
                builder: (_, value, _) => CheckboxMenuButton(
                  value: value,
                  closeOnActivate: false,
                  onChanged: (next) => checked.value = next ?? false,
                  child: const Text('Keep open'),
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(optical, findsOneWidget);
      expect(
        tester.widget<DropletCohesionSurface>(optical).geometry.shapes,
        hasLength(1),
      );
      await tester.tap(find.text('Keep open'));
      await tester.pumpAndSettle();
      expect(checked.value, isTrue);
      expect(menu.isOpen, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        optical,
        findsNothing,
        reason: 'Escape must skip the pointer return animation.',
      );
      await tester.pumpAndSettle();
      expect(menu.isOpen, isFalse);
      expect(optical, findsNothing);
      expect(focus.hasFocus, isTrue);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      image.dispose();
      focus.dispose();
      checked.dispose();
    }
  });
}
