// Standalone, opt-in geometry experiment for stable physical-pixel buckets
// (32, 64, 256) on regional backdrop captures. Pure Dart, no Flutter imports,
// no I/O unless --output/--check is passed.
//
// Geometry ports `SceneCaptureDemand.localReach`, `requiredPixels` and
// `SceneRegionalCapturePlan` from
// pkg/droplets_ui/lib/src/foundation/droplet_scene_capture_plan.dart without
// modifying that file. The matching package test checks tight-plan parity.
//
// Run from the repository root:
//   dart run tool/frost_optimization/backdrop_buckets.dart
//   dart run tool/frost_optimization/backdrop_buckets.dart \
//     --output=tool/frost_optimization/backdrop_buckets_results.json
//   dart run tool/frost_optimization/backdrop_buckets.dart --check
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

const supportedBucketSizes = <int>[32, 64, 256];
const defaultMaxAreaFraction = 0.75;
const defaultMaxPixels = 4000000;
const resultsPath = 'tool/frost_optimization/backdrop_buckets_results.json';

class BucketSize {
  const BucketSize(this.width, this.height);
  final double width, height;
  bool get isFinite => width.isFinite && height.isFinite;
  bool get isEmpty => width <= 0 || height <= 0;
}

class LogicalRect {
  const LogicalRect(this.left, this.top, this.width, this.height);
  const LogicalRect.fromLTRB(
    double left,
    double top,
    double right,
    double bottom,
  ) : left = left,
      top = top,
      width = right - left,
      height = bottom - top;
  final double left, top, width, height;
  double get right => left + width;
  double get bottom => top + height;
  bool get isFinite =>
      left.isFinite && top.isFinite && width.isFinite && height.isFinite;
  bool get isEmpty => width <= 0 || height <= 0;
  bool containsRect(LogicalRect inner) =>
      inner.left >= left &&
      inner.top >= top &&
      inner.right <= right &&
      inner.bottom <= bottom;
}

class BucketExperimentOptics {
  const BucketExperimentOptics({
    this.refraction = 1,
    this.dispersion = .12,
    this.magnify = 0,
    this.bendCurve = 1.6,
    this.clearBlur = 0,
    this.clearBlurEdge = 0,
    this.frostEdge = 1,
    this.frostMix = 1,
    this.bendMode = 'edge',
    this.reflection = 0,
  });

  final double refraction, dispersion, magnify, bendCurve;
  final double clearBlur, clearBlurEdge, frostEdge, frostMix, reflection;
  final String bendMode;

  static const defaults = BucketExperimentOptics();
  static const none = BucketExperimentOptics(refraction: 0, dispersion: 0);
}

class BucketExperimentMaterial {
  const BucketExperimentMaterial({
    this.isSolid = false,
    this.blurSigma = 0,
    this.optics = BucketExperimentOptics.defaults,
  });
  final bool isSolid;
  final double blurSigma;
  final BucketExperimentOptics optics;
}

class BucketExperimentGrid {
  const BucketExperimentGrid._({
    required this.logicalWidth,
    required this.logicalHeight,
    required this.ratio,
    required this.pixelWidth,
    required this.pixelHeight,
    required this.maxPixels,
  });

  final double logicalWidth, logicalHeight, ratio;
  final int pixelWidth, pixelHeight, maxPixels;
  double get pixelArea => pixelWidth * pixelHeight.toDouble();

  static BucketExperimentGrid? tryCreate(
    double logicalWidth,
    double logicalHeight,
    double ratio, {
    required int maxPixels,
  }) {
    if (!logicalWidth.isFinite ||
        !logicalHeight.isFinite ||
        !ratio.isFinite ||
        logicalWidth <= 0 ||
        logicalHeight <= 0 ||
        ratio <= 0 ||
        maxPixels <= 0) {
      return null;
    }
    final w = logicalWidth * ratio;
    final h = logicalHeight * ratio;
    if (!w.isFinite ||
        !h.isFinite ||
        w < 1 ||
        h < 1 ||
        w > 16384 ||
        h > 16384 ||
        w != w.floorToDouble() ||
        h != h.floorToDouble() ||
        w * h > maxPixels) {
      return null;
    }
    return BucketExperimentGrid._(
      logicalWidth: logicalWidth,
      logicalHeight: logicalHeight,
      ratio: ratio,
      pixelWidth: w.toInt(),
      pixelHeight: h.toInt(),
      maxPixels: maxPixels,
    );
  }
}

