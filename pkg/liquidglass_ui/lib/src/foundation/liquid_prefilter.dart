import 'dart:math' as math;
import 'dart:ui' as ui;

/// Quantizes blur sigma in source texels into a stable cache key (0.25px bins).
int prefilterSigmaKey(double sigmaX, double sigmaY) =>
    Object.hash((sigmaX * 4).round(), (sigmaY * 4).round());

/// Builds a separable hardware-filtered Gaussian blur of [source] at an
/// appropriate downsampled resolution so frosted glass fragments sample the
/// blurred backdrop in a single bilinear texture read instead of 24–384 reads.
///
/// The caller owns the returned [ui.Image] and must dispose it deterministically.
ui.Image? createPrefilteredBlurImage(
  ui.Image source,
  double sigmaX,
  double sigmaY, {
  int maxDimension = 1024,
}) {
  if (!sigmaX.isFinite ||
      !sigmaY.isFinite ||
      sigmaX <= 0.01 ||
      sigmaY <= 0.01 ||
      source.width <= 0 ||
      source.height <= 0) {
    return null;
  }
  final maxSigma = math.max(sigmaX, sigmaY);
  // Downsample proportionally to blur radius while preserving full Nyquist
  // smoothness (sigma < 10px -> 1x, 10..24px -> 2x, >= 24px -> 4x).
  final targetDivisor = maxSigma >= 24.0
      ? 4.0
      : maxSigma >= 10.0
      ? 2.0
      : 1.0;
  final capScale = math.min(
    1.0,
    maxDimension / math.max(source.width, source.height),
  );
  final scale = math.min(1.0 / targetDivisor, capScale);
  final dstW = math.max(
    math.min(source.width, 16),
    (source.width * scale).round(),
  );
  final dstH = math.max(
    math.min(source.height, 16),
    (source.height * scale).round(),
  );
  final sx = dstW / source.width;
  final sy = dstH / source.height;
  final srcRect = ui.Rect.fromLTWH(
    0,
    0,
    source.width.toDouble(),
    source.height.toDouble(),
  );
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, dstW.toDouble(), dstH.toDouble()),
  );
  // Apply downscale via the canvas CTM and specify sigma in source texels so
  // Skia/Impeller transforms the blur kernel consistently with the downscale.
  canvas.scale(sx, sy);
  final blurPaint = ui.Paint()
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: sigmaX,
      sigmaY: sigmaY,
      tileMode: ui.TileMode.clamp,
    );
  canvas.saveLayer(srcRect, blurPaint);
  canvas.drawImage(
    source,
    ui.Offset.zero,
    ui.Paint()..filterQuality = ui.FilterQuality.low,
  );
  canvas.restore();
  final picture = recorder.endRecording();
  try {
    return picture.toImageSync(dstW, dstH);
  } catch (_) {
    return null;
  } finally {
    picture.dispose();
  }
}
