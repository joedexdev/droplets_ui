import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

const _size = Size(420, 300);

class _Page extends CustomPainter {
  const _Page();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFE5432F),
    );
    for (var x = 8.0; x < size.width; x += 16) {
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 8, size.height),
        Paint()..color = const Color(0xFF1556DD),
      );
    }
  }

  @override
  bool shouldRepaint(_Page oldDelegate) => false;
}

Future<Uint8List> _rgba(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

Future<Uint8List> _capture(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        return await _rgba(image);
      } finally {
        image.dispose();
      }
    }))!;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'scoped arrival uses actual bounded page source and warps pixels',
    (tester) async {
      await tester.runAsync(DropletGatherSurface.precache);
      final controller = DropletToastController();
      final stage = GlobalKey();
      final oldDilation = timeDilation;
      final oldPolicy = binding.framePolicy;
      binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(760, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      try {
        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xffeeeeee),
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, _) => builder(context),
            ),
            home: Center(
              child: RepaintBoundary(
                key: stage,
                child: SizedBox.fromSize(
                  size: _size,
                  child: DropletToastScope(
                    controller: controller,
                    child: const CustomPaint(painter: _Page()),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final baseline = await _capture(tester, stage);
        // The native clock, capture deadline and shader loading are real.
        // Explicitly observe frames rather than depending on the number of
        // pumps fitting into an arbitrarily fast or slow host interval.
        final scope = tester.element(find.byType(DropletToastScope));
        final media = MediaQuery.of(scope);
        expect(media.disableAnimations, isFalse);
        expect(media.accessibleNavigation, isFalse);
        expect(media.highContrast, isFalse);
        expect(TickerMode.valuesOf(scope).enabled, isTrue);
        expect(
          binding.lifecycleState,
          anyOf(isNull, AppLifecycleState.resumed),
        );
        timeDilation = 4;
        final clock = Stopwatch()..start();
        final handle = controller.show(
          const DropletToast(title: Text('New notification'), persist: true),
        );
        final gather = find.byType(DropletGatherSurface);
        var observed = false;
        var mountedFrames = 0;
        var painterFrames = 0;
        var peak = 0.0;
        while (clock.elapsed < const Duration(seconds: 8)) {
          await tester.pump(const Duration(milliseconds: 16));
          if (gather.evaluate().isEmpty) continue;
          mountedFrames++;
          final surface = tester.widget<DropletGatherSurface>(gather);
          final p = surface.frame;
          if (p == null) continue;
          if (p.gather > peak) peak = p.gather;
          if (find
              .descendant(
                of: gather,
                matching: find.byWidgetPredicate(
                  (widget) =>
                      widget is CustomPaint &&
                      widget.painter.runtimeType.toString() == '_GatherPainter',
                ),
              )
              .evaluate()
              .isEmpty) {
            continue;
          }
          painterFrames++;
          if (p.gather < .2) continue;
          expect(surface.field.viewportWidth, _size.width);
          expect(surface.field.viewportHeight, _size.height);
          expect(surface.field.haze, 40);
          final source = surface.source.image;
          expect(source.width * source.height, lessThanOrEqualTo(2000000));
          final raw = (await tester.runAsync(() => _rgba(source)))!;
          // Capture must contain the actual striped page, not the toast stack.
          final x = (source.width * 2 / _size.width).floor();
          final y = (source.height * 150 / _size.height).floor();
          final pixel = (y * source.width + x) * 4;
          expect(raw.sublist(pixel, pixel + 4), [229, 67, 47, 255]);
          final bent = await _capture(tester, stage);
          var changed = 0;
          for (var py = 130; py < 270; py += 2) {
            for (var px = 24; px < 396; px += 2) {
              final i = (py * 420 + px) * 4;
              if ((baseline[i] - bent[i]).abs() > 15) changed++;
            }
          }
          expect(changed, greaterThan(30));
          observed = true;
          break;
        }
        debugPrint(
          'TOAST_GATHER elapsed=${clock.elapsedMilliseconds}ms '
          'mounted=$mountedFrames painter=$painterFrames peak=$peak '
          'observed=$observed',
        );
        expect(
          observed,
          isTrue,
          reason: 'Must observe actual Gather shader pixels.',
        );
        timeDilation = oldDilation;
        handle.close();
        await tester.pumpAndSettle();
        expect(await handle.closed, DropletSnackBarClosedReason.hide);
        expect(gather, findsNothing);
      } finally {
        timeDilation = oldDilation;
        await tester.pumpWidget(const SizedBox.shrink());
        binding.framePolicy = oldPolicy;
      }
    },
  );
}
