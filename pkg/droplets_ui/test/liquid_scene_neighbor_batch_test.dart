import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';

void main() {
  testWidgets('neighbor mutations share one repaint notification per batch', (
    tester,
  ) async {
    const count = 32;
    const background = Color(0xff112233);
    const tint = Color(0xffee4411);
    final controller = DropletSceneController();
    final keys = List.generate(count, (_) => GlobalKey());
    final identities = List.generate(count, (_) => Object());
    late BuildContext scopeContext;
    DropletSceneFrame? captured;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 160,
            height: 80,
            child: DropletScene(
              controller: controller,
              pixelRatio: 1,
              background: const ColoredBox(color: background),
              child: Builder(
                builder: (context) {
                  scopeContext = context;
                  captured = DropletSceneFrame.maybeOf(context)?.value;
                  return Stack(
                    children: [
                      for (var i = 0; i < count; i++)
                        Positioned(
                          left: (i % 8) * 20.0,
                          top: (i ~/ 8) * 20.0,
                          child: SizedBox(key: keys[i], width: 10, height: 10),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 50 && captured == null; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump();
    }
    final frame = captured!;
    final signal = frame.geometryChanges!;
    var notifications = 0;
    final listeners = List<VoidCallback>.generate(
      count,
      (_) => () {
        notifications++;
      },
    );
    for (final listener in listeners) {
      signal.addListener(listener);
    }
    void registerAll() {
      for (var i = 0; i < count; i++) {
        DropletScene.reportNeighbor(
          scopeContext,
          identities[i],
          keys[i].currentContext!.findRenderObject()! as RenderBox,
          BorderRadius.zero,
          tint,
        );
      }
    }

    try {
      final captureCount = controller.captureCount;
      registerAll();
      expect(frame.hasNeighbors, isTrue);
      final composite = frame.imageWithNeighbors()!;
      final pixels = await tester.runAsync(
        () => composite.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      expect(pixels!.getUint32((5 * 160 + 5) * 4), 0xee4411ff);
      expect(pixels.getUint32((15 * 160 + 15) * 4), 0x112233ff);
      await tester.pump();
      final registrationNotifications = notifications;
      notifications = 0;
      registerAll();
      await tester.pump();
      expect(notifications, 0, reason: 'identical registrations stay idle');
      expect(frame.imageWithNeighbors(), same(composite));

      for (final identity in identities) {
        DropletScene.removeNeighbor(scopeContext, identity);
      }
      expect(frame.hasNeighbors, isFalse);
      expect(frame.imageWithNeighbors(), isNull);
      await tester.pump();
      final removalNotifications = notifications;
      notifications = 0;
      controller.invalidateGeometry();
      expect(
        notifications,
        count,
        reason: 'explicit geometry stays synchronous',
      );
      expect(controller.captureCount, captureCount);
      // Record real listener invocations, not estimated GPU/frame speedups.
      // ignore: avoid_print
      print(
        'NEIGHBOR_BATCH registrations=$registrationNotifications '
        'removals=$removalNotifications listeners=$count',
      );
      expect(registrationNotifications, count);
      expect(removalNotifications, count);
    } finally {
      for (final listener in listeners) {
        signal.removeListener(listener);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });
}
