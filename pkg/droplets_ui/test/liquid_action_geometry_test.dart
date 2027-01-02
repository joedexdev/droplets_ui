import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/controls/droplet_action_contour.dart';
import 'package:droplets_ui/src/controls/droplet_action_geometry.dart';
import 'package:material_ui/material_ui.dart';

const _size = Size(240, 48);

double _refSmooth(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

// Independent rounded-box + polynomial smooth-min SDF oracle matching pinned
// glass-layer.tsx:835-945 and engine.ts:1011-1036.
double _refRoundedBoxSdf(Offset p, Rect bounds, double radius) {
  final r = math.min(radius, bounds.shortestSide / 2);
  final dx = (p.dx - bounds.center.dx).abs() - bounds.width / 2 + r;
  final dy = (p.dy - bounds.center.dy).abs() - bounds.height / 2 + r;
  final ox = math.max(dx, 0.0);
  final oy = math.max(dy, 0.0);
  return math.sqrt(ox * ox + oy * oy) + math.min(math.max(dx, dy), 0.0) - r;
}

double _refSmin(double a, double b, double k) {
  if (k <= 0) return math.min(a, b);
  final h = (0.5 + 0.5 * (b - a) / k).clamp(0.0, 1.0);
  return b * (1 - h) + a * h - k * h * (1 - h);
}

double _refGeometrySdf(DropletCohesionGeometry geometry, Offset p) {
  final first = geometry.shapes.first;
  var d = _refRoundedBoxSdf(p, first.bounds, first.corners.topLeft.x);
  for (final shape in geometry.shapes.skip(1)) {
    d = _refSmin(
      d,
      _refRoundedBoxSdf(p, shape.bounds, shape.corners.topLeft.x),
      geometry.smoothness,
    );
  }
  return d;
}

class _PathCaptureCanvas implements Canvas {
  final List<Path> drawn = [];
  final List<Paint> paints = [];

  @override
  void drawPath(Path path, Paint paint) {
    drawn.add(Path.from(path));
    paints.add(paint);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

List<CustomPaint> _actionContourPainters(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .where(
      (widget) =>
          widget.painter != null &&
          widget.painter.runtimeType.toString() == '_ActionContourPainter',
    )
    .toList();

({int contours, Rect bounds}) _capture(CustomPainter painter, Size size) {
  final canvas = _PathCaptureCanvas();
  painter.paint(canvas, size);
  final metrics = canvas.drawn.expand((p) => p.computeMetrics()).toList();
  Rect? union;
  for (final path in canvas.drawn) {
    final b = path.getBounds();
    if (!b.isEmpty) union = union == null ? b : union.expandToInclude(b);
  }
  return (contours: metrics.length, bounds: union ?? Rect.zero);
}

void main() {
  test(
    'upstream full-sized drop pulls back, then merges through a real neck',
    () {
      DropletActionGeometry at(
        double t, {
        bool rtl = false,
        double closing = 1,
      }) => DropletActionGeometry(
        size: _size,
        apart: t,
        closing: closing,
        rtl: rtl,
      );
      final idle = at(1);
      final idleBody = idle.geometry.shapes.first.bounds;
      final idleDrop = idle.geometry.shapes.last.bounds;
      expect(idleDrop.width, idleBody.height);
      expect(idleDrop.height, idleBody.height);
      expect(
        idleDrop.left - idleBody.right,
        closeTo(idleBody.height * .25, 1e-9),
      );
      expect(idle.geometry.smoothness, 0);
      expect(
        idle.geometry.contains(
          Offset((idleBody.right + idleDrop.left) / 2, 24),
        ),
        isFalse,
      );
      final neck = at(.83);
      final body = neck.geometry.shapes.first;
      final drop = neck.geometry.shapes.last;
      expect(drop.bounds.width, idleDrop.width);
      expect(body.bounds.width, greaterThan(idleBody.width));
      expect(body.bounds.right, lessThan(drop.bounds.left));
      final gap = Offset((body.bounds.right + drop.bounds.left) / 2, 24);
      expect(body.distanceTo(gap), greaterThan(0));
      expect(drop.distanceTo(gap), greaterThan(0));
      expect(neck.geometry.distanceTo(gap), lessThan(0));
      expect(neck.contour(_size).contains(gap), isTrue);
      final mirrored = at(.83, rtl: true);
      expect(
        mirrored.geometry.distanceTo(Offset(_size.width - gap.dx, gap.dy)),
        closeTo(neck.geometry.distanceTo(gap), 1e-9),
      );
      final merged = at(0);
      expect(merged.geometry.shapes, hasLength(1));
      expect(merged.geometry.smoothness, 0);
      expect(merged.geometry.shapes.first.bounds.width, 236);
      expect(merged.geometry.opticalFrame, Offset.zero & _size);
      expect(merged.contour(_size).contains(gap), isTrue);
    },
  );

  test('bounded contour matches the common SDF away from subpixel edges', () {
    for (final rtl in [false, true]) {
      for (final t in [0.0, .001, .06, .25, .55, .8, .83, .9, 1.0, 1.06]) {
        for (final closing in [0.0, 1.0]) {
          final shape = DropletActionGeometry(
            size: _size,
            apart: t,
            closing: closing,
            rtl: rtl,
          );
          final path = shape.contour(_size);
          for (var x = 2.0; x < 238; x += 3) {
            for (var y = 2.0; y < 46; y += 3) {
              final p = Offset(x, y),
                  d = shape.geometry.distanceTo(Offset(x, y));
              // Polygon tolerance, excluding AA/near-tangent endpoints.
              if (d.abs() > 1.5) {
                expect(
                  path.contains(p),
                  d < 0,
                  reason: 't=$t closing=$closing rtl=$rtl p=$p d=$d',
                );
              }
            }
          }
        }
      }
    }
  });

  testWidgets(
    'no-source fallback retains duplicate prevention and reduced motion',
    (tester) async {
      final first = Completer<void>();
      var calls = 0;
      Widget host(int reset) => MaterialApp(
        home: Center(
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: DropletActionButton(
              resetKey: reset,
              material: DropletMaterial.clear,
              semanticLabel: 'Run action',
              style: const DropletButtonStyle(
                fixedSize: WidgetStatePropertyAll(_size),
              ),
              onPressed: () {
                calls++;
                return first.future;
              },
              child: const Text('Run'),
            ),
          ),
        ),
      );
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(host(0));
        expect(find.byType(DropletCohesionSurface), findsNothing);
        expect(find.byType(DropletSurface), findsNothing);
        final native = find.byType(DropletActionTarget);
        final original = tester.getRect(native);
        final oldCallback = tester
            .widget<DropletActionTarget>(native)
            .onPressed!;
        oldCallback();
        oldCallback();
        await tester.pumpAndSettle();
        expect(calls, 1);
        expect(find.text('Working…'), findsOneWidget);
        expect(tester.getRect(native), original);
        expect(find.byType(DropletCohesionSurface), findsNothing);
        await tester.pumpWidget(host(1));
        expect(tester.widget<DropletActionTarget>(native).onPressed, isNull);
        first.complete();
        await tester.pumpAndSettle();
        expect(find.text('Run'), findsOneWidget);
        expect(find.bySemanticsLabel('Run action'), findsOneWidget);
        expect(tester.widget<DropletActionTarget>(native).onPressed, isNotNull);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        semantics.dispose();
      }
    },
  );

  test('shared contour matches independent glass-layer SDF across dimensions and edges', () {
    // Reference point from glass-layer.tsx:835-945 for 120x48 at apart=0.5,
    // closing=0, press=0, scale=1, hover=0, stretch=(1,1).
    const refSize = Size(120, 48);
    const refH = 48.0;
    const refPull = refH * 1.25 * 0.5;
    final refBridge =
        refH * 0.34 * _refSmooth(0, 0.15, 0.5) * (1 - _refSmooth(0.8, 1, 0.5));
    expect(refPull, 30.0);
    expect(refBridge, closeTo(16.32, 1e-9));
    const refFrame = Size(128, 56);
    final refCenter = refFrame.center(Offset.zero);
    final refGeometry = DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.roundedRect(
          Rect.fromCenter(
            center: refCenter + const Offset(-refPull / 2, 0),
            width: refSize.width - refPull,
            height: refH,
          ),
          corners: BorderRadius.circular(refH / 2),
        ),
        DropletCohesionShape.circle(
          center: refCenter + Offset(refSize.width / 2 - refH / 2, 0),
          radius: refH / 2,
        ),
      ],
      smoothness: refBridge,
      opticalFrame: Offset.zero & refFrame,
    );
    final refPath = dropletActionContourPath(refGeometry, refFrame);
    expect(refPath.computeMetrics().length, 1);
    // At the host center, body SDF = -24, drop SDF = 36 - 24 = 12,
    // smin(-24, 12, 16.32) is strictly negative; contour must contain it.
    expect(_refGeometrySdf(refGeometry, refCenter), lessThan(-20));
    expect(refPath.contains(refCenter), isTrue);

    // Dimensions including standard, tall, narrow (bodyW < bodyH), and wide.
    for (final size in const [
      Size(120, 48),
      Size(240, 48),
      Size(180, 56),
      Size(200, 80),
      Size(80, 48),
      Size(320, 32),
    ]) {
      for (final rtl in [false, true]) {
        for (final t in [0.0, 0.25, 0.5, 0.75, 0.83, 1.0, 1.06]) {
          for (final closing in [0.0, 0.5, 1.0]) {
            final g = DropletActionGeometry(
              size: size,
              apart: t,
              closing: closing,
              rtl: rtl,
            );
            final path = g.contour(size);
            final bounds = path.getBounds();
            expect(
              path.computeMetrics().length,
              greaterThan(0),
              reason: 'size=$size rtl=$rtl t=$t closing=$closing',
            );
            expect(
              bounds.center.dy,
              closeTo(size.height / 2, 0.5),
              reason: 'size=$size rtl=$rtl t=$t closing=$closing',
            );
            final stepX = math.max(3.0, size.width / 40);
            final stepY = math.max(3.0, size.height / 16);
            for (var x = 2.0; x < size.width - 2; x += stepX) {
              for (var y = 2.0; y < size.height - 2; y += stepY) {
                final p = Offset(x, y);
                final d = _refGeometrySdf(g.geometry, p);
                if (d.abs() > 1.5) {
                  expect(
                    path.contains(p),
                    d < 0,
                    reason:
                        'size=$size rtl=$rtl t=$t closing=$closing p=$p d=$d',
                  );
                }
              }
            }
          }
        }
      }
    }

    // Edge cases: empty/non-finite sizes, out-of-range bounds, off-center
    // frame, and overlapping shapes when smoothness is zero.
    expect(
      dropletActionContourPath(refGeometry, Size.zero).computeMetrics(),
      isEmpty,
    );
    expect(
      dropletActionContourPath(
        refGeometry,
        const Size(double.infinity, 48),
      ).computeMetrics(),
      isEmpty,
    );
    final offscreen = DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.circle(center: const Offset(400, 24), radius: 20),
      ],
      smoothness: 8,
    );
    expect(
      dropletActionContourPath(offscreen, const Size(120, 48)).computeMetrics(),
      isEmpty,
    );
    final offCenter = DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.roundedRect(
          const Rect.fromLTWH(10, 12, 60, 24),
          corners: BorderRadius.circular(12),
        ),
        DropletCohesionShape.circle(center: const Offset(82, 24), radius: 12),
      ],
      smoothness: 6,
    );
    final offCenterPath = dropletActionContourPath(
      offCenter,
      const Size(120, 68),
    );
    expect(offCenterPath.getBounds().center.dy, closeTo(24.0, 0.25));
    expect(offCenterPath.getBounds().top, greaterThanOrEqualTo(0));
    expect(offCenterPath.getBounds().bottom, lessThanOrEqualTo(68));

    final overlapping = DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.circle(center: const Offset(30, 24), radius: 20),
        DropletCohesionShape.circle(center: const Offset(44, 24), radius: 20),
      ],
      smoothness: 0,
    );
    expect(
      dropletActionContourPath(
        overlapping,
        const Size(80, 48),
      ).computeMetrics().length,
      1,
    );
  });

  testWidgets(
    'actual DropletActionButton fallback paints body and focus ring at all phases',
    (tester) async {
      Future<List<({Rect frame, Rect bounds, int body, int focus})>> runCase({
        required Size size,
        required bool rtl,
        required DropletMaterial material,
        bool highContrast = false,
        bool reduced = false,
        bool hoverFirst = false,
      }) async {
        final done = Completer<void>();
        final focus = FocusNode();
        final recorded = <({Rect frame, Rect bounds, int body, int focus})>[];
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  disableAnimations: reduced,
                  highContrast: highContrast,
                ),
                child: Directionality(
                  textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                  child: Center(
                    child: DropletActionButton(
                      focusNode: focus,
                      material: material,
                      style: DropletButtonStyle(
                        fixedSize: WidgetStatePropertyAll(size),
                      ),
                      onPressed: () => done.future,
                      child: const Text('Go'),
                    ),
                  ),
                ),
              ),
            ),
          );
          focus.requestFocus();
          await tester.pump();
          final target = tester.getRect(find.byType(DropletActionTarget));
          void sample(String stage) {
            final painters = _actionContourPainters(tester);
            expect(painters, hasLength(2), reason: '$size rtl=$rtl $stage');
            final box = tester.renderObject(
              find.byKey(const ValueKey('action-contour')),
            ) as RenderBox;
            final body = _capture(painters[0].painter!, box.size);
            final ring = _capture(painters[1].painter!, box.size);
            expect(
              body.contours,
              greaterThan(0),
              reason: 'empty body $size rtl=$rtl $stage frame=${box.size}',
            );
            expect(
              ring.contours,
              greaterThan(0),
              reason: 'empty focus $size rtl=$rtl $stage frame=${box.size}',
            );
            expect(
              body.bounds.center.dy,
              closeTo(box.size.height / 2, 0.5),
              reason: 'off-center $size rtl=$rtl $stage bounds=${body.bounds}',
            );
            expect(
              body.bounds.width,
              greaterThan(size.width * 0.75),
              reason: 'sliver $size rtl=$rtl $stage bounds=${body.bounds}',
            );
            recorded.add((
              frame: Offset.zero & box.size,
              bounds: body.bounds,
              body: body.contours,
              focus: ring.contours,
            ));
          }

          sample('idle');
          TestGesture? mouse;
          if (hoverFirst) {
            mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
            await mouse.addPointer(location: target.center);
            await tester.pump();
            for (var i = 0; i < 4; i++) {
              await tester.pump(const Duration(milliseconds: 32));
              sample('hover-$i');
            }
          }
          final press = await tester.startGesture(target.center);
          for (var i = 1; i <= 8; i++) {
            await tester.pump(const Duration(milliseconds: 32));
            sample('press-$i');
          }
          await press.up();
          done.completeError(StateError('split back'));
          await tester.pump();
          for (var i = 1; i <= 12; i++) {
            await tester.pump(const Duration(milliseconds: 32));
            sample('release-$i');
          }
          await tester.pumpAndSettle();
          sample('settled');
          if (mouse != null) await mouse.removePointer();
          expect(tester.takeException(), isNull);
          return recorded;
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          focus.dispose();
        }
      }

      const solid = DropletMaterial.solid(Color(0xFF223344));
      for (final size in const [
        Size(120, 48),
        Size(240, 48),
        Size(180, 56),
        Size(200, 80),
      ]) {
        final ltr = await runCase(size: size, rtl: false, material: solid);
        final rtl = await runCase(size: size, rtl: true, material: solid);
        expect(rtl, hasLength(ltr.length));
        for (var i = 0; i < ltr.length; i++) {
          expect(rtl[i].frame, ltr[i].frame);
          expect(
            rtl[i].bounds.left,
            closeTo(ltr[i].frame.width - ltr[i].bounds.right, 0.5),
            reason: 'size=$size sample=$i',
          );
          expect(
            rtl[i].bounds.right,
            closeTo(ltr[i].frame.width - ltr[i].bounds.left, 0.5),
            reason: 'size=$size sample=$i',
          );
        }
      }

      final clearNoSource = await runCase(
        size: const Size(120, 48),
        rtl: false,
        material: DropletMaterial.clear,
      );
      expect(clearNoSource.any((s) => s.focus == 1), isTrue);

      final highContrast = await runCase(
        size: const Size(120, 48),
        rtl: true,
        material: solid,
        highContrast: true,
      );
      expect(highContrast.any((s) => s.focus == 1), isTrue);

      final hovered = await runCase(
        size: const Size(120, 48),
        rtl: false,
        material: solid,
        hoverFirst: true,
      );
      expect(hovered.first.frame, const Rect.fromLTWH(0, 0, 128, 56));
      expect(hovered.skip(1).any((s) => s.frame.width > 128.5), isTrue);

      final reduced = await runCase(
        size: const Size(120, 48),
        rtl: false,
        material: solid,
        reduced: true,
      );
      expect(
        reduced.every((s) => s.frame == const Rect.fromLTWH(0, 0, 128, 56)),
        isTrue,
      );
    },
  );
}
