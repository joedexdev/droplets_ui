import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart' show DropletFaceProfile;
import 'package:droplets_ui_gpu/src/gpu_blur_kernel.dart';

double _sigmaForRadius(int radius) => radius / 1.73205080757 + 0.5;

({int tapCount, List<double> offsets, List<double> weights}) _taps(
  double sigmaDest,
) {
  final packed = packBlurPassParams(
    sigmaDest: sigmaDest,
    uvStepX: 1.0,
    uvStepY: 0.0,
    uvOriginX: 0.0,
    uvOriginY: 0.0,
    uvScaleX: 1.0,
    uvScaleY: 1.0,
    clampMinX: 0.0,
    clampMinY: 0.0,
    clampMaxX: 1.0,
    clampMaxY: 1.0,
  );
  final count = packed[208].round();
  return (
    tapCount: count,
    offsets: [for (var i = 0; i < count; i++) packed[4 * i].toDouble()],
    weights: [for (var i = 0; i < count; i++) packed[4 * i + 2].toDouble()],
  );
}

({int width, int height}) _referenceDimensions(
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

void main() {
  test('rim spill prevents full backing reuse across a viewport edge', () {
    const region = Rect.fromLTWH(128, 119, 128, 40);
    bool canReuse(DropletFaceProfile face) {
      final reach = faceBlurOutset(face, region.size);
      return canReuseFullBackingBlur(
        backingWidth: 512,
        backingHeight: 512,
        viewportClamp: const Rect.fromLTWH(0, 64, 512, 384),
        region: region,
        sigmaX: 10,
        sigmaY: 10,
        outwardReachX: reach,
        outwardReachY: reach,
      );
    }

    expect(canReuse(DropletFaceProfile.frostedLight), isFalse);
    expect(canReuse(DropletFaceProfile.hybridDark), isTrue);
    expect(
      faceBlurOutset(DropletFaceProfile.frostedLight, const Size(400, 320)),
      80,
    );
  });

  test('rim spill is independent of lift and requires a visible face', () {
    double reach({double spill = 1, double share = 1}) => faceBlurOutset(
      DropletFaceProfile(
        gamma: 1,
        lift: 0,
        gain: 1,
        curve: 0,
        saturation: 1,
        shine: 0,
        sheen: 0,
        spill: spill,
        share: share,
      ),
      const Size(128, 40),
    );
    expect(reach(), 60);
    expect(reach(spill: 0), 0);
    expect(reach(share: 0), 0);
  });

  test('impeller sigma scaling and blur radius match Impeller fit', () {
    expect(impellerScaleSigma(7.0), closeTo(6.8345662, 1e-5));
    expect(impellerBlurRadius(6.8345662), closeTo(10.9718, 1e-4));
    expect(impellerScaleSigma(0.0), 0.0);
    expect(impellerScaleSigma(-4.0), 0.0);
    expect(impellerScaleSigma(500.0), closeTo(75.0, 1e-9));
    expect(impellerScaleSigma(1000.0), impellerScaleSigma(500.0));
    expect(impellerBlurRadius(0.0), 0.0);
    expect(impellerBlurRadius(0.5), 0.0);
    expect(impellerBlurRadius(-1.0), 0.0);
  });

  test('weights sum to one for every representative sigma', () {
    const sigmas = [0.1, 0.5, 1.0, 3.0, 6.8345662, 10.0, 15.0, 25.0, 60.0];
    for (final sigma in sigmas) {
      final taps = _taps(sigma);
      final sum = taps.weights.fold<double>(0.0, (a, b) => a + b);
      expect(sum, closeTo(1.0, 1e-6), reason: 'sigma $sigma');
      expect(taps.tapCount, inInclusiveRange(1, gpuBlurMaxTaps));
      expect(
        taps.weights.every((weight) => weight >= 0.0 && weight <= 1.0),
        isTrue,
        reason: 'sigma $sigma weights stay normalized',
      );
    }
  });

  test('single center tap for sigma <= 0.5 and non-finite sigma', () {
    const sigmas = [0.1, 0.5, 0.0, -2.0, double.nan, double.infinity];
    for (final sigma in sigmas) {
      final params = packBlurPassParams(
        sigmaDest: sigma,
        uvStepX: 0.25,
        uvStepY: -0.5,
        uvOriginX: 0.1,
        uvOriginY: 0.2,
        uvScaleX: 0.3,
        uvScaleY: 0.4,
        clampMinX: 0.0,
        clampMinY: 0.0,
        clampMaxX: 1.0,
        clampMaxY: 1.0,
      );
      expect(params[208], 1.0, reason: 'sigma $sigma tap count');
      expect(params[0], 0.0, reason: 'sigma $sigma offset x');
      expect(params[1], 0.0, reason: 'sigma $sigma offset y');
      expect(params[2], 1.0, reason: 'sigma $sigma weight');
      expect(params[3], 0.0, reason: 'sigma $sigma padding');
      for (var i = 4; i < 200; i++) {
        expect(params[i], 0.0, reason: 'sigma $sigma unused slot $i');
      }
    }
  });

  test('taps are normalized and symmetric for even and odd radii', () {
    const radii = [
      1,
      2,
      3,
      4,
      5,
      6,
      7,
      8,
      9,
      10,
      11,
      12,
      13,
      14,
      15,
      17,
      18,
      21,
      25,
      42,
    ];
    for (final radius in radii) {
      final sigma = _sigmaForRadius(radius);
      expect(impellerBlurRadius(sigma).round(), radius);
      final taps = _taps(sigma);
      final count = taps.tapCount;
      final sum = taps.weights.fold<double>(0.0, (a, b) => a + b);
      expect(sum, closeTo(1.0, 1e-6), reason: 'radius $radius weight sum');
      expect(count, lessThanOrEqualTo(gpuBlurMaxTaps));

      var moment = 0.0;
      for (var i = 0; i < count; i++) {
        moment += taps.weights[i] * taps.offsets[i];
      }
      expect(moment, closeTo(0.0, 1e-5), reason: 'radius $radius mean');

      if (count.isOdd) {
        final middle = count ~/ 2;
        for (var i = 0; i < middle; i++) {
          final mirror = count - 1 - i;
          expect(
            taps.offsets[mirror],
            closeTo(-taps.offsets[i], 1e-6),
            reason: 'radius $radius offset $i',
          );
          expect(
            taps.weights[mirror],
            closeTo(taps.weights[i], 1e-6),
            reason: 'radius $radius weight $i',
          );
        }
        expect(
          taps.offsets[middle],
          closeTo(0.0, 1e-6),
          reason: 'radius $radius center offset',
        );
      } else {
        // Impeller's lerp hack merges adjacent raw samples, so with an even tap
        // count the two innermost taps split the three center samples. Outer
        // taps mirror exactly and the inner pair keeps the zero first moment.
        final middle = count ~/ 2;
        for (var i = 0; i < middle - 1; i++) {
          final mirror = count - 1 - i;
          expect(
            taps.offsets[mirror],
            closeTo(-taps.offsets[i], 1e-6),
            reason: 'radius $radius offset $i',
          );
          expect(
            taps.weights[mirror],
            closeTo(taps.weights[i], 1e-6),
            reason: 'radius $radius weight $i',
          );
        }
        final innerMoment =
            taps.weights[middle - 1] * taps.offsets[middle - 1] +
            taps.weights[middle] * taps.offsets[middle];
        expect(
          innerMoment,
          closeTo(0.0, 1e-5),
          reason: 'radius $radius inner pair moment',
        );
      }
    }
  });

  test('r >= 16 trims outer taps and caps at gpuBlurMaxTaps', () {
    expect(gpuBlurMaxTaps, 50);
    final fifteen = _taps(_sigmaForRadius(15));
    expect(fifteen.tapCount, 16);
    for (final radius in [16, 17, 25, 42]) {
      final taps = _taps(_sigmaForRadius(radius));
      expect(
        taps.tapCount,
        radius,
        reason: 'radius $radius trims the outermost pair',
      );
      expect(taps.tapCount, lessThanOrEqualTo(gpuBlurMaxTaps));
      expect(taps.offsets.first, greaterThan(-radius.toDouble()));
      expect(taps.offsets.last, lessThan(radius.toDouble()));
      final sum = taps.weights.fold<double>(0.0, (a, b) => a + b);
      expect(sum, closeTo(1.0, 1e-6), reason: 'radius $radius weight sum');
    }

    final capped = _taps(60.0);
    expect(impellerBlurRadius(60.0).round(), greaterThan(50));
    expect(capped.tapCount, gpuBlurMaxTaps);
    expect(capped.weights.fold<double>(0.0, (a, b) => a + b), closeTo(1, 1e-6));
    expect(capped.offsets.first, greaterThan(-49.0));
    expect(capped.offsets.last, lessThan(49.0));
  });

  test('packed std140 uniforms place transform, clamp and meta', () {
    final params = packBlurPassParams(
      sigmaDest: 3.0,
      uvStepX: 0.02,
      uvStepY: -0.01,
      uvOriginX: 0.1,
      uvOriginY: 0.2,
      uvScaleX: 0.3,
      uvScaleY: 0.4,
      clampMinX: 0.001,
      clampMinY: 0.002,
      clampMaxX: 0.999,
      clampMaxY: 0.998,
    );
    expect(params.length, 212);
    expect(params.lengthInBytes, 848);
    expect(params[200], closeTo(0.1, 1e-6));
    expect(params[201], closeTo(0.2, 1e-6));
    expect(params[202], closeTo(0.3, 1e-6));
    expect(params[203], closeTo(0.4, 1e-6));
    expect(params[204], closeTo(0.001, 1e-6));
    expect(params[205], closeTo(0.002, 1e-6));
    expect(params[206], closeTo(0.999, 1e-6));
    expect(params[207], closeTo(0.998, 1e-6));
    final count = params[208].round();
    expect(count, impellerBlurRadius(3.0).round() + 1);
    expect(params[208], count.toDouble());
    expect(params[209], 0.0);
    expect(params[210], 0.0);
    expect(params[211], 0.0);
    for (var i = 0; i < count; i++) {
      final offset = params[4 * i] / 0.02;
      expect(params[4 * i + 1], closeTo(offset * -0.01, 1e-6));
      expect(params[4 * i + 3], 0.0);
      expect(params[4 * i + 2], greaterThan(0.0));
    }
    for (var i = count; i < gpuBlurMaxTaps; i++) {
      for (var c = 0; c < 4; c++) {
        expect(params[4 * i + c], 0.0, reason: 'unused tap $i channel $c');
      }
    }
  });

  test('dimensions match liquid_prefilter across scale tiers', () {
    final cases =
        <({int w, int h, double sx, double sy, int max, int ew, int eh})>[
          (w: 400, h: 300, sx: 5, sy: 9, max: 1024, ew: 400, eh: 300),
          (w: 400, h: 300, sx: 10, sy: 1, max: 1024, ew: 200, eh: 150),
          (w: 400, h: 300, sx: 12, sy: 20, max: 1024, ew: 200, eh: 150),
          (w: 400, h: 300, sx: 24, sy: 20, max: 1024, ew: 100, eh: 75),
          (w: 400, h: 300, sx: 2, sy: 24, max: 1024, ew: 100, eh: 75),
          (w: 400, h: 300, sx: 30, sy: 15, max: 1024, ew: 100, eh: 75),
          (w: 4096, h: 2048, sx: 5, sy: 5, max: 1024, ew: 1024, eh: 512),
          (w: 4096, h: 2048, sx: 12, sy: 12, max: 1024, ew: 1024, eh: 512),
          (w: 2000, h: 1000, sx: 5, sy: 5, max: 1024, ew: 1024, eh: 512),
          (w: 40, h: 30, sx: 24, sy: 24, max: 1024, ew: 16, eh: 16),
          (w: 12, h: 8, sx: 24, sy: 24, max: 1024, ew: 12, eh: 8),
          (w: 100, h: 24, sx: 24, sy: 24, max: 1024, ew: 25, eh: 16),
          (w: 1000, h: 333, sx: 24, sy: 24, max: 1024, ew: 250, eh: 83),
          (w: 2000, h: 1000, sx: 5, sy: 5, max: 256, ew: 256, eh: 128),
        ];
    for (final c in cases) {
      final dims = computeGpuBlurDimensions(
        c.w,
        c.h,
        c.sx,
        c.sy,
        maxDimension: c.max,
      );
      expect(dims.width, c.ew, reason: 'width ${c.w}x${c.h} sigma ${c.sx}');
      expect(dims.height, c.eh, reason: 'height ${c.w}x${c.h} sigma ${c.sy}');
      expect(
        dims,
        _referenceDimensions(c.w, c.h, c.sx, c.sy, maxDimension: c.max),
      );
    }
  });

  test('dimensions match liquid_prefilter on a broad grid', () {
    const sizes = [
      (1, 1),
      (12, 40),
      (30, 333),
      (1024, 768),
      (4096, 2048),
      (8192, 100),
    ];
    const sigmas = [0.5, 5.0, 9.99, 10.0, 23.99, 24.0, 100.0];
    for (final (w, h) in sizes) {
      for (final sx in sigmas) {
        for (final sy in sigmas) {
          final dims = computeGpuBlurDimensions(w, h, sx, sy);
          expect(
            dims,
            _referenceDimensions(w, h, sx, sy),
            reason: '$w x $h, $sx/$sy',
          );
        }
      }
    }
  });

  test('temp blur dimensions stay within 2x downscale of the source', () {
    expect(computeGpuBlurTempDimensions(640, 448, (width: 640, height: 448)), (
      width: 640,
      height: 448,
    ));
    expect(computeGpuBlurTempDimensions(640, 448, (width: 320, height: 224)), (
      width: 320,
      height: 224,
    ));
    expect(computeGpuBlurTempDimensions(640, 448, (width: 160, height: 112)), (
      width: 320,
      height: 224,
    ));
    expect(
      computeGpuBlurTempDimensions(4096, 4096, (width: 1024, height: 1024)),
      (width: 2048, height: 2048),
    );
  });

  test('full backing reuse accepts DPR 2 and DPR 1.5 interior lenses', () {
    final macOS = canReuseFullBackingBlur(
      backingWidth: 1280,
      backingHeight: 1232,
      viewportClamp: const Rect.fromLTWH(0, 240, 1280, 720),
      region: const Rect.fromLTWH(100, 303, 200, 594),
      sigmaX: 6,
      sigmaY: 6,
    );
    expect(macOS, isTrue, reason: 'macOS DPR 2 zeroCopy interior');

    final android = canReuseFullBackingBlur(
      backingWidth: 960,
      backingHeight: 924,
      viewportClamp: const Rect.fromLTWH(0, 180, 960, 540),
      region: const Rect.fromLTWH(60, 227.25, 180, 445.5),
      sigmaX: 4.5,
      sigmaY: 4.5,
    );
    expect(android, isTrue, reason: 'Android DPR 1.5 zeroCopy interior');
  });

  test(
    'full backing reuse respects flush outer edges and interior margins',
    () {
      final flushEdge = canReuseFullBackingBlur(
        backingWidth: 320,
        backingHeight: 400,
        viewportClamp: const Rect.fromLTWH(0, 88, 320, 224),
        region: const Rect.fromLTWH(0, 144, 160, 80),
        sigmaX: 7,
        sigmaY: 7,
      );
      expect(flushEdge, isTrue, reason: 'flush outer edge needs no margin');

      final nearInteriorTop = canReuseFullBackingBlur(
        backingWidth: 320,
        backingHeight: 400,
        viewportClamp: const Rect.fromLTWH(0, 88, 320, 224),
        region: const Rect.fromLTWH(180, 89, 130, 80),
        sigmaX: 7,
        sigmaY: 7,
      );
      expect(nearInteriorTop, isFalse, reason: 'lens 1 px from interior top');

      final nearInteriorSide = canReuseFullBackingBlur(
        backingWidth: 320,
        backingHeight: 400,
        viewportClamp: const Rect.fromLTWH(40, 0, 240, 400),
        region: const Rect.fromLTWH(45, 100, 100, 80),
        sigmaX: 6,
        sigmaY: 6,
      );
      expect(nearInteriorSide, isFalse, reason: 'lens 5 px from interior left');
    },
  );

  test(
    'full backing reuse rejects divergent backing scale and outward reach',
    () {
      final divergentScale = canReuseFullBackingBlur(
        backingWidth: 1280,
        backingHeight: 3000,
        viewportClamp: const Rect.fromLTWH(0, 200, 1280, 720),
        region: const Rect.fromLTWH(100, 400, 200, 200),
        sigmaX: 6,
        sigmaY: 6,
        maxDimension: 1024,
      );
      expect(
        divergentScale,
        isFalse,
        reason: 'maxDimension downscale differs from viewport scale',
      );

      final outwardReach = canReuseFullBackingBlur(
        backingWidth: 1280,
        backingHeight: 1232,
        viewportClamp: const Rect.fromLTWH(0, 240, 1280, 720),
        region: const Rect.fromLTWH(100, 303, 200, 594),
        sigmaX: 6,
        sigmaY: 6,
        outwardReachY: 50,
      );
      expect(
        outwardReach,
        isFalse,
        reason: 'outward reach exceeds 63 px available margin',
      );
    },
  );

  test('packBlurPassParams returns independent buffers across calls', () {
    Float32List pack() => packBlurPassParams(
      sigmaDest: 6.0,
      uvStepX: 1 / 320,
      uvStepY: 0.0,
      uvOriginX: 0.0,
      uvOriginY: 88 / 400,
      uvScaleX: 1.0,
      uvScaleY: 224 / 400,
      clampMinX: 0.0,
      clampMinY: 88.5 / 400,
      clampMaxX: 1.0,
      clampMaxY: 311.5 / 400,
    );

    final first = pack();
    final snapshot = first.toList(growable: false);
    final second = pack();
    expect(second, orderedEquals(snapshot), reason: 'identical calls match');
    expect(identical(first, second), isFalse);

    first[0] = 999.0;
    first[2] = -1.0;
    expect(
      second,
      orderedEquals(snapshot),
      reason: 'mutating first buffer leaves second unchanged',
    );
    expect(second[0], isNot(999.0));
    expect(second[2], isNot(-1.0));
    expect(
      pack(),
      orderedEquals(snapshot),
      reason: 'mutating earlier buffer leaves later calls unchanged',
    );
  });

  test('viewport mapping is identity for null clamp', () {
    final mapping = computeGpuViewportMapping(
      backingWidth: 1234,
      backingHeight: 777,
    );
    expect(mapping.clampMinX, 0.0);
    expect(mapping.clampMinY, 0.0);
    expect(mapping.clampMaxX, 1.0);
    expect(mapping.clampMaxY, 1.0);
    expect(mapping.vpOriginX, 0.0);
    expect(mapping.vpOriginY, 0.0);
    expect(mapping.invVpScaleX, 1.0);
    expect(mapping.invVpScaleY, 1.0);
  });

  test('viewport mapping applies half-texel inset for interior sub-rect', () {
    final mapping = computeGpuViewportMapping(
      backingWidth: 1000,
      backingHeight: 800,
      viewportClamp: const Rect.fromLTWH(100, 80, 500, 400),
    );
    expect(mapping.clampMinX, closeTo(100.5 / 1000, 1e-12));
    expect(mapping.clampMinY, closeTo(80.5 / 800, 1e-12));
    expect(mapping.clampMaxX, closeTo(599.5 / 1000, 1e-12));
    expect(mapping.clampMaxY, closeTo(479.5 / 800, 1e-12));
    expect(mapping.vpOriginX, closeTo(0.1, 1e-12));
    expect(mapping.vpOriginY, closeTo(0.1, 1e-12));
    expect(mapping.invVpScaleX, closeTo(2.0, 1e-12));
    expect(mapping.invVpScaleY, closeTo(2.0, 1e-12));
  });

  test('viewport mapping preserves flush 0 and 1 edges', () {
    final full = computeGpuViewportMapping(
      backingWidth: 1000,
      backingHeight: 800,
      viewportClamp: const Rect.fromLTWH(0, 0, 1000, 800),
    );
    expect(full.clampMinX, 0.0);
    expect(full.clampMinY, 0.0);
    expect(full.clampMaxX, 1.0);
    expect(full.clampMaxY, 1.0);
    expect(full.vpOriginX, 0.0);
    expect(full.vpOriginY, 0.0);
    expect(full.invVpScaleX, 1.0);
    expect(full.invVpScaleY, 1.0);

    final partial = computeGpuViewportMapping(
      backingWidth: 1000,
      backingHeight: 800,
      viewportClamp: const Rect.fromLTWH(0, 100, 1000, 300),
    );
    expect(partial.clampMinX, 0.0);
    expect(partial.clampMinY, closeTo(100.5 / 800, 1e-12));
    expect(partial.clampMaxX, 1.0);
    expect(partial.clampMaxY, closeTo(399.5 / 800, 1e-12));
    expect(partial.vpOriginX, 0.0);
    expect(partial.vpOriginY, closeTo(100 / 800, 1e-12));
    expect(partial.invVpScaleX, 1.0);
    expect(partial.invVpScaleY, closeTo(800 / 300, 1e-12));
  });

  test('packBlurPassParams encodes pass-1 gamma in meta.y', () {
    Float32List pack(double gamma) => packBlurPassParams(
      sigmaDest: 3.0,
      uvStepX: 0.02,
      uvStepY: 0.0,
      uvOriginX: 0.0,
      uvOriginY: 0.0,
      uvScaleX: 1.0,
      uvScaleY: 1.0,
      clampMinX: 0.0,
      clampMinY: 0.0,
      clampMaxX: 1.0,
      clampMaxY: 1.0,
      gamma: gamma,
    );

    expect(pack(1.0)[209], 0.0);
    expect(pack(1.0005)[209], 0.0);
    expect(pack(0.0)[209], 0.0);
    expect(pack(-1.0)[209], 0.0);
    expect(pack(double.nan)[209], 0.0);
    expect(pack(double.infinity)[209], 0.0);
    expect(pack(1.4)[209], closeTo(1.4, 1e-6));
    expect(pack(0.8)[209], closeTo(0.8, 1e-6));
  });
}
