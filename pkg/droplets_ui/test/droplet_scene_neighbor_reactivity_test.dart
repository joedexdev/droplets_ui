import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_button_group_body.dart';

const _clear = DropletMaterial.clear;
const _warm = DropletMaterial(tint: Color(0xFFFF5500));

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

Widget _host(Widget child) => WidgetsApp(
  color: const Color(0xff181818),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  builder: (context, navigator) => MediaQuery(
    data: const MediaQueryData(devicePixelRatio: 1, disableAnimations: true),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: DropletTheme(
        data: const DropletThemeData(
          material: _clear,
          motion: DropletMotion.none,
        ),
        child: navigator!,
      ),
    ),
  ),
  home: Center(child: SizedBox(width: 360, height: 160, child: child)),
);

Widget _groupScene({
  required DropletSceneController controller,
  required bool neighbor,
}) => _host(
  DropletScene.painted(
    controller: controller,
    pixelRatio: 1,
    painter: const _SolidPainter(),
    child: Stack(
      children: [
        Positioned(
          left: 20,
          top: 48,
          child: DropletButtonGroup(
            material: _clear,
            motion: DropletMotion.none,
            children: [
              DropletButtonGroupItem(
                onPressed: () {},
                child: const SizedBox(
                  width: 56,
                  height: 36,
                  child: Center(child: Text('One')),
                ),
              ),
              DropletButtonGroupItem(
                onPressed: () {},
                child: const SizedBox(
                  width: 56,
                  height: 36,
                  child: Center(child: Text('Two')),
                ),
              ),
            ],
          ),
        ),
        if (neighbor)
          Positioned(
            left: 232,
            top: 42,
            child: DropletButton(
              onPressed: () {},
              material: _warm,
              motion: DropletMotion.none,
              child: const SizedBox(
                width: 88,
                height: 48,
                child: Center(child: Text('Tint')),
              ),
            ),
          ),
      ],
    ),
  ),
);

Widget _buttonScene({
  required DropletSceneController controller,
  required bool neighbor,
  required Key clearKey,
  DropletButtonVariant? variant,
  bool enabled = true,
}) => _host(
  DropletScene.painted(
    controller: controller,
    pixelRatio: 1,
    painter: const _SolidPainter(),
    child: Stack(
      children: [
        Positioned(
          left: 20,
          top: 48,
          child: DropletButton(
            key: clearKey,
            variant: variant,
            onPressed: enabled ? () {} : null,
            material: variant == null ? _clear : null,
            motion: DropletMotion.none,
            child: const SizedBox(
              width: 88,
              height: 48,
              child: Center(child: Text('Clear')),
            ),
          ),
        ),
        if (neighbor)
          Positioned(
            left: 232,
            top: 48,
            child: DropletButton(
              onPressed: () {},
              material: _warm,
              motion: DropletMotion.none,
              child: const SizedBox(
                width: 88,
                height: 48,
                child: Center(child: Text('Tint')),
              ),
            ),
          ),
      ],
    ),
  ),
);

Future<void> _pumpFrames(WidgetTester tester, [int count = 4]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump();
  }
}

Set<Element> _subtreeElements(Element root) {
  final result = <Element>{};
  void visit(Element element) {
    result.add(element);
    element.visitChildren(visit);
  }

  visit(root);
  return result;
}

