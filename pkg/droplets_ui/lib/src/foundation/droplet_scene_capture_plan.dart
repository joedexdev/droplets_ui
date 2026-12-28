// Full-source allocation planning is used by default in DropletScene. The
// regional planner below backs opt-in fail-closed regional capture
// (`DropletScene.regionalCapture`), using 16-px 4-edge phase alignment and
// 64-px default bucketing with automatic fallback to full-source capture.
// These planners own geometry only, never pixels, render objects or async work.
// Research anchors (independent implementation):
// g1455 9b0f6282, lib/src/proxy/proxy_atlas.dart:62-79,237-294
// (texel mapping and snapped padded regions); proxy_retention.dart:118-166
// (retained layout); lib/src/surface/glass_host.dart:377-394 (explicit frame lag).
// Renderer 9292da98, liquid_glass_render_object.dart:630-773
// (proof of transform/revision validity), 850-886 (sampling reach).
import 'dart:math' as math;
import 'dart:ui';

import 'droplet_material.dart';

/// Production full-source allocation plan. Keeps the existing uniform
/// sampling ratio and outward engine allocation; never substitutes a crop.
/// The dimension cap is a conservative software policy, not a queried GPU
/// capability. The pixel budget applies to one image, not every retained
/// consumer clone or native allocation.
final class SceneFullCapturePlan {
  const SceneFullCapturePlan._({
    required this.logicalSize,
    required this.requestedRatio,
    required this.maxPixels,
    required this.maxBytes,
    required this._pixelBudget,
    required this.ratio,
    required this.pixelSize,
  });

  static const maxDimension = 8192;
  static const int rgbaBytesPerPixel = 4;
  final Size logicalSize;
  final double requestedRatio;
  final int maxPixels;

  /// Optional RGBA byte ceiling applied together with [maxPixels].
  final int? maxBytes;
  final int _pixelBudget;
  final double ratio;
  final Size pixelSize;

  int get pixelCount => pixelSize.width.toInt() * pixelSize.height.toInt();
  int get estimatedRgbaBytes => pixelCount * rgbaBytesPerPixel;

  bool matches(Size size, double requested, int budget, {int? maxBytes}) =>
      size == logicalSize &&
      requested == requestedRatio &&
      budget == maxPixels &&
      maxBytes == this.maxBytes;

  bool acceptsImageSize(Size size) => size == pixelSize;

  /// Maps a declared logical rectangle onto the actual uniform capture
  /// grid. OffsetLayer scales by [ratio] before rounding the allocation
  /// outward; the rounded texture extent does not rescale the source.
  Rect? pixelRegionFor(Rect logical) {
    if (!logical.isFinite ||
        logical.isEmpty ||
        !_contains(Offset.zero & logicalSize, logical)) {
      return null;
    }
    final pixels = Rect.fromLTRB(
      logical.left * ratio,
      logical.top * ratio,
      logical.right * ratio,
      logical.bottom * ratio,
    );
    return pixels.isFinite &&
            !pixels.isEmpty &&
            _contains(Offset.zero & pixelSize, pixels)
        ? pixels
        : null;
  }

