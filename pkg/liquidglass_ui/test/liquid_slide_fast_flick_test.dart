import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:material_ui/material_ui.dart';

const _thumb = ValueKey('slide-confirm-thumb');

Widget _host(
  Future<void> Function()? confirm, {
  bool flick = true,
  bool endpoint = false,
  double threshold = .9,
  TextDirection direction = TextDirection.ltr,
  Object? resetKey,
  void Function(Object, StackTrace)? onError,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: Directionality(
            textDirection: direction,
            child: SizedBox(
              width: 320,
              child: LiquidSlideToConfirm(
                material: const LiquidMaterial.solid(Colors.blueGrey),
                confirmOnFastFlick: flick,
                confirmOnReachEnd: endpoint,
                threshold: threshold,
                resetKey: resetKey,
                onError: onError,
                onConfirm: confirm,
                child: const Text('Slide'),
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);

Duration _ms(int value) => Duration(milliseconds: value);

Future<TestGesture> _moves(
  WidgetTester tester,
  List<(double, int)> points, {
  TextDirection direction = TextDirection.ltr,
  int? pointer,
  Offset? origin,
}) async {
  final start = origin ?? tester.getCenter(find.byKey(_thumb));
  final gesture = await tester.startGesture(start, pointer: pointer);
  final sign = direction == TextDirection.rtl ? -1.0 : 1.0;
  for (final (position, time) in points) {
    await gesture.moveTo(
      start + Offset(sign * position, 0),
      timeStamp: _ms(time),
    );
  }
  return gesture;
}

// Width 320, inset 4 per side, thumb 48 => travel 264.
// First retained move x=36 at 100ms; last x=132 at 180ms.
// Releasing at 260ms gives exactly .5 progress and 96/160=.6px/ms.
// The middle sample makes strict (>80ms, not >=80ms) pruning observable.
const _boundary = <(double, int)>[(36, 100), (84, 140), (132, 180)];

void main() {
  for (final direction in TextDirection.values) {
    testWidgets('flick inclusive age, progress and speed ($direction)', (
      tester,
    ) async {
      final completion = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        _host(() {
          calls++;
          return completion.future;
        }, direction: direction),
      );
      final gesture = await _moves(tester, _boundary, direction: direction);
      expect(calls, 0, reason: 'Fast flick still requires release.');
      await gesture.up(timeStamp: _ms(260));
      expect(calls, 1);
      await tester.pumpAndSettle();
      expect(find.text('Working…'), findsOneWidget);
      // A second gesture while pending cannot commit again.
      final pending = await _moves(tester, _boundary, direction: direction);
      await pending.up(timeStamp: _ms(260));
      expect(calls, 1);
      completion.complete();
      await tester.pumpAndSettle();
      expect(find.text('Confirmed'), findsOneWidget);
      expect(calls, 1);
    });
  }

  for (final endpoint in [false, true]) {
    testWidgets('velocity remains disabled by default; endpoint=$endpoint', (
      tester,
    ) async {
      var calls = 0;
      await tester.pumpWidget(
        _host(() async => calls++, flick: false, endpoint: endpoint),
      );
      final gesture = await _moves(tester, _boundary);
      await gesture.up(timeStamp: _ms(260));
      await tester.pumpAndSettle();
      expect(calls, 0);
    });
  }

  for (final (name, points, release) in <(String, List<(double, int)>, int)>[
    ('release age 161ms', _boundary, 261),
    (
      'strictly older than 80ms pruned',
      [(36, 100), (84, 140), (132, 181)],
      260,
    ),
    ('forward speed below 600', [(37, 100), (84, 140), (132, 180)], 260),
    ('progress below one half', [(36, 100), (84, 120), (131, 140)], 150),
    ('backward terminal velocity', [(180, 100), (160, 140), (132, 180)], 190),
    ('zero timestamp age', [(36, 0), (84, 0), (132, 0)], 0),
  ]) {
    testWidgets('flick rejects $name', (tester) async {
      var calls = 0;
      await tester.pumpWidget(_host(() async => calls++));
      final gesture = await _moves(tester, points);
      await gesture.up(timeStamp: _ms(release));
      await tester.pumpAndSettle();
      expect(calls, 0);
    });
  }

  testWidgets('two samples survive the 80ms trail window', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_host(() async => calls++));
    final gesture = await _moves(tester, [(132, 100)]);
    expect(calls, 0);
    await gesture.up(timeStamp: _ms(160));
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('slow release above configured threshold still confirms', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(_host(() async => calls++, threshold: .8));
    final gesture = await _moves(tester, [(36, 100), (220, 800)]);
    await gesture.up(timeStamp: _ms(1600));
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('track origin, cancel and multipointer cannot use flick', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(_host(() async => calls++));
    final track = await _moves(
      tester,
      _boundary,
      origin: tester.getCenter(find.byType(LiquidSlideToConfirm)),
    );
    await track.up(timeStamp: _ms(260));
    expect(calls, 0);

    final cancelled = await _moves(tester, _boundary);
    await cancelled.cancel(timeStamp: _ms(260));
    await tester.pumpAndSettle();
    expect(calls, 0);

    final first = await _moves(tester, _boundary, pointer: 41);
    final second = await tester.startGesture(
      tester.getCenter(find.byType(LiquidSlideToConfirm)),
      pointer: 42,
    );
    await second.up(timeStamp: _ms(200));
    await first.up(timeStamp: _ms(220));
    await tester.pumpAndSettle();
    expect(calls, 0);

    final retry = await _moves(tester, _boundary);
    await retry.up(timeStamp: _ms(260));
    await tester.pumpAndSettle();
    expect(calls, 1, reason: 'New gesture starts with a fresh trail.');
  });

  for (final change in ['resetKey', 'flick', 'direction', 'disabled']) {
    testWidgets('$change invalidates a held fast flick', (tester) async {
      var calls = 0;
      Future<void> confirm() async {
        calls++;
      }

      await tester.pumpWidget(_host(confirm, resetKey: 1));
      final gesture = await _moves(tester, _boundary);
      await tester.pumpWidget(
        _host(
          change == 'disabled' ? null : confirm,
          resetKey: change == 'resetKey' ? 2 : 1,
          flick: change != 'flick',
          direction: change == 'direction'
              ? TextDirection.rtl
              : TextDirection.ltr,
        ),
      );
      await gesture.up(timeStamp: _ms(260));
      await tester.pumpAndSettle();
      expect(calls, 0);
      await tester.pumpWidget(_host(confirm, resetKey: 3));
      final retry = await _moves(tester, _boundary);
      await retry.up(timeStamp: _ms(260));
      await tester.pumpAndSettle();
      expect(calls, 1);
    });
  }

  testWidgets('endpoint and flick together consume the same sequence once', (
    tester,
  ) async {
    final completion = Completer<void>();
    var calls = 0;
    await tester.pumpWidget(
      _host(() {
        calls++;
        return completion.future;
      }, endpoint: true),
    );
    final gesture = await _moves(tester, [(36, 100), (264, 180)]);
    expect(calls, 1, reason: 'Endpoint mode is independent.');
    await gesture.up(timeStamp: _ms(190));
    await tester.pumpAndSettle();
    expect(calls, 1);
    completion.complete();
    await tester.pumpAndSettle();
    expect(find.text('Confirmed'), findsOneWidget);
  });

  testWidgets('reset during pending flick discards result without rearming', (
    tester,
  ) async {
    final first = Completer<void>();
    final second = Completer<void>();
    var calls = 0, errors = 0;
    Future<void> confirm() => ++calls == 1 ? first.future : second.future;
    Widget control(int key) =>
        _host(confirm, resetKey: key, onError: (_, _) => errors++);

    await tester.pumpWidget(control(1));
    final gesture = await _moves(tester, _boundary);
    await gesture.up(timeStamp: _ms(260));
    expect(calls, 1);
    await tester.pumpWidget(control(2));
    final pending = await _moves(tester, _boundary);
    await pending.up(timeStamp: _ms(260));
    expect(calls, 1);
    first.completeError(StateError('Discarded'));
    await tester.pumpAndSettle();
    expect(errors, 0);
    expect(find.text('Slide'), findsOneWidget);
    final retry = await _moves(tester, _boundary);
    await retry.up(timeStamp: _ms(260));
    expect(calls, 2);
    second.complete();
    await tester.pumpAndSettle();
    expect(find.text('Confirmed'), findsOneWidget);
    expect(calls, 2);
  });
}
