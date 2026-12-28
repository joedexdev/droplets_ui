import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

void main() {
  testWidgets('hover and press retarget independently after settling', (
    tester,
  ) async {
    const label = ValueKey(123);
    final states = WidgetStatesController();
    addTearDown(states.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: DropletButton(
            statesController: states,
            onPressed: () {},
            material: const DropletMaterial.solid(Color(0xffffffff)),
            child: const SizedBox(key: label, width: 60, height: 24),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final (state, value, target) in [
      (WidgetState.hovered, true, 1.04),
      (WidgetState.pressed, true, 1.08),
      (WidgetState.pressed, false, 1.04),
      (WidgetState.hovered, false, 1.0),
    ]) {
      expect(tester.binding.transientCallbackCount, 0);
      states.update(state, value);

      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      final box = tester.renderObject<RenderBox>(find.byKey(label));
      expect(
        box.getTransformTo(null).storage[0],
        closeTo(target, .002),
        reason: '$state must retarget independently when set to $value',
      );
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'shed lighting keeps a button interactive and restores on recovery',
    (tester) async {
      final policy = DropletQualityController(
        shedEffectsFirst: true,
        windowSize: 5,
        downWindows: 1,
        upWindows: 1,
      );
      addTearDown(policy.dispose);
      var count = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DropletAdaptiveQuality(
            controller: policy,
            observeFrames: false,
            child: Center(
              child: DropletButton(
                onPressed: () => count++,
                material: DropletMaterial.clear,
                child: const Text('Push'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      DropletPressLight? lighting() => tester
          .widget<DropletSurface>(find.byType(DropletSurface))
          .material!
          .optics
          .pressLight;
      expect(lighting(), isNotNull);
      for (var i = 0; i < 10; i++) {
        policy.recordFrame(Duration.zero, const Duration(milliseconds: 25));
      }
      await tester.pump();
      expect(lighting(), isNull);
      await tester.tap(find.text('Push'));
      await tester.pumpAndSettle();
      expect(count, 1);
      for (var i = 0; i < 5; i++) {
        policy.recordFrame(Duration.zero, const Duration(milliseconds: 1));
      }
      await tester.pump();
      expect(lighting(), isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