class BucketExperimentDemand {
  const BucketExperimentDemand({
    required this.localWidth,
    required this.localHeight,
    required this.sceneRect,
    required this.material,
    required this.devicePixelRatio,
  });

  final double localWidth, localHeight;
  final LogicalRect sceneRect;
  final BucketExperimentMaterial material;
  final double devicePixelRatio;

  bool _inRange(double x, double min, double max) =>
      x.isFinite && x >= min && x <= max;

  /// Exact port of `SceneCaptureDemand.localReach`.
  double? get localReach {
    final o = material.optics;
    final sigma = material.blurSigma;
    final dpr = devicePixelRatio;
    final size = BucketSize(localWidth, localHeight);
    if (material.isSolid ||
        o.bendMode != 'edge' ||
        o.reflection != 0 ||
        !size.isFinite ||
        size.isEmpty ||
        localWidth > 16384 ||
        localHeight > 16384 ||
        !sceneRect.isFinite ||
        sceneRect.isEmpty ||
        !_inRange(dpr, .25, 8) ||
        !_inRange(o.refraction, 0, 4) ||
        !_inRange(o.dispersion, 0, 4) ||
        !_inRange(o.magnify, 0, 4) ||
        !_inRange(o.bendCurve, .05, 16) ||
        !_inRange(o.clearBlur, 0, 8) ||
        !_inRange(o.clearBlurEdge, 0, 8) ||
        !_inRange(o.frostEdge, .05, 4) ||
        !_inRange(o.frostMix, 0, 1) ||
        !_inRange(sigma, 0, 64)) {
      return null;
    }
    final unit = math.max(localHeight / 120, .001);
    final devicePx = 1 / dpr;
    final bend = 44 * unit * o.refraction;
    final sharpLod = o.clearBlur == 0 && o.clearBlurEdge == 0
        ? 0.0
        : math.max(
            0.0,
            math.max(o.clearBlur, o.clearBlurEdge) +
                math.log(math.max(unit / devicePx / 2.27, .001)) / math.ln2,
          );
    final sharpFootprint = sharpLod <= .01
        ? 0.0
        : (math.pow(2, sharpLod).toDouble() - 1) * devicePx * .5;
    final sharp = bend * (1 + o.dispersion * .35) + sharpFootprint;
    final scaledSigma = sigma * math.max(1.0, o.frostEdge);
    final frost = sigma > .01 && o.frostMix > 0
        ? bend + 2.9 * scaledSigma
        : 0.0;
    final reach = devicePx + math.max(sharp, frost);
    return reach.isFinite ? reach : null;
  }

  /// Exact port of `SceneCaptureDemand.requiredPixels`.
  PixelRect? requiredPixels(BucketExperimentGrid grid) {
    final reach = localReach;
    if (reach == null || !gridContainsScene(grid, sceneRect)) return null;
    final sx = sceneRect.width / localWidth;
    final sy = sceneRect.height / localHeight;
    final x = reach * sx * grid.ratio + 2;
    final y = reach * sy * grid.ratio + 2;
    final l = sceneRect.left * grid.ratio - x;
    final t = sceneRect.top * grid.ratio - y;
    final r = sceneRect.right * grid.ratio + x;
    final b = sceneRect.bottom * grid.ratio + y;
    if (![l, t, r, b].every((v) => v.isFinite)) return null;
    return PixelRect(
      math.max(0.0, l.floorToDouble()).toInt(),
      math.max(0.0, t.floorToDouble()).toInt(),
      math.min(grid.pixelWidth.toDouble(), r.ceilToDouble()).toInt(),
      math.min(grid.pixelHeight.toDouble(), b.ceilToDouble()).toInt(),
    );
  }
}

bool gridContainsScene(BucketExperimentGrid grid, LogicalRect rect) =>
    rect.left >= 0 &&
    rect.top >= 0 &&
    rect.right <= grid.logicalWidth &&
    rect.bottom <= grid.logicalHeight;

