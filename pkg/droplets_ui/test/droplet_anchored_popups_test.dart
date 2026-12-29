import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_anchored_unfold.dart';
import 'package:droplets_ui/src/foundation/droplet_anchored_unfold_geometry.dart';
import 'package:droplets_ui/src/controls/droplet_popup_route.dart'
    show DropletPopupPanelMarker;
import 'package:material_ui/material_ui.dart';

const _solid = DropletMaterial.solid(Color(0xFF607D8B));

Widget _host(
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  bool disableAnimations = true,
}) => MaterialApp(
  home: Scaffold(
    body: MediaQuery(
      data: MediaQueryData(
        size: const Size(800, 600),
        disableAnimations: disableAnimations,
      ),
      child: Directionality(
        textDirection: direction,
        child: SizedBox.expand(child: Stack(children: [child])),
      ),
    ),
  ),
);

void _viewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Rect _triggerRect(WidgetTester tester, Key key) =>
    tester.getRect(find.byKey(key));

Rect _panelRect(WidgetTester tester) =>
    tester.getRect(find.byType(DropletPopupPanelMarker));

void main() {
  testWidgets('popover radius aligns optical and native outlines', (
    tester,
  ) async {
    for (final radius in [26.0, 24.0, 0.0]) {
      await tester.pumpWidget(
        _host(
          DropletPopover(
            cornerRadius: radius,
            material: _solid,
            builder: (context, controller, child) => const Text('Open'),
            content: const Text('Panel'),
          ),
        ),
      );
      final unfold = tester.widget<DropletAnchoredUnfold>(
        find.byType(DropletAnchoredUnfold),
      );
      expect(unfold.panelRadius, radius);
      expect(
        (unfold.shape as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(radius),
      );
    }
    expect(
      const DropletPopover(
        builder: _radiusBuilder,
        content: Text('Panel'),
      ).cornerRadius,
      26,
    );
  });

  group('opening families', () {
    testWidgets('popover, menu anchor and popup button map every opening', (
      tester,
    ) async {
      const expected = {
        DropletPopupOpening.morph: DropletAnchoredUnfoldKind.morph,
        DropletPopupOpening.grow: DropletAnchoredUnfoldKind.grow,
        DropletPopupOpening.stretch: DropletAnchoredUnfoldKind.stretch,
      };
      for (final entry in expected.entries) {
        await tester.pumpWidget(
          _host(
            Align(
              alignment: Alignment.topLeft,
              child: DropletPopover(
                opening: entry.key,
                material: _solid,
                builder: (context, menu, child) =>
                    const SizedBox(width: 160, height: 44),
                content: const Text('Popover body'),
              ),
            ),
          ),
        );
        expect(
          tester
              .widget<DropletAnchoredUnfold>(find.byType(DropletAnchoredUnfold))
              .kind,
          entry.value,
          reason: 'DropletPopover.opening=${entry.key.name} must be used',
        );

        await tester.pumpWidget(
          _host(
            Align(
              alignment: Alignment.topLeft,
              child: DropletMenuAnchor(
                opening: entry.key,
                material: _solid,
                menuChildren: const [
                  DropletMenuItemButton(child: Text('Action')),
                ],
                builder: (context, menu, child) =>
                    const SizedBox(width: 160, height: 44),
              ),
            ),
          ),
        );
        expect(
          tester
              .widget<DropletAnchoredUnfold>(find.byType(DropletAnchoredUnfold))
              .kind,
          entry.value,
          reason: 'DropletMenuAnchor.opening=${entry.key.name} must be used',
        );

        await tester.pumpWidget(
          _host(
            Align(
              alignment: Alignment.topLeft,
              child: DropletPopupMenuButton<int>(
                opening: entry.key,
                material: _solid,
                itemBuilder: (_) => const [
                  DropletPopupMenuItem(value: 1, child: Text('One')),
                ],
                child: const SizedBox(width: 160, height: 44),
              ),
            ),
          ),
        );
        expect(
          tester
              .widget<DropletAnchoredUnfold>(find.byType(DropletAnchoredUnfold))
              .kind,
          entry.value,
          reason: 'DropletPopupMenuButton.opening=${entry.key.name}',
        );
      }

      // Existing popup position defaults are retained when opening is null.
      for (final (position, expectedKind) in [
        (DropletPopupMenuPosition.over, DropletAnchoredUnfoldKind.morph),
        (DropletPopupMenuPosition.under, DropletAnchoredUnfoldKind.stretch),
      ]) {
        await tester.pumpWidget(
          _host(
            DropletPopupMenuButton<int>(
              position: position,
              material: _solid,
              itemBuilder: (_) => const [
                DropletPopupMenuItem(value: 1, child: Text('One')),
              ],
              child: const SizedBox(width: 160, height: 44),
            ),
          ),
        );
        expect(
          tester
              .widget<DropletAnchoredUnfold>(find.byType(DropletAnchoredUnfold))
              .kind,
          expectedKind,
        );
      }
    });
  });

  group('preferred side and edge flipping', () {
    for (final (placement, side, opensAbove) in [
      (Alignment.topLeft, DropletPopupSide.bottom, false),
      (Alignment.bottomLeft, DropletPopupSide.top, true),
    ]) {
      testWidgets('popover opens on $side without room to flip', (
        tester,
      ) async {
        _viewport(tester);
        final controller = MenuController();
        const trigger = ValueKey('trigger');
        await tester.pumpWidget(
          _host(
            Align(
              alignment: placement,
              child: DropletPopover(
                controller: controller,
                material: _solid,
                preferredSide: side,
                constraints: const BoxConstraints(maxWidth: 200),
                builder: (context, menu, child) => const SizedBox(
                  key: trigger,
                  width: 160,
                  height: 44,
                  child: Center(child: Text('Open')),
                ),
                content: const SizedBox(height: 120, child: Text('Body')),
              ),
            ),
          ),
        );
        controller.open();
        await tester.pumpAndSettle();
        final anchor = _triggerRect(tester, trigger);
        final panel = _panelRect(tester);
        if (opensAbove) {
          expect(panel.bottom, closeTo(anchor.top, .01));
        } else {
          expect(panel.top, closeTo(anchor.bottom, .01));
        }
        controller.close();
        await tester.pumpAndSettle();
      });

      testWidgets('menu anchor opens on $side without room to flip', (
        tester,
      ) async {
        _viewport(tester);
        final controller = MenuController();
        const trigger = ValueKey('trigger');
        await tester.pumpWidget(
          _host(
            Align(
              alignment: placement,
              child: DropletMenuAnchor(
                controller: controller,
                material: _solid,
                preferredSide: side,
                menuChildren: const [
                  DropletMenuItemButton(child: Text('Rename')),
                  DropletMenuItemButton(child: Text('Duplicate')),
                ],
                builder: (context, menu, child) => const SizedBox(
                  key: trigger,
                  width: 160,
                  height: 44,
                  child: Center(child: Text('Open')),
                ),
              ),
            ),
          ),
        );
        controller.open();
        await tester.pumpAndSettle();
        final anchor = _triggerRect(tester, trigger);
        final panel = _panelRect(tester);
        if (opensAbove) {
          expect(panel.bottom, closeTo(anchor.top, .01));
        } else {
          expect(panel.top, closeTo(anchor.bottom, .01));
        }
        controller.close();
        await tester.pumpAndSettle();
      });
    }

    testWidgets('preferred sides flip to the opposite edge when needed', (
      tester,
    ) async {
      _viewport(tester);
      final controller = MenuController();
      const trigger = ValueKey('trigger');

      // Preferred bottom near the bottom edge flips above the trigger.
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.bottomLeft,
            child: DropletPopover(
              controller: controller,
              material: _solid,
              preferredSide: DropletPopupSide.bottom,
              constraints: const BoxConstraints(maxWidth: 200),
              builder: (context, menu, child) => const SizedBox(
                key: trigger,
                width: 160,
                height: 44,
                child: Center(child: Text('Open')),
              ),
              content: const SizedBox(height: 120, child: Text('Body')),
            ),
          ),
        ),
      );
      controller.open();
      await tester.pumpAndSettle();
      var anchor = _triggerRect(tester, trigger);
      var panel = _panelRect(tester);
      expect(panel.bottom, closeTo(anchor.top, .01));
      controller.close();
      await tester.pumpAndSettle();

      // Preferred top near the top edge flips below the trigger.
      final topController = MenuController();
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.topLeft,
            child: DropletMenuAnchor(
              controller: topController,
              material: _solid,
              preferredSide: DropletPopupSide.top,
              menuChildren: const [
                DropletMenuItemButton(child: Text('Rename')),
                DropletMenuItemButton(child: Text('Duplicate')),
              ],
              builder: (context, menu, child) => const SizedBox(
                key: trigger,
                width: 160,
                height: 44,
                child: Center(child: Text('Open')),
              ),
            ),
          ),
        ),
      );
      topController.open();
      await tester.pumpAndSettle();
      anchor = _triggerRect(tester, trigger);
      panel = _panelRect(tester);
      expect(panel.top, closeTo(anchor.bottom, .01));
      topController.close();
      await tester.pumpAndSettle();
    });

    testWidgets('popover preferredSide aligns to the start edge in RTL', (
      tester,
    ) async {
      _viewport(tester);
      final controller = MenuController();
      const trigger = ValueKey('trigger');
      await tester.pumpWidget(
        _host(
          direction: TextDirection.rtl,
          Align(
            alignment: Alignment.topRight,
            child: DropletPopover(
              controller: controller,
              material: _solid,
              preferredSide: DropletPopupSide.bottom,
              constraints: const BoxConstraints(maxWidth: 200),
              builder: (context, menu, child) => const SizedBox(
                key: trigger,
                width: 160,
                height: 44,
                child: Center(child: Text('Open')),
              ),
              content: const SizedBox(height: 60, child: Text('Body')),
            ),
          ),
        ),
      );
      controller.open();
      await tester.pumpAndSettle();
      final anchor = _triggerRect(tester, trigger);
      final panel = _panelRect(tester);
      expect(panel.top, closeTo(anchor.bottom, .01));
      expect(panel.right, closeTo(anchor.right, .01));
      controller.close();
      await tester.pumpAndSettle();
    });

    testWidgets('popup route preferredSide places and flips a typed menu', (
      tester,
    ) async {
      _viewport(tester);
      const trigger = ValueKey('trigger');
      final picked = <int>[];
      Future<void> pumpMenu({
        required Alignment alignment,
        required DropletPopupSide side,
      }) => tester.pumpWidget(
        _host(
          Align(
            alignment: alignment,
            child: DropletPopupMenuButton<int>(
              material: _solid,
              preferredSide: side,
              onSelected: picked.add,
              itemBuilder: (_) => const [
                DropletPopupMenuItem(value: 1, child: Text('First')),
                DropletPopupMenuItem(value: 2, child: Text('Second')),
              ],
              child: const SizedBox(
                key: trigger,
                width: 160,
                height: 44,
                child: Center(child: Text('Open menu')),
              ),
            ),
          ),
        ),
      );

      await pumpMenu(
        alignment: Alignment.topLeft,
        side: DropletPopupSide.bottom,
      );
      await tester.tap(find.byKey(trigger));
      await tester.pumpAndSettle();
      var anchor = _triggerRect(tester, trigger);
      var panel = _panelRect(tester);
      expect(panel.top, closeTo(anchor.bottom, .01));
      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();
      expect(picked, [2]);

      await pumpMenu(
        alignment: Alignment.bottomLeft,
        side: DropletPopupSide.top,
      );
      await tester.tap(find.byKey(trigger));
      await tester.pumpAndSettle();
      anchor = _triggerRect(tester, trigger);
      panel = _panelRect(tester);
      expect(panel.bottom, closeTo(anchor.top, .01));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      // Preferred top near the top flips below; preferred bottom near the
      // bottom flips above.
      await pumpMenu(alignment: Alignment.topLeft, side: DropletPopupSide.top);
      await tester.tap(find.byKey(trigger));
      await tester.pumpAndSettle();
      anchor = _triggerRect(tester, trigger);
      panel = _panelRect(tester);
      expect(panel.top, closeTo(anchor.bottom, .01));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await pumpMenu(
        alignment: Alignment.bottomLeft,
        side: DropletPopupSide.bottom,
      );
      await tester.tap(find.byKey(trigger));
      await tester.pumpAndSettle();
      anchor = _triggerRect(tester, trigger);
      panel = _panelRect(tester);
      expect(panel.bottom, closeTo(anchor.top, .01));
      await tester.tap(find.text('First'));
      await tester.pumpAndSettle();
      expect(picked, [2, 1]);
      expect(tester.takeException(), isNull);
    });
    testWidgets('route flip keeps the outward offset gap on the new edge', (
      tester,
    ) async {
      _viewport(tester);
      const trigger = ValueKey('trigger');
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.topLeft,
            child: DropletPopupMenuButton<int>(
              material: _solid,
              preferredSide: DropletPopupSide.top,
              offset: const Offset(0, -8),
              itemBuilder: (_) => const [
                DropletPopupMenuItem(value: 1, child: Text('One')),
              ],
              child: const SizedBox(
                key: trigger,
                width: 160,
                height: 44,
                child: Center(child: Text('Open')),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(trigger));
      await tester.pumpAndSettle();
      final anchor = _triggerRect(tester, trigger);
      final panel = _panelRect(tester);
      expect(panel.top, closeTo(anchor.bottom + 8, .01));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('width matching', () {
    testWidgets('popover matchWidth uses the trigger width exactly', (
      tester,
    ) async {
      _viewport(tester);
      final controller = MenuController();
      const trigger = ValueKey('trigger');
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.topLeft,
            child: DropletPopover(
              controller: controller,
              material: _solid,
              matchWidth: true,
              constraints: const BoxConstraints(maxWidth: 320),
              builder: (context, menu, child) => const SizedBox(
                key: trigger,
                width: 236,
                height: 44,
                child: Center(child: Text('Open')),
              ),
              content: const Text('Short'),
            ),
          ),
        ),
      );
      controller.open();
      await tester.pumpAndSettle();
      final anchor = _triggerRect(tester, trigger);
      final panel = _panelRect(tester);
      expect(panel.width, closeTo(anchor.width, .01));
      expect(panel.width, closeTo(236, .01));
      controller.close();
      await tester.pumpAndSettle();
    });

    testWidgets('menu anchor matchWidth uses the trigger width exactly', (
      tester,
    ) async {
      _viewport(tester);
      final controller = MenuController();
      const trigger = ValueKey('trigger');
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.topLeft,
            child: DropletMenuAnchor(
              controller: controller,
              material: _solid,
              matchWidth: true,
              menuChildren: const [DropletMenuItemButton(child: Text('Go'))],
              builder: (context, menu, child) => const SizedBox(
                key: trigger,
                width: 184,
                height: 44,
                child: Center(child: Text('Open')),
              ),
            ),
          ),
        ),
      );
      controller.open();
      await tester.pumpAndSettle();
      final anchor = _triggerRect(tester, trigger);
      final panel = _panelRect(tester);
      expect(panel.width, closeTo(anchor.width, .01));
      expect(panel.width, closeTo(184, .01));
      controller.close();
      await tester.pumpAndSettle();
    });

    testWidgets('popup route matchWidth overrides default width limits', (
      tester,
    ) async {
      _viewport(tester);
      const trigger = ValueKey('trigger');
      await tester.pumpWidget(
        _host(
          Align(
            alignment: Alignment.topLeft,
            child: DropletPopupMenuButton<int>(
              material: _solid,
              matchWidth: true,
              itemBuilder: (_) => const [
                DropletPopupMenuItem(value: 1, child: Text('One')),
              ],
              child: const SizedBox(
                key: trigger,
                width: 360,
                height: 44,
                child: Center(child: Text('Open')),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(trigger));
      await tester.pumpAndSettle();
      final anchor = _triggerRect(tester, trigger);
      final panel = _panelRect(tester);
      expect(panel.width, closeTo(anchor.width, .01));
      expect(panel.width, closeTo(360, .01));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    });
  });

  testWidgets(
    'typed popup selection restores focus and composes animated label text',
    (tester) async {
      _viewport(tester);
      const trigger = ValueKey('trigger');
      var selected = 0;
      var canceled = 0;
      late StateSetter setHostState;
      await tester.pumpWidget(
        _host(
          disableAnimations: false,
          Align(
            alignment: Alignment.topLeft,
            child: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return DropletPopupMenuButton<String>(
                  material: _solid,
                  initialValue: 'Draft',
                  onSelected: (value) {
                    selected++;
                    setHostState(() {});
                  },
                  onCanceled: () => canceled++,
                  itemBuilder: (_) => const [
                    DropletPopupMenuItem(value: 'Draft', child: Text('Draft')),
                    DropletPopupMenuItem(
                      value: 'Published',
                      child: Text('Published'),
                    ),
                  ],
                  child: SizedBox(
                    key: trigger,
                    width: 180,
                    height: 44,
                    child: Center(
                      child: DropletAnimatedSwap(
                        child: Text(
                          selected == 0 ? 'Draft' : 'Published',
                          key: ValueKey(selected),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(trigger));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Published'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(selected, 1);
      expect(canceled, 0);
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      expect(
        find.descendant(
          of: find.byKey(trigger),
          matching: find.text('Published'),
        ),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byKey(trigger), matching: find.text('Draft')),
        findsNothing,
      );

      // Escape cancels without selecting and returns focus to the trigger.
      await tester.tap(find.byKey(trigger));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(canceled, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Draft'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Draft'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('popover trigger text composition survives selection and close', (
    tester,
  ) async {
    _viewport(tester);
    final controller = MenuController();
    const trigger = ValueKey('trigger');
    var picked = 'Remind me';
    late StateSetter setHostState;
    await tester.pumpWidget(
      _host(
        disableAnimations: false,
        Align(
          alignment: Alignment.topLeft,
          child: StatefulBuilder(
            builder: (context, setState) {
              setHostState = setState;
              return DropletPopover(
                controller: controller,
                material: _solid,
                constraints: const BoxConstraints(maxWidth: 220),
                builder: (context, menu, child) => SizedBox(
                  key: trigger,
                  width: 180,
                  height: 44,
                  child: Center(
                    child: DropletAnimatedSwap(
                      child: Text(picked, key: ValueKey(picked)),
                    ),
                  ),
                ),
                content: DropletMenuItemButton(
                  onPressed: () {
                    setHostState(() => picked = 'Tomorrow morning');
                    controller.close();
                  },
                  child: const Text('Tomorrow morning'),
                ),
              );
            },
          ),
        ),
      ),
    );
    controller.open();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomorrow morning'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.isOpen, isFalse);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(trigger),
        matching: find.text('Tomorrow morning'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(trigger),
        matching: find.text('Remind me'),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}

Widget _radiusBuilder(
  BuildContext context,
  MenuController controller,
  Widget? child,
) => const Text('Open');
