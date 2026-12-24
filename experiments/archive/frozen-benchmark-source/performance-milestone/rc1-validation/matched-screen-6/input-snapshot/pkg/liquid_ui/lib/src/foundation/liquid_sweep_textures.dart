import 'dart:math' as math;
import 'dart:ui' as ui;

import 'liquid_page_optics.dart';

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
/// The budget covers sharp images, all four downsampled blur images and
/// one intermediate downsampled image; engine scratch/memory is additional.
/// The original uses a mip copy and separable Gaussian passes. Here the same
/// downsample factor and sigma are used, but Flutter's filtered resampling
/// and Gaussian ImageFilter are not claimed to be pixel-identical.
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
    if (cancellation._started)
      throw StateError('Preparation token already used.');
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
    ({int w, int h, double sigma}) plan(double sigmaPt) {
      final sigmaPx = sigmaPt * pxPerPt;
      final factor = math.max(1, (sigmaPx / 5).round());
      return (
        w: math.max(1, (w / factor).round()),
        h: math.max(1, (h / factor).round()),
        sigma: sigmaPx / factor,
      );
    }

    final near = plan(7), far = plan(field.blur);
    final np = near.w * near.h, fp = far.w * far.h;
    final total =
        (oldPage == null ? 1 : 2) * (w * h + np + fp) + (np > fp ? np : fp);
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
      Future<PageSweepImageSet?> make(ui.Image sharp) async {
        ui.Image? n, f;
        try {
          if (cancellation.cancelled) return null;
          n = await _blur(sharp, near.w, near.h, near.sigma, cancellation);
          if (n == null || cancellation.cancelled) return null;
          f = await _blur(sharp, far.w, far.h, far.sigma, cancellation);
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

  static Future<ui.Image?> _blur(
    ui.Image sharp,
    int w,
    int h,
    double sigma,
    PageSweepPreparation token,
  ) async {
    final rect = ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawImageRect(
      sharp,
      ui.Rect.fromLTWH(0, 0, sharp.width.toDouble(), sharp.height.toDouble()),
      rect,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    ui.Image? small;
    try {
      small = await picture.toImage(w, h);
      if (token.cancelled) return null;
      final blurRecorder = ui.PictureRecorder();
      final canvas = ui.Canvas(blurRecorder);
      // ImageFilter on an image (not a backdrop) with clamped edge sampling.
      canvas.drawImage(
        small,
        ui.Offset.zero,
        ui.Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: ui.TileMode.clamp,
          ),
      );
      final blurred = blurRecorder.endRecording();
      try {
        final result = await blurred.toImage(w, h);
        if (token.cancelled) {
          result.dispose();
          return null;
        }
        return result;
      } finally {
        blurred.dispose();
      }
    } finally {
      picture.dispose();
      small?.dispose();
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
