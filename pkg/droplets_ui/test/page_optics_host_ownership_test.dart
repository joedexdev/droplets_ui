import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_page_optics.dart';
import 'package:droplets_ui/src/foundation/droplet_page_optics_host.dart';

class _ImageAudit {
  _ImageAudit() {
    _previousCreate = ui.Image.onCreate;
    _previousDispose = ui.Image.onDispose;
    ui.Image.onCreate = _createHook = (image) {
      _previousCreate?.call(image);
      created.add(image);
    };
    ui.Image.onDispose = _disposeHook = (image) {
      _previousDispose?.call(image);
    };
  }

  late final ui.ImageEventCallback? _previousCreate;
  late final ui.ImageEventCallback? _previousDispose;
  late final ui.ImageEventCallback _createHook;
  late final ui.ImageEventCallback _disposeHook;
  final created = <ui.Image>[];

  List<ui.Image> get live =>
      created.where((image) => !image.debugDisposed).toList(growable: false);

  void restore() {
    if (identical(ui.Image.onCreate, _createHook)) {
      ui.Image.onCreate = _previousCreate;
    }
    if (identical(ui.Image.onDispose, _disposeHook)) {
      ui.Image.onDispose = _previousDispose;
    }
  }
}

Widget _hostTree(
  GlobalKey<DropletPageOpticsHostState> hostKey, {
  Size size = const Size(100, 100),
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(
    child: SizedBox(
      width: size.width,
      height: size.height,
      child: DropletPageOpticsHost(
        key: hostKey,
        child: const SizedBox.expand(
          child: ColoredBox(color: Color(0xff224466)),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('successful gather retains its capture until cancellation', (
    tester,
  ) async {
    final hostKey = GlobalKey<DropletPageOpticsHostState>();
    await tester.pumpWidget(_hostTree(hostKey));
    final host = hostKey.currentState!;
    final audit = _ImageAudit();
    addTearDown(audit.restore);

    bool? started;
    await tester.runAsync(() async {
      started = await host.gatherAt(const Offset(50, 50));
    });
    expect(started, isTrue);
    expect(host.isGathering, isTrue);
    expect(audit.created, hasLength(1));
    expect(audit.live, hasLength(1));

    host.cancelGather();
    await tester.pump();
    expect(host.isGathering, isFalse);
    expect(audit.live, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('gatherAt disposes its capture on field validation failure', (
    tester,
  ) async {
    final hostKey = GlobalKey<DropletPageOpticsHostState>();
    await tester.pumpWidget(_hostTree(hostKey));
    final host = hostKey.currentState!;
    final audit = _ImageAudit();
    addTearDown(audit.restore);

    await tester.runAsync(() async {
      await expectLater(
        host.gatherAt(const Offset(50, 50), haze: 300),
        throwsArgumentError,
      );
    });
    expect(host.isGathering, isFalse);
    expect(audit.created, hasLength(1));
    expect(audit.live, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('sweepFrom disposes its capture on field validation failure', (
    tester,
  ) async {
    final hostKey = GlobalKey<DropletPageOpticsHostState>();
    await tester.pumpWidget(_hostTree(hostKey, size: const Size(28, 100)));
    final host = hostKey.currentState!;
    final audit = _ImageAudit();
    addTearDown(audit.restore);
    final callbacks = <String>[];

    await tester.runAsync(() async {
      await expectLater(
        host.sweepFrom(
          hostKey.currentContext!,
          from: PageWaveFrom.top,
          work: () => callbacks.add('work'),
          change: () => callbacks.add('change'),
        ),
        throwsArgumentError,
      );
    });
    expect(callbacks, isEmpty);
    expect(host.isSweeping, isFalse);
    expect(audit.created, hasLength(1));
    expect(audit.live, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sweepFrom disposes post-turn capture when texture preparation fails',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(4000, 3000);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final hostKey = GlobalKey<DropletPageOpticsHostState>();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: DropletPageOpticsHost(
            key: hostKey,
            child: const SizedBox.expand(
              child: ColoredBox(color: Color(0xff224466)),
            ),
          ),
        ),
      );
      final host = hostKey.currentState!;
      final audit = _ImageAudit();
      addTearDown(audit.restore);

      var changed = false;
      late Future<bool> sweep;
      await tester.runAsync(() async {
        sweep = host.sweepFrom(
          hostKey.currentContext!,
          work: () {},
          change: () {
            changed = true;
          },
        );
        for (var i = 0; i < 1000 && !host.isSweeping; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
      });
      expect(host.isSweeping, isTrue);

      for (var i = 0; i < 60 && !changed; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(changed, isTrue);
      // Let the post-turn frame callback complete and start the new capture.
      await tester.pump();
      await tester.pump();

      bool? result;
      await tester.runAsync(() async {
        result = await sweep.timeout(const Duration(seconds: 15));
      });
      expect(result, isFalse);

      expect(host.isSweeping, isFalse);
      // Release the host's retained captures and surface lease, leaving only
      // any handle leaked by the failed preparation.
      host.cancelSweep();
      await tester.pump();
      expect(audit.created.length, greaterThanOrEqualTo(2));
      expect(audit.live, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
