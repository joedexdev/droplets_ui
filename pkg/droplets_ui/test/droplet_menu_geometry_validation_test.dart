import 'dart:ui' show SemanticsRole;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_optical_submenu.dart';

class _SolidPainter extends CustomPainter {
  const _SolidPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF224466),
    );
  }

  @override
  bool shouldRepaint(_SolidPainter oldDelegate) => false;
}

Widget _host(Widget child, {bool rtl = false}) => WidgetsApp(
  color: const Color(0xff181818),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  builder: (context, navigator) => MediaQuery(
    data: const MediaQueryData(devicePixelRatio: 1),
    child: Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: DropletTheme(data: const DropletThemeData(), child: navigator!),
    ),
  ),
  home: Center(child: child),
);

Future<void> _pumpFrames(WidgetTester tester, [int count = 8]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump();
  }
}

void main() {
  testWidgets('dropdown preserves caller panelAlignment placement', (
    tester,
  ) async {
    final menu = MenuController();
    const entries = [
      DropletDropdownMenuEntry(value: 1, label: 'Alpha'),
      DropletDropdownMenuEntry(value: 2, label: 'Beta'),
    ];
    await tester.pumpWidget(
      _host(
        DropletDropdownMenu<int>(
          width: 160,
          selectOnly: true,
          menuController: menu,
          dropdownMenuEntries: entries,
          menuStyle: const DropletMenuStyle(
            alignment: Alignment.bottomCenter,
            panelAlignment: Alignment.topCenter,
            constraints: BoxConstraints.tightFor(width: 240),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final trigger = tester.getRect(find.byType(DropletDropdownMenu<int>));

    menu.open();
    await tester.pumpAndSettle();
    expect(menu.isOpen, isTrue);
    final row = find
        .ancestor(
          of: find.text('Alpha'),
          matching: find.byType(DropletMenuItemButton),
        )
        .first;
    final panelRow = tester.getRect(row);
    expect(
      panelRow.center.dx,
      closeTo(trigger.center.dx, 0.5),
      reason:
          'panelAlignment: topCenter centers the 240px panel on the trigger',
    );
    expect(panelRow.top, greaterThan(trigger.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('optical submenu rejects perspective transforms fail-closed', (
    tester,
  ) async {
    final material = DropletOpticalSubmenu.referenceMaterial(Brightness.light);
    await tester.runAsync(
      () => DropletSurface.precache(material, explicitSource: true),
    );
    const cardKey = ValueKey('submenu-radial-card');

    Future<void> openSubmenu(Matrix4 transform) async {
      await tester.pumpWidget(
        _host(
          Transform(
            transform: transform,
            child: SizedBox(
              width: 480,
              height: 300,
              child: DropletScene.painted(
                pixelRatio: 1,
                painter: const _SolidPainter(),
                child: Align(
                  alignment: const Alignment(-0.8, -0.7),
                  child: SizedBox(
                    width: 140,
                    height: 40,
                    child: Semantics(
                      role: SemanticsRole.menu,
                      explicitChildNodes: true,
                      child: DropletOpticalSubmenu(
                        material: material,
                        onOpen: () {},
                        menuChildren: const [
                          DropletMenuItemButton(child: Text('Archive')),
                        ],
                        child: const Text('Move to'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _pumpFrames(tester);
      await tester.tap(find.text('Move to'));
      await _pumpFrames(tester, 12);
    }

    // A pure 2D host still maps the radial card normally.
    await openSubmenu(Matrix4.identity());
    expect(find.byKey(cardKey), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpFrames(tester);

    final perspective = Matrix4.identity()
      ..setEntry(3, 2, 0.001)
      ..setEntry(3, 3, 1.0);
    await openSubmenu(perspective);
    expect(
      find.byKey(cardKey),
      findsNothing,
      reason: 'a perspective ancestor must not sample an unscaled scene rect',
    );
    expect(tester.takeException(), isNull);
  });
}
