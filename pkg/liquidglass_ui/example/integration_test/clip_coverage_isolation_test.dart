import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _stage = Size(320, 224);
const _start = Rect.fromLTRB(51, 64, 239, 160);
const _end = Rect.fromLTRB(58, 58, 268, 166);
const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
const _subcells = 8;

enum _Draw { exact, inflated, transformAware, clipFill, unclippedExact }

class _Case {
  const _Case(this.dpr, this.phase, this.scale);

  final double dpr, phase, scale;
  Rect get layout => Rect.lerp(_start, _end, phase)!;
  double get radius => ui.lerpDouble(47.5, 53.5, phase)!;
  Rect get painted => Rect.fromLTWH(
    layout.left,
    layout.top,
    layout.width * scale,
    layout.height * scale,
  );
  String get name =>
      '${dpr.toInt()}x-p${(phase * 100).round()}-s${(scale * 100).round()}';
}

class _OpaquePainter extends CustomPainter {
  const _OpaquePainter(this.draw, this.dpr, this.scale);

  final _Draw draw;
  final double dpr, scale;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xff467bd3);
    final bounds = Offset.zero & size;
    switch (draw) {
      case _Draw.exact:
      case _Draw.unclippedExact:
        canvas.drawRect(bounds, paint);
      case _Draw.inflated:
        canvas.drawRect(bounds.inflate(1 / dpr), paint);
      case _Draw.transformAware:
        canvas.drawRect(bounds.inflate(1 / (dpr * scale)), paint);
      case _Draw.clipFill:
        canvas.drawPaint(paint);
    }
  }

  @override
  bool shouldRepaint(_OpaquePainter oldDelegate) =>
      draw != oldDelegate.draw ||
      dpr != oldDelegate.dpr ||
      scale != oldDelegate.scale;
}

