import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/widgets.dart';
import 'package:droplets_ui_example/docs_main.dart';

const _red = Color(0xffef143c), _green = Color(0xff0af538);
const _markers = Row(
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  children: [
    SizedBox.square(dimension: 20, child: ColoredBox(color: _red)),
    SizedBox.square(dimension: 20, child: ColoredBox(color: _green)),
  ],
);

class _Stripes extends CustomPainter {
  const _Stripes();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xffe7e7e7);
    canvas.drawRect(Offset.zero & size, paint);
    paint.color = const Color(0xff444444);
    for (var x = 0.0; x < size.width; x += 20) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 7, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_Stripes oldDelegate) => false;
}

/// Strong foreground colors far apart on the same card. Geometry/hit tests
/// pass even when the page's captured pixels composite *over* these targets.
Future<(int, int, Uint8List)> _samples(
  WidgetTester tester,
  GlobalKey key,
) async => (await tester.runAsync(() async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 1);
  try {
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final Uint8List rgba = bytes.buffer.asUint8List(
      bytes.offsetInBytes,
      bytes.lengthInBytes,
    );
    int red = 0, green = 0;
    for (int i = 0; i < rgba.length; i += 4) {
      if (rgba[i] > 195 && rgba[i + 1] < 57 && rgba[i + 2] < 95) red++;
      if (rgba[i] < 55 && rgba[i + 1] > 205 && rgba[i + 2] < 90) green++;
    }
    // Sample the still-live page outside the toast too: preserving the
    // foreground by accidentally cancelling the entire shader must fail.
    final page = <int>[];
    for (var y = image.height ~/ 3; y < 2 * image.height ~/ 3; y += 4) {
      for (var x = 0; x < image.width; x += 4) {
        page.add(rgba[(y * image.width + x) * 4]);
      }
    }
    return (red, green, Uint8List.fromList(page));
  } finally {
    image.dispose();
  }
}))!;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final portal in [true, false]) {
    testWidgets(
      'real page Gather does not paint over ${portal ? "portalled" : "inline"} toast edges',
      (tester) async {
        await tester.runAsync(DropletGatherSurface.precache);
        final controller = DropletToastController(), capture = GlobalKey();
        final oldPolicy = binding.framePolicy;
        final oldDelay = timeDilation;
        binding.framePolicy =
            LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
        try {
          await tester.pumpWidget(
            RepaintBoundary(
              key: capture,
              child: DropletDocsApp(
                homeBuilder: (_) => DropletToastScope(
                  controller: controller,
                  useOverlay: portal,
                  rippleTarget: DropletToastRippleTarget.rootHost,
                  child: const SizedBox.expand(
                    child: CustomPaint(painter: _Stripes()),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          // Slow the animations to sample the actual composited image while
          // the page mesh is active, not after it returns to rest.
          final clean = (await _samples(tester, capture)).$3;
          var warped = 0;
          timeDilation = 2;
          controller.show(
            const DropletToast(
              title: _markers,
              persist: true,
              showCloseIcon: false,
            ),
          );
          final surface = find.byType(DropletGatherSurface);
          final clock = Stopwatch()..start();
          final samples = <(int, int)>[];
          while (clock.elapsed < const Duration(seconds: 8)) {
            await tester.pump(const Duration(milliseconds: 16));
            if (surface.evaluate().isEmpty) {
              if (samples.isNotEmpty) break;
              continue;
            }
            final frame = tester.widget<DropletGatherSurface>(surface).frame;
            // The ripple follows release. The arrival is fully opaque and still
            // on screen while the captured page's expanding wave crosses it.
            if (frame == null || frame.ring <= .15 || frame.front < 100) {
              continue;
            }
            final (red, green, page) = await _samples(tester, capture);
            var changed = 0;
            for (var i = 0; i < page.length; i++) {
              if ((page[i] - clean[i]).abs() > 24) changed++;
            }
            if (changed > warped) warped = changed;
            samples.add((red, green));
          }
          await tester.pumpAndSettle();
          final (red, green, _) = await _samples(tester, capture);
          final settled = (red, green);
          expect(
            warped,
            greaterThan(40),
            reason: 'page outside the foreground must still warp',
          );
          expect(settled.$1, greaterThan(300));
          expect(settled.$2, greaterThan(300));
          expect(samples.length, greaterThanOrEqualTo(2));
          final weakest = samples.reduce(
            (a, b) => (a.$1 < b.$1 ? a.$1 : b.$1, a.$2 < b.$2 ? a.$2 : b.$2),
          );
          debugPrint(
            'TOAST_FOREGROUND portal=$portal activeSamples=${samples.length} weakest=$weakest settled=$settled warpedSamples=$warped',
          );
          expect(
            weakest.$1,
            greaterThan(settled.$1 * .65),
            reason: 'left title edge eclipsed by page capture',
          );
          expect(
            weakest.$2,
            greaterThan(settled.$2 * .65),
            reason: 'right action edge eclipsed by page capture',
          );
        } finally {
          timeDilation = oldDelay;
          await tester.pumpWidget(const SizedBox.shrink());
          binding.framePolicy = oldPolicy;
        }
      },
    );
  }
}
