import 'dart:math' as math;
import 'dart:ui' as ui;

import 'liquid_shader_programs.dart';

/// Pixel extent of one explicit mip level or raster target.
typedef SweepPixelExtent = ({int width, int height});

int _pixels(SweepPixelExtent extent) => extent.width * extent.height;

/// Exact pinned radius/downsample plan, specialized to explicit bounded mip
/// levels. The source is level 0 and is borrowed by the prefilter.
///
/// Only adjacent levels needed for log2(factor) survive at copy time.
/// [temporaryPeakPixels] includes the final target and all live intermediate
/// images during this one blur, but excludes the borrowed level 0.
final class SweepBlurPlan {
  factory SweepBlurPlan(int width, int height, double sigmaPx) {
    if (width < 1 || height < 1 || !sigmaPx.isFinite || sigmaPx <= 0) {
      throw ArgumentError('Invalid sweep prefilter extent or sigma.');
    }
    final factor = math.max(1, (sigmaPx / 5).round());
    final target = (
      width: math.max(1, (width / factor).round()),
      height: math.max(1, (height / factor).round()),
    );
    final lastLevel = math.max(width, height).bitLength - 1;
    final low = math.min(lastLevel, factor.bitLength - 1);
    final integral = (factor & (factor - 1)) == 0;
    final high = integral ? low : math.min(lastLevel, low + 1);
    final mix = low == high
        ? 0.0
        : (math.log(factor) / math.ln2 - low).clamp(0.0, 1.0);
    final levels = <SweepPixelExtent>[(width: width, height: height)];
    for (var i = 1; i <= high; i++) {
      final prior = levels.last;
      levels.add((
        width: math.max(1, prior.width ~/ 2),
        height: math.max(1, prior.height ~/ 2),
      ));
    }
    // Copy + horizontal output, or horizontal + vertical output.
    var peak = 2 * _pixels(target);
    // Rolling mip generation keeps at most the prior and next levels.
    for (var i = 1; i < levels.length; i++) {
      peak = math.max(
        peak,
        _pixels(levels[i]) + (i > 1 ? _pixels(levels[i - 1]) : 0),
      );
    }
    // The two final levels and the copy destination coexist for one pass.
    final mipPixels =
        (low > 0 ? _pixels(levels[low]) : 0) +
        (high != low ? _pixels(levels[high]) : 0);
    peak = math.max(peak, mipPixels + _pixels(target));
    return SweepBlurPlan._(
      factor,
      target,
      math.max(sigmaPx / factor, .01),
      low,
      high,
      mix,
      List.unmodifiable(levels),
      peak,
    );
  }

  const SweepBlurPlan._(
    this.factor,
    this.target,
    this.sigma,
    this.lowerLevel,
    this.upperLevel,
    this.levelMix,
    this.levels,
    this.temporaryPeakPixels,
  );

  final int factor, lowerLevel, upperLevel;
  final double sigma, levelMix;
  final SweepPixelExtent target;
  final List<SweepPixelExtent> levels;
  final int temporaryPeakPixels;
  int get outputPixels => _pixels(target);
}

/// Preserve the old conservative reservation (all final images and one
/// maximum-sized blur target) and include the actual rolling mip peaks.
/// Both sharp sources are retained before the first await. The old page
/// is prepared first, then the new page; each near copy precedes its far
/// copy. Cloned handles to the same input texture are conservatively counted
/// per source, as before.
int sweepPreparationPixelBudget({
  required int sourceCount,
  required SweepBlurPlan near,
  required SweepBlurPlan far,
}) {
  if (sourceCount != 1 && sourceCount != 2) {
    throw ArgumentError.value(sourceCount, 'sourceCount');
  }
  if (near.levels.first != far.levels.first) {
    throw ArgumentError('Sweep blur plans must use matching sources.');
  }
  final sharp = sourceCount * _pixels(near.levels.first);
  final n = near.outputPixels, f = far.outputPixels;
  final previous = (sourceCount - 1) * (n + f);
  final legacy = sharp + sourceCount * (n + f) + math.max(n, f);
  final nearPeak = sharp + previous + near.temporaryPeakPixels;
  final farPeak = sharp + previous + n + far.temporaryPeakPixels;
  return math.max(legacy, math.max(nearPeak, farPeak)).toInt();
}

/// One preparation's explicitly submitted GPU work. No image cache,
/// texture readback, implicit mip sampling or retained scratch targets.
/// Each pass has its own mutable shader; the immutable program is cached.
final class SweepTexturePrefilter {
  const SweepTexturePrefilter(this.program);

  static const shaderAsset =
      'packages/liquidglass_ui/shaders/page_sweep_prepare.frag';
  static Future<ui.FragmentProgram> load() =>
      LiquidShaderPrograms.loadAsset(shaderAsset);

  final ui.FragmentProgram program;

