import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_scene.dart'
    show LiquidSceneFrame;
import 'package:liquidglass_ui/src/foundation/liquid_shader_programs.dart';
import 'package:material_ui/material_ui.dart';

// Independent evaluation of the pinned single-body exterior formula in
// physical pixels. The body interior and its source are compared separately.
const body = Rect.fromLTWH(93, 70, 134, 64);
const stageSize = Size(320, 240);
double smooth(double a, double b, double v) {
  final t = ((v - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

double distance(Offset p) {
  final local = p - body.center;
  final q = Offset(local.dx.abs() - 35, local.dy);
  return Offset(math.max(q.dx, 0), q.dy).distance - 32;
}

double restAlpha(Offset p, double dpr) {
  final d = distance(p);
  if (d <= 0) return 0;
  const unit = 64 / 120;
  final near =
      1 -
      smooth(-6 * unit, 20.4 * unit, distance(p - const Offset(0, 11 * unit)));
  final far =
      1 -
      smooth(
        -10 * unit,
        30.6 * unit,
        distance(p - const Offset(0, 17.6 * unit)),
      );
  final fade = smooth(-.1, .9, (p.dy - body.center.dy) / 32) * .92 + .08;
  final bounds = Rect.fromLTRB(
    body.left - 8,
    body.top - 10,
    body.right + 8,
    body.bottom + 55,
  );
  final edge = [
    p.dx - bounds.left,
    bounds.right - p.dx,
    p.dy - bounds.top,
    bounds.bottom - p.dy,
  ].reduce(math.min);
  final a =
      (near + far) *
      .066 *
      fade *
      smooth(-4 * unit, 14 * unit, d) *
      smooth(0, 14, edge * dpr);
  return (1 - math.pow(1 - a.clamp(0.0, .85), 1 / 2.2)) *
      smooth(-1 / dpr, 1 / dpr, d);
}

Future<Uint8List> pixels(WidgetTester tester, GlobalKey key, double dpr) async {
  return (await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: dpr);
    try {
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return Uint8List.fromList(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  }))!;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  for (final dpr in [1.0, 2.0]) {
    testWidgets(
      'single body exterior shadow at DPR $dpr retains scene and native hit geometry',
      (tester) async {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = Size(760 * dpr, 720 * dpr);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final controller = LiquidSceneController();
        final key = GlobalKey();
        final background = const ColoredBox(color: Color(0xffeeeeee));
        var hits = 0;
        Widget host(bool shadow, {bool contrast = false}) => MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(highContrast: contrast, disableAnimations: true),
                child: Center(
                  child: RepaintBoundary(
                    key: key,
                    child: SizedBox.fromSize(
                      size: stageSize,
                      child: LiquidScene(
                        controller: controller,
                        pixelRatio: dpr,
                        background: background,
                        child: Stack(
                          children: [
                            Positioned.fromRect(
                              rect: body,
                              child: LiquidButton(
                                shadows: shadow,
                                material: const LiquidMaterial(
                                  tint: Colors.transparent,
                                ),
                                onPressed: () => hits++,
                                child: const Text('Play'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final surface = find.byType(LiquidSurface);
        final painter = find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_ButtonShadowPainter',
        );
        await tester.runAsync(
          () => LiquidShaderPrograms.loadAsset(
            'packages/liquidglass_ui/shaders/button_shadow.frag',
          ),
        );
        Future<void> ready(bool shadow) async {
          final clock = Stopwatch()..start();
          while (clock.elapsed < const Duration(seconds: 20)) {
            await tester.pump(const Duration(milliseconds: 16));
            final scene = find.descendant(
              of: surface,
              matching: find.byWidgetPredicate(
                (w) => w.runtimeType.toString() == '_ScenePaint',
              ),
            );
            if (scene.evaluate().length == 1 &&
                (painter.evaluate().length == 1) == shadow &&
                LiquidSceneFrame.maybeOf(tester.element(surface))?.value !=
                    null) {
              return;
            }
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 5)),
            );
          }
          fail('Actual scene renderer and shadow readiness did not converge');
        }

        try {
          await tester.pumpWidget(host(false));
          await ready(false);
          final frame = LiquidSceneFrame.maybeOf(tester.element(surface))!
              .value;
          final captureCount = controller.captureCount;
          final bounds = tester.getRect(find.byType(LiquidActionTarget));
          final plain = await pixels(tester, key, dpr);
          await tester.pumpWidget(host(true));
          await ready(true);
          final shaded = await pixels(tester, key, dpr);
          expect(tester.getRect(find.byType(LiquidActionTarget)), bounds);
          expect(controller.captureCount, captureCount);
          expect(
            LiquidSceneFrame.maybeOf(tester.element(surface))!.value,
            same(frame),
          );
          var samples = 0, witnesses = 0, sum = 0.0, maxError = 0.0;
          var interior = 0, distant = 0;
          final width = (stageSize.width * dpr).round(),
              height = (stageSize.height * dpr).round();
          for (var y = 0; y < height; y++) {
            for (var x = 0; x < width; x++) {
              final p = Offset((x + .5) / dpr, (y + .5) / dpr),
                  i = (y * width + x) * 4;
              final actual = plain[i] - shaded[i];
              if (distance(p) < -2) interior = math.max(interior, actual.abs());
              if (!body.inflate(60).contains(p)) {
                distant = math.max(distant, actual.abs());
              }
              if (distance(p) <= 2) continue;
              final expected = plain[i] * restAlpha(p, dpr);
              if (expected > 2) {
                final error = (actual - expected).abs();
                samples++;
                sum += error;
                maxError = math.max(maxError, error);
                if (actual > 2) witnesses++;
              }
            }
          }
          debugPrint(
            'BUTTON_SHADOW DPR=$dpr samples=$samples witnesses=$witnesses mean=${sum / samples} max=$maxError interior=$interior distant=$distant',
          );
          expect(samples, greaterThan(100));
          expect(witnesses, greaterThan(samples * .9));
          expect(sum / samples, lessThanOrEqualTo(1.5));
          expect(maxError, lessThanOrEqualTo(4));
          expect(interior, 0);
          expect(distant, 0);
          await tester.tap(find.byType(LiquidActionTarget));
          expect(hits, 1);
          await tester.pumpWidget(host(false));
          await ready(false);
          expect(painter, findsNothing);
          await tester.pumpWidget(host(true, contrast: true));
          await tester.pumpAndSettle();
          expect(painter, findsNothing);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          controller.dispose();
        }
      },
    );
  }
}
