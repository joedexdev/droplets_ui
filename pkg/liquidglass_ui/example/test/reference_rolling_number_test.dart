import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:liquidglass_ui_example/catalog_demos/reference_rolling_number.dart';

void main() {
  testWidgets('unrelated parent rebuild preserves an in-flight roll', (
    tester,
  ) async {
    final parent = ValueNotifier(0);
    addTearDown(parent.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: ValueListenableBuilder(
            valueListenable: parent,
            builder: (_, tick, _) => ReferenceRollingNumber(
              text: tick == 0 ? '8.4' : '2,480',
              style: const TextStyle(fontSize: 60, height: 1),
            ),
          ),
        ),
      ),
    );
    final number = find.byType(ReferenceRollingNumber);
    parent.value = 1;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    final during = tester.getSize(number);
    parent.value = 2;
    await tester.pump();
    expect(tester.getSize(number), during);
    await tester.pumpAndSettle();
    expect(tester.getSize(number).width, greaterThan(during.width));
  });

  for (final brightness in Brightness.values) {
    testWidgets('rolling value retargets without a width jump in $brightness', (
      tester,
    ) async {
      final value = ValueNotifier('52.1');
      addTearDown(value.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Center(
            child: ValueListenableBuilder(
              valueListenable: value,
              builder: (context, text, _) => ReferenceRollingNumber(
                text: text,
                style: const TextStyle(fontSize: 60, height: 1),
              ),
            ),
          ),
        ),
      );
      final number = find.byType(ReferenceRollingNumber);
      final initial = tester.getSize(number);
      value.value = '2,480';
      await tester.pump();
      expect(tester.getSize(number), initial);
      await tester.pump(const Duration(milliseconds: 200));
      final intermediate = tester.getSize(number);
      expect(intermediate.width, greaterThan(initial.width));
      value.value = '8.4';
      await tester.pump();
      expect(tester.getSize(number), intermediate);
      await tester.pumpAndSettle();
      expect(tester.getSize(number).width, lessThan(initial.width));
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'reduced motion presents the final accessible value immediately',
    (tester) async {
      final value = ValueNotifier(r'$96');
      addTearDown(value.dispose);
      final semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Center(
                child: ValueListenableBuilder(
                  valueListenable: value,
                  builder: (context, text, _) => ReferenceRollingNumber(
                    text: text,
                    style: const TextStyle(fontSize: 60, height: 1),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      value.value = r'$12';
      await tester.pump();
      expect(find.bySemanticsLabel(r'$12'), findsOneWidget);
      expect(tester.getSize(find.byType(ReferenceRollingNumber)).height, 184);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(tester.takeException(), isNull);
      semantics.dispose();
    },
  );
}
