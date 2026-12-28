import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_async_action.dart';

void main() {
  test(
    'starts idle and reports the running transition synchronously',
    () async {
      final controller = DropletActionController();
      expect(controller.value.phase, DropletActionPhase.idle);
      expect(controller.value.isRunning, isFalse);
      expect(controller.canStart, isTrue);

      final completer = Completer<void>();
      final order = <String>[];
      var started = 0;
      var completed = 0;
      final future = controller.run(
        operation: () {
          order.add('operation');
          return completer.future;
        },
        onStarted: () {
          started++;
          order.add('started');
        },
        onCompleted: () {
          completed++;
          order.add('completed');
        },
        onError: (_, _) => order.add('error'),
      );

      // Lock acquired and onStarted delivered synchronously, before the result.
      expect(controller.value.phase, DropletActionPhase.running);
      expect(controller.value.isRunning, isTrue);
      expect(controller.canStart, isFalse);
      expect(started, 1);
      expect(order, ['started', 'operation']);

      completer.complete();
      await future;
      expect(controller.value.phase, DropletActionPhase.completed);
      expect(controller.value.isCompleted, isTrue);
      expect(completed, 1);
      expect(order, ['started', 'operation', 'completed']);
    },
  );

  test('failed state carries the original error and stack trace', () async {
    final failure = StateError('boom');
    final stack = StackTrace.current;
    final controller = DropletActionController();
    final errors = <(Object, StackTrace)>[];
    var started = 0;
    var completed = 0;

    await controller.run(
      operation: () => Future<void>.error(failure, stack),
      onStarted: () => started++,
      onCompleted: () => completed++,
      onError: (error, trace) => errors.add((error, trace)),
    );

    expect(controller.value.phase, DropletActionPhase.failed);
    expect(controller.value.isFailed, isTrue);
    expect(controller.value.error, same(failure));
    expect(controller.value.stackTrace, same(stack));
    expect(started, 1);
    expect(completed, 0);
    expect(errors, [(failure, stack)]);
  });

  test(
    'an asynchronous failure also becomes failed and is retryable',
    () async {
      final failure = StateError('async boom');
      final controller = DropletActionController();
      var completed = 0;
      var failed = 0;

      await controller.run(
        operation: () async => throw failure,
        onCompleted: () => completed++,
        onError: (_, _) => failed++,
      );

      expect(controller.value.phase, DropletActionPhase.failed);
      expect(controller.value.error, same(failure));
      expect(completed, 0);
      expect(failed, 1);
      expect(controller.canStart, isTrue, reason: 'A failure is retryable.');
    },
  );

  test('reset during work discards the result but keeps the lock', () async {
    final controller = DropletActionController();
    final completer = Completer<void>();
    var completed = 0;
    var failed = 0;

    final future = controller.run(
      operation: () => completer.future,
      onCompleted: () => completed++,
      onError: (_, _) => failed++,
    );
    expect(controller.value.isRunning, isTrue);
    controller.reset();
    // Still locked until the Future settles; no early idle.
    expect(controller.value.isRunning, isTrue);
    expect(controller.canStart, isFalse);

    completer.complete();
    await future;
    expect(controller.value.phase, DropletActionPhase.idle);
    expect(completed, 0);
    expect(failed, 0);
    expect(controller.canStart, isTrue);
  });

  test('reset clears completed and failed back to idle', () async {
    final controller = DropletActionController();
    await controller.run(operation: () async {});
    expect(controller.value.phase, DropletActionPhase.completed);
    controller.reset();
    expect(controller.value.phase, DropletActionPhase.idle);

    await controller.run(operation: () => throw StateError('x'));
    expect(controller.value.phase, DropletActionPhase.failed);
    controller.reset();
    expect(controller.value.phase, DropletActionPhase.idle);
  });

  test(
    'timed reset returns a completed control to idle, not a failed one',
    () async {
      final controller = DropletActionController(
        resetAfter: const Duration(milliseconds: 10),
      );
      await controller.run(operation: () async {});
      expect(controller.value.phase, DropletActionPhase.completed);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(controller.value.phase, DropletActionPhase.idle);

      await controller.run(operation: () => throw StateError('keep'));
      expect(controller.value.phase, DropletActionPhase.failed);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(
        controller.value.phase,
        DropletActionPhase.failed,
        reason: 'A failure is never auto-reset so a retry stays available.',
      );
    },
  );

  test('disposal during work stops notifications and callbacks', () async {
    final controller = DropletActionController();
    final completer = Completer<void>();
    var notifications = 0;
    var completed = 0;
    var failed = 0;
    controller.addListener(() => notifications++);

    final future = controller.run(
      operation: () => completer.future,
      onCompleted: () => completed++,
      onError: (_, _) => failed++,
    );
    expect(notifications, 1, reason: 'Only the running transition.');
    controller.dispose();
    completer.complete();
    await future;

    expect(completed, 0);
    expect(failed, 0);
    expect(notifications, 1, reason: 'No emit after dispose.');
    expect(controller.value.phase, DropletActionPhase.running);
  });

  test('reentrant run from onCompleted cannot double-submit', () async {
    var operations = 0;
    final controller = DropletActionController();
    await controller.run(
      operation: () async {
        operations++;
      },
      onCompleted: () {
        // Reentrant attempt while the controller is completed.
        unawaited(
          controller.run(
            operation: () async {
              operations++;
            },
          ),
        );
      },
    );
    expect(operations, 1);
    expect(controller.value.phase, DropletActionPhase.completed);
  });

  test('a null operation never starts or calls callbacks', () async {
    final controller = DropletActionController();
    var started = 0;
    var completed = 0;
    await controller.run(
      onStarted: () => started++,
      onCompleted: () => completed++,
    );
    expect(started, 0);
    expect(completed, 0);
    expect(controller.value.phase, DropletActionPhase.idle);
  });
}