void main() {
  for (final variant in [
    DropletButtonVariant.prominent,
    DropletButtonVariant.subtle,
  ]) {
    testWidgets(
      'disabled $variant tracks reflections as enabled state changes',
      (tester) async {
        final controller = DropletSceneController();
        addTearDown(controller.dispose);
        const key = ValueKey('disabled');
        Future<void> check(bool enabled, bool neighbor, double expected) async {
          await tester.pumpWidget(
            _buttonScene(
              controller: controller,
              neighbor: neighbor,
              clearKey: key,
              variant: variant,
              enabled: enabled,
            ),
          );
          await _pumpFrames(tester, 6);
          final lens = find.descendant(
            of: find.byKey(key),
            matching: find.byType(DropletSurface),
          );
          expect(
            tester.widget<DropletSurface>(lens).material!.optics.reflection,
            expected,
          );
        }

        await check(false, true, 1);
        await check(true, true, 0);
        await check(false, true, 1);
        await check(false, false, 0);
        await check(false, true, 1);
      },
    );
  }

  testWidgets(
    'leaf group reacts to colored sibling neighbor registration and removal',
    (tester) async {
      await tester.runAsync(() => DropletCohesionSurface.precache(_clear));
      final controller = DropletSceneController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _groupScene(controller: controller, neighbor: false),
      );
      await _pumpFrames(tester);
      expect(
        find.byKey(const ValueKey('cohesive-group-body')),
        findsOneWidget,
        reason: 'without neighbors the leaf group maps the shared frame',
      );

      await tester.pumpWidget(
        _groupScene(controller: controller, neighbor: true),
      );
      await _pumpFrames(tester, 6);
      expect(
        find.byKey(const ValueKey('native-group-backing')),
        findsOneWidget,
        reason: 'a registered colored sibling switches to the reflective lens',
      );
      expect(find.byKey(const ValueKey('cohesive-group-body')), findsNothing);
      final surface = tester.widget<DropletSurface>(
        find.descendant(
          of: find.byKey(const ValueKey('native-group-backing')),
          matching: find.byType(DropletSurface),
        ),
      );
      expect(surface.material!.optics.reflection, 1);
      expect(
        surface.material!.optics.reflectionReach,
        inInclusiveRange(24, 48),
      );

      await tester.pumpWidget(
        _groupScene(controller: controller, neighbor: false),
      );
      await _pumpFrames(tester, 6);
      expect(
        find.byKey(const ValueKey('cohesive-group-body')),
        findsOneWidget,
        reason: 'removing the only neighbor restores the shared mapped body',
      );
      expect(find.byKey(const ValueKey('native-group-backing')), findsNothing);

      // Steady-state geometry invalidation must not rebuild the group body.
      final group = tester.element(find.byType(DropletButtonGroupBody));
      var bodyBuilds = 0;
      final previous = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, _) {
        if (element == group) bodyBuilds++;
      };
      try {
        for (var i = 0; i < 20; i++) {
          controller.invalidateGeometry();
          await tester.pump();
        }
      } finally {
        debugOnRebuildDirtyWidget = previous;
      }
      expect(bodyBuilds, 0);
      // ignore: avoid_print
      print('GROUP_NEIGHBOR_STEADY_REBUILDS=$bodyBuilds notifications=20');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'clear standalone button reflects a colored sibling after post-frame report',
    (tester) async {
      final controller = DropletSceneController();
      addTearDown(controller.dispose);
      const clearKey = ValueKey('clear-button');

      await tester.pumpWidget(
        _buttonScene(
          controller: controller,
          neighbor: true,
          clearKey: clearKey,
        ),
      );
      await _pumpFrames(tester, 6);
      final clearSurface = find.descendant(
        of: find.byKey(clearKey),
        matching: find.byType(DropletSurface),
      );
      expect(clearSurface, findsOneWidget);
      var material = tester.widget<DropletSurface>(clearSurface).material!;
      expect(
        material.optics.reflection,
        1,
        reason: 'clear button must auto-reflect after the sibling registers',
      );
      final height = tester.getSize(clearSurface).height;
      expect(
        material.optics.reflectionReach,
        closeTo((height * .85).clamp(24.0, 48.0), 1e-6),
      );

      // Neighbor registrations do not add per-frame rebuilds to the clear button.
      final subtree = _subtreeElements(tester.element(find.byKey(clearKey)));
      var subtreeBuilds = 0;
      final previous = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, _) {
        if (subtree.contains(element)) subtreeBuilds++;
      };
      try {
        for (var i = 0; i < 20; i++) {
          controller.invalidateGeometry();
          await tester.pump();
        }
      } finally {
        debugOnRebuildDirtyWidget = previous;
      }
      expect(subtreeBuilds, 0);
      // ignore: avoid_print
      print('BUTTON_NEIGHBOR_STEADY_REBUILDS=$subtreeBuilds notifications=20');

      await tester.pumpWidget(
        _buttonScene(
          controller: controller,
          neighbor: false,
          clearKey: clearKey,
        ),
      );
      await _pumpFrames(tester, 4);
      material = tester.widget<DropletSurface>(clearSurface).material!;
      expect(material.optics.reflection, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