  // These three internal stages are also used by the native test to
  // inspect actual intermediate images before later blur can mask a
  // downsample or axis-specific error.
  Future<ui.Image?> reduceMip(ui.Image source, bool Function() cancelled) =>
      _pass(
        low: source,
        high: source,
        target: (
          width: math.max(1, source.width ~/ 2),
          height: math.max(1, source.height ~/ 2),
        ),
        mode: 0,
        cancelled: cancelled,
      );

  Future<ui.Image?> copyMip({
    required ui.Image lower,
    required ui.Image upper,
    required SweepPixelExtent target,
    required double levelMix,
    required bool Function() cancelled,
  }) => _pass(
    low: lower,
    high: upper,
    target: target,
    mode: 1,
    mix: levelMix,
    cancelled: cancelled,
  );

  Future<ui.Image?> gaussianAxis({
    required ui.Image source,
    required double sigma,
    required bool vertical,
    required bool Function() cancelled,
  }) => _pass(
    low: source,
    high: source,
    target: (width: source.width, height: source.height),
    mode: 2,
    sigma: sigma,
    vertical: vertical,
    cancelled: cancelled,
  );

  Future<ui.Image?> blur(
    ui.Image sharp,
    SweepBlurPlan plan,
    bool Function() cancelled,
  ) async {
    if (cancelled()) return null;
    if (plan.levels.first != (width: sharp.width, height: sharp.height)) {
      throw ArgumentError('Sweep prefilter source does not match its plan.');
    }
    // level 0 is borrowed. Only the rolling image and (at most) one held
    // lower level are owned during mip generation/copy.
    ui.Image? level, heldLow, small, horizontal;
    try {
      for (var i = 1; i <= plan.upperLevel; i++) {
        final prior = level ?? sharp;
        final next = await reduceMip(prior, cancelled);
        if (next == null) return null;
        if (i - 1 == plan.lowerLevel && level != null) {
          heldLow = level;
        } else {
          level?.dispose();
        }
        level = next;
      }
      final lower = plan.lowerLevel == 0 ? sharp : (heldLow ?? level!);
      final upper = level ?? sharp;
      // COPY_FRAG: same normalized coordinates for both adjacent levels.
      // This also performs the identity copy when factor == 1.
      small = await copyMip(
        lower: lower,
        upper: upper,
        target: plan.target,
        levelMix: plan.levelMix,
        cancelled: cancelled,
      );
      heldLow?.dispose();
      heldLow = null;
      level?.dispose();
      level = null;
      if (small == null) return null;
      horizontal = await gaussianAxis(
        source: small,
        sigma: plan.sigma,
        vertical: false,
        cancelled: cancelled,
      );
      small.dispose();
      small = null;
      if (horizontal == null) return null;
      // Distinct image for the vertical pass, preserving the reference's
      // intervening 8-bit target quantization on standard sRGB rasters.
      return await gaussianAxis(
        source: horizontal,
        sigma: plan.sigma,
        vertical: true,
        cancelled: cancelled,
      );
    } finally {
      level?.dispose();
      heldLow?.dispose();
      small?.dispose();
      horizontal?.dispose();
    }
  }

  Future<ui.Image?> _pass({
    required ui.Image low,
    required ui.Image high,
    required SweepPixelExtent target,
    required double mode,
    double mix = 0,
    double sigma = 1,
    bool vertical = false,
    required bool Function() cancelled,
  }) async {
    if (cancelled()) return null;
    final shader = program.fragmentShader();
    final recorder = ui.PictureRecorder();
    ui.Picture? picture;
    try {
      final w = target.width.toDouble(), h = target.height.toDouble();
      final floats = [
        w,
        h,
        low.width.toDouble(),
        low.height.toDouble(),
        mode,
        mix,
        sigma,
        vertical ? 1.0 : 0.0,
      ];
      for (var i = 0; i < floats.length; i++) {
        shader.setFloat(i, floats[i]);
      }
      // Mip reduction and Gaussian evaluate integer texel centers. The
      // copy instead requires bilinear reads within each explicit level.
      final filter = mode == 1 ? ui.FilterQuality.low : ui.FilterQuality.none;
      shader.setImageSampler(0, low, filterQuality: filter);
      shader.setImageSampler(1, high, filterQuality: filter);
      ui.Canvas(recorder).drawRect(
        ui.Rect.fromLTWH(0, 0, w, h),
        ui.Paint()
          ..shader = shader
          ..blendMode = ui.BlendMode.src,
      );
      picture = recorder.endRecording();
      final result = await picture.toImage(target.width, target.height);
      if (cancelled()) {
        result.dispose();
        return null;
      }
      return result;
    } finally {
      if (recorder.isRecording) recorder.endRecording().dispose();
      picture?.dispose();
      shader.dispose();
    }
  }
}