  static SceneFullCapturePlan? tryCreate(
    Size size,
    double requested, {
    required int maxPixels,
    int? maxBytes,
  }) {
    if (!size.isFinite ||
        size.isEmpty ||
        !requested.isFinite ||
        requested <= 0 ||
        maxPixels <= 0 ||
        (maxBytes != null && maxBytes <= 0)) {
      return null;
    }
    final bytePixels = maxBytes == null
        ? maxPixels
        : math.min(maxPixels, maxBytes ~/ rgbaBytesPerPixel);
    if (bytePixels <= 0) return null;
    final budget = math.min(bytePixels, maxDimension * maxDimension);
    final area = size.width * size.height;
    // Preserve the established ratio for ordinary scene sizes. Separate
    // square roots avoid overflow/underflow in exceptional aspect ratios.
    final areaRatio = area.isFinite && area > 0
        ? math.sqrt(budget / area)
        : math.sqrt(budget.toDouble()) /
              math.sqrt(size.width) /
              math.sqrt(size.height);
    final candidate = math.min(
      requested,
      math.min(
        areaRatio,
        math.min(maxDimension / size.width, maxDimension / size.height),
      ),
    );
    if (!candidate.isFinite || candidate <= 0) return null;
    final w = math.max(1, (size.width * candidate).floor());
    final h = math.max(1, (size.height * candidate).floor());
    var ratio = math.min(candidate, math.min(w / size.width, h / size.height));

    Size? allocation(double r) {
      final width = size.width * r;
      final height = size.height * r;
      if (!r.isFinite ||
          r <= 0 ||
          !width.isFinite ||
          !height.isFinite ||
          width <= 0 ||
          height <= 0 ||
          width > maxDimension ||
          height > maxDimension) {
        return null;
      }
      final pixels = Size(width.ceilToDouble(), height.ceilToDouble());
      return pixels.width * pixels.height <= budget ? pixels : null;
    }

    // Floating point multiplication can round an apparently integral
    // allocation just above its texel boundary. Validate the actual ceil
    // formula before toImage; find a smaller valid uniform scale if needed.
    // A bounded search avoids a retry loop or a geometry-clipping workaround.
    var pixels = allocation(ratio);
    if (pixels == null) {
      var low = 0.0;
      var high = ratio;
      for (var i = 0; i < 64; i++) {
        final mid = low + (high - low) * .5;
        if (mid == low || mid == high) break;
        final trial = allocation(mid);
        if (trial == null) {
          high = mid;
        } else {
          low = mid;
          pixels = trial;
        }
      }
      ratio = low;
    }
    if (pixels == null) return null;
    return SceneFullCapturePlan._(
      logicalSize: size,
      requestedRatio: requested,
      maxPixels: maxPixels,
      maxBytes: maxBytes,
      pixelBudget: bytePixels,
      ratio: ratio,
      pixelSize: pixels,
    );
  }

  Map<String, Object?> diagnosticSnapshot() => {
    'kind': 'full-source',
    'requestedRatio': requestedRatio,
    'captureRatio': ratio,
    'logicalSize': [logicalSize.width, logicalSize.height],
    'plannedPixelSize': [pixelSize.width, pixelSize.height],
    'maxPixels': maxPixels,
    'maxBytes': maxBytes,
    'effectivePixelBudget': _pixelBudget,
    'softwareDimensionLimit': maxDimension,
    'estimatedRgbaBytes': estimatedRgbaBytes,
    'regionalCaptureEnabled': false,
    'reason': ratio < requestedRatio
        ? 'bounded-uniform-scale'
        : 'requested-uniform-scale',
  };
}

/// The exact full-frame texel grid against which a crop must be equivalent.
/// Reject rounded allocations rather than silently change sample scale/phase.
/// Supply the effective full-scene capture ratio after its pixel budget,
/// not necessarily the surface's display DPR.
final class SceneCaptureGrid {
  const SceneCaptureGrid._(this.logicalSize, this.ratio, this.pixelSize);

  final Size logicalSize;
  final double ratio;
  final Size pixelSize;

  static SceneCaptureGrid? tryCreate(
    Size size,
    double ratio, {
    required int maxPixels,
    int? maxBytes,
  }) {
    if (!size.isFinite ||
        size.isEmpty ||
        !ratio.isFinite ||
        ratio <= 0 ||
        maxPixels <= 0 ||
        (maxBytes != null && maxBytes <= 0)) {
      return null;
    }
    final bytePixels = maxBytes == null
        ? maxPixels
        : math.min(
            maxPixels,
            maxBytes ~/ SceneFullCapturePlan.rgbaBytesPerPixel,
          );
    if (bytePixels <= 0) return null;
    final w = size.width * ratio, h = size.height * ratio;
    // Bound exact integer arithmetic on web as well as native. This is an
    // experimental planner limit, not a claim about a device texture limit.
    if (!w.isFinite ||
        !h.isFinite ||
        w < 1 ||
        h < 1 ||
        w > 16384 ||
        h > 16384 ||
        w != w.floorToDouble() ||
        h != h.floorToDouble() ||
        w * h > bytePixels) {
      return null;
    }
    return SceneCaptureGrid._(size, ratio, Size(w, h));
  }