Widget _frame(GlobalKey key, _Case scenario, _Draw draw) {
  // Match the optical trajectory layout, ClipPath and nominal paint size.
  // In the downscale case the ancestor transform leaves the clip and
  // CustomPaint local geometry untouched. All variants share this tree.
  Widget surface = ClipPath(
    clipper: ShapeBorderClipper(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(scenario.radius),
      ),
      textDirection: TextDirection.ltr,
    ),
    clipBehavior: draw == _Draw.unclippedExact ? Clip.none : Clip.antiAlias,
    child: CustomPaint(
      painter: _OpaquePainter(draw, scenario.dpr, scenario.scale),
      child: const SizedBox.expand(),
    ),
  );
  if (scenario.scale != 1) {
    surface = Transform.scale(
      scale: scenario.scale,
      alignment: Alignment.topLeft,
      child: surface,
    );
  }
  return Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(devicePixelRatio: scenario.dpr),
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox.fromSize(
            size: _stage,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fromRect(rect: scenario.layout, child: surface),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

double _sdf(double x, double y, Rect rect, double radius) {
  final dx = (x - rect.center.dx).abs() - rect.width / 2 + radius;
  final dy = (y - rect.center.dy).abs() - rect.height / 2 + radius;
  final ox = math.max(dx, 0.0), oy = math.max(dy, 0.0);
  return math.sqrt(ox * ox + oy * oy) +
      math.min(math.max(dx, dy), 0.0) -
      radius;
}

double _coverage(int x, int y, double dpr, Rect rect, double radius) {
  final cx = (x + .5) / dpr, cy = (y + .5) / dpr;
  final distance = _sdf(cx, cy, rect, radius);
  final halfDiagonal = math.sqrt(.5) / dpr;
  if (distance < -halfDiagonal) return 1;
  if (distance > halfDiagonal) return 0;
  // Exact overlap for cells wholly in the straight horizontal strip, or
  // every cell of the unclipped rectangular control. Curved edge cells
  // use deterministic subcell integration, not engine coverage as oracle.
  if (radius == 0 ||
      (x / dpr >= rect.left + radius && (x + 1) / dpr <= rect.right - radius)) {
    final dx =
        math.min(rect.right, (x + 1) / dpr) - math.max(rect.left, x / dpr);
    final dy =
        math.min(rect.bottom, (y + 1) / dpr) - math.max(rect.top, y / dpr);
    return math.max(dx, 0.0) * math.max(dy, 0.0) * dpr * dpr;
  }
  var hits = 0;
  for (var sy = 0; sy < _subcells; sy++) {
    for (var sx = 0; sx < _subcells; sx++) {
      if (_sdf(
            (x + (sx + .5) / _subcells) / dpr,
            (y + (sy + .5) / _subcells) / dpr,
            rect,
            radius,
          ) <=
          0) {
        hits++;
      }
    }
  }
  return hits / (_subcells * _subcells);
}

Map<String, Object> _measure(
  Uint8List alpha,
  int width,
  int height,
  _Case scenario,
  _Draw draw,
) {
  final rect = scenario.painted, dpr = scenario.dpr;
  final radius = draw == _Draw.unclippedExact
      ? 0.0
      : scenario.radius * scenario.scale;
  final center = rect.center;
  var area = 0, intersection = 0, union = 0;
  var outsideMax = 0, outsideCount = 0, interiorMin = 255;
  var sx = 0.0, sy = 0.0, weight = 0.0, wx = 0.0, wy = 0.0;
  var idealArea = 0.0, idealX = 0.0, idealY = 0.0, l1 = 0.0;
  for (var y = 0; y < height; y++) {
    final py = (y + .5) / dpr;
    for (var x = 0; x < width; x++) {
      final px = (x + .5) / dpr;
      final a = alpha[y * width + x];
      final d = _sdf(px, py, rect, radius);
      final actual = a >= 128, expected = d <= 0;
      if (actual) {
        area++;
        sx += px - center.dx;
        sy += py - center.dy;
      }
      if (actual && expected) intersection++;
      if (actual || expected) union++;
      if (d > 2 / dpr && a > 0) {
        outsideMax = math.max(outsideMax, a);
        outsideCount++;
      }
      if (d < -2 / dpr) interiorMin = math.min(interiorMin, a);
      final w = a / 255;
      weight += w;
      wx += w * (px - center.dx);
      wy += w * (py - center.dy);
      final coverage = _coverage(x, y, dpr, rect, radius);
      idealArea += coverage;
      idealX += coverage * (px - center.dx);
      idealY += coverage * (py - center.dy);
      l1 += (w - coverage).abs();
    }
  }
  // For each horizontal edge, sample three adjacent rows across three
  // columns in the straight portion, including the original center probe.
  var edgeError = 0.0;
  final rows = <Map<String, Object>>[];
  for (final (name, edge) in [('top', rect.top), ('bottom', rect.bottom)]) {
    final row = (edge * dpr).floor();
    for (var y = row - 1; y <= row + 1; y++) {
      final probes = <Map<String, Object>>[];
      for (final fraction in [.375, .5, .625]) {
        final x = ((rect.left + fraction * rect.width) * dpr).floor();
        // Check the exact overlap oracle really applies to the whole cell.
        expect(x / dpr, greaterThanOrEqualTo(rect.left + radius));
        expect((x + 1) / dpr, lessThanOrEqualTo(rect.right - radius));
        final overlap =
            math.min(rect.bottom, (y + 1) / dpr) - math.max(rect.top, y / dpr);
        final expected = overlap.clamp(0.0, 1 / dpr).toDouble() * dpr * 255;
        final actual = alpha[y * width + x];
        edgeError = math.max(edgeError, (actual - expected).abs());
        probes.add({'x': x, 'actual': actual, 'expected': expected});
      }
      rows.add({'edge': name, 'y': y, 'probes': probes});
    }
  }
  double error(double x, double y, double mass) =>
      mass == 0 ? 1e9 : math.sqrt(x * x + y * y) / mass;
  return {
    'oracle': radius == 0 ? 'rectangle' : 'roundedRectangle',
    'areaPixels': area,
    'idealAreaPixels': idealArea,
    'actualAlphaAreaPixels': weight,
    'iou': union == 0 ? 0.0 : intersection / union,
    'outsideAlphaMax': outsideMax,
    'outsidePixelCount': outsideCount,
    'interiorAlphaMin': interiorMin,
    'binaryCentroidError': error(sx, sy, area.toDouble()),
    if (area != 0) 'binaryCentroidOffset': [sx / area, sy / area],
    'alphaCentroidError': error(wx, wy, weight),
    'idealCoverageCentroidError': error(idealX, idealY, idealArea),
    'coverageL1Pixels': l1,
    'straightEdgeAlphaMaxError': edgeError,
    'straightEdgePass': edgeError <= 32,
    'centroidPass': error(sx, sy, area.toDouble()) <= .25,
    'horizontalAlphaRows': rows,
  };
}

Map<String, Object> _compare(Uint8List a, Uint8List b) {
  expect(a.length, b.length);
  var sum = 0, changed = 0, max = 0;
  for (var i = 0; i < a.length; i++) {
    final delta = (a[i] - b[i]).abs();
    sum += delta;
    if (delta != 0) changed++;
    max = math.max(max, delta);
  }
  return {
    'alphaMae': sum / a.length,
    'changedPixels': changed,
    'alphaMax': max,
  };
}

Map<String, Object> _compareStraightEdges(
  Uint8List a,
  Uint8List b,
  int width,
  _Case scenario,
) {
  final rect = scenario.painted, dpr = scenario.dpr;
  var sum = 0, max = 0, changed = 0, count = 0;
  for (final edge in [rect.top, rect.bottom]) {
    final row = (edge * dpr).floor();
    for (var y = row - 1; y <= row + 1; y++) {
      for (final fraction in [.375, .5, .625]) {
        final x = ((rect.left + fraction * rect.width) * dpr).floor();
        final i = y * width + x;
        final delta = (a[i] - b[i]).abs();
        count++;
        sum += delta;
        max = math.max(max, delta);
        if (delta != 0) changed++;
      }
    }
  }
  return {
    'probeCount': count,
    'alphaMae': sum / count,
    'alphaMax': max,
    'changedProbes': changed,
  };
}

Future<Uint8List> _capture(
  WidgetTester tester,
  GlobalKey key,
  _Case scenario,
  _Draw draw,
) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final alpha = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: scenario.dpr);
    try {
      expect(image.width, (_stage.width * scenario.dpr).round());
      expect(image.height, (_stage.height * scenario.dpr).round());
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final a = Uint8List(image.width * image.height);
      for (var i = 0; i < a.length; i++) {
        a[i] = bytes.getUint8(i * 4 + 3);
      }
      if (_output.isNotEmpty) {
        final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
        await File('$_output/${scenario.name}-${draw.name}.png').writeAsBytes(
          png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        );
      }
      return a;
    } finally {
      image.dispose();
    }
  });
  return alpha!;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('opaque clip coverage isolates fractional draw bounds', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    if (_output.isNotEmpty) {
      await tester.runAsync(() => Directory(_output).create(recursive: true));
    }
    final results = <Map<String, Object>>[];
    final sanityChecks = <Map<String, Object>>[];
    for (final dpr in [1.0, 2.0]) {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = Size(640 * dpr, 480 * dpr);
      for (final scenario in [
        _Case(dpr, 0, 1), // Integer-aligned control.
        _Case(dpr, .25, 1),
        _Case(dpr, .75, 1),
        _Case(dpr, .25, .25),
        _Case(dpr, .75, .25),
      ]) {
        final key = GlobalKey();
        final masks = <_Draw, Uint8List>{};
        final metrics = <String, Map<String, Object>>{};
        final width = (_stage.width * dpr).round();
        final height = (_stage.height * dpr).round();
        for (final draw in _Draw.values) {
          await tester.pumpWidget(_frame(key, scenario, draw));
          await tester.pumpAndSettle();
          final alpha = await _capture(tester, key, scenario, draw);
          masks[draw] = alpha;
          final measured = _measure(alpha, width, height, scenario, draw);
          metrics[draw.name] = measured;
          sanityChecks.add({
            'scenario': scenario.name,
            'draw': draw.name,
            'outsideAlphaMax': measured['outsideAlphaMax']!,
            'interiorAlphaMin': measured['interiorAlphaMin']!,
            if (scenario.phase == 0 && scenario.scale == 1)
              'integerEdgeError': measured['straightEdgeAlphaMaxError']!,
          });
        }
        final comparisons = <String, Object>{};
        // Identical geometry and clip across these four variants. The
        // unclipped rectangular control is compared only in its own oracle
        // and straight-edge probes, not full rounded silhouette difference.
        for (final draw in [
          _Draw.exact,
          _Draw.inflated,
          _Draw.transformAware,
        ]) {
          comparisons['${draw.name}-vs-clipFill'] = _compare(
            masks[draw]!,
            masks[_Draw.clipFill]!,
          );
          if (draw != _Draw.exact) {
            comparisons['${draw.name}-vs-exact'] = _compare(
              masks[draw]!,
              masks[_Draw.exact]!,
            );
          }
        }
        comparisons['exact-vs-unclippedExact-straightEdges'] =
            _compareStraightEdges(
              masks[_Draw.exact]!,
              masks[_Draw.unclippedExact]!,
              width,
              scenario,
            );
        comparisons['clipFill-vs-unclippedExact-straightEdges'] =
            _compareStraightEdges(
              masks[_Draw.clipFill]!,
              masks[_Draw.unclippedExact]!,
              width,
              scenario,
            );
        results.add({
          'scenario': scenario.name,
          'dpr': scenario.dpr,
          'phase': scenario.phase,
          'scale': scenario.scale,
          'layoutRect': [
            scenario.layout.left,
            scenario.layout.top,
            scenario.layout.right,
            scenario.layout.bottom,
          ],
          'paintedRect': [
            scenario.painted.left,
            scenario.painted.top,
            scenario.painted.right,
            scenario.painted.bottom,
          ],
          'localRadius': scenario.radius,
          'localInflation': 1 / scenario.dpr,
          'transformAwareInflation': 1 / (scenario.dpr * scenario.scale),
          'modes': metrics,
          'comparisons': comparisons,
        });
        await tester.pumpWidget(const SizedBox());
      }
    }
    final report = const JsonEncoder.withIndent('  ').convert(results);
    if (_output.isNotEmpty) {
      await tester.runAsync(
        () =>
            File('$_output/clip-coverage-isolation.json').writeAsString(report),
      );
    } else {
      debugPrint(report, wrapWidth: 120);
    }
    // Capture all modes even if a candidate fails. Fractional results are
    // diagnostic: report their gates but do not assert a favored hypothesis.
    // An escaped clip, absent interior or broken integer control is a real
    // failure and must not be mistaken for useful comparative evidence.
    for (final row in sanityChecks) {
      expect(row['outsideAlphaMax'], 0, reason: row.toString());
      expect(row['interiorAlphaMin'], 255, reason: row.toString());
      if (row.containsKey('integerEdgeError')) {
        expect(
          row['integerEdgeError'],
          lessThanOrEqualTo(32),
          reason: row.toString(),
        );
      }
    }
  });
}
