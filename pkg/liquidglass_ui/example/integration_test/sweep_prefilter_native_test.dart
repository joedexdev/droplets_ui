import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui/src/foundation/liquid_sweep_prefilter.dart';

import '../../test/sweep_prefilter_oracle.dart';

SweepOracleImage _pattern(int w, int h, bool old) =>
    SweepOracleImage.make(w, h, (x, y) {
      // Three independent high-frequency/low-frequency signals, including
      // odd trailing row/column impulses. No uniform-color witness.
      final checker = (x + y + (old ? 1 : 0)) % 2;
      final band = (x ~/ 9 + y ~/ 17 + (old ? 1 : 0)) % 2;
      final edge = x == w - 1 || y == h - 1;
      final r = old ? 220 - x * 190 ~/ w : 20 + x * 200 ~/ w;
      final g = old ? 10 + y * 210 ~/ h : 235 - y * 210 ~/ h;
      return [
        edge ? (old ? 255 : 0) : ((r + checker * 45).clamp(0, 255)),
        ((g + band * 20).clamp(0, 255)),
        edge ? (old ? 0 : 255) : (checker * 95 + band * 120 + 20),
      ];
    });

Future<ui.Image> _image(SweepOracleImage source) async {
  final result = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    source.rgba,
    source.width,
    source.height,
    ui.PixelFormat.rgba8888,
    result.complete,
  );
  return result.future;
}

