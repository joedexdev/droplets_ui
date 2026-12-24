import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/src/foundation/liquid_sweep_prefilter.dart';

import 'sweep_prefilter_oracle.dart';

SweepOracleImage _row(List<int> values) => SweepOracleImage.make(
  values.length,
  1,
  (x, y) => List.filled(3, values[x]),
);

void main() {
  test('reference sigma, factor, mip levels and NPOT output rounding', () {
    final identity = SweepBlurPlan(128, 128, 4.2);
    expect(identity.factor, 1);
    expect(identity.target, (width: 128, height: 128));
    expect(identity.sigma, 4.2);
    expect(identity.levels.length, 1);
    expect(identity.lowerLevel, 0);
    expect(identity.upperLevel, 0);
    expect(identity.levelMix, 0);
    final even = SweepBlurPlan(128, 128, 10.8);
    expect(even.factor, 2);
    expect(even.target, (width: 64, height: 64));
    expect(even.sigma, 5.4);
    expect(even.lowerLevel, 1);
    expect(even.upperLevel, 1);
    expect(even.levelMix, 0);
    final odd = SweepBlurPlan(195, 147, 16.2);
    expect(odd.factor, 3);
    expect(odd.target, (width: 65, height: 49));
    expect(odd.sigma, closeTo(5.4, 1e-12));
    expect(odd.levels, [
      (width: 195, height: 147),
      (width: 97, height: 73),
      (width: 48, height: 36),
    ]);
    expect(odd.lowerLevel, 1);
    expect(odd.upperLevel, 2);
    expect(odd.levelMix, closeTo(.5849625007211561, 1e-12));
    expect(odd.temporaryPeakPixels, 11994); // 97*73 + 48*36 + 65*49
    final tiny = SweepBlurPlan(1, 3, 80);
    expect(tiny.factor, 16);
    expect(tiny.target, (width: 1, height: 1));
    expect(tiny.lowerLevel, 1);
    expect(tiny.upperLevel, 1);
    expect(tiny.levelMix, 0);
  });

  test('budget includes actual overlapping rolling mip images', () {
    final near = SweepBlurPlan(200, 100, 30.8);
    final far = SweepBlurPlan(200, 100, 79.2);
    expect(near.factor, 6);
    expect(far.factor, 16);
    expect(near.outputPixels, 561);
    expect(far.outputPixels, 78);
    // The first two generated levels coexist (100*50+50*25).
    expect(near.temporaryPeakPixels, 6250);
    expect(far.temporaryPeakPixels, 6250);
    expect(
      sweepPreparationPixelBudget(sourceCount: 1, near: near, far: far),
      26811,
    );
    expect(
      sweepPreparationPixelBudget(sourceCount: 2, near: near, far: far),
      47450,
    );
    // Former reservation was 41839 for two sources; it is inadequate.
    expect(
      sweepPreparationPixelBudget(sourceCount: 2, near: near, far: far),
      greaterThan(41839),
    );
    final n = SweepBlurPlan(195, 147, 6.3), f = SweepBlurPlan(195, 147, 16.2);
    // The former conservative budget is retained where it already covers
    // every new in-flight target.
    expect(
      sweepPreparationPixelBudget(sourceCount: 2, near: n, far: f),
      149695,
    );
    expect(
      () => sweepPreparationPixelBudget(sourceCount: 0, near: n, far: f),
      throwsArgumentError,
    );
    expect(
      () => sweepPreparationPixelBudget(sourceCount: 1, near: n, far: far),
      throwsArgumentError,
    );
  });

  test('independent area weights preserve odd edge energy', () {
    expect(_row([0, 30, 90]).half().red, [40]);
    expect(_row([0, 20, 40, 60, 80]).half().red, [16, 64]);
    expect(_row([0, 64, 128, 255]).half().red, [32, 192]);
    final square = SweepOracleImage.make(
      2,
      2,
      (x, y) => [x * 100 + y * 50, x * 30 + y * 10, 255],
    );
    expect(square.half().rgba, [75, 20, 255, 255]);
  });

  test('Gaussian finite kernel, clamped boundaries and per-axis rounding', () {
    expect(_row([0, 0, 255, 0, 0]).gaussian(1, vertical: false).red, [
      14,
      62,
      102,
      62,
      14,
    ]);
    expect(_row([255, 0, 0, 0, 0]).gaussian(1, vertical: false).red, [
      178,
      77,
      15,
      1,
      0,
    ]);
    expect(_row([29, 78, 201]).prefilter(.01).red, [29, 78, 201]);
    final pattern = SweepOracleImage.make(
      7,
      5,
      (x, y) => List.filled(3, x * 19 + y * 11 + ((x + y) % 2) * 60),
    );
    // Independently computed in a scalar integer-overlap + normalized
    // Gaussian reference: mip0 7x5, mip1 3x2, mip2 1x1, factor 3.
    expect(pattern.half().red, [52, 95, 138, 78, 121, 165]);
    expect(pattern.half().half().red, [108]);
    final finalImage = pattern.prefilter(15);
    expect((finalImage.width, finalImage.height), (2, 2));
    expect(finalImage.red, [106, 109, 107, 110]);
  });
}
