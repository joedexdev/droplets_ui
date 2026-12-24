import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/src/controls/liquid_validation_motion.dart';
import 'package:liquidglass_ui/widgets.dart';

void main() {
  test('independent validation motion has bounded continuous endpoints', () {
    expect(ValidationMotion.shakeOffset(0), 0);
    expect(ValidationMotion.shakeOffset(1), 0);
    expect(ValidationMotion.shakeOffset(.3, reducedMotion: true), 0);
    for (var i = 0; i <= 100; i++) {
      expect(ValidationMotion.shakeOffset(i / 100).abs(), lessThanOrEqualTo(4));
    }
    expect(
      ValidationMotion.between(
        ValidationMotion.arrivalStart,
        ValidationMotion.rest,
        1,
      ),
      ValidationMotion.rest,
    );
    expect(
      ValidationMotion.between(
        ValidationMotion.rest,
        ValidationMotion.dismissEnd,
        0,
      ),
      ValidationMotion.rest,
    );
    expect(
      ValidationMotion.dwellDuration(100),
      greaterThan(ValidationMotion.dwellDuration(1)),
    );
  });

  testWidgets('visible rejection restarts from the currently painted pose', (
    tester,
  ) async {
    final rejected = ValueNotifier<int>(0);
    var dismissed = 0;
    const message = 'Invalid email';
    Widget host({bool reduced = false}) => WidgetsApp(
      color: const Color(0xff18181b),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Center(
          child: LiquidInputErrorPill(
            message,
            rejections: rejected,
            onDismissed: () => dismissed++,
          ),
        ),
      ),
    );
    double opacity() => tester
        .widget<Opacity>(
          find
              .descendant(
                of: find.byType(LiquidInputErrorPill),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;
    try {
      await tester.pumpWidget(host());
      await tester.pump(ValidationMotion.arrivalDuration);
      expect(opacity(), 1);
      await tester.pump(ValidationMotion.dwellDuration(message.runes.length));
      await tester.pump(const Duration(milliseconds: 90));
      expect(opacity(), inExclusiveRange(0, 1));
      final before = opacity();
      rejected.value++;
      await tester.pump();
      expect(opacity(), closeTo(before, .001));
      await tester.pump(ValidationMotion.arrivalDuration);
      expect(opacity(), 1);
      expect(dismissed, 0);
      await tester.pumpWidget(host(reduced: true));
      await tester.pump(ValidationMotion.dwellDuration(message.runes.length));
      await tester.pump(ValidationMotion.arrivalDuration);
      expect(opacity(), 0);
      expect(find.text(message), findsOneWidget);
      expect(dismissed, 1);
      rejected.value++;
      await tester.pump();
      expect(opacity(), 1);
      expect(find.text(message), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      rejected.dispose();
    }
  });
  testWidgets('native field nudge restarts without a discontinuity', (
    tester,
  ) async {
    final trigger = ValueNotifier<int>(0);
    final controller = TextEditingController();
    Widget host(bool reduced) => WidgetsApp(
      color: const Color(0xff18181b),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Center(
          child: SizedBox(
            width: 280,
            child: LiquidTextField(
              controller: controller,
              clearable: false,
              validationError: 'Try again',
              rejections: trigger,
            ),
          ),
        ),
      ),
    );
    Future<void> frames(int count) async {
      for (var i = 0; i < count; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    double center() => tester.getCenter(find.byType(EditableText)).dx;
    try {
      await tester.pumpWidget(host(false));
      await frames(22);
      final resting = center();
      trigger.value++;
      await frames(6);
      final moving = center();
      expect((moving - resting).abs(), greaterThan(.1));
      trigger.value++;
      await tester.pump();
      expect(center(), closeTo(moving, .3));
      await frames(22);
      expect(center(), closeTo(resting, .01));
      await tester.pumpWidget(host(true));
      trigger.value++;
      await frames(5);
      expect(center(), closeTo(resting, .01));
      expect(find.text('Try again'), findsOneWidget);
      expect(controller.text, isEmpty);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      trigger.dispose();
      controller.dispose();
    }
  });
}
