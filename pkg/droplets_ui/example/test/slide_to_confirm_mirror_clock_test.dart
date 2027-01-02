import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui_example/catalog_variants/slide_to_confirm_mirror_demo.dart';

Widget _host(DateTime Function() now, {bool ticker = true}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: const MediaQueryData(size: Size(680, 520)),
    child: Center(
      child: SizedBox(
        width: 672,
        height: 500,
        child: TickerMode(
          enabled: ticker,
          child: SlideToConfirmMirrorDemo(now: now),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('clock wakes once per minute and crosses midnight', (
    tester,
  ) async {
    final start = tester.binding.clock.now();
    var reads = 0;
    DateTime now() {
      reads++;
      return DateTime(
        2027,
        1,
        1,
        23,
        59,
        58,
        500,
      ).add(tester.binding.clock.now().difference(start));
    }

    await tester.pumpWidget(_host(now));
    expect(find.text('23:59'), findsOneWidget);
    reads = 0;
    await tester.pump(const Duration(milliseconds: 1499));
    expect(reads, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('00:00'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 58500));
    expect(reads, 1);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.text('00:01'), findsOneWidget);
    expect(reads, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(minutes: 2));
    expect(reads, 2);
  });

  testWidgets(
    'clock pauses offstage and in background and catches up on resume',
    (tester) async {
      var reads = 0;
      var value = DateTime(2027, 1, 1, 9, 10);
      DateTime now() {
        reads++;
        return value;
      }

      final lifecycle = tester.binding.handleAppLifecycleStateChanged;
      addTearDown(() => lifecycle(AppLifecycleState.resumed));
      lifecycle(AppLifecycleState.paused);
      await tester.pumpWidget(_host(now));
      reads = 0;
      await tester.pump(const Duration(minutes: 2));
      expect(reads, 0);
      value = DateTime(2027, 1, 1, 9, 12);
      lifecycle(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('09:12'), findsOneWidget);
      lifecycle(AppLifecycleState.paused);
      reads = 0;
      await tester.pump(const Duration(minutes: 2));
      expect(reads, 0);
      await tester.pumpWidget(_host(now, ticker: false));
      lifecycle(AppLifecycleState.resumed);
      await tester.pump();
      reads = 0;
      await tester.pump(const Duration(minutes: 2));
      expect(reads, 0);
      value = DateTime(2027, 1, 1, 9, 16);
      await tester.pumpWidget(_host(now));
      expect(find.text('09:16'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
