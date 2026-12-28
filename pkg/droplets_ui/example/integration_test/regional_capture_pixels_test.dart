import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
// The experimental planner is intentionally not a public or integrated API.
// ignore: implementation_imports
import 'package:droplets_ui/src/foundation/droplet_scene_capture_plan.dart';
// ignore: implementation_imports
import 'package:droplets_ui/src/foundation/droplet_scene_regional_capture.dart';

// Independent native pixel gate. From pkg/droplets_ui/example:
// flutter test integration_test/regional_capture_pixels_test.dart -d windows
//   --dart-define=LIQUID_REGION_CAPTURE_EXPERIMENT=true --reporter expanded
// Use a serial native debug run; painter identity is a debug witness.
// No DropletScene integration, publication, performance, or GPU claims.
const _enabled = bool.fromEnvironment('LIQUID_REGION_CAPTURE_EXPERIMENT');
const _stage = Size(320, 224);
const _body = Size(80, 56);
const _edge = DropletMaterial(
  tint: Color(0x1660B9E0),
  optics: DropletOptics(
    refraction: .9,
    dispersion: .45,
    magnify: .15,
    thickness: 18,
    light: 0,
  ),
);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.only(
    topLeft: Radius.circular(10),
    topRight: Radius.circular(22),
    bottomLeft: Radius.circular(18),
    bottomRight: Radius.circular(6),
  ),
);

class _AsymmetricSource extends CustomPainter {
  const _AsymmetricSource();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size, doAntiAlias: false);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(3, 7),
          const Offset(307, 199),
          const [Color(0x3830D052), Color(0xB7E42A89)],
        ),
    );
    final paint = Paint();
    for (var y = 0; y < size.height; y += 7) {
      for (var x = 0; x < size.width; x += 11) {
        paint.color = Color.fromARGB(
          48 + (x * 13 + y * 9) % 208,
          (x * 19 + y * 7) % 256,
          (x * 3 + y * 29) % 256,
          (x * 31 + y * 11) % 256,
        );
        canvas.drawRect(Rect.fromLTWH(x + .375, y + .625, 6.25, 3.5), paint);
      }
    }
    canvas.drawCircle(
      const Offset(131.375, 95.625),
      18.25,
      paint..color = const Color(0xFFE12812),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 4.5, 224),
      paint..color = const Color(0xF01162FF),
    );
    canvas.drawRect(
      const Rect.fromLTWH(0, 219, 320, 5),
      paint..color = const Color(0xFF2FE12D),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AsymmetricSource oldDelegate) => false;
}

Size _size(ui.Image image) =>
    Size(image.width.toDouble(), image.height.toDouble());

Future<Uint8List> _rgba(ui.Image image) async {
  // Compare native premultiplied RGBA, including alpha; no PNG round trip.
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
}

Rect _pixels(Rect logical, double ratio) => Rect.fromLTRB(
  logical.left * ratio,
  logical.top * ratio,
  logical.right * ratio,
  logical.bottom * ratio,
);

// Same budget calculation used by DropletScene._capture (scene.dart:251–262).
// The planner rejects allocations that cannot retain the exact texel grid.
double _effectiveRatio(double requested, int budget) {
  final candidate = math.min(
    requested,
    math.sqrt(budget / (_stage.width * _stage.height)),
  );
  final w = math.max(1, (_stage.width * candidate).floor());
  final h = math.max(1, (_stage.height * candidate).floor());
  return math.min(candidate, math.min(w / _stage.width, h / _stage.height));
}

_Diff _sourceDiff(
  String kind,
  Uint8List full,
  Uint8List crop,
  int fullWidth,
  Rect r,
) {
  final width = r.width.toInt();
  final height = r.height.toInt();
  expect(crop.length, width * height * 4);
  final diff = _Diff();
  String? first;
  for (var y = 0; y < height; y++) {
    final offset = ((r.top.toInt() + y) * fullWidth + r.left.toInt()) * 4;
    for (var i = 0; i < width * 4; i++) {
      final a = full[offset + i];
      final b = crop[y * width * 4 + i];
      diff.add(a, b);
      if (a != b && first == null) {
        first = 'crop pixel (${i ~/ 4}, $y) channel ${i % 4}: $a != $b';
      }
    }
  }
  debugPrint('REGIONAL_PIXELS source[$kind] $diff first=$first');
  return diff;
}