  Rect get pixels => Offset.zero & pixelSize;

  bool matches(SceneCaptureGrid other) =>
      logicalSize == other.logicalSize &&
      ratio == other.ratio &&
      pixelSize == other.pixelSize;
}

/// A demand from one explicit nonreflective edge surface. The caller must
/// have validated the current transform, including positive axis-aligned scale
/// and absence of perspective/rotation/shear. A rectangular bound alone
/// cannot establish that property. Unsupported contributors must cause full
/// scene capture, never be omitted from the demand list.
final class SceneCaptureDemand {
  const SceneCaptureDemand({
    required this.localSize,
    required this.sceneRect,
    required this.material,
    required this.devicePixelRatio,
  });

  final Size localSize;
  final Rect sceneRect;
  final DropletMaterial material;
  final double devicePixelRatio;

  /// Conservative per-axis logical sampling reach for the current specialized
  /// edge shader, inclusive of the draw rectangle's antialias fringe.
  /// Null means this prototype cannot establish eligibility.
  double? get localReach {
    final o = material.optics;
    final sigma = material.blurSigma;
    final dpr = devicePixelRatio;
    bool inRange(double x, double min, double max) =>
        x.isFinite && x >= min && x <= max;
    if (material.isSolid ||
        o.bendMode != DropletBendMode.edge ||
        o.reflection != 0 ||
        !localSize.isFinite ||
        localSize.isEmpty ||
        localSize.width > 16384 ||
        localSize.height > 16384 ||
        !sceneRect.isFinite ||
        sceneRect.isEmpty ||
        !inRange(dpr, .25, 8) ||
        !inRange(o.refraction, 0, 4) ||
        !inRange(o.dispersion, 0, 4) ||
        !inRange(o.magnify, 0, 4) ||
        !inRange(o.bendCurve, .05, 16) ||
        !inRange(o.clearBlur, 0, 8) ||
        !inRange(o.clearBlurEdge, 0, 8) ||
        !inRange(o.frostEdge, .05, 4) ||
        !inRange(o.frostMix, 0, 1) ||
        !inRange(sigma, 0, 64)) {
      return null;
    }
    final unit = math.max(localSize.height / 120, .001);
    final devicePx = 1 / dpr;
    // optics.glsl:188-194,236-244. Nonnegative magnify moves the
    // sample toward the center. The unit normal and edge weight <=1
    // bound each axis of refraction by the maximum bend amplitude.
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
    // optics.glsl:39-69. Radial tap distance <=2.5 sigma; the mip or
    // paired tangent footprint is <=.4 sigma (conservative for all
    // three quality modes). Full frost still follows the sharp path.
    final scaledSigma = sigma * math.max(1.0, o.frostEdge);
    final frost = sigma > .01 && o.frostMix > 0
        ? bend + 2.9 * scaledSigma
        : 0.0;
    final reach = devicePx + math.max(sharp, frost);
    return reach.isFinite ? reach : null;
  }