class PixelRect {
  const PixelRect(this.left, this.top, this.right, this.bottom);
  final int left, top, right, bottom;
  int get width => right - left;
  int get height => bottom - top;
  int get pixelCount => width * height;
  bool get isEmpty => left >= right || top >= bottom;
  bool contains(PixelRect inner) =>
      inner.left >= left &&
      inner.top >= top &&
      inner.right <= right &&
      inner.bottom <= bottom;
  PixelRect expandToInclude(PixelRect other) => PixelRect(
    math.min(left, other.left),
    math.min(top, other.top),
    math.max(right, other.right),
    math.max(bottom, other.bottom),
  );
}

class BucketExperimentPlan {
  const BucketExperimentPlan._({
    required this.grid,
    required this.pixels,
    required this.bucketed,
    required this.bucketFallback,
    required this.bucketSize,
    required this.travelPixels,
    required this.maxAreaFraction,
  });

  final BucketExperimentGrid grid;
  final PixelRect pixels;

  /// True when the effective crop is the outward bucket snap (including when
  /// the wanted rect was already bucket aligned).
  final bool bucketed;

  /// True when a bucket was requested but its expansion crossed the area
  /// guard, so the plan safely degraded to the tight (travel-only) crop.
  final bool bucketFallback;
  final int? bucketSize;
  final int travelPixels;
  final double maxAreaFraction;

  int get left => pixels.left;
  int get top => pixels.top;
  int get right => pixels.right;
  int get bottom => pixels.bottom;
  int get pixelCount => pixels.pixelCount;
  bool get touchesGridEdge =>
      left == 0 ||
      top == 0 ||
      right == grid.pixelWidth ||
      bottom == grid.pixelHeight;

  LogicalRect get logicalCrop => LogicalRect(
    left / grid.ratio,
    top / grid.ratio,
    (right - left) / grid.ratio,
    (bottom - top) / grid.ratio,
  );

  bool covers(Iterable<BucketExperimentDemand> demands) {
    var any = false;
    for (final demand in demands) {
      any = true;
      final wanted = demand.requiredPixels(grid);
      if (wanted == null || !pixels.contains(wanted)) return false;
    }
    return any;
  }

  LogicalRect? regionFor(BucketExperimentDemand demand) {
    if (!covers([demand])) return null;
    final rect = demand.sceneRect;
    final ratio = grid.ratio;
    return LogicalRect(
      rect.left * ratio - left,
      rect.top * ratio - top,
      rect.width * ratio,
      rect.height * ratio,
    );
  }
}