class _Diff {
  final histogram = List<int>.filled(256, 0);
  int count = 0, changed = 0, sum = 0, max = 0;
  void add(int a, int b) {
    final d = (a - b).abs();
    histogram[d]++;
    count++;
    if (d != 0) changed++;
    sum += d;
    max = math.max(max, d);
  }

  double get mae => sum / count;
  int get p95 {
    var n = 0;
    for (var i = 0; i < histogram.length; i++) {
      n += histogram[i];
      if (n >= (count * .95).ceil()) return i;
    }
    throw StateError('Empty difference histogram');
  }

  @override
  String toString() => 'n=$count changed=$changed mae=$mae p95=$p95 max=$max';
}

({_Diff body, _Diff outside}) _compare(
  Uint8List a,
  Uint8List b,
  Size pixels,
  Rect rect,
  double dpr, {
  bool blockAlignOutside = false,
}) {
  final w = pixels.width.toInt(), h = pixels.height.toInt();
  expect(a.length, w * h * 4);
  expect(b.length, a.length);
  final body = _Diff(), outside = _Diff();
  var bounds = _pixels(rect, dpr).inflate(2);
  if (blockAlignOutside) {
    // On Apple Silicon Metal, 16-px MTLTextureCompressionTypeLossy macroblocks
    // straddling the lens edge can shift pixels outside when the negative
    // control intentionally alters lens pixels by ~179 levels.
    bounds = Rect.fromLTRB(
      (bounds.left / 16).floor() * 16.0,
      (bounds.top / 16).floor() * 16.0,
      (bounds.right / 16).ceil() * 16.0,
      (bounds.bottom / 16).ceil() * 16.0,
    );
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final diff = bounds.contains(Offset(x + .5, y + .5)) ? body : outside;
      final i = (y * w + x) * 4;
      for (var c = 0; c < 4; c++) {
        diff.add(a[i + c], b[i + c]);
      }
    }
  }
  expect(body.count, greaterThan(0));
  expect(outside.count, greaterThan(0));
  return (body: body, outside: outside);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Native display and capture DPR are equal except in the budget arm.
  for (final (dpr, budget, expectedRatio) in [
    (1.0, 1000000, 1.0),
    (1.25, 1000000, 1.25),
    (2.0, 1000000, 2.0),
    (2.0, 40320, .75),
  ]) {
    testWidgets('regional pixels display=$dpr capture=$expectedRatio', (
      tester,
    ) async {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = Size(400 * dpr, 304 * dpr);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ratio = _effectiveRatio(dpr, budget);
      expect(ratio, expectedRatio);
      final grid = SceneCaptureGrid.tryCreate(
        _stage,
        ratio,
        maxPixels: budget,
      )!;
      final backgroundKey = GlobalKey();
      final outputKey = GlobalKey();
      final surfaceKey = GlobalKey();
      RenderRepaintBoundary boundary(GlobalKey key) =>
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;

      Future<void> mount({
        SceneCaptureDemand? demand,
        DropletImageSource? source,
        DropletMaterial material = _edge,
      }) async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(
                devicePixelRatio: dpr,
                disableAnimations: true,
              ),
              child: Align(
                alignment: Alignment.topLeft,
                child: Padding(
                  // A real fractional global boundary origin, independent of
                  // fractional local demand geometry and crop texel snapping.
                  padding: const EdgeInsets.only(left: 7.25, top: 5.75),
                  child: RepaintBoundary(
                    key: outputKey,
                    child: SizedBox.fromSize(
                      size: _stage,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          RepaintBoundary(
                            key: backgroundKey,
                            child: const CustomPaint(
                              painter: _AsymmetricSource(),
                            ),
                          ),
                          if (demand != null)
                            Positioned.fromRect(
                              rect: demand.sceneRect,
                              child: DropletSurface(
                                key: surfaceKey,
                                source: source,
                                material: material,
                                shape: _shape,
                                renderer: DropletRenderMode.explicit,
                                quality: DropletQuality.reference,
                                child: const SizedBox.expand(),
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
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(boundary(backgroundKey).size, _stage);
        if (demand != null) {
          expect(source!.isValid, isTrue);
          expect(tester.getSize(find.byKey(surfaceKey)), _body);
          expect(
            find.descendant(
              of: find.byKey(surfaceKey),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is CustomPaint &&
                    w.painter.runtimeType.toString() == '_ExplicitPainter',
              ),
            ),
            findsOneWidget,
            reason: 'Unsupported/fallback renderer cannot establish optical equivalence.',
          );
        }
      }

      Future<Uint8List> render(
        SceneCaptureDemand demand,
        ui.Image image,
        Rect rect, {
        DropletMaterial material = _edge,
      }) async {
        await mount(
          demand: demand,
          source: DropletImageSource(image, rect: rect),
          material: material,
        );
        return (await tester.runAsync(() async {
          final frame = await boundary(outputKey).toImage(pixelRatio: dpr);
          try {
            expect(_size(frame), _stage * dpr);
            return await _rgba(frame);
          } finally {
            frame.dispose();
          }
        }))!;
      }

      final owned = <ui.Image>[];
      final mismatches = <String>[];
      try {
        await tester.runAsync(
          () => DropletSurface.precache(_edge, explicitSource: true),
        );
        for (final origin in [
          const Offset(81.375, 55.625),
          const Offset(239.75, 167.875), // crop reaches true right/bottom edges
        ]) {
          final demand = SceneCaptureDemand(
            localSize: _body,
            sceneRect: origin & _body,
            material: _edge,
            devicePixelRatio: dpr,
          );
          for (final bucket in [null, 32, 64, 256]) {
            final plan = SceneRegionalCapturePlan.tryCreate(grid, [
              demand,
            ], bucketPixels: bucket)!;
            expect(
              plan.pixelCount,
              lessThan(grid.pixelSize.width * grid.pixelSize.height),
            );
            if (origin.dx > 200) {
              expect(plan.pixelCrop.bottomRight, grid.pixels.bottomRight);
            }
            await mount();
            final background = boundary(backgroundKey);
            expect(
              background.localToGlobal(Offset.zero),
              const Offset(7.25, 5.75),
            );
            // ignore: invalid_use_of_protected_member
            final layer = background.layer! as OffsetLayer;
            final pair = (await tester.runAsync(() async {
              // Same live, painted layer, no intervening pump or mutation.
              final full = await background.toImage(pixelRatio: ratio);
              owned.add(full);
              final directCrop = await captureOffsetLayerRegion(layer, plan);
              owned.add(directCrop);
              final copyCrop = await DropletImageSource(
                full,
                rect: plan.pixelCrop,
              ).cropToImage();
              owned.add(copyCrop);
              return (
                full,
                directCrop,
                copyCrop,
                await _rgba(full),
                await _rgba(directCrop),
                await _rgba(copyCrop),
              );
            }))!;
            final (
              full,
              directCrop,
              copyCrop,
              fullBytes,
              directBytes,
              copyBytes,
            ) = pair;
            debugPrint(
              'REGIONAL_PIXELS bucket=$bucket display=$dpr capture=$ratio origin=$origin '
              'grid=${grid.pixelSize} planned=${plan.pixelCrop} '
              'logical=${plan.logicalCrop} directActual=${_size(directCrop)} '
              'copyActual=${_size(copyCrop)}',
            );
            expect(_size(full), grid.pixelSize);
            expect(
              plan.matchesImageSize(_size(directCrop)),
              isTrue,
              reason: 'directCrop size mismatch bucket=$bucket origin=$origin',
            );
            expect(
              plan.matchesImageSize(_size(copyCrop)),
              isTrue,
              reason: 'copyCrop size mismatch bucket=$bucket origin=$origin',
            );
            expect(full.width * full.height, lessThanOrEqualTo(budget));
            final alphas = <int>{
              for (var i = 3; i < directBytes.length; i += 4) directBytes[i],
            };
            expect(alphas.length, greaterThan(16));
            expect(alphas.any((a) => a > 0 && a < 255), isTrue);

            final copyDiff = _sourceDiff(
              'copy',
              fullBytes,
              copyBytes,
              full.width,
              plan.pixelCrop,
            );
            if (copyDiff.changed != 0 || copyDiff.max != 0) {
              mismatches.add('copy source bucket=$bucket origin=$origin');
              continue;
            }
            final directDiff = _sourceDiff(
              'direct',
              fullBytes,
              directBytes,
              full.width,
              plan.pixelCrop,
            );
            final directOk = defaultTargetPlatform == TargetPlatform.android
                ? directDiff.mae <= 0.0001 &&
                      directDiff.p95 == 0 &&
                      directDiff.max <= 1
                : directDiff.mae <= 0.002 &&
                      directDiff.p95 == 0 &&
                      directDiff.max <= 2;
            if (!directOk) {
              mismatches.add(
                'direct source bucket=$bucket origin=$origin ($directDiff)',
              );
              continue;
            }

            final fullRegion = _pixels(demand.sceneRect, ratio);
            final a = await render(demand, full, fullRegion);
            final bDirect = await render(
              demand,
              directCrop,
              plan.regionFor(demand)!,
            );
            final directOptical = _compare(
              a,
              bDirect,
              _stage * dpr,
              demand.sceneRect,
              dpr,
            );
            debugPrint(
              'REGIONAL_PIXELS optical[direct] body=(${directOptical.body}) outside=(${directOptical.outside})',
            );
            expect(directOptical.body.mae, lessThanOrEqualTo(.1));
            expect(directOptical.body.p95, lessThanOrEqualTo(1));
            expect(directOptical.body.max, lessThanOrEqualTo(2));
            if (directOptical.outside.max != 0) {
              mismatches.add('direct outside bucket=$bucket origin=$origin');
            }

            final bCopy = await render(
              demand,
              copyCrop,
              plan.regionFor(demand)!,
            );
            final copyOptical = _compare(
              a,
              bCopy,
              _stage * dpr,
              demand.sceneRect,
              dpr,
            );
            debugPrint(
              'REGIONAL_PIXELS optical[copy] body=(${copyOptical.body}) outside=(${copyOptical.outside})',
            );
            expect(copyOptical.body.mae, lessThanOrEqualTo(.1));
            expect(copyOptical.body.p95, lessThanOrEqualTo(1));
            expect(copyOptical.body.max, lessThanOrEqualTo(2));
            if (copyOptical.outside.max != 0) {
              mismatches.add('copy outside bucket=$bucket origin=$origin');
            }

            final flat = _edge.copyWith(
              optics: _edge.optics.copyWith(
                refraction: 0,
                dispersion: 0,
                magnify: 0,
              ),
            );
            final c = await render(demand, full, fullRegion, material: flat);
            final control = _compare(
              a,
              c,
              _stage * dpr,
              demand.sceneRect,
              dpr,
              blockAlignOutside: true,
            );
            debugPrint(
              'REGIONAL_PIXELS zero-bend control body=(${control.body})',
            );
            expect(
              control.body.mae,
              greaterThan(.1),
              reason:
                  'A shader witness alone cannot prove actual optical reads.',
            );
            expect(control.body.max, greaterThan(8));
            if (control.outside.max != 0) {
              mismatches.add('control outside bucket=$bucket origin=$origin');
            }
          }
        }
        expect(
          mismatches,
          isEmpty,
          reason: 'Allocation, same-layer bytes and outside pixels must match',
        );
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        for (final image in owned.reversed) {
          image.dispose();
        }
      }
    }, skip: !_enabled);
  }

  test('regional planner rejects unsupported optical profiles', () {
    final grid = SceneCaptureGrid.tryCreate(_stage, 1, maxPixels: 1000000)!;
    for (final (name, material) in [
      (
        'radial',
        _edge.copyWith(
          optics: _edge.optics.copyWith(bendMode: DropletBendMode.radial),
        ),
      ),
      (
        'bezel',
        _edge.copyWith(
          optics: _edge.optics.copyWith(bendMode: DropletBendMode.bezel),
        ),
      ),
      (
        'reflection',
        _edge.copyWith(optics: _edge.optics.copyWith(reflection: .5)),
      ),
      ('solid', const DropletMaterial.solid(Color(0xFFFFFFFF))),
    ]) {
      final demand = SceneCaptureDemand(
        localSize: _body,
        sceneRect: const Offset(80, 56) & _body,
        material: material,
        devicePixelRatio: 1,
      );
      expect(
        SceneRegionalCapturePlan.tryCreate(grid, [demand]),
        isNull,
        reason: name,
      );
      debugPrint('REGIONAL_PIXELS unsupported planner profile=$name (no crop)');
    }
    // This focused fixture does not qualify frost, LOD, press lighting,
    // other quality tiers, transformed demands, or scene lifecycle.
  }, skip: !_enabled);
}
