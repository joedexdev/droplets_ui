import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/catalog_demos/reference_button_stage.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/date_reel_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/dialog_alert_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/dialog_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/dialog_stack_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/dropdown_menu_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/dropdown_menu_group_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/dropdown_menu_stretch_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/input_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/menu_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/menu_options_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/menu_sides_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/button_group_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/button_group_split_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/select_basic_demo.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child, double width) => MaterialApp(
  theme: ThemeData(fontFamily: 'Geist', useMaterial3: true),
  home: Scaffold(
    body: SingleChildScrollView(
      child: Center(
        child: SizedBox(
          width: width,
          child: Center(child: child),
        ),
      ),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Geist')
      ..addFont(rootBundle.load('assets/fonts/Geist.ttf'));
    await loader.load();
  });

  // The expanded audit recorded 758/325px outer widths. Subtract the
  // corresponding two 48/24px insets to exercise the actual demo bounds.
  for (final width in [662.0, 277.0]) {
    testWidgets('source-authored inner compositions at ${width}px', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width + 100, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final (demo, height) in <(Widget, double)>[
        (const ButtonGroupBasicDemo(), 288),
        (const DateReelBasicDemo(), 416),
        (const DialogAlertDemo(), 352),
        (const DialogBasicDemo(), 352),
        (const DialogStackDemo(), 352),
        (const DropdownMenuBasicDemo(), 384),
        (const DropdownMenuStretchDemo(), 464),
        (const DropdownMenuGroupDemo(), 288),
        (const InputBasicDemo(), 384),
        (const MenuBasicDemo(), 416),
        (const MenuOptionsDemo(), 512),
        (const MenuSidesDemo(), 544),
        (const SelectBasicDemo(), 384),
      ]) {
        await tester.pumpWidget(_host(demo, width));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${demo.runtimeType}');
        final stage = find.byType(ReferenceButtonStage);
        final size = tester.getSize(stage);
        expect(size.height, closeTo(height, .1), reason: '${demo.runtimeType}');
        expect(size.width, lessThanOrEqualTo(width));
        debugPrint('${demo.runtimeType} available=$width stage=$size');
        if (demo is DateReelBasicDemo) {
          final reels = LiquidDateReelField.values
              .map(
                (field) => tester.getRect(
                  find.byKey(ValueKey('liquid-date-reel-drum-${field.name}')),
                ),
              )
              .toList();
          for (final rect in reels) {
            expect(rect.top, closeTo(reels.first.top, .1));
            expect(rect.height, closeTo(241.92, .1));
          }
          expect(
            reels.map((r) => r.width).reduce((a, b) => a + b),
            lessThanOrEqualTo(width),
          );
        }
      }

      await tester.pumpWidget(_host(const ButtonGroupSplitDemo(), width));
      await tester.pumpAndSettle();
      final split = tester.getSize(find.byType(ButtonGroupSplitDemo));
      debugPrint('ButtonGroupSplitDemo available=$width intrinsic=$split');
      expect(find.byType(ReferenceButtonStage), findsNothing);
      expect(split.height, closeTo(width > 400 ? 136 : 304, 1));
      expect(tester.takeException(), isNull);
      final groups = find.byType(LiquidButtonGroup);
      expect(groups, findsNWidgets(5));
      final bounds = List.generate(5, (i) => tester.getRect(groups.at(i)));
      const heights = [48.0, 48.0, 32.0, 40.0, 48.0];
      for (var i = 0; i < bounds.length; i++) {
        expect(bounds[i].height, closeTo(heights[i], .1));
        expect(bounds[i].width, lessThanOrEqualTo(width));
      }
      if (width > 400) {
        expect(bounds[1].center.dy, closeTo(bounds[0].center.dy, .1));
        for (final rect in bounds.skip(3)) {
          expect(rect.center.dy, closeTo(bounds[2].center.dy, .1));
        }
        expect(bounds[4].top - bounds[0].bottom, closeTo(40, .1));
      } else {
        expect(bounds[1].top - bounds[0].bottom, closeTo(16, .1));
        expect(bounds[2].top - bounds[1].bottom, closeTo(40, .1));
        expect(bounds[3].top - bounds[2].bottom, closeTo(16, .1));
        expect(bounds[4].top - bounds[3].bottom, closeTo(16, .1));
      }
    });
  }

  testWidgets(
    'narrow dialog retains actions and fixed composition after close',
    (tester) async {
      await tester.pumpWidget(_host(const DialogStackDemo(), 277));
      await tester.pumpAndSettle();
      final stage = find.byType(ReferenceButtonStage);
      final before = tester.getRect(stage);
      await tester.tap(find.text('Close Draft'));
      await tester.pumpAndSettle();
      expect(find.text('Cancel'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.getRect(stage), before);
      expect(find.text('Close Draft'), findsOneWidget);
    },
  );

  testWidgets('group action feedback does not resize or shift the toolbar', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const ButtonGroupBasicDemo(), 662));
    await tester.pumpAndSettle();
    final stage = find.byType(ReferenceButtonStage);
    final archive = find.byWidgetPredicate(
      (widget) =>
          widget is LiquidButtonGroupItem && widget.semanticLabel == 'Archive',
    );
    final before = tester.getRect(stage);
    final trigger = tester.getRect(archive);
    await tester.tap(archive);
    await tester.pumpAndSettle();
    expect(find.text('Archived'), findsOneWidget);
    expect(tester.getRect(stage), before);
    expect(tester.getRect(archive), trigger);
  });

  testWidgets(
    'message More opens the local native route after toolbar mouse actions',
    (tester) async {
      // Match the source33 desktop-light reduced-motion input transport.
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Geist', useMaterial3: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const Scaffold(
            body: Center(
              child: SizedBox(width: 662, child: ButtonGroupBasicDemo()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Finder item(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is LiquidButtonGroupItem && widget.semanticLabel == label,
      );
      final stage = find.byType(ReferenceButtonStage);
      final bounds = tester.getRect(stage);
      final more = item('More message actions');
      expect(more, findsOneWidget);
      final focus = tester.widget<LiquidButtonGroupItem>(more).focusNode!;

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(1, 1));
      Future<void> click(Finder target) async {
        final point = tester.getCenter(target);
        // A separate mouse move can trigger reveal/layout changes before
        // the actual down event. Keep the same acquired point, as the
        // source33 runner did, and diagnose geometry before activation.
        await mouse.moveTo(point);
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester.getRect(target).contains(point),
          isTrue,
          reason: 'Mouse move displaced the acquired target: $target',
        );
        await mouse.down(point);
        await tester.pump(const Duration(milliseconds: 32));
        await mouse.up();
        await tester.pumpAndSettle();
      }

      try {
        await click(item('Archive'));
        expect(find.text('Archived'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        final reportButton = find.descendant(
          of: item('Report'),
          matching: find.byType(LiquidActionTarget),
        );
        expect(
          tester.widget<LiquidActionTarget>(reportButton).focusNode!.hasFocus,
          isTrue,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('Reported'), findsOneWidget);
        final snooze = find.byWidgetPredicate(
          (widget) =>
              widget is LiquidButtonGroupItem && widget.reveal == 'Snooze',
        );
        await click(snooze);
        expect(find.text('Snoozed'), findsOneWidget);
        expect(more.hitTestable(), findsOneWidget);
        await click(more);
        final markRead = find.text('Mark as read');
        expect(markRead, findsOneWidget);
        expect(markRead.hitTestable(), findsOneWidget);
        final menuBounds = tester.getRect(markRead);
        expect(bounds.contains(menuBounds.center), isTrue);
        await click(markRead);
        expect(find.text('Marked read'), findsOneWidget);
        expect(markRead, findsNothing);
        expect(tester.getRect(stage), bounds);
        expect(focus.hasFocus, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(markRead, findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(markRead, findsNothing);
        expect(find.text('Marked read'), findsOneWidget);
        expect(focus.hasFocus, isTrue);
        expect(tester.takeException(), isNull);
      } finally {
        await mouse.removePointer();
      }
    },
  );
}