/// Opt-in bucketed regional crop planner. With `bucketSize == null` it is the
/// existing tight planner (union of required pixels, optional travel inflation,
/// grid clamp, 75% area guard). With 32/64/256 it snaps the wanted rect
/// outward on the full-frame physical-pixel grid, clamps only at the real grid
/// edges, and falls back to the tight crop if the snapped crop would cross the
/// same area guard.
BucketExperimentPlan? tryBucketPlan(
  BucketExperimentGrid grid,
  Iterable<BucketExperimentDemand> demands, {
  int travelPixels = 0,
  double maxAreaFraction = defaultMaxAreaFraction,
  int? bucketSize,
}) {
  if (bucketSize != null && !supportedBucketSizes.contains(bucketSize)) {
    throw ArgumentError.value(
      bucketSize,
      'bucketSize',
      'Only 32, 64 and 256 physical pixels are supported',
    );
  }
  if (travelPixels < 0 ||
      travelPixels > 16384 ||
      !maxAreaFraction.isFinite ||
      maxAreaFraction <= 0 ||
      maxAreaFraction >= 1) {
    return null;
  }
  PixelRect? union;
  for (final demand in demands) {
    final wanted = demand.requiredPixels(grid);
    if (wanted == null) return null;
    union = union == null ? wanted : union.expandToInclude(wanted);
  }
  if (union == null) return null;
  final wanted = PixelRect(
    math.max(0, union.left - travelPixels),
    math.max(0, union.top - travelPixels),
    math.min(grid.pixelWidth, union.right + travelPixels),
    math.min(grid.pixelHeight, union.bottom + travelPixels),
  );
  // Mirror SceneRegionalCapturePlan.phaseAlignmentPixels (4-edge 16 px align).
  const align = 16;
  final aligned = PixelRect(
    math.max(0, (wanted.left ~/ align) * align),
    math.max(0, (wanted.top ~/ align) * align),
    math.min(grid.pixelWidth, ((wanted.right + align - 1) ~/ align) * align),
    math.min(grid.pixelHeight, ((wanted.bottom + align - 1) ~/ align) * align),
  );
  final guard = grid.pixelArea * maxAreaFraction;
  if (aligned.isEmpty || aligned.pixelCount >= guard) return null;

  BucketExperimentPlan tightPlan({required bool bucketFallback}) =>
      BucketExperimentPlan._(
        grid: grid,
        pixels: aligned,
        bucketed: false,
        bucketFallback: bucketFallback,
        bucketSize: bucketSize,
        travelPixels: travelPixels,
        maxAreaFraction: maxAreaFraction,
      );

  if (bucketSize == null) return tightPlan(bucketFallback: false);

  final snapped = PixelRect(
    math.max(
      0,
      math.min(grid.pixelWidth, (aligned.left ~/ bucketSize) * bucketSize),
    ),
    math.max(
      0,
      math.min(grid.pixelHeight, (aligned.top ~/ bucketSize) * bucketSize),
    ),
    math.max(
      0,
      math.min(
        grid.pixelWidth,
        ((aligned.right + bucketSize - 1) ~/ bucketSize) * bucketSize,
      ),
    ),
    math.max(
      0,
      math.min(
        grid.pixelHeight,
        ((aligned.bottom + bucketSize - 1) ~/ bucketSize) * bucketSize,
      ),
    ),
  );
  // The snapped rect always contains the wanted rect (clamping only cuts at
  // true grid edges, which the wanted rect already respects). Keep the guard.
  if (snapped.isEmpty || snapped.pixelCount >= guard) {
    return tightPlan(bucketFallback: true);
  }
  return BucketExperimentPlan._(
    grid: grid,
    pixels: snapped,
    bucketed: true,
    bucketFallback: false,
    bucketSize: bucketSize,
    travelPixels: travelPixels,
    maxAreaFraction: maxAreaFraction,
  );
}

// ---------------------------------------------------------------------------
// Benchmark scenes and reproducible comparison.

typedef BucketBounds = LogicalRect Function(int index, int phase);

class BucketScene {
  const BucketScene({
    required this.name,
    required this.logicalWidth,
    required this.logicalHeight,
    required this.shapeCount,
    required this.material,
    required this.bounds,
    this.note = '',
  });
  final String name;
  final double logicalWidth, logicalHeight;
  final int shapeCount;
  final BucketExperimentMaterial material;
  final BucketBounds bounds;
  final String note;
}

class BucketVariant {
  const BucketVariant(this.name, this.bucketSize, this.travelPixels);
  final String name;
  final int? bucketSize;
  final int travelPixels;
}

const benchMaterial = BucketExperimentMaterial(
  blurSigma: 3,
  optics: BucketExperimentOptics.defaults,
);
const fixtureFrost = BucketExperimentMaterial(
  blurSigma: 8,
  optics: BucketExperimentOptics(
    refraction: 1.1,
    dispersion: .75,
    magnify: .2,
    clearBlurEdge: 2,
    frostEdge: 1.35,
    frostMix: .65,
  ),
);
const fixtureClear = BucketExperimentMaterial(
  blurSigma: 0,
  optics: BucketExperimentOptics(
    refraction: 1.25,
    dispersion: .8,
    clearBlurEdge: 3,
  ),
);

/// `_Case.bounds` from pkg/droplets_ui/example/lib/production_benchmark.dart
/// and pkg/droplets_ui_gpu/example/lib/production_benchmark.dart.
LogicalRect benchmarkBounds(
  double width,
  double height,
  int count,
  int index,
  int phase,
) {
  final columns = count == 1 ? 1 : 2;
  final rows = (count / columns).ceil();
  final cellW = width / columns;
  final cellH = height / rows;
  final w = math.min(cellW * .72, 230.0);
  final h = math.min(cellH * .65, 124.0);
  final x =
      cellW * (index % columns + .5) +
      cellW * .07 * math.sin(phase * math.pi / 60 + index);
  final y = cellH * (index ~/ columns + .5);
  return LogicalRect(x - w / 2, y - h / 2, w, h);
}

