import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_scene_capture_plan.dart';

import '../../../tool/frost_optimization/backdrop_buckets.dart' as buckets;

const _bench = DropletMaterial(
  tint: Color(0x28FFFFFF),
  blurSigma: 3,
  optics: DropletOptics(),
);
const _frost = DropletMaterial(
  tint: Color(0x2255CCFF),
  blurSigma: 8,
  optics: DropletOptics(
    refraction: 1.1,
    dispersion: .75,
    magnify: .2,
    clearBlurEdge: 2,
    frostEdge: 1.35,
    frostMix: .65,
  ),
);

buckets.BucketExperimentMaterial _mirrorMaterial(DropletMaterial material) =>
    buckets.BucketExperimentMaterial(
      isSolid: material.isSolid,
      blurSigma: material.blurSigma,
      optics: buckets.BucketExperimentOptics(
        refraction: material.optics.refraction,
        dispersion: material.optics.dispersion,
        magnify: material.optics.magnify,
        bendCurve: material.optics.bendCurve,
        clearBlur: material.optics.clearBlur,
        clearBlurEdge: material.optics.clearBlurEdge,
        frostEdge: material.optics.frostEdge,
        frostMix: material.optics.frostMix,
        bendMode: material.optics.bendMode.name,
        reflection: material.optics.reflection,
      ),
    );

({SceneCaptureDemand real, buckets.BucketExperimentDemand tool}) _pair(
  Rect rect,
  DropletMaterial material, {
  double dpr = 2,
  double? localWidth,
  double? localHeight,
}) {
  final w = localWidth ?? rect.width;
  final h = localHeight ?? rect.height;
  return (
    real: SceneCaptureDemand(
      localSize: Size(w, h),
      sceneRect: rect,
      material: material,
      devicePixelRatio: dpr,
    ),
    tool: buckets.BucketExperimentDemand(
      localWidth: w,
      localHeight: h,
      sceneRect: buckets.LogicalRect(
        rect.left,
        rect.top,
        rect.width,
        rect.height,
      ),
      material: _mirrorMaterial(material),
      devicePixelRatio: dpr,
    ),
  );
}

// Same clamped-linear neighbor check as liquid_scene_capture_plan_test.dart.
List<int> _neighbors(double coordinate, int extent, int origin) {
  final lower = (coordinate - .5).floor();
  return [
    lower.clamp(0, extent - 1).toInt() + origin,
    (lower + 1).clamp(0, extent - 1).toInt() + origin,
  ];
}

List<({SceneCaptureDemand real, buckets.BucketExperimentDemand tool})>
_sceneDemands(
  buckets.BucketScene scene,
  int phase, {
  required double dpr,
  required DropletMaterial material,
}) => [
  for (var i = 0; i < scene.shapeCount; i++)
    () {
      final r = scene.bounds(i, phase);
      return _pair(
        Rect.fromLTWH(r.left, r.top, r.width, r.height),
        material,
        dpr: dpr,
      );
    }(),
];

