import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('DropletSurface propagates motion and respects clipBehavior', (
    tester,
  ) async {
    DropletMotion? observed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DropletSurface(
            motion: DropletMotion.none,
            clipBehavior: Clip.none,
            child: Builder(
              builder: (context) {
                observed = DropletTheme.of(context).motion;
                return const Text('Inside');
              },
            ),
          ),
        ),
      ),
    );
    expect(observed, DropletMotion.none);
    expect(find.byType(ClipPath), findsNothing);
    expect(find.text('Inside'), findsOneWidget);
  });

  testWidgets('DropletCard forwards clipBehavior to DropletSurface', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DropletCard(clipBehavior: Clip.hardEdge, child: Text('Card')),
        ),
      ),
    );
    final surface = tester.widget<DropletSurface>(find.byType(DropletSurface));
    expect(surface.clipBehavior, Clip.hardEdge);
  });

  testWidgets('DropletFilledButton.tonal and tonalIcon invoke callbacks', (
    tester,
  ) async {
    var tonalCount = 0;
    var tonalIconCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              DropletFilledButton.tonal(
                onPressed: () => tonalCount++,
                child: const Text('Tonal'),
              ),
              DropletFilledButton.tonalIcon(
                onPressed: () => tonalIconCount++,
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Tonal'));
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(tonalCount, 1);
    expect(tonalIconCount, 1);
  });

  testWidgets('DropletTabBar.secondary switches DropletTabController tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: DropletTabs(
          length: 2,
          child: Scaffold(
            body: Column(
              children: [
                DropletTabBar.secondary(
                  tabs: [Text('Overview'), Text('Details')],
                ),
                Expanded(
                  child: DropletTabView(
                    children: [Text('Tab 1'), Text('Tab 2')],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('Tab 1'), findsOneWidget);
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    expect(find.text('Tab 2'), findsOneWidget);
  });

  testWidgets(
    'DropletLensController drives target and glow without rebuilding child',
    (tester) async {
      final controller = DropletLensController(
        target: const Rect.fromLTWH(0, 0, 80, 40),
      );
      addTearDown(controller.dispose);
      var childBuilds = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 240,
              height: 80,
              child: DropletAnimatedLens<dynamic>.controlled(
                controller: controller,
                child: Builder(
                  builder: (_) {
                    childBuilds++;
                    return const SizedBox.expand();
                  },
                ),
              ),
            ),
          ),
        ),
      );
      expect(childBuilds, 1);
      controller.moveTo(const Rect.fromLTWH(120, 0, 80, 40), pressed: true);
      controller.pulseGlow();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      // Lens spring animation must not rebuild the child widget subtree.
      expect(childBuilds, 1);
      controller.pressed = false;
      await tester.pumpAndSettle();
      expect(childBuilds, 1);
    },
  );
}
