import 'dart:ui' as ui;

import 'droplet_page_optics.dart';
import 'droplet_sweep_prefilter.dart';

/// Single-use preparation token. Cancellation cannot interrupt an engine
/// raster operation already submitted; it prevents publication and releases
/// every owned handle once that operation settles.
final class PageSweepPreparation {
  bool _started = false;
  bool _cancelled = false;
  bool get cancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// One explicit full-viewport snapshot and two actual preblurred copies.
/// Owns its handles. Call [dispose] once finished; [clone] retains independent
/// handles. Do not dispose the individual image handles.
final class PageSweepImageSet {
  PageSweepImageSet._(this.sharp, this.near, this.far);
  final ui.Image sharp, near, far;
  bool _disposed = false;
  bool get disposed => _disposed;

  PageSweepImageSet clone() {
    if (_disposed) throw StateError('Disposed sweep image set.');
    ui.Image? s, n, f;
    try {
      s = sharp.clone();
      n = near.clone();
      f = far.clone();
      final result = PageSweepImageSet._(s, n, f);
      s = n = f = null;
      return result;
    } finally {
      s?.dispose();
      n?.dispose();
      f?.dispose();
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    sharp.dispose();
    near.dispose();
    far.dispose();
  }
}

/// Immutable, explicitly prepared snapshots. Caller owns the result, and must
/// dispose it on cancellation, replacement or completion. No automatic
/// capture or global cache; serialize preparations for each transition.
///
/// Sources must be opaque, composited full-viewport pictures with matching
/// pixel dimensions. The renderer holds independent cloned handles.
/// The budget covers sharp images, all final downsampled blur images and the
/// peak live explicit mip/copy/axis targets, with the previous conservative
/// reservation as a floor. Engine scratch/memory is additional.
/// Mip generation uses explicit area-box reductions (including fractional
/// weights for odd dimensions), two-level bilinear/trilinear interpolation,
/// and the pinned normalized discrete horizontal then vertical Gaussian.
/// Public Flutter runtime effects cannot expose the browser driver's exact
/// generateMipmap algorithm or specify the offscreen target's texture format.
/// For opaque standard sRGB snapshots, separate raster passes retain the
/// intermediate quantization. Exact NPOT/driver byte identity is not claimed.
final class PageSweepTextures {
  PageSweepTextures._(
    this.oldPage,
    this.newPage,
    this.width,
    this.height,
    this.scale,
    this.farSigma,
    this.trackedPixels,
  );

  final PageSweepImageSet? oldPage;
  final PageSweepImageSet newPage;
  final double width, height, scale, farSigma;
  final int trackedPixels;
  bool _disposed = false;
  bool get disposed => _disposed;

  /// Optional warm-up; prepare() also loads this immutable program lazily.
  static const preparationShaderAsset = SweepTexturePrefilter.shaderAsset;
  static Future<void> precache() async {
    await SweepTexturePrefilter.load();
  }

  /// Prepare up to two sources once. A null old page creates the single-page
  /// continuation after early release. The caller must not start another
  /// preparation until this future settles, even if cancelled.
  static Future<PageSweepTextures?> prepare({
    required PageWaveField field,
    required ui.Image newPage,
    ui.Image? oldPage,
    required PageSweepPreparation cancellation,
    int maxTrackedPixels = pageMaxSourcePixels,
  }) async {
    if (cancellation._started) {
      throw StateError('Preparation token already used.');
    }
    cancellation._started = true;
    if (cancellation.cancelled) return null;
    if (maxTrackedPixels < 1 || maxTrackedPixels > pageMaxSourcePixels) {
      throw ArgumentError('Invalid sweep texture budget.');
    }
    final w = newPage.width, h = newPage.height;
    if (oldPage != null && (oldPage.width != w || oldPage.height != h)) {
      throw ArgumentError(
        'Sweep snapshots must have matching pixel dimensions.',
      );
    }
    // Match the upstream full-screen backing resolution, at most DPR 2.
    // One pixel of tolerance accounts for rounded capture dimensions.
    final ratio = w / field.width;
    if (ratio > 2 + 1 / field.width ||
        h / field.height > 2 + 1 / field.height ||
        (h - field.height * ratio).abs() > 1 + field.height / field.width) {
      throw ArgumentError(
        'Sweep snapshots must match the viewport at <=2 DPR.',
      );
    }
    final pxPerPt = ratio * field.scale;
    final near = SweepBlurPlan(w, h, 7 * pxPerPt);
    final far = SweepBlurPlan(w, h, field.blur * pxPerPt);
    final total = sweepPreparationPixelBudget(
      sourceCount: oldPage == null ? 1 : 2,
      near: near,
      far: far,
    );
    if (total > maxTrackedPixels) {
      throw ArgumentError(
        'Sweep preparation exceeds tracked pixel budget ($total).',
      );
    }
    ui.Image? oldSharp, newSharp;
    PageSweepImageSet? oldSet, newSet;
    try {
      // Retain both before the first await; callers may release their handles
      // immediately after prepare() has returned its future.
      oldSharp = oldPage?.clone();
      newSharp = newPage.clone();
      final program = await SweepTexturePrefilter.load();
      if (cancellation.cancelled) return null;
      final prefilter = SweepTexturePrefilter(program);
      Future<PageSweepImageSet?> make(ui.Image sharp) async {
        ui.Image? n, f;
        try {
          if (cancellation.cancelled) return null;
          n = await prefilter.blur(sharp, near, () => cancellation.cancelled);
          if (n == null || cancellation.cancelled) return null;
          f = await prefilter.blur(sharp, far, () => cancellation.cancelled);
          if (f == null || cancellation.cancelled) return null;
          final set = PageSweepImageSet._(sharp, n, f);
          n = f = null;
          return set;
        } finally {
          n?.dispose();
          f?.dispose();
        }
      }

      if (oldSharp != null) {
        oldSet = await make(oldSharp);
        if (oldSet == null) return null;
        oldSharp = null; // transferred
      }
      newSet = await make(newSharp);
      if (newSet == null) return null;
      newSharp = null; // transferred
      if (cancellation.cancelled) return null;
      final result = PageSweepTextures._(
        oldSet,
        newSet,
        field.width,
        field.height,
        field.scale,
        field.blur,
        total,
      );
      oldSet = newSet = null;
      return result;
    } finally {
      oldSharp?.dispose();
      newSharp?.dispose();
      oldSet?.dispose();
      newSet?.dispose();
    }
  }

  bool matches(PageWaveField field) =>
      !_disposed &&
      width == field.width &&
      height == field.height &&
      scale == field.scale &&
      farSigma == field.blur;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    oldPage?.dispose();
    newPage.dispose();
  }
}