void main() {
  test('tool tight planner, reach and regions match library scene planner', () {
    final scenes = [
      buckets.benchmarkScene('benchSmall', 320, 240, 1),
      buckets.benchmarkScene('benchLarge', 640, 360, 1),
      buckets.benchmarkScene('benchMulti', 640, 360, 4),
      buckets.benchmarkScene('benchMobileMulti', 320, 360, 4),
      buckets.benchmarkScene('gpuOverlapResize', 640, 360, 4, overlap: true),
      buckets.regionSweepScene(),
    ];
    final materials = {
      'benchSmall': _bench,
      'benchLarge': _bench,
      'benchMulti': _bench,
      'benchMobileMulti': _bench,
      'gpuOverlapResize': _bench,
      'regionFixtureSweep': _frost,
    };
    final violations = <String>[];
    var compared = 0;
    for (final scene in scenes) {
      final material = materials[scene.name]!;
      for (final dpr in [1.0, 1.25, 2.0]) {
        final realGrid = SceneCaptureGrid.tryCreate(
          Size(scene.logicalWidth, scene.logicalHeight),
          dpr,
          maxPixels: 4000000,
        );
        final toolGrid = buckets.BucketExperimentGrid.tryCreate(
          scene.logicalWidth,
          scene.logicalHeight,
          dpr,
          maxPixels: 4000000,
        );
        if ((realGrid == null) != (toolGrid == null)) {
          violations.add('grid null mismatch ${scene.name} dpr=$dpr');
          continue;
        }
        if (realGrid == null || toolGrid == null) continue;
        for (final phase in [0, 17, 30, 90, 143, 211]) {
          final pairs = _sceneDemands(
            scene,
            phase,
            dpr: dpr,
            material: material,
          );
          for (final pair in pairs) {
            compared++;
            if (pair.real.localReach != pair.tool.localReach) {
              violations.add(
                'reach ${scene.name} dpr=$dpr phase=$phase: '
                '${pair.real.localReach} != ${pair.tool.localReach}',
              );
            }
            final realRequired = pair.real.requiredPixels(realGrid);
            final toolRequired = pair.tool.requiredPixels(toolGrid);
            if ((realRequired == null) != (toolRequired == null) ||
                (realRequired != null &&
                    (realRequired.left != toolRequired!.left.toDouble() ||
                        realRequired.top != toolRequired.top.toDouble() ||
                        realRequired.right != toolRequired.right.toDouble() ||
                        realRequired.bottom !=
                            toolRequired.bottom.toDouble()))) {
              violations.add(
                'required ${scene.name} dpr=$dpr phase=$phase: '
                '${realRequired ?? 'null'} != ${toolRequired ?? 'null'}',
              );
            }
          }
          for (final travel in [0, 20]) {
            final reals = [for (final p in pairs) p.real];
            final tools = [for (final p in pairs) p.tool];
            for (final bucket in [null, ...buckets.supportedBucketSizes]) {
              final realPlan = SceneRegionalCapturePlan.tryCreate(
                realGrid,
                reals,
                bucketPixels: bucket,
                travelPixels: travel,
              );
              final toolPlan = buckets.tryBucketPlan(
                toolGrid,
                tools,
                bucketSize: bucket,
                travelPixels: travel,
              );
              if ((realPlan == null) != (toolPlan == null)) {
                violations.add(
                  'plan null mismatch ${scene.name} dpr=$dpr phase=$phase '
                  'travel=$travel: real=${realPlan?.pixelCrop} tool=$toolPlan',
                );
                continue;
              }
              if (realPlan == null || toolPlan == null) continue;
              final crop = realPlan.pixelCrop;
              if (crop.left != toolPlan.left.toDouble() ||
                  crop.top != toolPlan.top.toDouble() ||
                  crop.right != toolPlan.right.toDouble() ||
                  crop.bottom != toolPlan.bottom.toDouble()) {
                violations.add(
                  'crop mismatch ${scene.name} dpr=$dpr phase=$phase '
                  'travel=$travel: $crop != ${toolPlan.pixels}',
                );
              }
              for (final pair in pairs) {
                final realRegion = realPlan.regionFor(pair.real);
                final toolRegion = toolPlan.regionFor(pair.tool);
                if ((realRegion == null) != (toolRegion == null)) {
                  violations.add('region null mismatch ${scene.name}');
                  continue;
                }
                if (realRegion == null || toolRegion == null) continue;
                if ((realRegion.left - toolRegion.left).abs() > 1e-9 ||
                    (realRegion.top - toolRegion.top).abs() > 1e-9 ||
                    (realRegion.width - toolRegion.width).abs() > 1e-9 ||
                    (realRegion.height - toolRegion.height).abs() > 1e-9) {
                  violations.add(
                    'region mismatch ${scene.name} dpr=$dpr phase=$phase: '
                    '$realRegion != $toolRegion',
                  );
                }
              }
            }
          }
        }
      }
    }
    expect(compared, greaterThan(200));
    expect(violations, isEmpty);
  });

  test('grid ratio may differ from display DPR: parity holds', () {
    for (final material in [_bench, _frost]) {
      final realGrid = SceneCaptureGrid.tryCreate(
        const Size(400, 320),
        1.25,
        maxPixels: 4000000,
      )!;
      final toolGrid = buckets.BucketExperimentGrid.tryCreate(
        400,
        320,
        1.25,
        maxPixels: 4000000,
      )!;
      final a = _pair(
        const Rect.fromLTWH(110.25, 84.75, 84, 56),
        material,
        dpr: 2,
      );
      final b = _pair(
        const Rect.fromLTWH(115.625, 81.625, 84, 56),
        material,
        dpr: 2,
      );
      final realPlan = SceneRegionalCapturePlan.tryCreate(realGrid, [
        a.real,
        b.real,
      ], travelPixels: 20)!;
      final toolPlan = buckets.tryBucketPlan(toolGrid, [
        a.tool,
        b.tool,
      ], travelPixels: 20)!;
      expect(toolPlan.left, realPlan.pixelCrop.left);
      expect(toolPlan.top, realPlan.pixelCrop.top);
      expect(toolPlan.right, realPlan.pixelCrop.right);
      expect(toolPlan.bottom, realPlan.pixelCrop.bottom);
      expect(
        toolPlan.logicalCrop.left * 1.25,
        closeTo(realPlan.pixelCrop.left, 1e-9),
      );
    }
  });

  test(
    'bucket crops preserve clip, alignment, guard and full-grid sampling',
    () {
      final sceneSpecs = <(String, int)>[
        ('regionFixtureSweep', 240),
        ('benchLarge', 240),
      ];
      final violations = <String>[];
      var checkedFrames = 0;
      for (final spec in sceneSpecs) {
        final scene = spec.$1 == 'regionFixtureSweep'
            ? buckets.regionSweepScene()
            : buckets.benchmarkScene('benchLarge', 640, 360, 1);
        for (final dpr in [1.0, 1.25, 2.0]) {
          final grid = buckets.BucketExperimentGrid.tryCreate(
            scene.logicalWidth,
            scene.logicalHeight,
            dpr,
            maxPixels: 4000000,
          )!;
          final gridArea = grid.pixelWidth * grid.pixelHeight;
          for (final bucket in buckets.supportedBucketSizes) {
            for (var phase = 0; phase < spec.$2; phase += 2) {
              final demands = _sceneDemands(
                scene,
                phase,
                dpr: dpr,
                material: spec.$1 == 'regionFixtureSweep' ? _frost : _bench,
              );
              final tools = [for (final d in demands) d.tool];
              final tight = buckets.tryBucketPlan(grid, tools);
              final plan = buckets.tryBucketPlan(
                grid,
                tools,
                bucketSize: bucket,
              );
              if ((tight == null) != (plan == null)) {
                violations.add(
                  '${spec.$1} dpr=$dpr b=$bucket phase=$phase: '
                  'tight=${tight != null} plan=${plan != null}',
                );
                continue;
              }
              if (plan == null || tight == null) continue;
              checkedFrames++;
              final p = plan.pixels;
              if (!p.contains(tight.pixels)) {
                violations.add(
                  '${spec.$1} dpr=$dpr b=$bucket phase=$phase: '
                  '${p.left},${p.top},${p.right},${p.bottom} does not cover '
                  '${tight.left},${tight.top},${tight.right},${tight.bottom}',
                );
              }
              if (p.left < 0 ||
                  p.top < 0 ||
                  p.right > grid.pixelWidth ||
                  p.bottom > grid.pixelHeight ||
                  p.isEmpty) {
                violations.add(
                  '${spec.$1} dpr=$dpr b=$bucket phase=$phase: out of grid $p',
                );
              }
              if (p.pixelCount >= gridArea * 0.75) {
                violations.add(
                  '${spec.$1} dpr=$dpr b=$bucket phase=$phase: '
                  'guard exceeded ${p.pixelCount}/$gridArea',
                );
              }
              if (p.left % SceneRegionalCapturePlan.phaseAlignmentPixels != 0 ||
                  p.top % SceneRegionalCapturePlan.phaseAlignmentPixels != 0 ||
                  (p.right < grid.pixelWidth &&
                      p.right % SceneRegionalCapturePlan.phaseAlignmentPixels !=
                          0) ||
                  (p.bottom < grid.pixelHeight &&
                      p.bottom %
                              SceneRegionalCapturePlan.phaseAlignmentPixels !=
                          0)) {
                violations.add(
                  '${spec.$1} dpr=$dpr b=$bucket phase=$phase: '
                  'unaligned phase edge $p on grid '
                  '${grid.pixelWidth}x${grid.pixelHeight}',
                );
              }
              if (plan.bucketFallback) {
                if (p.left != tight.left ||
                    p.top != tight.top ||
                    p.right != tight.right ||
                    p.bottom != tight.bottom ||
                    plan.bucketed) {
                  violations.add(
                    '${spec.$1} dpr=$dpr b=$bucket phase=$phase: '
                    'fallback was not the tight crop',
                  );
                }
              } else if (plan.bucketed) {
                if ((p.left > 0 && p.left % bucket != 0) ||
                    (p.top > 0 && p.top % bucket != 0) ||
                    (p.right < grid.pixelWidth && p.right % bucket != 0) ||
                    (p.bottom < grid.pixelHeight && p.bottom % bucket != 0)) {
                  violations.add(
                    '${spec.$1} dpr=$dpr b=$bucket phase=$phase: '
                    'unaligned interior edge $p on grid '
                    '${grid.pixelWidth}x${grid.pixelHeight}',
                  );
                }
              }
              if (!plan.covers(tools)) {
                violations.add(
                  '${spec.$1} dpr=$dpr b=$bucket phase=$phase: does not cover',
                );
              }
              final logical = plan.logicalCrop;
              if ((logical.left * dpr - p.left).abs() > 1e-9 ||
                  (logical.top * dpr - p.top).abs() > 1e-9 ||
                  (logical.width * dpr - p.width).abs() > 1e-9 ||
                  (logical.height * dpr - p.height).abs() > 1e-9) {
                violations.add(
                  '${spec.$1} dpr=$dpr b=$bucket phase=$phase: '
                  'logical round-trip ${logical.left},${logical.top},'
                  '${logical.width},${logical.height} for $p',
                );
              }
              for (final pair in demands) {
                final region = plan.regionFor(pair.tool)!;
                final reach = pair.tool.localReach!;
                final rect = pair.tool.sceneRect;
                final fx = [
                  -reach / rect.width,
                  -.001,
                  .137,
                  .5,
                  .91,
                  1.001,
                  1 + reach / rect.width,
                ];
                final fy = [
                  -reach / rect.height,
                  -.001,
                  .237,
                  .5,
                  .81,
                  1.001,
                  1 + reach / rect.height,
                ];
                for (final t in [...fx, ...fy]) {
                  final isX = fx.contains(t);
                  final full = isX
                      ? (rect.left + rect.width * t) * dpr
                      : (rect.top + rect.height * t) * dpr;
                  final local = isX
                      ? region.left + region.width * t
                      : region.top + region.height * t;
                  final expected = isX
                      ? _neighbors(full, grid.pixelWidth, 0)
                      : _neighbors(full, grid.pixelHeight, 0);
                  final actual = isX
                      ? _neighbors(local, p.width, p.left)
                      : _neighbors(local, p.height, p.top);
                  if (expected[0] != actual[0] || expected[1] != actual[1]) {
                    violations.add(
                      '${spec.$1} dpr=$dpr b=$bucket phase=$phase: '
                      'neighbors $expected != $actual at t=$t',
                    );
                    break;
                  }
                }
              }
            }
          }
        }
      }
      expect(checkedFrames, greaterThan(500));
      expect(violations, isEmpty);
    },
  );

  test('buckets hold one crop through translation and resizing, with edges', () {
    // Interior translation: 0.5 logical px/frame at DPR 2 = 1 physical px/frame.
    final grid = buckets.BucketExperimentGrid.tryCreate(
      800,
      600,
      2,
      maxPixels: 4000000,
    )!;
    final material = _mirrorMaterial(_frost);
    buckets.BucketExperimentDemand positioned(double x) =>
        buckets.BucketExperimentDemand(
          localWidth: 84,
          localHeight: 56,
          sceneRect: buckets.LogicalRect(x, 200, 84, 56),
          material: material,
          devicePixelRatio: 2,
        );
    final crops = <String>{};
    final rects = <buckets.PixelRect>[];
    for (var i = 0; i < 120; i++) {
      final plan = buckets.tryBucketPlan(grid, [
        positioned(200 + i * .5),
      ], bucketSize: 64)!;
      crops.add('${plan.left},${plan.top},${plan.right},${plan.bottom}');
      rects.add(plan.pixels);
    }
    expect(crops.length, lessThan(8));
    expect(rects.every((r) => r.left % 64 == 0 && r.top % 64 == 0), isTrue);
    expect(rects.every((r) => r.right % 64 == 0 && r.bottom % 64 == 0), isTrue);
    // Every distinct crop still covers the demand that produced it.
    for (var i = 0; i < rects.length; i++) {
      final plan = buckets.tryBucketPlan(grid, [
        positioned(200 + i * .5),
      ], bucketSize: 64)!;
      expect(plan.covers([positioned(200 + i * .5)]), isTrue);
    }

    // Resizing: crop stays fixed inside a bucket and moves outward on steps.
    final resizedCrops = <String>{};
    var prior = <int>[];
    var directionChanges = 0;
    for (var i = 0; i < 100; i++) {
      final w = 120 + i * .5;
      final d = buckets.BucketExperimentDemand(
        localWidth: w,
        localHeight: 80,
        sceneRect: buckets.LogicalRect(500 - w / 2, 300, w, 80),
        material: _mirrorMaterial(_bench),
        devicePixelRatio: 2,
      );
      final plan = buckets.tryBucketPlan(grid, [d], bucketSize: 64)!;
      resizedCrops.add('${plan.left},${plan.top},${plan.right},${plan.bottom}');
      expect(plan.covers([d]), isTrue);
      final current = [plan.left, plan.top, plan.right, plan.bottom];
      if (prior.isNotEmpty) {
        for (var k = 0; k < 4; k++) {
          if ((k == 0 || k == 1) && current[k] > prior[k]) directionChanges++;
          if ((k == 2 || k == 3) && current[k] < prior[k]) directionChanges++;
        }
      }
      prior = current;
    }
    expect(resizedCrops.length, lessThan(12));
    expect(directionChanges, 0, reason: 'a bucket crop only grows or holds');

    // Actual clip edges: bucket cannot exceed the grid and keeps integer edges.
    final stage = buckets.BucketExperimentGrid.tryCreate(
      400,
      320,
      2,
      maxPixels: 4000000,
    )!;
    for (final origin in [
      const buckets.LogicalRect(.25, .25, 84, 56),
      const buckets.LogicalRect(400 - 84 - .25, 320 - 56 - .25, 84, 56),
    ]) {
      final d = buckets.BucketExperimentDemand(
        localWidth: 84,
        localHeight: 56,
        sceneRect: origin,
        material: _mirrorMaterial(_frost),
        devicePixelRatio: 2,
      );
      final plan = buckets.tryBucketPlan(stage, [d], bucketSize: 64)!;
      expect(plan.covers([d]), isTrue);
      expect(plan.left, greaterThanOrEqualTo(0));
      expect(plan.top, greaterThanOrEqualTo(0));
      expect(plan.right, lessThanOrEqualTo(stage.pixelWidth));
      expect(plan.bottom, lessThanOrEqualTo(stage.pixelHeight));
      if (origin.left < 1) {
        expect(plan.left, 0);
        expect(plan.top, 0);
      }
      if (origin.left > 300) {
        expect(plan.right, stage.pixelWidth);
        expect(plan.bottom, stage.pixelHeight);
      }
      expect(plan.logicalCrop.right * 2, closeTo(plan.right, 1e-9));
      expect(plan.logicalCrop.bottom * 2, closeTo(plan.bottom, 1e-9));
    }
  });

  test('area guard falls back to tight crop and rejects invalid buckets', () {
    final grid = buckets.BucketExperimentGrid.tryCreate(
      400,
      320,
      1,
      maxPixels: 4000000,
    )!;
    final material = _mirrorMaterial(_bench);
    final d = buckets.BucketExperimentDemand(
      localWidth: 120,
      localHeight: 80,
      sceneRect: const buckets.LogicalRect(140, 120, 120, 80),
      material: material,
      devicePixelRatio: 1,
    );
    final tight = buckets.tryBucketPlan(grid, [d])!;
    final b64 = buckets.tryBucketPlan(grid, [d], bucketSize: 64)!;
    expect(b64.bucketed, isTrue);
    expect(b64.bucketFallback, isFalse);
    expect(b64.left % 64, 0);
    expect(b64.pixelCount, greaterThan(tight.pixelCount));
    expect(b64.pixelCount, lessThan(128000 * .75));

    final b256 = buckets.tryBucketPlan(grid, [d], bucketSize: 256)!;
    expect(b256.bucketed, isFalse);
    expect(b256.bucketFallback, isTrue);
    expect(b256.pixels.left, tight.left);
    expect(b256.pixels.top, tight.top);
    expect(b256.pixels.right, tight.right);
    expect(b256.pixels.bottom, tight.bottom);
    expect(b256.pixelCount, lessThan(128000 * .75));

    // Guard-exceeding tight plans stay rejected regardless of bucket request.
    final big = buckets.BucketExperimentDemand(
      localWidth: 230,
      localHeight: 180,
      sceneRect: const buckets.LogicalRect(85, 70, 230, 180),
      material: material,
      devicePixelRatio: 1,
    );
    expect(buckets.tryBucketPlan(grid, [big]), isNull);
    expect(buckets.tryBucketPlan(grid, [big], bucketSize: 32), isNull);
    for (final invalid in [-32, 0, 16, 33, 48, 128, 512]) {
      expect(
        () => buckets.tryBucketPlan(grid, [d], bucketSize: invalid),
        throwsArgumentError,
      );
    }
  });
}
