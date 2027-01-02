import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/advanced.dart' as advanced;
import 'package:droplets_ui/diagnostics.dart' show DropletRenderDiagnostics;
import 'package:droplets_ui/droplets_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'advanced exports retain canonical type identities and real counters',
    () {
      final advanced.DropletSceneController scene = DropletSceneController();
      final advanced.DropletQualityController quality =
          DropletQualityController();
      try {
        expect(scene.captureCount, 0);
        expect(quality.quality, DropletQuality.high);
        final advanced.DropletMaterial material = DropletMaterial.clear;
        expect(material, same(advanced.DropletMaterial.clear));
        expect(
          advanced.DropletCapabilities.supportsBackdrop,
          DropletCapabilities.supportsBackdrop,
        );
        expect(
          advanced.DropletDiagnostics.enabled,
          DropletRenderDiagnostics.enabled,
        );
        final snapshot = advanced.DropletDiagnostics.snapshot();
        expect(snapshot, DropletRenderDiagnostics.snapshot());
        expect(() => snapshot['enabled'] = false, throwsUnsupportedError);
        if (advanced.DropletDiagnostics.enabled) {
          final counts = snapshot['counts']! as Map<String, Object>;
          expect(() => counts['liveResolve'] = -1, throwsUnsupportedError);
          final timers = snapshot['wallTimers']! as Map<String, Object>;
          final timer = timers['liveResolveWall']! as Map<String, Object>;
          expect(() => timer['samples'] = -1, throwsUnsupportedError);
        } else {
          expect(snapshot, {'enabled': false});
        }
      } finally {
        scene.dispose();
        quality.dispose();
      }
    },
  );

  testWidgets('icon selection is controlled, native and style-aware', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final states = WidgetStatesController();
    final focus = FocusNode();
    var presses = 0;
    const label = 'Favorite';
    Widget host({bool? selected, bool enabled = true, double? size = 30}) =>
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: DropletIconButton(
                icon: const Icon(Icons.favorite_border),
                selectedIcon: const Icon(Icons.favorite),
                isSelected: selected,
                iconSize: size,
                semanticLabel: label,
                focusNode: focus,
                statesController: states,
                material: .solid(Colors.white),
                motion: .none,
                style: DropletButtonStyle(
                  foregroundColor: WidgetStateProperty.resolveWith(
                    (values) => values.contains(WidgetState.selected)
                        ? Colors.red
                        : Colors.black,
                  ),
                ),
                onPressed: enabled ? () => presses++ : null,
              ),
            ),
          ),
        );
    final native = find.byType(DropletActionTarget);
    void checkSelection(bool? selected, {bool enabled = true}) {
      final finder = find.bySemanticsLabel(label);
      expect(finder, findsOneWidget);
      final data = tester.getSemantics(finder).getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isSelected, switch (selected) {
        true => ui.Tristate.isTrue,
        false => ui.Tristate.isFalse,
        null => ui.Tristate.none,
      });
      expect(data.hasAction(ui.SemanticsAction.tap), enabled);
      expect(states.value.contains(WidgetState.selected), selected == true);
      final shown = find.byIcon(
        selected == true ? Icons.favorite : Icons.favorite_border,
      );
      expect(shown, findsOneWidget);
      expect(IconTheme.of(tester.element(shown)).size, 30);
      expect(tester.getSize(native).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(native).height, greaterThanOrEqualTo(48));
      expect(
        tester
            .widget<DropletActionTarget>(native)
            .style
            .foregroundColor!
            .resolve(states.value),
        selected == true ? Colors.red : Colors.black,
      );
    }

    try {
      await tester.pumpWidget(host(selected: false));
      checkSelection(false);
      await tester.tap(native);
      await tester.pumpAndSettle();
      expect(presses, 1);
      checkSelection(false); // Parent has not changed the value.
      await tester.pumpWidget(host(selected: true));
      await tester.pumpAndSettle();
      checkSelection(true);
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(presses, 2);
      checkSelection(true);
      await tester.pumpWidget(host(selected: true, enabled: false));
      await tester.pumpAndSettle();
      checkSelection(true, enabled: false);
      await tester.tap(native);
      expect(presses, 2);
      await tester.pumpWidget(host(selected: null));
      await tester.pumpAndSettle();
      checkSelection(null);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      focus.dispose();
      states.dispose();
      semantics.dispose();
    }
  });

  testWidgets('iconSize precedence is style, parameter, theme, then default', (
    tester,
  ) async {
    Widget host(
      double? iconSize,
      DropletButtonStyle? style, {
      DropletButtonStyle themeIconSize = const DropletButtonStyle(
        iconSize: WidgetStatePropertyAll(26),
      ),
    }) => MaterialApp(
      home: DropletTheme(
        data: DropletThemeData(buttonStyle: themeIconSize),
        child: Center(
          child: DropletIconButton(
            icon: const Icon(Icons.add),
            iconSize: iconSize,
            style: style,
            isSelected: true,
            // No selectedIcon: retain the original glyph.
            onPressed: () {},
            material: .solid(Colors.white),
            motion: .none,
          ),
        ),
      ),
    );
    // Native ButtonStyleButton animates IconTheme with AnimatedTheme. Assert
    // the resolved target immediately, then the settled actual glyph size.
    void checkTarget(double expected) {
      final native = tester.widget<DropletActionTarget>(
        find.byType(DropletActionTarget),
      );
      expect(native.style.iconSize!.resolve({}), expected);
    }

    await tester.pumpWidget(host(null, null));
    checkTarget(26);
    expect(IconTheme.of(tester.element(find.byIcon(Icons.add))).size, 26);
    await tester.pumpWidget(host(32, null));
    checkTarget(32);
    await tester.pumpAndSettle();
    expect(IconTheme.of(tester.element(find.byIcon(Icons.add))).size, 32);
    await tester.pumpWidget(
      host(32, const DropletButtonStyle(iconSize: WidgetStatePropertyAll(36))),
    );
    checkTarget(36);
    await tester.pumpAndSettle();
    expect(IconTheme.of(tester.element(find.byIcon(Icons.add))).size, 36);
    await tester.pumpWidget(
      host(null, null, themeIconSize: const DropletButtonStyle()),
    );
    final fallback = tester.widget<DropletActionTarget>(
      find.byType(DropletActionTarget),
    );
    expect(fallback.style.iconSize, isNull);
    expect(IconTheme.of(tester.element(find.byIcon(Icons.add))).size, 24);
    expect(tester.getSize(find.byIcon(Icons.add)), const Size.square(24));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
