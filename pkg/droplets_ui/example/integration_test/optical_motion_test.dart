import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';

const _stage = Size(320, 224);
const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
const _start = Rect.fromLTRB(51, 64, 239, 160);
const _end = Rect.fromLTRB(58, 58, 268, 166);
const _press = DropletPressLight(
  direction: Offset(-.8, -.6),
  directionalMix: 1,
  glow: DropletLightSpot(
    center: Offset(-40.5, -7.2),
    radius: 85.5,
    amount: .35,
  ),
  white: DropletLightSpot(center: Offset(-40.5, -7.2), radius: 99, amount: .22),
);
final _rest = DropletMaterial(
  tint: const Color(0x26ffffff),
  optics: DropletOptics(pressLight: _press.unlit, thickness: 40.32),
);
const _active = DropletMaterial(
  tint: Color(0x26ffffff),
  optics: DropletOptics(
    pressLight: _press,
    thickness: 53.19,
    refraction: 38.75 / 44,
  ),
);

// Each channel encodes a known source coordinate. Unlike shape centroid,
// this can independently measure optical displacement in the rendered image.
Future<ui.Image> _ramp(double dpr, {bool localSlope = false}) {
  final w = (_stage.width * dpr).round(), h = (_stage.height * dpr).round();
  final rgba = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      final px = (x + .5) / dpr, py = (y + .5) / dpr;
      // Four intensity levels per logical pixel at the displacement probes,
      // with enough reach in both directions. A full-width 8-bit ramp cannot
      // resolve one physical pixel at DPR2; these local linear windows can.
      rgba[i] = localSlope
          ? (4 * (px - (px < 160 ? 42 : 218))).round().clamp(0, 255)
          : (255 * (x + .5) / w).round();
      rgba[i + 1] = localSlope
          ? (4 * (py - (py < 112 ? 44 : 120))).round().clamp(0, 255)
          : (255 * (y + .5) / h).round();
      rgba[i + 2] = 96;
      rgba[i + 3] = 255;
    }
  }
  final ready = Completer<ui.Image>();
  ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, ready.complete);
  return ready.future;
}

