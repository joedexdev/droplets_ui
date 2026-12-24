// Public entry-point fixture: no src imports, scene, diagnostics, GPU plugin
// or renderer initialization. The pinned SDK moved Material to material_ui.
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('public typed theme and native state style precedence', (
    tester,
  ) async {
    const general = LiquidMaterial.solid(Colors.blue);
    const component = LiquidMaterial.solid(Colors.green);
    const explicit = LiquidMaterial.solid(Colors.red);
    const EdgeInsets inset = .all(16);
    const LiquidButtonStyle style = .new(
      padding: WidgetStatePropertyAll(inset),
      foregroundColor: WidgetStatePropertyAll(Colors.orange),
    );
    final states = WidgetStatesController();
    final themedStyle = LiquidButtonStyle(
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      foregroundColor: const WidgetStatePropertyAll(Colors.purple),
      overlayColor: WidgetStateProperty.resolveWith<Color?>(
        (values) => values.contains(WidgetState.pressed)
            ? Colors.yellow
            : Colors.transparent,
      ),
    );
    final theme = LiquidThemeData(
      material: general,
      buttonMaterial: component,
      motion: .none,
      quality: .auto,
      buttonStyle: themedStyle,
    );
    final second = theme.copyWith(material: explicit, quality: .high);
    expect(LiquidThemeData.lerp(theme, second, 0), same(theme));
    expect(LiquidThemeData.lerp(theme, second, 1), same(second));
    final middle = LiquidThemeData.lerp(theme, second, .5);
    expect(middle.material.tint, Color.lerp(general.tint, explicit.tint, .5));
    // Color.lerp produces a Color, not its input MaterialColor swatch.
    // Flutter Color equality includes runtimeType; interpolation promises
    // equivalent optical values, not preservation of palette metadata.
    final interpolatedComponent = middle.buttonMaterial!;
    expect(interpolatedComponent.tint.a, component.tint.a);
    expect(interpolatedComponent.tint.r, component.tint.r);
    expect(interpolatedComponent.tint.g, component.tint.g);
    expect(interpolatedComponent.tint.b, component.tint.b);
    expect(interpolatedComponent.tint.colorSpace, component.tint.colorSpace);
    expect(interpolatedComponent.blurSigma, component.blurSigma);
    expect(interpolatedComponent.optics, component.optics);
    expect(interpolatedComponent.isSolid, component.isSolid);
    expect(middle.quality, LiquidQuality.high);
    final firstKey = const Key('explicit');
    final secondKey = const Key('component');
    LiquidSurface surfaceFor(Key key) => tester.widget<LiquidSurface>(
      find.descendant(
        of: find.byKey(key),
        matching: find.byType(LiquidSurface),
      ),
    );
    var presses = 0;
    try {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => LiquidTheme(data: theme, child: child!),
          home: Scaffold(
            body: Column(
              children: [
                LiquidButton.icon(
                  key: firstKey,
                  material: explicit,
                  style: style,
                  statesController: states,
                  onPressed: () => presses++,
                  icon: const Icon(Icons.save),
                  label: const Text('Save'),
                ),
                LiquidOutlinedButton.icon(
                  key: secondKey,
                  onPressed: () {},
                  icon: const Icon(Icons.edit),
                  label: const Text('Edit'),
                ),
                LiquidTheme(
                  data: const LiquidThemeData(
                    material: general,
                    motion: LiquidMotion.none,
                    quality: LiquidQuality.auto,
                  ),
                  child: LiquidTextButton.icon(
                    // Text variant uses transparent material when idle.
                    // This explicit nested general surface is tested below.
                    onPressed: () {},
                    icon: const Icon(Icons.add),
                    label: const Text('Add'),
                  ),
                ),
                const LiquidTheme(
                  data: LiquidThemeData(material: general, motion: .none),
                  child: LiquidButton(
                    key: Key('general-button'),
                    onPressed: null,
                    child: Text('Unavailable'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(surfaceFor(firstKey).material, explicit);
      expect(surfaceFor(secondKey).material, component);
      expect(surfaceFor(const Key('general-button')).material, general);
      expect(find.text('Add'), findsOneWidget);
      final native = find.descendant(
        of: find.byKey(firstKey),
        matching: find.byType(LiquidActionTarget),
      );
      final resolved = tester.widget<LiquidActionTarget>(native).style;
      expect(resolved.foregroundColor!.resolve({}), Colors.orange);
      expect(resolved.padding!.resolve({}), inset);
      expect(resolved.shape!.resolve({}), const StadiumBorder());
      final pointer = await tester.startGesture(tester.getCenter(native));
      try {
        await tester.pump(const Duration(milliseconds: 150));
        expect(states.value, contains(WidgetState.pressed));
        expect(resolved.overlayColor!.resolve(states.value), Colors.yellow);
      } finally {
        await pointer.up();
        await tester.pumpAndSettle();
      }
      expect(presses, 1);
      expect(states.value, isNot(contains(WidgetState.pressed)));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      // The caller's controller must remain usable after the entire
      // consumer subtree (including the native LiquidActionTarget) is removed.
      var notifications = 0;
      states.addListener(() => notifications++);
      states.update(WidgetState.selected, true);
      expect(states.value, contains(WidgetState.selected));
      expect(notifications, 1);
      states.dispose();
    }
  });

  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets('Arabic RTL scale $scale: independent native action bounds', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final firstFocus = FocusNode();
      final secondFocus = FocusNode();
      final activations = <String>[];
      const firstLabel = 'حفظ';
      const secondLabel = 'إلغاء';
      const disabledLabel = 'غير متاح';
      try {
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
                highContrast: true,
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
            ),
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 340,
                  child: FocusTraversalGroup(
                    policy: OrderedTraversalPolicy(),
                    child: Column(
                      mainAxisSize: .min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FocusTraversalOrder(
                          order: const NumericFocusOrder(1),
                          child: LiquidButton(
                            focusNode: firstFocus,
                            semanticLabel: firstLabel,
                            material: .clear,
                            motion: .elastic,
                            onPressed: () => activations.add(firstLabel),
                            child: const Text(firstLabel),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FocusTraversalOrder(
                          order: const NumericFocusOrder(2),
                          child: LiquidOutlinedButton(
                            focusNode: secondFocus,
                            semanticLabel: secondLabel,
                            onPressed: () => activations.add(secondLabel),
                            child: const Text(secondLabel),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const LiquidFilledButton(
                          semanticLabel: disabledLabel,
                          onPressed: null,
                          child: Text(disabledLabel),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final rects = <Rect>[];
        for (final label in [firstLabel, secondLabel, disabledLabel]) {
          final finder = find.bySemanticsLabel(label);
          expect(finder, findsOneWidget, reason: 'one semantic label: $label');
          final node = tester.getSemantics(finder);
          final data = node.getSemanticsData();
          expect(data.flagsCollection.isButton, isTrue);
          final enabled = label != disabledLabel;
          expect(
            data.flagsCollection.isEnabled,
            enabled ? ui.Tristate.isTrue : ui.Tristate.isFalse,
          );
          expect(data.hasAction(ui.SemanticsAction.tap), enabled);
          expect(node.rect.width, greaterThanOrEqualTo(48));
          expect(node.rect.height, greaterThanOrEqualTo(48));
          final text = find.text(label);
          final button = find.ancestor(
            of: text,
            matching: find.byType(LiquidActionTarget),
          );
          final rect = tester.getRect(button);
          expect(rect.width, greaterThanOrEqualTo(48));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.contains(tester.getTopLeft(text)), isTrue);
          expect(
            rect.inflate(.01).contains(tester.getBottomRight(text)),
            isTrue,
          );
          for (final previous in rects) {
            expect(previous.overlaps(rect), isFalse);
          }
          rects.add(rect);
        }
        // Real edge hits (not direct callbacks) must activate exactly one
        // native action and leave the disabled action inactive.
        for (final rect in rects) {
          await tester.tapAt(rect.topLeft + const Offset(4, 4));
          await tester.pumpAndSettle();
        }
        expect(activations, [firstLabel, secondLabel]);
        firstFocus.requestFocus();
        await tester.pump();
        expect(firstFocus.hasPrimaryFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(secondFocus.hasPrimaryFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(activations, [firstLabel, secondLabel, secondLabel]);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        firstFocus.dispose();
        secondFocus.dispose();
        semantics.dispose();
      }
    });
  }
}
