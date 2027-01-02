import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:droplets_ui/droplets_ui.dart' show DropletFaceProfile;

/// Furthest outward sample in shadeFace (surface_edge_frost_prefiltered.frag).
double faceBlurOutset(DropletFaceProfile face, Size size) {
  if (face.share <= 0) return 0;
  final outer = face.lift > 0 ? math.max(16.0, size.shortestSide * 0.25) : 0.0;
  // Rim spill samples 60 logical pixels past the edge even with lift disabled.
  return face.kitLight < 0 && face.spill > 0 ? math.max(60.0, outer) : outer;
}

/// Maximum number of taps stored in the std140 `BlurParams` kernel.
const gpuBlurMaxTaps = 50;

const _maxBlurKernelCacheEntries = 32;

typedef _BlurKernel1D = ({
  int tapCount,
  Float64List offsets,
  Float64List weights,
});

final _blurKernelCache = <double, _BlurKernel1D>{};

/// Destination dimensions of a separable GPU blur prefilter pass.
typedef GpuBlurDimensions = ({int width, int height});

/// Intermediate horizontal-pass dimensions bounded to at most 2x downscale
/// per pass so 4x blurs (e.g. sigma >= 24) do not skip source rows/columns
/// under bilinear filtering.
GpuBlurDimensions computeGpuBlurTempDimensions(
  int sourceWidth,
  int sourceHeight,
  GpuBlurDimensions finalDims,
) {
  final tempW = sourceWidth > finalDims.width * 2
      ? math.min(sourceWidth, finalDims.width * 2)
      : finalDims.width;
  final tempH = sourceHeight > finalDims.height * 2
      ? math.min(sourceHeight, finalDims.height * 2)
      : finalDims.height;
  return (width: tempW, height: tempH);
}

/// Mirrors Impeller's `GaussianBlurFilterContents::ScaleSigma` fit.
double impellerScaleSigma(double sigma) {
  if (sigma <= 0.0) return 0.0;
  final c = math.min(sigma, 500.0);
  return c * (1.0 - 3.4e-3 * c + 3.4e-6 * c * c);
}

/// Mirrors Impeller's `GaussianBlurFilterContents::CalculateBlurRadius`.
double impellerBlurRadius(double scaledSigma) =>
    scaledSigma > 0.5 ? (scaledSigma - 0.5) * 1.73205080757 : 0.0;

/// Mirrors the blur prefilter dimensions in
/// `pkg/droplets_ui/lib/src/foundation/droplet_prefilter.dart`.
GpuBlurDimensions computeGpuBlurDimensions(
  int sourceWidth,
  int sourceHeight,
  double sigmaX,
  double sigmaY, {
  int maxDimension = 1024,
}) {
  final maxSigma = math.max(sigmaX, sigmaY);
  final targetDivisor = maxSigma >= 24.0
      ? 4.0
      : maxSigma >= 10.0
      ? 2.0
      : 1.0;
  final capScale = math.min(
    1.0,
    maxDimension / math.max(sourceWidth, sourceHeight),
  );
  final scale = math.min(1.0 / targetDivisor, capScale);
  final dstW = math.max(
    math.min(sourceWidth, 16),
    (sourceWidth * scale).round(),
  );
  final dstH = math.max(
    math.min(sourceHeight, 16),
    (sourceHeight * scale).round(),
  );
  return (width: dstW, height: dstH);
}