Widget _frame(
  GlobalKey stageKey,
  GlobalKey surfaceKey,
  double dpr,
  ui.Image image,
  Rect rect,
  double radius,
  DropletMaterial material,
) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(devicePixelRatio: dpr),
    child: Center(
      child: RepaintBoundary(
        key: stageKey,
        child: SizedBox.fromSize(
          size: _stage,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fromRect(
                rect: rect,
                child: DropletSurface(
                  key: surfaceKey,
                  renderer: .explicit,
                  quality: .reference,
                  material: material,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(radius),
                  ),
                  source: DropletImageSource(
                    image,
                    rect: Rect.fromLTRB(
                      rect.left * dpr,
                      rect.top * dpr,
                      rect.right * dpr,
                      rect.bottom * dpr,
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

Future<ui.Image> _capture(
  WidgetTester tester,
  GlobalKey key,
  double dpr,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() => boundary.toImage(pixelRatio: dpr)))!;
}

Future<ByteData> _pixels(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

Future<void> _save(ui.Image image, String name) async {
  if (_output.isEmpty) return;
  await Directory(_output).create(recursive: true);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
  await File('$_output/$name.png').writeAsBytes(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
}

double _sdf(Offset p, Rect rect, double radius) {
  final q = p - rect.center;
  final x = q.dx.abs() - rect.width / 2 + radius;
  final y = q.dy.abs() - rect.height / 2 + radius;
  return Offset(math.max(x, 0.0), math.max(y, 0.0)).distance +
      math.min(math.max(x, y), 0.0) -
      radius;
}

Map<String, Object> _mask(
  ByteData data,
  int w,
  int h,
  double dpr,
  Rect rect,
  double radius,
) {
  var area = 0, intersection = 0, union = 0, outside = 0;
  var sx = 0.0, sy = 0.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final point = Offset((x + .5) / dpr, (y + .5) / dpr);
      final alpha = data.getUint8((y * w + x) * 4 + 3);
      final d = _sdf(point, rect, radius);
      final actual = alpha >= 128, expected = d <= 0;
      if (actual) {
        area++;
        sx += point.dx;
        sy += point.dy;
      }
      if (actual && expected) intersection++;
      if (actual || expected) union++;
      if (d > 2 / dpr) outside = math.max(outside, alpha);
    }
  }
  // At the horizontal straight edges, exact pixel-cell coverage follows
  // from the rectangle's vertical interval. Unlike a binary silhouette,
  // this rejects a missing half-pixel row even if symmetric thresholding
  // or a different alpha tie convention happens to center the mask.
  var edgeError = 0.0;
  final edgeProbes = <Map<String, Object>>[];
  for (final edge in [rect.top, rect.bottom]) {
    final edgeRow = (edge * dpr).floor();
    for (final fraction in [.375, .5, .625]) {
      final x = ((rect.left + fraction * rect.width) * dpr).floor();
      // Keep the entire pixel cell inside the straight portion of the edge.
      assert(x / dpr >= rect.left + radius);
      assert((x + 1) / dpr <= rect.right - radius);
      for (var y = edgeRow - 1; y <= edgeRow + 1; y++) {
        final height =
            math.min(rect.bottom, (y + 1) / dpr) - math.max(rect.top, y / dpr);
        final expected = (height * dpr).clamp(0.0, 1.0).toDouble() * 255;
        final actual = data.getUint8((y * w + x) * 4 + 3);
        edgeError = math.max(edgeError, (actual - expected).abs());
        if (fraction == .5 && y == edgeRow) {
          edgeProbes.add({
            'x': x,
            'y': y,
            'expected': expected,
            'actual': actual,
          });
        }
      }
    }
  }
  return {
    'areaPixels': area,
    'iou': intersection / union,
    'outsideAlphaMax': outside,
    'centroidError': area == 0
        ? 1e9
        : (Offset(sx / area, sy / area) - rect.center).distance,
    'straightEdgeAlphaMaxError': edgeError,
    'straightEdgeAlphaProbes': edgeProbes,
  };
}

Map<String, Object> _delta(ByteData a, ByteData b) {
  expect(a.lengthInBytes, b.lengthInBytes);
  var sum = 0, maxError = 0, changed = 0;
  for (var i = 0; i < a.lengthInBytes; i++) {
    final e = (a.getUint8(i) - b.getUint8(i)).abs();
    sum += e;
    maxError = math.max(maxError, e);
    if (e > 3) changed++;
  }
  return {
    'mae': sum / a.lengthInBytes,
    'max': maxError,
    'changedChannels': changed,
  };
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'fixed-source retained press trajectory matches fresh states and reverse replay',
    (tester) async {
      final reports = <Map<String, Object>>[];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final dpr in [1.0, 2.0]) {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = Size(640 * dpr, 480 * dpr);
        final source = (await tester.runAsync(() => _ramp(dpr)))!;
        final stageKey = GlobalKey(), surfaceKey = GlobalKey();
        final captured = <double, ByteData>{};
        final phases = [0.0, .25, .5, .75, 1.0, .5, 0.0];
        ByteData? previous;
        final motionRows = <Map<String, Object>>[];
        Rect rect(double t) => Rect.lerp(_start, _end, t)!;
        double radius(double t) => ui.lerpDouble(47.5, 53.5, t)!;
        DropletMaterial material(double t) =>
            DropletMaterial.lerp(_rest, _active, t);
        try {
          await tester.runAsync(
            () => DropletSurface.precache(_rest, explicitSource: true),
          );
          await tester.pumpWidget(
            _frame(
              stageKey,
              surfaceKey,
              dpr,
              source,
              rect(0),
              radius(0),
              material(0),
            ),
          );
          await tester.pumpAndSettle();
          final element = surfaceKey.currentContext;
          for (final (i, t) in phases.indexed) {
            if (i > 0) {
              // Rebuild same retained element; do not settle away intermediate
              // stale-frame defects. These are explicit value steps, not a
              // measurement of real-time physics or frame throughput.
              await tester.pumpWidget(
                _frame(
                  stageKey,
                  surfaceKey,
                  dpr,
                  source,
                  rect(t),
                  radius(t),
                  material(t),
                ),
                duration: const Duration(milliseconds: 16),
              );
            }
            expect(identical(surfaceKey.currentContext, element), isTrue);
            final image = await _capture(tester, stageKey, dpr);
            try {
              final data = (await tester.runAsync(() => _pixels(image)))!;
              final row = <String, Object>{
                'dpr': dpr,
                'step': i,
                'phase': t,
                ..._mask(
                  data,
                  image.width,
                  image.height,
                  dpr,
                  rect(t),
                  radius(t),
                ),
              };
              if (previous != null) {
                row['adjacentDelta'] = _delta(previous, data);
              }
              final first = captured[t];
              if (first == null) {
                captured[t] = data;
              } else {
                row['reverseDelta'] = _delta(first, data);
              }
              previous = data;
              motionRows.add(row);
              await tester.runAsync(
                () => _save(image, 'trajectory-${dpr.toInt()}x-$i'),
              );
            } finally {
              image.dispose();
            }
          }
          // Compare every sampled phase to a newly mounted state, with same
          // source and material, so stale uniforms cannot pass via centroid alone.
          for (final entry in captured.entries) {
            await tester.pumpWidget(const SizedBox());
            final freshStage = GlobalKey(), freshSurface = GlobalKey();
            await tester.pumpWidget(
              _frame(
                freshStage,
                freshSurface,
                dpr,
                source,
                rect(entry.key),
                radius(entry.key),
                material(entry.key),
              ),
            );
            await tester.pumpAndSettle();
            final image = await _capture(tester, freshStage, dpr);
            try {
              final data = (await tester.runAsync(() => _pixels(image)))!;
              final delta = _delta(entry.value, data);
              for (final row in motionRows.where(
                (r) => r['phase'] == entry.key,
              )) {
                row['freshDelta'] = delta;
              }
            } finally {
              image.dispose();
            }
          }
          reports.addAll(motionRows);
        } finally {
          await tester.pumpWidget(const SizedBox());
          source.dispose();
        }
      }
      if (_output.isNotEmpty) {
        await File('$_output/press-trajectory.json')
            .writeAsString(const JsonEncoder.withIndent('  ').convert(reports));
      }
      for (final row in reports) {
        final reason = row.toString();
        expect(row['iou'], greaterThanOrEqualTo(.99), reason: reason);
        expect(row['outsideAlphaMax'], 0, reason: reason);
        expect(row['centroidError'], lessThanOrEqualTo(.25), reason: reason);
        // Allow minor rasterizer quantization, but require real coverage
        // on each edge (a missing half-pixel is an error of 127.5).
        expect(
          row['straightEdgeAlphaMaxError'],
          lessThanOrEqualTo(32),
          reason: reason,
        );
        for (final name in ['freshDelta', 'reverseDelta']) {
          final delta = row[name];
          if (delta is Map) {
            expect(delta['mae'], lessThanOrEqualTo(.1), reason: reason);
            expect(delta['max'], lessThanOrEqualTo(1), reason: reason);
          }
        }
        final adjacent = row['adjacentDelta'];
        if (adjacent is Map) {
          expect(adjacent['changedChannels'], greaterThan(100), reason: reason);
        }
      }
    },
  );

  testWidgets(
    'coordinate ramp measures horizontal and vertical refraction independently of silhouette',
    (tester) async {
      final rows = <Map<String, Object>>[];
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const rect = Rect.fromLTRB(50, 52, 270, 172);
      const material = DropletMaterial(
        tint: Color(0x00000000),
        optics: DropletOptics(
          refraction: 1,
          dispersion: 0,
          light: 0,
          thickness: 38.4,
        ),
      );
      for (final dpr in [1.0, 2.0]) {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = Size(640 * dpr, 480 * dpr);
        final source = (await tester.runAsync(
          () => _ramp(dpr, localSlope: true),
        ))!;
        final key = GlobalKey(), surface = GlobalKey();
        try {
          await tester.runAsync(
            () => DropletSurface.precache(material, explicitSource: true),
          );
          await tester.pumpWidget(
            _frame(key, surface, dpr, source, rect, 32, material),
          );
          await tester.pumpAndSettle();
          final image = await _capture(tester, key, dpr);
          try {
            final base = (await tester.runAsync(() => _pixels(source)))!;
            final actual = (await tester.runAsync(() => _pixels(image)))!;
            for (final (axis, logical, sign) in [
              (0, const Offset(58, 112), 1),
              (0, const Offset(262, 112), -1),
              (1, const Offset(160, 60), 1),
              (1, const Offset(160, 164), -1),
            ]) {
              final x = (logical.dx * dpr).floor(),
                  y = (logical.dy * dpr).floor();
              final p = Offset((x + .5) / dpr, (y + .5) / dpr);
              final i = (y * image.width + x) * 4;
              // At straight mid-edges the forward SDF gradient is axis-aligned.
              // Production nonpress field uses nominal band 50.4*.35.
              final t = (-_sdf(p, rect, 32) / 17.64).clamp(0.0, 1.0);
              final expected =
                  sign * 44 * math.pow(1 - t * t * (3 - 2 * t), 1.6);
              final measured =
                  (actual.getUint8(i + axis) - base.getUint8(i + axis)) / 4;
              rows.add({
                'dpr': dpr,
                'point': [p.dx, p.dy],
                'axis': axis,
                'expectedLogicalShift': expected,
                'measuredLogicalShift': measured,
                'absError': (expected - measured).abs(),
                'absErrorPhysical': (expected - measured).abs() * dpr,
                'alpha': actual.getUint8(i + 3),
              });
            }
            await tester.runAsync(
              () => _save(image, 'displacement-${dpr.toInt()}x'),
            );
          } finally {
            image.dispose();
          }
        } finally {
          await tester.pumpWidget(const SizedBox());
          source.dispose();
        }
      }
      if (_output.isNotEmpty) {
        await File('$_output/optical-displacement.json')
            .writeAsString(const JsonEncoder.withIndent('  ').convert(rows));
      }
      for (final row in rows) {
        expect(row['alpha'], 255, reason: row.toString());
        expect(
          row['absErrorPhysical'],
          lessThanOrEqualTo(1),
          reason: row.toString(),
        );
        expect(
          (row['measuredLogicalShift'] as num).abs(),
          greaterThan(5),
          reason: row.toString(),
        );
      }
    },
  );
}
