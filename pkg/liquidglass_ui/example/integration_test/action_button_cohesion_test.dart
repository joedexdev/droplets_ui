import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/controls/liquid_action_geometry.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(240, 48);
const _material = LiquidMaterial(tint: Color(0x00FFFFFF));

Future<ui.Image> _source(bool cool) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Offset.zero & _size,
    Paint()..color = cool ? const Color(0xFF2458EA) : const Color(0xFFE34024),
  );
  for (var x = 0.0; x < _size.width; x += 12) {
    canvas.drawRect(
      Rect.fromLTWH(x, 0, 3, _size.height),
      Paint()..color = cool ? const Color(0xFF72B5FF) : const Color(0xFFFFBD76),
    );
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(240, 48);
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey key) async =>
    (await tester.runAsync<Uint8List>(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1);
      try {
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      } finally {
        image.dispose();
      }
    }))!;

int _rgb(Uint8List pixels, int x, int y) {
  final i = (y * 240 + x) * 4;
  return pixels[i] + pixels[i + 1] + pixels[i + 2];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('fixed phase native neck samples the real source', (
    tester,
  ) async {
    await tester.runAsync<void>(
      () => LiquidCohesionSurface.precache(_material),
    );
    final warm = (await tester.runAsync(() => _source(false)))!;
    final cool = (await tester.runAsync(() => _source(true)))!;
    final key = GlobalKey();
    final g = LiquidActionGeometry(
      size: _size,
      apart: .85,
      closing: .6,
      rtl: false,
    ).geometry;
    Widget host(ui.Image image) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox.fromSize(
            size: _size,
            child: ColoredBox(
              color: Colors.black,
              child: LiquidCohesionSurface(
                outputSize: _size,
                geometry: g,
                source: LiquidImageSource(image),
                material: _material,
                quality: LiquidQuality.reference,
              ),
            ),
          ),
        ),
      ),
    );
    try {
      await tester.pumpWidget(host(warm));
      await tester.pumpAndSettle();
      final a = await _pixels(tester, key);
      await tester.pumpWidget(host(cool));
      await tester.pumpAndSettle();
      final b = await _pixels(tester, key);
      var witnesses = 0;
      for (var x = 0; x < 240; x++) {
        final p = Offset(x + .5, 24.5);
        if (g.shapes.every((s) => s.distanceTo(p) > .3) &&
            g.distanceTo(p) < -.6) {
          final i = (24 * 240 + x) * 4;
          expect(_rgb(a, x, 24), greaterThan(30));
          expect(a[i] - b[i], greaterThan(30));
          expect(b[i + 2] - a[i + 2], greaterThan(30));
          witnesses++;
        }
      }
      expect(witnesses, greaterThan(0));
      debugPrint(
        'ACTION_FIXED_PHASE witnesses=$witnesses gap=${g.shapes.last.bounds.left - g.shapes.first.bounds.right}',
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      warm.dispose();
      cool.dispose();
    }
  });
  testWidgets(
    'actual action optics connect the gap and sample the explicit image',
    (tester) async {
      await tester.runAsync<void>(
        () => LiquidCohesionSurface.precache(_material),
      );
      final warm = (await tester.runAsync(() => _source(false)))!;
      final cool = (await tester.runAsync(() => _source(true)))!;
      final key = GlobalKey();
      final completion = Completer<void>();
      var calls = 0;
      Widget tree(ui.Image source, {bool reduced = false}) => MaterialApp(
        home: Center(
          child: MediaQuery(
            data: MediaQueryData(
              devicePixelRatio: 1,
              disableAnimations: reduced,
            ),
            child: RepaintBoundary(
              key: key,
              child: SizedBox.fromSize(
                size: _size,
                child: ColoredBox(
                  color: Colors.black,
                  child: LiquidActionButton(
                    material: _material,
                    source: LiquidImageSource(source),
                    quality: LiquidQuality.reference,
                    style: const LiquidButtonStyle(
                      fixedSize: WidgetStatePropertyAll(_size),
                    ),
                    onPressed: () {
                      calls++;
                      return completion.future;
                    },
                    icon: const SizedBox.shrink(),
                    pending: const SizedBox(width: 20, height: 10),
                    success: const SizedBox(width: 20, height: 10),
                    child: const SizedBox(width: 20, height: 10),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      LiquidCohesionGeometry geometry() => tester
          .widget<LiquidCohesionSurface>(find.byType(LiquidCohesionSurface))
          .geometry;
      final oldDilation = timeDilation;
      try {
        await tester.pumpWidget(tree(warm));
        await tester.pumpAndSettle();
        expect(find.byType(LiquidCohesionSurface), findsOneWidget);
        expect(find.byType(LiquidSurface), findsNothing);
        final hit = tester.getRect(find.byType(LiquidActionTarget));
        final idle = await _pixels(tester, key);
        final initial = geometry();
        final a = initial.shapes.first.bounds, b = initial.shapes.last.bounds;
        expect(a.right, lessThan(b.left));
        final gap = ((a.right + b.left) / 2).floor();
        expect(_rgb(idle, gap, 24), 0);
        // The fallback tint is fully transparent; optical body must sample
        // the supplied image, even though the real underlying page is black.
        expect(_rgb(idle, 40, 24), greaterThan(80));
        // Observe the same press-triggered melt before releasing. Native
        // tap() can consume the short transition while dispatching events.
        // This is a phase-observation experiment, not real-time performance.
        // Native integration pumping uses the wall clock, not fake 4ms ticks.
        // Dilate the scheduler so the exact short neck phase is sampled.
        timeDilation = 8;
        final gesture = await tester.startGesture(hit.center);
        var found = false;
        final trace = <String>[];
        for (var frame = 0; frame < 100; frame++) {
          final g = geometry();
          if (g.shapes.length == 2 && g.smoothness > 0) {
            final body = g.shapes.first, drop = g.shapes.last;
            trace.add(
              '$frame: gap=${drop.bounds.left - body.bounds.right}, k=${g.smoothness}',
            );
            // Require a point inside the smooth union but strictly outside
            // BOTH raw shapes, in the gap on the centerline.
            for (
              var x = body.bounds.right.ceil();
              x < drop.bounds.left.floor();
              x++
            ) {
              final p = Offset(x + .5, 24.5);
              if (body.distanceTo(p) > .3 &&
                  drop.distanceTo(p) > .3 &&
                  g.distanceTo(p) < -.6) {
                final pixels = await _pixels(tester, key);
                expect(
                  _rgb(pixels, x, 24),
                  greaterThan(30),
                  reason: 'A genuine optical neck must paint the raw gap.',
                );
                found = true;
                break;
              }
            }
          }
          if (found) break;
          await tester.pump(const Duration(milliseconds: 4));
        }
        expect(
          found,
          isTrue,
          reason:
              'Observe the continuous neck before the shapes overlap. $trace',
        );
        await gesture.up();
        timeDilation = oldDilation;
        await tester.pump();
        expect(calls, 1);
        expect(tester.getRect(find.byType(LiquidActionTarget)), hit);
        completion.complete();
        await tester.pumpAndSettle();
        expect(geometry().shapes, hasLength(1));
        final mergedWarm = await _pixels(tester, key);
        await tester.pumpWidget(tree(cool, reduced: true));
        await tester.pumpAndSettle();
        final mergedCool = await _pixels(tester, key);
        final i = (24 * 240 + 40) * 4;
        expect(mergedWarm[i] - mergedCool[i], greaterThan(30));
        expect(mergedCool[i + 2] - mergedWarm[i + 2], greaterThan(30));
        expect(tester.getRect(find.byType(LiquidActionTarget)), hit);
        expect(tester.takeException(), isNull);
      } finally {
        timeDilation = oldDilation;
        await tester.pumpWidget(const SizedBox.shrink());
        warm.dispose();
        cool.dispose();
      }
    },
  );
}
