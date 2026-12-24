import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/dialog_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/input_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/search_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/sweep_basic_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/select_basic_demo.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child) => MaterialApp(
  theme: ThemeData.dark(),
  home: LiquidBrightness(
    brightness: Brightness.dark,
    child: Scaffold(body: Center(child: child)),
  ),
);

void main() {
  testWidgets(
    'email accepts IME submission and releases transient error space',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(host(const InputBasicDemo()));
      await tester.pumpAndSettle();
      final editor = find.byType(EditableText);
      final button = find.text('Subscribe');
      final origin = tester.getCenter(button);
      await tester.tap(button);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(tester.getCenter(button).dy, greaterThan(origin.dy));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(tester.getCenter(button), origin);
      await tester.enterText(editor, 'demo@example.com');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Subscribed'), findsOneWidget);
    },
  );

  testWidgets('cancelled sweep waits for real work and releases the caller', (
    tester,
  ) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: LiquidPageOpticsHost(
          child: Center(child: SizedBox(key: key, width: 120, height: 44)),
        ),
      ),
    );
    final context = key.currentContext!;
    final host = LiquidPageOpticsHost.maybeOf(context)!;
    await tester.runAsync(() async {
      final started = Completer<void>();
      final pending = Completer<void>();
      bool? result;
      final turn = host
          .sweepFrom(
            context,
            from: PageWaveFrom.center,
            work: () {
              started.complete();
              return pending.future;
            },
            change: () => fail('Cancelled sweep must not turn'),
          )
          .then((ok) => result = ok);
      await started.future.timeout(const Duration(seconds: 5));
      expect(host.isSweeping, isTrue);
      host.cancelSweep();
      await Future<void>.delayed(Duration.zero);
      expect(result, isNull);
      pending.complete();
      expect(await turn.timeout(const Duration(seconds: 5)), isFalse);
    });
    await tester.pumpAndSettle();
    expect(host.isSweeping, isFalse);
  });

  testWidgets('payment status does not move the live wave origin', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const LiquidPageOpticsHost(
          motion: LiquidMotion.none,
          child: Center(child: SweepBasicDemo()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.byType(LiquidActionButton);
    final origin = tester.getCenter(button);
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();
    expect(find.text('Back to the order'), findsOneWidget);
    expect(tester.getCenter(button), origin);
    expect(find.bySemanticsLabel('Sweep complete'), findsOneWidget);
  });

  testWidgets(
    'typed search stays centered with bright icons and trailing metadata',
    (tester) async {
      await tester.pumpWidget(host(const SearchBasicDemo()));
      final field = find.byType(EditableText);
      final top = tester.getTopLeft(field).dy;
      await tester.enterText(field, 'al');
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(field).dy, closeTo(top, 1));
      final icons = find.byIcon(Icons.person_outline);
      expect(icons, findsWidgets);
      for (final icon in tester.elementList(icons)) {
        expect(IconTheme.of(icon).color!.computeLuminance(), greaterThan(.5));
      }
      final people = find.text('People').last;
      expect(
        tester.getTopRight(people).dx,
        greaterThan(tester.getTopRight(field).dx - 50),
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('rename scrim covers the full viewport and exits on Escape', (
    tester,
  ) async {
    await tester.pumpWidget(host(const DialogBasicDemo()));
    await tester.tap(find.text('Spring launch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final barrier = find.byType(ModalBarrier).last;
    final dim = tester.widget<ModalBarrier>(barrier).color;
    await tester.pumpAndSettle();
    expect(dim, tester.widget<ModalBarrier>(barrier).color);
    expect(
      tester.getSize(find.byType(ModalBarrier).last),
      tester.getSize(find.byType(Scaffold)),
    );
    expect(find.text('Rename Board'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump();
    expect(find.text('Rename Board'), findsNothing);
  });

  testWidgets(
    'select retains the label and supports another choice on reopen',
    (tester) async {
      await tester.pumpWidget(host(const SelectBasicDemo()));
      final trigger = find.byType(LiquidDropdownMenu<String>);
      for (final choice in ['Express', 'Same day']) {
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        await tester.tap(find.text(choice).last);
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: trigger, matching: find.text(choice)),
          findsOneWidget,
        );
      }
    },
  );
}