  Rect? requiredPixels(SceneCaptureGrid grid) {
    final reach = localReach;
    if (reach == null ||
        !_contains(Offset.zero & grid.logicalSize, sceneRect)) {
      return null;
    }
    final sx = sceneRect.width / localSize.width;
    final sy = sceneRect.height / localSize.height;
    // Include two full texels beyond the logical reach: bilinear neighbors
    // and numerical guard. Snap outward on the ORIGINAL full texture grid.
    // Clamp only at its true outer boundary, never an interior crop edge.
    final x = reach * sx * grid.ratio + 2;
    final y = reach * sy * grid.ratio + 2;
    final l = sceneRect.left * grid.ratio - x;
    final t = sceneRect.top * grid.ratio - y;
    final r = sceneRect.right * grid.ratio + x;
    final b = sceneRect.bottom * grid.ratio + y;
    if (![l, t, r, b].every((v) => v.isFinite)) return null;
    return Rect.fromLTRB(
      math.max(0.0, l.floorToDouble()),
      math.max(0.0, t.floorToDouble()),
      math.min(grid.pixelSize.width, r.ceilToDouble()),
      math.min(grid.pixelSize.height, b.ceilToDouble()),
    );
  }
}

bool _contains(Rect outer, Rect inner) =>
    inner.left >= outer.left &&
    inner.top >= outer.top &&
    inner.right <= outer.right &&
    inner.bottom <= outer.bottom;

/// Geometry retention is separate from pixel retention. A plan can be reused
/// across moving demands only while it contains their complete sample reach.
/// The layout does not grant permission to reuse any previously captured image.
final class SceneRegionalCapturePlan {
  const SceneRegionalCapturePlan._(this.grid, this.pixelCrop);

  /// Physical-pixel alignment applied to all four interior edges of every
  /// regional capture crop (clamped at true grid boundaries). Aligns to
  /// multiples of 16 px to preserve Impeller's 8×8 Bayer ordered gradient
  /// dithering (`gl_FragCoord.xy`), Impeller `GaussianBlurFilterContents`
  /// downsample `divisible_padding` parity (up to 1/16 scale), and Apple
  /// Silicon Metal's 16-px `MTLTextureCompressionTypeLossy` macroblocks.
  static const int phaseAlignmentPixels = 16;

  final SceneCaptureGrid grid;
  final Rect pixelCrop;

  /// Logical rectangle for a future OffsetLayer.toImage(bounds, pixelRatio:).
  /// Native returned dimensions must be checked before publishing; fractional
  /// divisions may round differently in the engine.
  Rect get logicalCrop => Rect.fromLTRB(
    pixelCrop.left / grid.ratio,
    pixelCrop.top / grid.ratio,
    pixelCrop.right / grid.ratio,
    pixelCrop.bottom / grid.ratio,
  );

  int get pixelCount => (pixelCrop.width * pixelCrop.height).toInt();

  static SceneRegionalCapturePlan? tryCreate(
    SceneCaptureGrid grid,
    Iterable<SceneCaptureDemand> demands, {
    int travelPixels = 0,
    int? bucketPixels,
    double maxAreaFraction = .75,
  }) {
    if ((bucketPixels != null && !const {32, 64, 256}.contains(bucketPixels)) ||
        travelPixels < 0 ||
        travelPixels > 16384 ||
        !maxAreaFraction.isFinite ||
        maxAreaFraction <= 0 ||
        maxAreaFraction >= 1) {
      return null;
    }
    Rect? union;
    for (final demand in demands) {
      final wanted = demand.requiredPixels(grid);
      if (wanted == null) return null;
      union = union == null ? wanted : union.expandToInclude(wanted);
    }
    if (union == null) return null;
    final crop = union.inflate(travelPixels.toDouble()).intersect(grid.pixels);
    const align = phaseAlignmentPixels;
    final aligned = Rect.fromLTRB(
      (crop.left / align).floor() * align.toDouble(),
      (crop.top / align).floor() * align.toDouble(),
      (crop.right / align).ceil() * align.toDouble(),
      (crop.bottom / align).ceil() * align.toDouble(),
    ).intersect(grid.pixels);
    final area = aligned.width * aligned.height;
    if (aligned.isEmpty ||
        area >=
            grid.pixelSize.width * grid.pixelSize.height * maxAreaFraction) {
      return null;
    }
    // Snap allocation only. The lens and its sample origin stay on the
    // original grid. Fall back to the 16-px-aligned tight plan if padding
    // costs too much.
    if (bucketPixels != null) {
      final b = bucketPixels.toDouble();
      final padded = Rect.fromLTRB(
        (aligned.left / b).floor() * b,
        (aligned.top / b).floor() * b,
        (aligned.right / b).ceil() * b,
        (aligned.bottom / b).ceil() * b,
      ).intersect(grid.pixels);
      if (padded.width * padded.height <
          grid.pixelSize.width * grid.pixelSize.height * maxAreaFraction) {
        return SceneRegionalCapturePlan._(grid, padded);
      }
    }
    return SceneRegionalCapturePlan._(grid, aligned);
  }