Future<Uint8List> _bytes(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return Uint8List.fromList(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
}

int? _handles(ui.Image image) => image.debugGetOpenHandleStackTraces()?.length;

Future<void> _compare(
  ui.Image actual,
  SweepOracleImage expected,
  String label,
) async {
  expect((actual.width, actual.height), (expected.width, expected.height));
  final bytes = await _bytes(actual);
  final errors = <int>[];
  var sum = 0;
  var low = 255, high = 0;
  for (var i = 0; i < bytes.length; i += 4) {
    expect(bytes[i + 3], 255, reason: '$label opaque target');
    low = math.min(low, bytes[i]);
    high = math.max(high, bytes[i]);
    for (var c = 0; c < 3; c++) {
      final error = (bytes[i + c] - expected.rgba[i + c]).abs();
      sum += error;
      errors.add(error);
    }
  }
  expect(high - low, greaterThan(35), reason: '$label nonuniform output');
  errors.sort();
  final mae = sum / errors.length;
  final p95 = errors[(errors.length * .95).floor()];
  final max = errors.last;
  debugPrint('$label: RGB MAE=$mae, p95=$p95, max=$max');
  expect(mae, lessThanOrEqualTo(1.0), reason: label);
  expect(p95, lessThanOrEqualTo(2), reason: label);
  expect(max, lessThanOrEqualTo(4), reason: label);
}

Future<void> _smallWitness(
  ui.Image actual,
  int width,
  int height,
  List<int> expected,
  String stage, {
  int tolerance = 1,
}) async {
  expect((actual.width, actual.height), (width, height));
  final bytes = await _bytes(actual);
  expect(expected.length, width * height);
  for (var i = 0; i < expected.length; i++) {
    for (var c = 0; c < 3; c++) {
      expect(
        bytes[i * 4 + c],
        closeTo(expected[i], tolerance),
        reason: '$stage texel $i channel $c',
      );
    }
    expect(bytes[i * 4 + 3], 255, reason: stage);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native mip levels, fractional copy and each axis have real pixel witnesses',
    (tester) async {
      await tester.runAsync(() async {
        final helper = SweepTexturePrefilter(
          await SweepTexturePrefilter.load(),
        );
        bool cancelled() => false;
        final pattern = SweepOracleImage.make(
          7,
          5,
          (x, y) => List.filled(3, x * 19 + y * 11 + ((x + y) % 2) * 60),
        );
        final owned = <ui.Image>[];
        ui.Image retain(ui.Image? image) {
          expect(image, isNotNull);
          owned.add(image!);
          return image;
        }

        try {
          final sharp = retain(await _image(pattern));
          final low = retain(await helper.reduceMip(sharp, cancelled));
          await _smallWitness(low, 3, 2, [
            52,
            95,
            138,
            78,
            121,
            165,
          ], 'odd mip 1');
          final high = retain(await helper.reduceMip(low, cancelled));
          await _smallWitness(high, 1, 1, [108], 'odd mip 2');
          final copied = retain(
            await helper.copyMip(
              lower: low,
              upper: high,
              target: (width: 2, height: 2),
              levelMix: .5849625007211561,
              cancelled: cancelled,
            ),
          );
          // Distinguishes real two-level trilinear copy from either level.
          await _smallWitness(
            copied,
            2,
            2,
            [89, 116, 100, 127],
            'fractional LOD',
            tolerance: 2,
          );
          final h = retain(
            await helper.gaussianAxis(
              source: copied,
              sigma: 5,
              vertical: false,
              cancelled: cancelled,
            ),
          );
          await _smallWitness(
            h,
            2,
            2,
            [101, 104, 112, 115],
            'horizontal target',
            tolerance: 2,
          );
          final v = retain(
            await helper.gaussianAxis(
              source: h,
              sigma: 5,
              vertical: true,
              cancelled: cancelled,
            ),
          );
          await _smallWitness(
            v,
            2,
            2,
            [106, 109, 107, 110],
            'vertical target',
            tolerance: 2,
          );
          for (final vertical in [false, true]) {
            final edge = retain(
              await _image(
                SweepOracleImage.make(
                  vertical ? 1 : 5,
                  vertical ? 5 : 1,
                  (x, y) => List.filled(3, (vertical ? y : x) == 0 ? 255 : 0),
                ),
              ),
            );
            final result = retain(
              await helper.gaussianAxis(
                source: edge,
                sigma: 1,
                vertical: vertical,
                cancelled: cancelled,
              ),
            );
            await _smallWitness(result, edge.width, edge.height, [
              178,
              77,
              15,
              1,
              0,
            ], 'clamped edge ${vertical ? 'Y' : 'X'}');
          }
        } finally {
          for (final image in owned.reversed) {
            image.dispose();
          }
        }
      });
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'native prefilter matches independent nonuniform RGBA8 mip and Gaussian oracle',
    (tester) async {
      await tester.runAsync(() async {
        await PageSweepTextures.precache();
        // POT with factor 1/2; odd NPOT with fractional LOD 3; odd
        // high-DPR center case with factors 2/3 and a different far sigma.
        for (final (w, h, ratio, from) in [
          (128, 128, 1.0, PageWaveFrom.bottom),
          (195, 147, 1.5, PageWaveFrom.right),
          (257, 129, 2.0, PageWaveFrom.center),
        ]) {
          final field = PageWaveField(
            width: w / ratio,
            height: h / ratio,
            origin: (x: w / ratio / 2, y: h / ratio / 2),
            from: from,
          );
          final oldPattern = _pattern(w, h, true);
          final newPattern = _pattern(w, h, false);
          final old = await _image(oldPattern), next = await _image(newPattern);
          final oldWitness = old.clone(), nextWitness = next.clone();
          PageSweepTextures? lease;
          var callerDisposed = false;
          try {
            final pxPerPt = ratio * field.scale;
            final near = SweepBlurPlan(w, h, 7 * pxPerPt);
            final far = SweepBlurPlan(w, h, field.blur * pxPerPt);
            final budget = sweepPreparationPixelBudget(
              sourceCount: 2,
              near: near,
              far: far,
            );
            final oldCount = _handles(oldWitness);
            final nextCount = _handles(nextWitness);
            await expectLater(
              PageSweepTextures.prepare(
                field: field,
                oldPage: old,
                newPage: next,
                cancellation: PageSweepPreparation(),
                maxTrackedPixels: budget - 1,
              ),
              throwsArgumentError,
            );
            expect(_handles(oldWitness), oldCount);
            expect(_handles(nextWitness), nextCount);
            final token = PageSweepPreparation();
            final pending = PageSweepTextures.prepare(
              field: field,
              oldPage: old,
              newPage: next,
              cancellation: token,
              maxTrackedPixels: budget,
            );
            // Caller handles may be dropped immediately; only the prepared
            // lease owns its own clones throughout the submitted GPU work.
            old.dispose();
            next.dispose();
            callerDisposed = true;
            lease = await pending;
            expect(lease, isNotNull);
            final prepared = lease!;
            expect(prepared.trackedPixels, budget);
            expect(prepared.matches(field), isTrue);
            expect(prepared.oldPage!.sharp.isCloneOf(oldWitness), isTrue);
            expect(prepared.newPage.sharp.isCloneOf(nextWitness), isTrue);
            expect(await _bytes(prepared.oldPage!.sharp), oldPattern.rgba);
            expect(await _bytes(prepared.newPage.sharp), newPattern.rgba);
            for (final (set, pattern, name) in [
              (prepared.oldPage!, oldPattern, 'old'),
              (prepared.newPage, newPattern, 'new'),
            ]) {
              expect(set.near.isCloneOf(set.sharp), isFalse);
              expect(set.far.isCloneOf(set.sharp), isFalse);
              expect(set.near.isCloneOf(set.far), isFalse);
              await _compare(
                set.near,
                pattern.prefilter(7 * pxPerPt),
                '$w x $h $name near f=${near.factor}',
              );
              await _compare(
                set.far,
                pattern.prefilter(field.blur * pxPerPt),
                '$w x $h $name far f=${far.factor}',
              );
            }
            final clone = prepared.newPage.clone();
            try {
              expect(clone.near.isCloneOf(prepared.newPage.near), isTrue);
              prepared.dispose();
              expect(prepared.matches(field), isFalse);
              // Image set clone remains independently live.
              await _compare(
                clone.near,
                newPattern.prefilter(7 * pxPerPt),
                '$w x $h retained clone',
              );
            } finally {
              clone.dispose();
            }
            if (oldCount != null) expect(_handles(oldWitness), oldCount - 1);
            if (nextCount != null) expect(_handles(nextWitness), nextCount - 1);
            await expectLater(
              PageSweepTextures.prepare(
                field: field,
                newPage: nextWitness,
                cancellation: token,
              ),
              throwsStateError,
            );
          } finally {
            lease?.dispose();
            // Caller handles might already have been disposed after starting.
            if (!callerDisposed) {
              old.dispose();
              next.dispose();
            }
            oldWitness.dispose();
            nextWitness.dispose();
          }
        }
      });
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rolling mip preparation cancels after submitted passes', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final program = await SweepTexturePrefilter.load();
      final helper = SweepTexturePrefilter(program);
      final source = _pattern(31, 23, false);
      final image = await _image(source);
      try {
        final plan = SweepBlurPlan(31, 23, 15); // f3: mip1,mip2,copy,H,V
        final before = _handles(image);
        // Initial check + two checks per submitted pass. Cancel just after
        // the first mip, after the copy, and after the final vertical pass.
        for (final cancelAt in [3, 7, 11]) {
          var checks = 0;
          final output = await helper.blur(
            image,
            plan,
            () => ++checks >= cancelAt,
          );
          try {
            expect(output, isNull, reason: 'cancel at check $cancelAt');
            expect(checks, greaterThanOrEqualTo(cancelAt));
          } finally {
            output?.dispose();
          }
          expect(_handles(image), before);
          expect(await _bytes(image), source.rgba);
        }
        final result = await helper.blur(image, plan, () => false);
        expect(result, isNotNull);
        try {
          await _compare(
            result!,
            source.prefilter(15),
            'post-cancel full prepare',
          );
        } finally {
          result?.dispose();
        }
        final field = PageWaveField(
          width: 31,
          height: 23,
          origin: (x: 15, y: 11),
          from: .center,
        );
        final token = PageSweepPreparation();
        final pending = PageSweepTextures.prepare(
          field: field,
          newPage: image,
          cancellation: token,
        );
        token.cancel();
        expect(await pending, isNull);
        expect(_handles(image), before);
      } finally {
        image.dispose();
      }
    });
    expect(tester.takeException(), isNull);
  });
}
