import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('LiquidSurface propagates motion and respects clipBehavior', (
    tester,
  ) async {
    LiquidMotion? observed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiquidSurface(
            motion: LiquidMotion.none,
            clipBehavior: Clip.none,
            child: Builder(
              builder: (context) {
                observed = LiquidTheme.of(context).motion;
                return const Text('Inside');
              },
            ),
          ),
        ),
      ),
    );
    expect(observed, LiquidMotion.none);
    expect(find.byType(ClipPath), findsNothing);
    expect(find.text('Inside'), findsOneWidget);
  });

  testWidgets('LiquidCard forwards clipBehavior to LiquidSurface', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LiquidCard(clipBehavior: Clip.hardEdge, child: Text('Card')),
        ),
      ),
    );
    final surface = tester.widget<LiquidSurface>(find.byType(LiquidSurface));
    expect(surface.clipBehavior, Clip.hardEdge);
  });

  testWidgets('LiquidFilledButton.tonal and tonalIcon invoke callbacks', (
    tester,
  ) async {
    var tonalCount = 0;
    var tonalIconCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              LiquidFilledButton.tonal(
                onPressed: () => tonalCount++,
                child: const Text('Tonal'),
              ),
              LiquidFilledButton.tonalIcon(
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

  testWidgets('LiquidTabBar.secondary switches LiquidTabController tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LiquidTabs(
          length: 2,
          child: Scaffold(
            body: Column(
              children: [
                LiquidTabBar.secondary(
                  tabs: [Text('Overview'), Text('Details')],
                ),
                Expanded(
                  child: LiquidTabView(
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
    'LiquidLensController drives target and glow without rebuilding child',
    (tester) async {
      final controller = LiquidLensController(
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
              child: LiquidLens.controlled(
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
