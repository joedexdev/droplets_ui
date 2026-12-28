import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

Finder get _paint =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == '_SwapPaint');
dynamic _swap(WidgetTester tester) => tester.widget(_paint.first);

void main() {
  testWidgets(
    'label changes are paint-only, staggered and retain native input',
    (tester) async {
      var text = 'Save';
      var activations = 0;
      final focus = FocusNode();
      addTearDown(focus.dispose);
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (context, set) {
                  update = set;
                  return DropletButton(
                    material: const DropletMaterial.solid(Colors.white),
                    focusNode: focus,
                    onPressed: () => set(() {
                      activations++;
                      text = 'Done';
                    }),
                    child: Text(text),
                  );
                },
              ),
            ),
          ),
        ),
      );
      expect(_swap(tester).animation.value, 1);
      final original = tester.element(find.text('Save'));
      final native = tester.element(find.byType(DropletActionTarget));
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(activations, 1);
      expect(find.text('Done'), findsOneWidget);
      expect(tester.element(find.text('Done')), same(original));
      expect(tester.element(find.byType(DropletActionTarget)), same(native));
      expect(focus.hasFocus, isTrue);
      expect(_swap(tester).baseMs, 400);
      expect(_swap(tester).letters, 4);
      expect(_swap(tester).animation.value, 0);
      await tester.pump(const Duration(milliseconds: 100));
      final progress = _swap(tester).animation.value as double;
      expect(progress, closeTo(100 / 430, .001));
      update(() {}); // The same visible label is not a new transition.
      await tester.pump();
      expect(_swap(tester).animation.value, progress);
      update(() => text = 'Next');
      await tester.pump();
      expect(_swap(tester).animation.value, 0);
      expect(find.text('Next'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(_swap(tester).animation.value, 1);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'quick and reduced motion preserve the label and skip idle work',
    (tester) async {
      Widget host(
        String text, {
        DropletMotion motion = DropletMotion.quick,
        bool reduced = false,
      }) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: DropletButton(
                onPressed: () {},
                material: const DropletMaterial.solid(Colors.white),
                motion: motion,
                child: Text(text),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(host('One'));
      await tester.pumpWidget(host('Two'));
      expect(_swap(tester).baseMs, 250);
      expect(_swap(tester).letters, 3);
      await tester.pumpAndSettle();
      await tester.pumpWidget(host('Two', reduced: true));
      await tester.pumpWidget(host('Three', reduced: true));
      expect(_swap(tester).baseMs, 150);
      expect(_swap(tester).letters, 0);
      expect(_swap(tester).reduced, isTrue);
      await tester.pumpAndSettle();
      await tester.pumpWidget(host('Four', motion: DropletMotion.none));
      expect(_swap(tester).animation.value, 1);
      // The button's pre-existing geometry ticker processes its motion-policy
      // change on the next frame. The label itself must already be snapped.
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.binding.transientCallbackCount, 0);
    },
  );
}