  bool covers(Iterable<SceneCaptureDemand> demands) {
    var any = false;
    for (final demand in demands) {
      any = true;
      final wanted = demand.requiredPixels(grid);
      if (wanted == null || !_contains(pixelCrop, wanted)) return false;
    }
    return any;
  }

  /// Corresponding shader region in cropped-image pixel coordinates.
  /// The full-frame sampling grid is unchanged in real arithmetic; UV
  /// normalization/engine raster rounding still require native equivalence.
  Rect? regionFor(SceneCaptureDemand demand) {
    if (!covers([demand])) return null;
    final rect = demand.sceneRect;
    final ratio = grid.ratio;
    return Rect.fromLTRB(
      rect.left * ratio - pixelCrop.left,
      rect.top * ratio - pixelCrop.top,
      rect.right * ratio - pixelCrop.left,
      rect.bottom * ratio - pixelCrop.top,
    );
  }

  bool matchesImageSize(Size size) => size == pixelCrop.size;
}

/// Candidate publication token. The future caller must increment content
/// revision for every declared background invalidation, and configuration
/// revision on boundary/size/DPR changes. Pixel freshness is only as strong as
/// that invalidation contract; this does not infer arbitrary widget repaint.
/// A completion may cover changed geometry, but must never predate declared
/// content or configuration changes. On a miss, dispose the completion and
/// request a fresh full/region capture (do not display unrelated crop pixels).
final class SceneRegionalCaptureTicket {
  const SceneRegionalCaptureTicket({
    required this.plan,
    required this.contentRevision,
    required this.configurationRevision,
  });

  final SceneRegionalCapturePlan plan;
  final int contentRevision;
  final int configurationRevision;

  bool canPublish({
    required SceneCaptureGrid currentGrid,
    required Iterable<SceneCaptureDemand> currentDemands,
    required int currentContentRevision,
    required int currentConfigurationRevision,
    required Size actualImageSize,
  }) =>
      currentContentRevision == contentRevision &&
      currentConfigurationRevision == configurationRevision &&
      plan.grid.matches(currentGrid) &&
      plan.matchesImageSize(actualImageSize) &&
      plan.covers(currentDemands);
}

// Before integration:
// 1. Collect every participating surface's demand after paint, including
//    membership/material/transform changes; use full capture on unknowns.
// 2. Verify OffsetLayer region capture matches the full-frame texel phase and
//    dimensions at DPR 1/1.25/2 and under budget downscaling. Compare actual
//    asymmetric RGBA pixels, fractional positions and crop-border bleed.
// 3. Verify all three quality levels, partial frost, clear LOD, press lighting,
//    foreground isolation, movement inside/outside travel, and resize races.
// 4. Instrument content epochs and source age. Rejection under continuous
//    invalidation can starve publication; keep the existing full-scene path
//    until a tested policy avoids that regression. Do not reuse stale pixels
//    merely because retained geometry covers new demands. Invalidation must
//    also invalidate any previously published crop for subsequent paints;
//    checking the asynchronous completion alone is insufficient.
// 5. Measure capture pixels, lifecycle wall time, memory and matched native
//    static/moving scene timings. The old retained-scene measurement captured
//    zero frames during its window, so it cannot justify a capture speed claim.