/// Overlap/resize `_Case.bounds` from
/// pkg/droplets_ui_gpu/example/lib/production_benchmark.dart.
LogicalRect overlapBounds(double width, double height, int index, int phase) {
  final angle = phase * math.pi / 60 + index * .7;
  final w = 210 + 34 * math.sin(angle + .8);
  final h = 112 + 24 * math.cos(angle + .3);
  final cx = width / 2 + (index % 2 == 0 ? -48 : 48) + 24 * math.sin(angle);
  final cy = height / 2 + (index ~/ 2 == 0 ? -36 : 36) + 16 * math.cos(angle);
  return LogicalRect(cx - w / 2, cy - h / 2, w, h);
}

BucketScene benchmarkScene(
  String name,
  double width,
  double height,
  int count, {
  bool stationary = false,
  bool overlap = false,
}) => BucketScene(
  name: name,
  logicalWidth: width,
  logicalHeight: height,
  shapeCount: count,
  material: benchMaterial,
  note: overlap
      ? 'gpu production_benchmark overlap resize formula'
      : 'droplets_ui production_benchmark _Case formula${stationary ? ' (stationary)' : ''}',
  bounds: (index, phase) {
    if (stationary) phase = 0;
    return overlap
        ? overlapBounds(width, height, index, phase)
        : benchmarkBounds(width, height, count, index, phase);
  },
);

/// Real `region_capture_test.dart` stage/material/lens extended to a diagonal
/// 1.25 logical px/frame sweep from the top-left toward the bottom-right edge.
const regionSweepFrames = 240;
BucketScene regionSweepScene() => BucketScene(
  name: 'regionFixtureSweep',
  logicalWidth: 400,
  logicalHeight: 320,
  shapeCount: 1,
  material: fixtureFrost,
  note: 'region_capture_test.dart stage 400x320, lens 84x56, _frost; diagonal sweep touching both clip edges',
  bounds: (index, phase) {
    final t = phase / (regionSweepFrames - 1);
    return LogicalRect(
      .25 + t * (400 - 84 - .5),
      .25 + t * (320 - 56 - .5),
      84,
      56,
    );
  },
);

class BucketCase {
  const BucketCase(this.scene, this.dpr, {this.frames = 240});
  final BucketScene scene;
  final double dpr;
  final int frames;
}

void main(List<String> args) {
  var check = false;
  String? output;
  for (final arg in args) {
    if (arg == '--check') {
      check = true;
    } else if (arg.startsWith('--output=')) {
      output = arg.substring('--output='.length);
    } else {
      stderr.writeln(
        'Usage: dart run tool/frost_optimization/backdrop_buckets.dart '
        '[--output=path] [--check]',
      );
      exitCode = 64;
      return;
    }
  }
  final report = buildBucketBenchmarkReport();
  final text = '${const JsonEncoder.withIndent('  ').convert(report)}\n';
  if (check) {
    final target = output ?? resultsPath;
    final file = File(target);
    if (!file.existsSync()) {
      stderr.writeln('MISSING $target');
      exitCode = 1;
      return;
    }
    if (file.readAsStringSync() != text) {
      stderr.writeln('MISMATCH $target');
      exitCode = 1;
      return;
    }
    stdout.writeln('MATCH $target');
    return;
  }
  if (output != null) {
    File(output).writeAsStringSync(text);
    stdout.writeln('WROTE $output');
  } else {
    stdout.write(text);
  }
}

