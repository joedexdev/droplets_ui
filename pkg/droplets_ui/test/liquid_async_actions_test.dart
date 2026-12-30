import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/widgets.dart'
    show DropletButtonStyle, DropletActionTarget;
import 'package:droplets_ui/src/controls/droplet_action_button.dart';
import 'package:droplets_ui/src/controls/droplet_slide_to_confirm.dart';
import 'package:droplets_ui/src/controls/droplet_async_action.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:material_ui/material_ui.dart';

const _solid = DropletMaterial.solid(Colors.blueGrey);
const _thumb = ValueKey('slide-confirm-thumb');
const _body = ValueKey('action-contour');

Widget _host(
  Widget child, {
  TextDirection direction = TextDirection.ltr,
  bool reduced = true,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: Directionality(textDirection: direction, child: child),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'async button locks synchronously and succeeds only on completion',
    (tester) async {
      final pending = Completer<void>();
      var calls = 0;
      final focus = FocusNode();
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _host(
            DropletActionButton(
              contentBuilder: (context, state, child) => switch (state.phase) {
                DropletActionPhase.running => const Text('Deploying'),
                DropletActionPhase.completed => const Text('Deployed'),
                _ => child,
              },
              semanticLabel: 'Deploy project',
              focusNode: focus,
              material: _solid,
              onPressed: () {
                calls++;
                return pending.future;
              },
              child: const Text('Deploy'),
            ),
          ),
        );
        final native = find.byType(DropletActionTarget);
        expect(find.byKey(_body), findsOneWidget);
        expect(find.bySemanticsLabel('Deploy project'), findsOneWidget);
        focus.requestFocus();
        await tester.pump();
        final staleCallback = tester
            .widget<DropletActionTarget>(native)
            .onPressed!;
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        // Call the old native callback before its next rebuild.
        staleCallback();
        expect(calls, 1);
        await tester.pumpAndSettle();
        expect(find.text('Deploying'), findsOneWidget);
        expect(find.text('Deployed'), findsNothing);
        expect(tester.widget<DropletActionTarget>(native).onPressed, isNull);
        expect(find.byKey(_body), findsOneWidget);
        await tester.tap(native);
        expect(calls, 1);
        pending.complete();
        await tester.pumpAndSettle();
        expect(find.text('Deployed'), findsOneWidget);
        expect(tester.widget<DropletActionTarget>(native).onPressed, isNull);
        expect(calls, 1);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'async button reports original error, supports retry and reset timer',
    (tester) async {
      final first = Completer<void>();
      final second = Completer<void>();
      final failure = StateError('Network failed');
      final stack = StackTrace.current;
      final errors = <(Object, StackTrace)>[];
      var calls = 0;
      await tester.pumpWidget(
        _host(
          DropletActionButton(
            contentBuilder: (context, state, child) => switch (state.phase) {
              DropletActionPhase.running => const Text('Sending'),
              DropletActionPhase.completed => const Text('Sent'),
              DropletActionPhase.failed => const Text('Retry sending'),
              _ => child,
            },
            onError: (error, trace) => errors.add((error, trace)),
            resetAfter: const Duration(milliseconds: 300),
            material: _solid,
            onPressed: () => ++calls == 1 ? first.future : second.future,
            child: const Text('Send'),
          ),
        ),
      );
      await tester.tap(find.text('Send'));
      await tester.pump();
      first.completeError(failure, stack);
      await tester.pumpAndSettle();
      expect(errors, [(failure, stack)]);
      expect(find.text('Retry sending'), findsOneWidget);
      expect(find.byKey(_body), findsOneWidget);
      await tester.tap(find.text('Retry sending'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Sending'), findsOneWidget);
      expect(calls, 2);
      second.complete();
      // Flush the asynchronous Future continuation, then paint its state.
      await tester.pump();
      await tester.pump();
      expect(find.text('Sent'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 299));
      expect(find.text('Sent'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(find.text('Send'), findsOneWidget);
    },
  );

  testWidgets(
    'reset in flight does not unlock, stale result and disposal are safe',
    (tester) async {
      final first = Completer<void>();
      final second = Completer<void>();
      var calls = 0;
      var errors = 0;
      Widget control(int key, {bool enabled = true}) => _host(
        DropletActionButton(
          resetKey: key,
          material: _solid,
          onError: (_, _) => errors++,
          onPressed: enabled
              ? () => ++calls == 1 ? first.future : second.future
              : null,
          child: const Text('Save'),
        ),
      );
      await tester.pumpWidget(control(1));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(control(2));
      await tester.pumpAndSettle();
      expect(find.text('Working…'), findsOneWidget);
      expect(
        tester
            .widget<DropletActionTarget>(find.byType(DropletActionTarget))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byType(DropletActionTarget));
      expect(calls, 1);
      first.completeError(StateError('Discarded'));
      await tester.pumpAndSettle();
      expect(find.text('Save'), findsOneWidget);
      expect(errors, 0);
      await tester.pumpWidget(control(2, enabled: false));
      await tester.tap(find.byType(DropletActionTarget));
      expect(calls, 1);
      await tester.pumpWidget(control(2));
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(calls, 2);
      await tester.pumpWidget(const SizedBox.shrink());
      second.completeError(StateError('After disposal'));
      await tester.pump();
      expect(errors, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('synchronous async-action throw enters retry state', (
    tester,
  ) async {
    final failure = StateError('Synchronous failure');
    final errors = <Object>[];
    await tester.pumpWidget(
      _host(
        DropletActionButton(
          material: _solid,
          onPressed: () => throw failure,
          onError: (error, _) => errors.add(error),
          child: const Text('Run'),
        ),
      ),
    );
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(errors, [failure]);
    expect(find.text('Try again'), findsOneWidget);
    expect(
      tester
          .widget<DropletActionTarget>(find.byType(DropletActionTarget))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'action button springs actual optical body, not its native hit target',
    (tester) async {
      final completion = Completer<void>();
      await tester.pumpWidget(
        _host(
          DropletActionButton(
            material: _solid,
            style: const DropletButtonStyle(
              fixedSize: WidgetStatePropertyAll(Size(240, 48)),
            ),
            onPressed: () => completion.future,
            child: const Text('Run'),
          ),
          reduced: false,
        ),
      );
      final body = find.byKey(_body);
      final native = find.byType(DropletActionTarget);
      final original = tester.widget<CustomPaint>(body).painter!;
      final hitRect = tester.getRect(native);
      await tester.tap(native);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final moving = tester.widget<CustomPaint>(body).painter!;
      expect(moving.shouldRepaint(original), isTrue);
      expect(tester.getRect(native), hitRect);
      completion.complete();
      await tester.pumpAndSettle();
      // The optical frame keeps 4px of antialias room on every side of the
      // host; the native hit target and the painted contour stay 240x48.
      final frame = tester.getRect(body);
      expect(frame.width, closeTo(hitRect.width + 8, .01));
      expect(frame.height, closeTo(hitRect.height + 8, .01));
      expect(frame.center, hitRect.center);
      expect(
        tester.widget<CustomPaint>(body).painter!.shouldRepaint(original),
        isTrue,
      );
    },
  );

  testWidgets(
    'slide requires thumb and release threshold; cancel and short drag do not confirm',
    (tester) async {
      final completion = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: DropletSlideToConfirm(
              material: _solid,
              onConfirm: () {
                calls++;
                return completion.future;
              },
              child: const Text('Slide to send'),
            ),
          ),
        ),
      );
      final thumb = find.byKey(_thumb);
      final control = find.byType(DropletSlideToConfirm);
      final start = tester.getCenter(thumb);
      final travel =
          tester.getSize(control).width - tester.getSize(thumb).width - 8;
      await tester.tap(find.text('Slide to send'));
      await tester.dragFrom(tester.getCenter(control), Offset(travel, 0));
      expect(calls, 0);
      final partial = await tester.startGesture(start);
      await partial.moveBy(const Offset(25, 0));
      await partial.moveTo(start + Offset(travel * .5, 0));
      await tester.pump();
      expect(tester.getCenter(thumb).dx, greaterThan(start.dx));
      await partial.up();
      await tester.pumpAndSettle();
      expect(calls, 0);
      expect(tester.getCenter(thumb), start);
      final cancelled = await tester.startGesture(start);
      await cancelled.moveBy(const Offset(25, 0));
      await cancelled.moveTo(start + Offset(travel, 0));
      await tester.pump();
      expect(calls, 0); // End position alone does not confirm.
      await cancelled.cancel();
      await tester.pumpAndSettle();
      expect(tester.getCenter(thumb), start);
      expect(calls, 0);

      final confirmed = await tester.startGesture(start);
      await confirmed.moveBy(const Offset(25, 0));
      await confirmed.moveTo(start + Offset(travel * .97, 0));
      await tester.pump();
      expect(calls, 0);
      await confirmed.up();
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Working…'), findsOneWidget);
      expect(tester.getCenter(thumb).dx, closeTo(start.dx + travel, .01));
      await tester.tap(thumb);
      expect(calls, 1);
      completion.complete();
      await tester.pumpAndSettle();
      expect(find.text('Confirmed'), findsOneWidget);
    },
  );

  testWidgets(
    'slide RTL keyboard stepping, cancellation, reset and accessible action',
    (tester) async {
      final focus = FocusNode();
      final semantics = tester.ensureSemantics();
      final first = Completer<void>();
      final second = Completer<void>();
      var calls = 0;
      Widget control(int key, {bool enabled = true}) => _host(
        SizedBox(
          width: 320,
          child: DropletSlideToConfirm(
            resetKey: key,
            semanticLabel: 'Confirm payment',
            focusNode: focus,
            material: _solid,
            onConfirm: enabled
                ? () => ++calls == 1 ? first.future : second.future
                : null,
            child: const Text('Slide to confirm'),
          ),
        ),
        direction: TextDirection.rtl,
      );
      try {
        await tester.pumpWidget(control(1));
        final thumb = find.byKey(_thumb);
        final start = tester.getCenter(thumb);
        focus.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(tester.getCenter(thumb).dx, lessThan(start.dx));
        expect(calls, 0);
        await tester.sendKeyEvent(LogicalKeyboardKey.home);
        await tester.pumpAndSettle();
        expect(tester.getCenter(thumb), start);
        await tester.sendKeyEvent(LogicalKeyboardKey.end);
        await tester.pumpAndSettle();
        expect(calls, 1);
        first.complete();
        await tester.pumpAndSettle();
        expect(find.text('Confirmed'), findsOneWidget);
        await tester.pumpWidget(control(2));
        await tester.pumpAndSettle();
        expect(tester.getCenter(thumb), start);
        final semanticControl = find.bySemanticsLabel('Confirm payment');
        expect(semanticControl, findsOneWidget);
        // Dispatch the real accessibility action through the semantics owner.
        tester.semantics.tap(find.semantics.byLabel('Confirm payment'));
        await tester.pumpAndSettle();
        expect(calls, 2);
        second.complete();
        await tester.pumpAndSettle();
        await tester.pumpWidget(control(3, enabled: false));
        await tester.pumpAndSettle();
        await tester.drag(thumb, const Offset(-300, 0));
        expect(calls, 2);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        focus.dispose();
        semantics.dispose();
      }
    },
  );

  testWidgets('slide springs back and a second pointer invalidates the drag', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 320,
          child: DropletSlideToConfirm(
            material: _solid,
            shimmer: false,
            onConfirm: () async {
              calls++;
            },
            child: const Text('Slide'),
          ),
        ),
        reduced: false,
      ),
    );
    final thumb = find.byKey(_thumb);
    final start = tester.getCenter(thumb);
    final first = await tester.startGesture(start, pointer: 1);
    await first.moveBy(const Offset(25, 0));
    await first.moveTo(start + const Offset(230, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.getCenter(thumb).dx, greaterThan(start.dx));
    expect(tester.getCenter(thumb).dx, lessThan(start.dx + 230));
    final other = await tester.startGesture(
      tester.getCenter(find.byType(DropletSlideToConfirm)),
      pointer: 2,
    );
    await first.moveTo(start + const Offset(264, 0));
    await first.up();
    await other.up();
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(tester.getCenter(thumb).dx, closeTo(start.dx, .01));
  });

  testWidgets('slide RTL drag errors spring home and are retryable', (
    tester,
  ) async {
    final first = Completer<void>();
    final failure = StateError('Rejected');
    final stack = StackTrace.current;
    final errors = <(Object, StackTrace)>[];
    var calls = 0;
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 320,
          child: DropletSlideToConfirm(
            contentBuilder: (context, state, child) => switch (state.phase) {
              DropletActionPhase.failed => const Text('Slide again'),
              _ => child,
            },
            material: _solid,
            onError: (error, trace) => errors.add((error, trace)),
            onConfirm: () {
              calls++;
              return first.future;
            },
            child: const Text('Slide'),
          ),
        ),
        direction: TextDirection.rtl,
      ),
    );
    final thumb = find.byKey(_thumb);
    final start = tester.getCenter(thumb);
    await tester.drag(thumb, const Offset(-270, 0));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(tester.getCenter(thumb).dx, lessThan(start.dx));
    first.completeError(failure, stack);
    await tester.pumpAndSettle();
    expect(errors, [(failure, stack)]);
    expect(find.text('Slide again'), findsOneWidget);
    expect(tester.getCenter(thumb), start);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delivers started then completed exactly once, in order', (
    tester,
  ) async {
    final completion = Completer<void>();
    final order = <String>[];
    await tester.pumpWidget(
      _host(
        DropletActionButton(
          material: _solid,
          onPressed: () => completion.future,
          onStarted: () => order.add('started'),
          onCompleted: () => order.add('completed'),
          onError: (_, _) => order.add('error'),
          child: const Text('Run'),
        ),
      ),
    );
    await tester.tap(find.text('Run'));
    await tester.pump();
    expect(order, ['started']);
    completion.complete();
    await tester.pumpAndSettle();
    expect(order, ['started', 'completed']);
  });

  testWidgets('contentBuilder receives the default phase child', (
    tester,
  ) async {
    final completion = Completer<void>();
    Widget? seen;
    await tester.pumpWidget(
      _host(
        DropletActionButton(
          material: _solid,
          onPressed: () => completion.future,
          contentBuilder: (context, state, child) {
            seen = child;
            return child;
          },
          child: const Text('Run'),
        ),
      ),
    );
    expect((seen! as Text).data, 'Run', reason: 'Idle child is the original.');
    await tester.tap(find.text('Run'));
    await tester.pump();
    expect((seen! as Text).data, 'Working…');
    completion.complete();
    await tester.pumpAndSettle();
    expect((seen! as Text).data, 'Done');
  });

  testWidgets('external controller drives the button and can be replaced', (
    tester,
  ) async {
    final controller = DropletActionController();
    final completion = Completer<void>();
    await tester.pumpWidget(
      _host(
        DropletActionButton(
          material: _solid,
          controller: controller,
          onPressed: () => completion.future,
          child: const Text('Run'),
        ),
      ),
    );
    expect(controller.value.isIdle, isTrue);
    await tester.tap(find.text('Run'));
    await tester.pump();
    expect(controller.value.isRunning, isTrue);
    expect(find.text('Working…'), findsOneWidget);
    completion.complete();
    await tester.pumpAndSettle();
    expect(controller.value.isCompleted, isTrue);
    expect(find.text('Done'), findsOneWidget);

    final second = DropletActionController();
    await tester.pumpWidget(
      _host(
        DropletActionButton(
          material: _solid,
          controller: second,
          onPressed: () async {},
          child: const Text('Run'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Run'),
      findsOneWidget,
      reason: 'Fresh controller is idle.',
    );
    expect(second.value.isIdle, isTrue);
    expect(
      controller.value.isCompleted,
      isTrue,
      reason: 'Old controller is untouched.',
    );
    controller.dispose();
    second.dispose();
  });

  testWidgets('a throwing onCompleted is reported without changing phase', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        DropletActionButton(
          material: _solid,
          onPressed: () async {},
          onCompleted: () => throw StateError('observer'),
          child: const Text('Run'),
        ),
      ),
    );
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isA<StateError>());
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('material tint change during a press does not throw', (
    tester,
  ) async {
    final completion = Completer<void>();
    Widget control(Color tint) => _host(
      DropletActionButton(
        material: DropletMaterial.solid(tint),
        onPressed: () => completion.future,
        child: const Text('Run'),
      ),
      reduced: false,
    );
    await tester.pumpWidget(control(const Color(0xFF171717)));
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Run')),
    );
    await tester.pump();
    await tester.pumpWidget(control(const Color(0xFF30D158)));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));
    await gesture.up();
    await tester.pump();
    completion.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