_BlurKernel1D _getBlurKernel(double sigmaDest, int blurRadius) {
  final cached = _blurKernelCache.remove(sigmaDest);
  if (cached != null) {
    _blurKernelCache[sigmaDest] = cached;
    return cached;
  }
  var rawCount = 2 * blurRadius + 1;
  var xOffset = 0;
  if (blurRadius >= 16) {
    rawCount -= 2;
    xOffset = 1;
  }
  if (rawCount > 99) {
    final trim = (rawCount - 99) ~/ 2;
    rawCount = 99;
    xOffset += trim;
  }
  final rawWeights = Float64List(rawCount);
  var total = 0.0;
  for (var i = 0; i < rawCount; i++) {
    final x = xOffset + i - blurRadius;
    final weight = math.exp(-0.5 * x * x / (sigmaDest * sigmaDest));
    rawWeights[i] = weight;
    total += weight;
  }
  for (var i = 0; i < rawCount; i++) {
    rawWeights[i] /= total;
  }
  final tapCount = ((rawCount - 1) ~/ 2) + 1;
  final offsets = Float64List(tapCount);
  final weights = Float64List(tapCount);
  final middle = tapCount ~/ 2;
  var j = 0;
  for (var i = 0; i < tapCount; i++) {
    if (i == middle) {
      offsets[i] = (xOffset + j - blurRadius).toDouble();
      weights[i] = rawWeights[j];
      j += 1;
    } else {
      final w0 = rawWeights[j];
      final w1 = rawWeights[j + 1];
      final weight = w0 + w1;
      final o0 = xOffset + j - blurRadius;
      final o1 = o0 + 1;
      offsets[i] = (o0 * w0 + o1 * w1) / weight;
      weights[i] = weight;
      j += 2;
    }
  }
  final kernel = (tapCount: tapCount, offsets: offsets, weights: weights);
  _blurKernelCache[sigmaDest] = kernel;
  while (_blurKernelCache.length > _maxBlurKernelCacheEntries) {
    _blurKernelCache.remove(_blurKernelCache.keys.first);
  }
  return kernel;
}

/// Packs std140 `BlurParams` (848 bytes): 50 vec4 kernel samples, the UV
/// transform, UV clamp bounds and metadata with the tap count in `meta.x` and
/// optional pass-1 power-encoding gamma in `meta.y` (`0.0` means linear).
Float32List packBlurPassParams({
  required double sigmaDest,
  required double uvStepX,
  required double uvStepY,
  required double uvOriginX,
  required double uvOriginY,
  required double uvScaleX,
  required double uvScaleY,
  required double clampMinX,
  required double clampMinY,
  required double clampMaxX,
  required double clampMaxY,
  double gamma = 1.0,
}) {
  final params = Float32List(212);
  final blurRadius = sigmaDest.isFinite
      ? impellerBlurRadius(sigmaDest).round()
      : 0;
  var tapCount = 1;
  if (blurRadius <= 0 || !sigmaDest.isFinite || sigmaDest <= 0.5) {
    params[0] = 0.0;
    params[1] = 0.0;
    params[2] = 1.0;
    params[3] = 0.0;
  } else {
    final kernel = _getBlurKernel(sigmaDest, blurRadius);
    tapCount = kernel.tapCount;
    for (var i = 0; i < tapCount; i++) {
      final offset = kernel.offsets[i];
      final base = 4 * i;
      params[base] = offset * uvStepX;
      params[base + 1] = offset * uvStepY;
      params[base + 2] = kernel.weights[i];
      params[base + 3] = 0.0;
    }
  }
  final encodeGamma =
      gamma.isFinite && gamma > 0.0 && (gamma - 1.0).abs() > 0.001
      ? gamma
      : 0.0;
  params[200] = uvOriginX;
  params[201] = uvOriginY;
  params[202] = uvScaleX;
  params[203] = uvScaleY;
  params[204] = clampMinX;
  params[205] = clampMinY;
  params[206] = clampMaxX;
  params[207] = clampMaxY;
  params[208] = tapCount.toDouble();
  params[209] = encodeGamma;
  params[210] = 0.0;
  params[211] = 0.0;
  return params;
}

