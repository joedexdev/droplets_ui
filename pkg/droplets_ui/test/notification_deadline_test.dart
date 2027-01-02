import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

const _solid = DropletMaterial.solid(Color(0xFF607D8B));

final class _CompletionProbe {
  _CompletionProbe(Future<Object?> future) {
    future.then((_) => done = true);
  }

  bool done = false;
}

Widget _toastHost(DropletToastController controller, {int maxVisible = 3}) =>
    WidgetsApp(
      color: const Color(0xffeeeeee),
      pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
        settings: settings,
        pageBuilder: (context, _, _) => builder(context),
      ),
      home: Center(
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              width: 420,
              height: 300,
              child: DropletToastScope(
                controller: controller,
                gather: false,
                maxVisible: maxVisible,
                child: const ColoredBox(color: Color(0xffffffff)),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('snackbar preserves partial active time across lifecycle pause', (
    tester,
  ) async {
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    late BuildContext page;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xffeeeeee),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
        builder: (_, child) => DropletNotificationHost(child: child!),
        home: Builder(
          builder: (context) {
            page = context;
            return const ColoredBox(color: Color(0xffffffff));
          },
        ),
      ),
    );
    final handle = showDropletSnackBar(
      page,
      const DropletSnackBar(
        content: Text('Paused snack'),
        material: _solid,
        duration: Duration(milliseconds: 1000),
      ),
    );
    final handleDone = _CompletionProbe(handle.closed);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 317));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Paused snack'), findsOneWidget);
    expect(handleDone.done, isFalse);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 682));
    expect(handleDone.done, isFalse);
    expect(find.text('Paused snack'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(await handle.closed, DropletSnackBarClosedReason.timeout);
    expect(find.text('Paused snack'), findsNothing);
  });

  testWidgets('snackbar queues the next notice for its full duration', (
    tester,
  ) async {
    late BuildContext page;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xffeeeeee),
        pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
          settings: settings,
          pageBuilder: (context, _, _) => builder(context),
        ),
        builder: (_, child) => DropletNotificationHost(child: child!),
        home: Builder(
          builder: (context) {
            page = context;
            return const ColoredBox(color: Color(0xffffffff));
          },
        ),
      ),
    );
    final first = showDropletSnackBar(
      page,
      const DropletSnackBar(
        content: Text('First'),
        material: _solid,
        duration: Duration(milliseconds: 400),
      ),
    );
    final second = showDropletSnackBar(
      page,
      const DropletSnackBar(
        content: Text('Second'),
        material: _solid,
        duration: Duration(milliseconds: 400),
      ),
    );
    final secondDone = _CompletionProbe(second.closed);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(await first.closed, DropletSnackBarClosedReason.timeout);
    expect(find.text('Second'), findsOneWidget);
    expect(secondDone.done, isFalse);
    await tester.pump(const Duration(milliseconds: 399));
    expect(secondDone.done, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(await second.closed, DropletSnackBarClosedReason.timeout);
  });

  testWidgets('toast hover pause keeps partial active time', (tester) async {
    final controller = DropletToastController();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    try {
      await tester.pumpWidget(_toastHost(controller, maxVisible: 1));
      final handle = controller.show(
        const DropletToast(
          title: Text('Hoverable'),
          material: _solid,
          duration: Duration(milliseconds: 1000),
        ),
      );
      final handleDone = _CompletionProbe(handle.closed);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 317));
      await mouse.addPointer(
        location: tester.getCenter(find.text('Hoverable')),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Hoverable'), findsOneWidget);
      expect(handleDone.done, isFalse);

      await mouse.moveTo(const Offset(1, 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 682));
      expect(handleDone.done, isFalse);
      expect(find.text('Hoverable'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(await handle.closed, DropletSnackBarClosedReason.timeout);
      expect(find.text('Hoverable'), findsNothing);
    } finally {
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('toast deadlines support overlap, staggering and timeout', (
    tester,
  ) async {
    final controller = DropletToastController();
    try {
      await tester.pumpWidget(_toastHost(controller, maxVisible: 2));
      final early = controller.show(
        const DropletToast(
          title: Text('Early'),
          material: _solid,
          duration: Duration(milliseconds: 300),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final late = controller.show(
        const DropletToast(
          title: Text('Late'),
          material: _solid,
          duration: Duration(milliseconds: 500),
        ),
      );
      final earlyDone = _CompletionProbe(early.closed);
      final lateDone = _CompletionProbe(late.closed);
      await tester.pump();
      await tester.pump();
      expect(find.text('Early'), findsOneWidget);
      expect(find.text('Late'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 199));
      expect(earlyDone.done, isFalse);
      expect(lateDone.done, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(await early.closed, DropletSnackBarClosedReason.timeout);
      expect(lateDone.done, isFalse);
      expect(find.text('Late'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 199));
      expect(lateDone.done, isFalse);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(await late.closed, DropletSnackBarClosedReason.timeout);
      expect(find.text('Late'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('toast replacement restarts the full countdown and persistence', (
    tester,
  ) async {
    final controller = DropletToastController();
    try {
      await tester.pumpWidget(_toastHost(controller, maxVisible: 1));
      final handle = controller.show(
        const DropletToast(
          title: Text('Before'),
          material: _solid,
          duration: Duration(milliseconds: 500),
        ),
      );
      final replacedDone = _CompletionProbe(handle.closed);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      handle.replace(
        const DropletToast(
          title: Text('After'),
          material: _solid,
          duration: Duration(milliseconds: 500),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 499));
      expect(replacedDone.done, isFalse);
      expect(find.text('After'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(await handle.closed, DropletSnackBarClosedReason.timeout);

      final persistent = controller.show(
        const DropletToast(
          title: Text('Sticky'),
          material: _solid,
          duration: Duration(milliseconds: 100),
        ),
      );
      final persistentDone = _CompletionProbe(persistent.closed);
      await tester.pump();
      await tester.pump();
      persistent.replace(
        const DropletToast(
          title: Text('Still here'),
          material: _solid,
          duration: Duration(milliseconds: 100),
          persist: true,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(find.text('Still here'), findsOneWidget);
      expect(persistentDone.done, isFalse);
      persistent.close();
      await tester.pumpAndSettle();
      expect(await persistent.closed, DropletSnackBarClosedReason.hide);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('simultaneous toast deadlines share a single wakeup', (
    tester,
  ) async {
    final controller = DropletToastController();
    var fired = 0;
    await runZoned(
      () async {
        await tester.pumpWidget(_toastHost(controller));
        final handles = [
          for (var i = 0; i < 3; i++)
            controller.show(
              DropletToast(
                title: Text('Item $i'),
                material: _solid,
                duration: const Duration(seconds: 4),
              ),
            ),
        ];
        await tester.pump();
        await tester.pump();
        fired = 0;
        await tester.pump(const Duration(milliseconds: 3999));
        expect(fired, 0);
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pumpAndSettle();
        expect(fired, 1);
        for (final handle in handles) {
          expect(await handle.closed, DropletSnackBarClosedReason.timeout);
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
      zoneSpecification: ZoneSpecification(
        createTimer: (_, parent, zone, duration, callback) =>
            parent.createTimer(zone, duration, () {
              fired++;
              callback();
            }),
        createPeriodicTimer: (_, parent, zone, duration, callback) =>
            parent.createPeriodicTimer(zone, duration, (timer) {
              fired++;
              callback(timer);
            }),
      ),
    );
  });

  testWidgets('zero duration toast times out on the next deadline tick', (
    tester,
  ) async {
    final controller = DropletToastController();
    try {
      await tester.pumpWidget(_toastHost(controller, maxVisible: 1));
      final handle = controller.show(
        const DropletToast(
          title: Text('Instant'),
          material: _solid,
          duration: Duration.zero,
        ),
      );
      await tester.pumpAndSettle();
      expect(await handle.closed, DropletSnackBarClosedReason.timeout);
      expect(find.text('Instant'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