Map<String, Object?> buildBucketBenchmarkReport() {
  const tight = BucketVariant('tight', null, 0);
  const travel20 = BucketVariant('travel20', null, 20);
  const buckets = <BucketVariant>[
    BucketVariant('b32', 32, 0),
    BucketVariant('b64', 64, 0),
    BucketVariant('b256', 256, 0),
  ];
  const mainVariants = [tight, travel20, ...buckets];
  const bucketVariants = [tight, ...buckets];

  final scenes = <BucketScene>[
    benchmarkScene('benchSmall', 320, 240, 1),
    benchmarkScene('benchLarge', 640, 360, 1),
    benchmarkScene('benchMulti', 640, 360, 4),
    benchmarkScene('benchMobileMulti', 320, 360, 4),
    benchmarkScene('benchLargeStationary', 640, 360, 1, stationary: true),
    benchmarkScene('gpuOverlapResize', 640, 360, 4, overlap: true),
    regionSweepScene(),
  ];
  final byName = {for (final scene in scenes) scene.name: scene};

  final mainRuns = <Map<String, Object?>>[];
  void addMain(String sceneName, double dpr, {int frames = 240}) {
    mainRuns.addAll(
      runBucketCase(
        section: 'main',
        scene: byName[sceneName]!,
        dpr: dpr,
        frames: frames,
        variants: mainVariants,
      ),
    );
  }

  addMain('benchSmall', 1);
  addMain('benchSmall', 1.25);
  addMain('benchSmall', 2);
  addMain('benchLarge', 1);
  addMain('benchLarge', 2);
  addMain('benchMulti', 1);
  addMain('benchMulti', 2);
  addMain('benchMobileMulti', 2);
  addMain('benchLargeStationary', 2);
  addMain('gpuOverlapResize', 1);
  addMain('gpuOverlapResize', 2);
  addMain('regionFixtureSweep', 1, frames: regionSweepFrames);
  addMain('regionFixtureSweep', 1.25, frames: regionSweepFrames);
  addMain('regionFixtureSweep', 2, frames: regionSweepFrames);

  final shapeRuns = <Map<String, Object?>>[];
  for (final count in [1, 2, 4]) {
    shapeRuns.addAll(
      runBucketCase(
        section: 'shapeCount',
        scene: benchmarkScene(
          'gpuOverlapN$count',
          640,
          360,
          count,
          overlap: true,
        ),
        dpr: 2,
        frames: 240,
        variants: bucketVariants,
      ),
    );
  }

  final churnRuns = <Map<String, Object?>>[];
  final overlap = byName['gpuOverlapResize']!;
  for (final stride in [1, 2, 4, 8]) {
    churnRuns.addAll(
      runBucketCase(
        section: 'churn',
        scene: overlap,
        dpr: 2,
        frames: 120,
        phaseStep: stride,
        variants: bucketVariants,
      ),
    );
  }

  return {
    'schema': 1,
    'tool': 'tool/frost_optimization/backdrop_buckets.dart',
    'command': 'dart run tool/frost_optimization/backdrop_buckets.dart --check',
    'description':
        'Deterministic geometry-only pixel and capture-transition counts for '
        'opt-in 32/64/256 physical-pixel buckets on regional scene captures. '
        'Capture counts '
        'assume unchanged source content within a frame and reuse only while '
        'the effective crop rect is identical.',
    'bucketSizesPhysicalPixels': supportedBucketSizes,
    'maxAreaFraction': defaultMaxAreaFraction,
    'maxPixels': defaultMaxPixels,
    'main': mainRuns,
    'shapeCount': shapeRuns,
    'churn': churnRuns,
  };
}

List<Map<String, Object?>> runBucketCase({
  required String section,
  required BucketScene scene,
  required double dpr,
  required int frames,
  required List<BucketVariant> variants,
  int phaseStep = 1,
}) {
  final grid = BucketExperimentGrid.tryCreate(
    scene.logicalWidth,
    scene.logicalHeight,
    dpr,
    maxPixels: defaultMaxPixels,
  );
  if (grid == null) {
    throw StateError('Invalid benchmark grid for ${scene.name} at DPR $dpr');
  }
  final raw = <String, Map<String, Object?>>{};
  final variantByName = {for (final v in variants) v.name: v};
  for (final variant in variants) {
    raw[variant.name] = simulateVariant(
      scene: scene,
      grid: grid,
      dpr: dpr,
      frames: frames,
      phaseStep: phaseStep,
      variant: variant,
    );
  }
  final baseline = variantByName.containsKey('tight')
      ? raw['tight']!
      : simulateVariant(
          scene: scene,
          grid: grid,
          dpr: dpr,
          frames: frames,
          phaseStep: phaseStep,
          variant: const BucketVariant('tight', null, 0),
        );
  final baselineCaptures = baseline['geometryCaptures']! as int;
  final baselineCapturePixels = baseline['geometryCapturePixels']! as int;

  return [
    for (final variant in variants)
      () {
        final metrics = raw[variant.name]!;
        final captures = metrics['geometryCaptures']! as int;
        final capturePixels = metrics['geometryCapturePixels']! as int;
        return <String, Object?>{
          'section': section,
          'scene': scene.name,
          'sceneShapeCount': scene.shapeCount,
          'sceneNote': scene.note,
          'dpr': dpr,
          'ratio': grid.ratio,
          'grid': [grid.pixelWidth, grid.pixelHeight],
          'frames': frames,
          'phaseStep': phaseStep,
          'variant': variant.name,
          'bucketSize': variant.bucketSize,
          'travelPixels': variant.travelPixels,
          ...metrics,
          'tightGeometryCaptures': baselineCaptures,
          'tightGeometryCapturePixels': baselineCapturePixels,
          'captureReductionPct': _roundPct(1 - captures / baselineCaptures),
          'geometryCapturePixelsChangePct': _roundPct(
            capturePixels / baselineCapturePixels - 1,
          ),
        };
      }(),
  ];
}