/// Resolves normalized viewport clamps and destination UV transform for the
/// blur prefilter. Interior sub-rect edges are inset by half a source texel.
({
  double clampMinX,
  double clampMinY,
  double clampMaxX,
  double clampMaxY,
  double vpOriginX,
  double vpOriginY,
  double invVpScaleX,
  double invVpScaleY,
})
computeGpuViewportMapping({
  required int backingWidth,
  required int backingHeight,
  Rect? viewportClamp,
}) {
  if (viewportClamp == null) {
    return (
      clampMinX: 0.0,
      clampMinY: 0.0,
      clampMaxX: 1.0,
      clampMaxY: 1.0,
      vpOriginX: 0.0,
      vpOriginY: 0.0,
      invVpScaleX: 1.0,
      invVpScaleY: 1.0,
    );
  }
  final vp = viewportClamp;
  final bgW = backingWidth.toDouble();
  final bgH = backingHeight.toDouble();
  return (
    clampMinX: vp.left <= 0 ? 0.0 : (vp.left + 0.5) / bgW,
    clampMinY: vp.top <= 0 ? 0.0 : (vp.top + 0.5) / bgH,
    clampMaxX: vp.right >= bgW ? 1.0 : (vp.right - 0.5) / bgW,
    clampMaxY: vp.bottom >= bgH ? 1.0 : (vp.bottom - 0.5) / bgH,
    vpOriginX: vp.left / bgW,
    vpOriginY: vp.top / bgH,
    invVpScaleX: bgW / vp.width,
    invVpScaleY: bgH / vp.height,
  );
}

/// Returns true when a prefiltered lens inside [viewportClamp] stays far
/// enough from every strictly interior viewport edge (and downscale ratios
/// match within 0.01) that sampling a full-backing prefilter blur matches a
/// viewport-clamped blur without edge bleed.
bool canReuseFullBackingBlur({
  required int backingWidth,
  required int backingHeight,
  required Rect viewportClamp,
  required Rect region,
  required double sigmaX,
  required double sigmaY,
  double outwardReachX = 0.0,
  double outwardReachY = 0.0,
  int maxDimension = 1024,
}) {
  if (backingWidth <= 0 ||
      backingHeight <= 0 ||
      !viewportClamp.isFinite ||
      viewportClamp.isEmpty ||
      !region.isFinite ||
      region.isEmpty ||
      !sigmaX.isFinite ||
      !sigmaY.isFinite ||
      sigmaX < 0 ||
      sigmaY < 0 ||
      !outwardReachX.isFinite ||
      !outwardReachY.isFinite ||
      outwardReachX < 0 ||
      outwardReachY < 0) {
    return false;
  }
  final vpW = viewportClamp.width.round();
  final vpH = viewportClamp.height.round();
  if (vpW <= 0 || vpH <= 0) return false;
  final vpDims = computeGpuBlurDimensions(
    vpW,
    vpH,
    sigmaX,
    sigmaY,
    maxDimension: maxDimension,
  );
  final bgDims = computeGpuBlurDimensions(
    backingWidth,
    backingHeight,
    sigmaX,
    sigmaY,
    maxDimension: maxDimension,
  );
  final vpScaleX = vpDims.width / vpW;
  final vpScaleY = vpDims.height / vpH;
  final bgScaleX = bgDims.width / backingWidth;
  final bgScaleY = bgDims.height / backingHeight;
  if ((bgScaleX - vpScaleX).abs() > 0.01 ||
      (bgScaleY - vpScaleY).abs() > 0.01) {
    return false;
  }
  final sigmaDestX = (impellerScaleSigma(sigmaX) * vpScaleX).clamp(0.0, 500.0);
  final sigmaDestY = (impellerScaleSigma(sigmaY) * vpScaleY).clamp(0.0, 500.0);
  final blurRadiusX = impellerBlurRadius(sigmaDestX).round();
  final blurRadiusY = impellerBlurRadius(sigmaDestY).round();
  final blurSupportX = math.max(
    (blurRadiusX + 2.0) / vpScaleX,
    3.0 * sigmaX + 2.0,
  );
  final blurSupportY = math.max(
    (blurRadiusY + 2.0) / vpScaleY,
    3.0 * sigmaY + 2.0,
  );
  final marginX = outwardReachX + blurSupportX;
  final marginY = outwardReachY + blurSupportY;
  if (viewportClamp.left > 0 && region.left - viewportClamp.left < marginX) {
    return false;
  }
  if (viewportClamp.top > 0 && region.top - viewportClamp.top < marginY) {
    return false;
  }
  if (viewportClamp.right < backingWidth &&
      viewportClamp.right - region.right < marginX) {
    return false;
  }
  if (viewportClamp.bottom < backingHeight &&
      viewportClamp.bottom - region.bottom < marginY) {
    return false;
  }
  return true;
}
