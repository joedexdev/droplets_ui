import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

const _thumb = ValueKey('slide-confirm-thumb');

Widget _host(
  Future<void> Function()? onConfirm, {
  bool confirmOnReachEnd = true,
  bool reduced = true,
  double threshold = .9,
  TextDirection direction = TextDirection.ltr,
  Object? resetKey,
  Duration? resetAfter,
  void Function(Object, StackTrace)? onError,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: Directionality(
            textDirection: direction,
            child: SizedBox(
              width: 320,
              child: LiquidSlideToConfirm(
                material: const LiquidMaterial.solid(Colors.blueGrey),
                confirmOnReachEnd: confirmOnReachEnd,
                threshold: threshold,
                resetKey: resetKey,
                resetAfter: resetAfter,
                onError: onError,
                onConfirm: onConfirm,
                child: const Text('Slide'),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

double _travel(WidgetTester tester) =>
    tester.getSize(find.byType(LiquidSlideToConfirm)).width -
    tester.getSize(find.byKey(_thumb)).width -
    8;

void main() {
  for (final direction in TextDirection.values) {
    testWidgets('endpoint opt-in confirms before release ($direction)', (
      tester,
    ) async {
      final completion = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        _host(
          () {
            calls++;
            return completion.future;
          },
          direction: direction,
          reduced: false,
        ),
      );
      final start = tester.getCenter(find.byKey(_thumb));
      final travel = _travel(tester);
      final sign = direction == TextDirection.rtl ? -1.0 : 1.0;
      final gesture = await tester.startGesture(start);
      await gesture.moveBy(Offset(sign * 25, 0));
      await gesture.moveTo(start + Offset(sign * travel * .97, 0));
      await tester.pump();
      expect(calls, 0, reason: 'Crossing threshold alone is not immediate');
      await gesture.moveTo(start + Offset(sign * travel, 0));
      expect(calls, 1, reason: 'Raw endpoint input commits before pointer up');
      await tester.pump();
      expect(find.text('Working…'), findsOneWidget);
      expect(find.text('Confirmed'), findsNothing);
      // Move back, then release: neither can commit the same action again.
      await gesture.moveTo(start + Offset(sign * travel * .95, 0));
      await gesture.up();
      expect(calls, 1);
      completion.complete();
      await tester.pumpAndSettle();
      expect(find.text('Confirmed'), findsOneWidget);
      expect(calls, 1);
    });
  }

  testWidgets('opt-in preserves below-end threshold and cancellation', (
    tester,
  ) async {
    final completion = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      _host(() {
        calls++;
        return completion.future;
      }, threshold: .8),
    );
    final thumb = find.byKey(_thumb);
    final start = tester.getCenter(thumb);
    final travel = _travel(tester);
    // A track-origin gesture cannot become an endpoint confirmation.
    await tester.dragFrom(
      tester.getCenter(find.byType(LiquidSlideToConfirm)),
      Offset(travel, 0),
    );
    expect(calls, 0);
    // Unlike the upstream's separate velocity shortcut, even a fast flick
    // covering more than half the track cannot bypass the threshold.
    await tester.fling(thumb, Offset(travel * .65, 0), 2400);
    await tester.pumpAndSettle();
    expect(calls, 0);
    final cancelled = await tester.startGesture(start);
    await cancelled.moveBy(const Offset(25, 0));
    await cancelled.moveTo(start + Offset(travel * .95, 0));
    await cancelled.cancel();
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(tester.getCenter(thumb), start);
    final released = await tester.startGesture(start);
    await released.moveBy(const Offset(25, 0));
    await released.moveTo(start + Offset(travel * .85, 0));
    expect(calls, 0);
    await released.up();
    expect(calls, 1);
    completion.complete();
    await tester.pumpAndSettle();
    expect(find.text('Confirmed'), findsOneWidget);
  });

  testWidgets('second pointer blocks opt-in endpoint until a new gesture', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(() async {
        calls++;
      }),
    );
    final thumb = find.byKey(_thumb);
    final start = tester.getCenter(thumb);
    final travel = _travel(tester);
    final first = await tester.startGesture(start, pointer: 1);
    await first.moveBy(const Offset(25, 0));
    await first.moveTo(start + Offset(travel * .75, 0));
    await tester.pump();
    final second = await tester.startGesture(
      tester.getCenter(find.byType(LiquidSlideToConfirm)),
      pointer: 2,
    );
    await second.up();
    await first.moveTo(start + Offset(travel + 10, 0));
    await first.up();
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(tester.getCenter(thumb), start);
    final retry = await tester.startGesture(start);
    await retry.moveBy(const Offset(25, 0));
    await retry.moveTo(start + Offset(travel, 0));
    expect(calls, 1);
    await retry.up();
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('changing endpoint mode during a drag invalidates its input', (
    tester,
  ) async {
    var calls = 0;
    Future<void> confirm() async {
      calls++;
    }

    await tester.pumpWidget(_host(confirm, confirmOnReachEnd: false));
    final start = tester.getCenter(find.byKey(_thumb));
    final travel = _travel(tester);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(25, 0));
    await gesture.moveTo(start + Offset(travel * .8, 0));
    await tester.pumpWidget(_host(confirm));
    await gesture.moveTo(start + Offset(travel, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, 0);
    final retry = await tester.startGesture(start);
    await retry.moveBy(const Offset(25, 0));
    await retry.moveTo(start + Offset(travel, 0));
    expect(calls, 1);
    await retry.up();
    await tester.pumpAndSettle();
  });

  testWidgets('endpoint consumes pointer even after stale request resets', (
    tester,
  ) async {
    final first = Completer<void>();
    final second = Completer<void>();
    var calls = 0;
    var errors = 0;
    Future<void> confirm() => ++calls == 1 ? first.future : second.future;
    Widget control(int resetKey) =>
        _host(confirm, resetKey: resetKey, onError: (_, _) => errors++);
    await tester.pumpWidget(control(1));
    final thumb = find.byKey(_thumb);
    final start = tester.getCenter(thumb);
    final travel = _travel(tester);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(25, 0));
    await gesture.moveTo(start + Offset(travel, 0));
    expect(calls, 1);
    await tester.pumpWidget(control(2));
    expect(find.text('Working…'), findsOneWidget);
    first.completeError(StateError('Discarded'));
    await tester.pumpAndSettle();
    expect(find.text('Slide'), findsOneWidget);
    expect(errors, 0);
    // The old finger remains down, even though the stale request is done.
    await gesture.moveTo(start + Offset(travel * .8, 0));
    await gesture.moveTo(start + Offset(travel + 5, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, 1);
    final retry = await tester.startGesture(tester.getCenter(thumb));
    await retry.moveBy(const Offset(25, 0));
    await retry.moveBy(Offset(travel, 0));
    expect(calls, 2);
    // Cancellation after a commit does not cancel the owned Future.
    await retry.cancel();
    await tester.pumpWidget(const SizedBox.shrink());
    second.completeError(StateError('Disposed'));
    await tester.pump();
    expect(errors, 0);
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('instant failure cannot retry from the same held pointer', (
    tester,
  ) async {
    var calls = 0;
    final errors = <Object>[];
    final failure = StateError('Immediate failure');
    await tester.pumpWidget(
      _host(() {
        calls++;
        throw failure;
      }, onError: (error, _) => errors.add(error)),
    );
    final thumb = find.byKey(_thumb);
    final start = tester.getCenter(thumb);
    final travel = _travel(tester);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(25, 0));
    await gesture.moveTo(start + Offset(travel, 0));
    expect(calls, 1);
    await tester.pumpAndSettle();
    expect(errors, [failure]);
    expect(find.text('Try again'), findsOneWidget);
    await gesture.moveTo(start + Offset(travel * .85, 0));
    await gesture.moveTo(start + Offset(travel + 1, 0));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(tester.getCenter(thumb), start);
  });

  testWidgets('timed reset does not rearm an already held pointer', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(() async {
        calls++;
      }, resetAfter: const Duration(milliseconds: 100)),
    );
    final thumb = find.byKey(_thumb);
    final start = tester.getCenter(thumb);
    final travel = _travel(tester);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(25, 0));
    await gesture.moveTo(start + Offset(travel, 0));
    expect(calls, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 101));
    await tester.pumpAndSettle();
    expect(find.text('Slide'), findsOneWidget);
    await gesture.moveTo(start + Offset(travel * .8, 0));
    await gesture.moveTo(start + Offset(travel, 0));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(calls, 1);
    final retry = await tester.startGesture(tester.getCenter(thumb));
    await retry.moveBy(const Offset(25, 0));
    await retry.moveTo(start + Offset(travel, 0));
    expect(calls, 2);
    await retry.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 101));
    await tester.pumpAndSettle();
    expect(find.text('Slide'), findsOneWidget);
  });
}