Map<String, Object?> simulateVariant({
  required BucketScene scene,
  required BucketExperimentGrid grid,
  required double dpr,
  required int frames,
  required int phaseStep,
  required BucketVariant variant,
}) {
  final gridArea = grid.pixelWidth * grid.pixelHeight;
  var validFrames = 0, rejectedFrames = 0, bucketFallbackFrames = 0;
  var edgeClampedFrames = 0;
  var sumTightPixels = 0, sumPlanPixels = 0, maxPlanPixels = 0;
  var geometryCaptures = 0, geometryCapturePixels = 0;
  var cropTransitions = 0;
  String? prevPlanKey;

  for (var frame = 0; frame < frames; frame++) {
    final phase = frame * phaseStep;
    final demands = [
      for (var i = 0; i < scene.shapeCount; i++)
        () {
          final rect = scene.bounds(i, phase);
          return BucketExperimentDemand(
            localWidth: rect.width,
            localHeight: rect.height,
            sceneRect: rect,
            material: scene.material,
            devicePixelRatio: dpr,
          );
        }(),
    ];
    // Tight baseline always uses travel 0 so travel20 and buckets compare to
    // the same unchanged library planner output.
    final tight = tryBucketPlan(
      grid,
      demands,
      travelPixels: 0,
      maxAreaFraction: defaultMaxAreaFraction,
    );
    final plan = tryBucketPlan(
      grid,
      demands,
      travelPixels: variant.travelPixels,
      maxAreaFraction: defaultMaxAreaFraction,
      bucketSize: variant.bucketSize,
    );
    int effectiveArea(BucketExperimentPlan? p) => p?.pixelCount ?? gridArea;
    final tightArea = effectiveArea(tight);
    final planArea = effectiveArea(plan);
    sumTightPixels += tightArea;
    sumPlanPixels += planArea;
    if (plan == null) {
      rejectedFrames++;
    } else {
      validFrames++;
      if (plan.pixelCount > maxPlanPixels) maxPlanPixels = plan.pixelCount;
      if (plan.bucketFallback) bucketFallbackFrames++;
      if (plan.touchesGridEdge) edgeClampedFrames++;
    }
    String keyOf(BucketExperimentPlan? p) =>
        p == null ? 'full' : '${p.left},${p.top},${p.right},${p.bottom}';
    final planKey = keyOf(plan);
    if (frame == 0 || planKey != prevPlanKey) {
      geometryCaptures++;
      geometryCapturePixels += planArea;
    }
    if (frame > 0 && planKey != prevPlanKey) cropTransitions++;
    prevPlanKey = planKey;
  }

  return {
    'validFrames': validFrames,
    'rejectedFrames': rejectedFrames,
    'bucketFallbackFrames': bucketFallbackFrames,
    'edgeClampedFrames': edgeClampedFrames,
    'cropTransitions': cropTransitions,
    'geometryCaptures': geometryCaptures,
    'geometryCapturePixels': geometryCapturePixels,
    'meanTightPixels': _round(sumTightPixels / frames, 1),
    'meanPlanPixels': _round(sumPlanPixels / frames, 1),
    'pixelOverheadPct': _roundPct(sumPlanPixels / sumTightPixels - 1),
    'maxPlanPixels': maxPlanPixels,
    'maxObservedAreaFraction': _round(maxPlanPixels / gridArea, 4),
  };
}

double _round(num value, int digits) =>
    double.parse(value.toStringAsFixed(digits));

double _roundPct(num fraction) => _round(fraction * 100, 2);
