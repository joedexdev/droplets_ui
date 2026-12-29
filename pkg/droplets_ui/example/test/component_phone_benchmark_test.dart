import 'package:droplets_ui_example/component_phone_benchmark.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('schedule covers all six demos and rotates every round', () {
    final names = {for (final spec in kTrialSpecs) spec.component};
    expect(names, {
      'carousel-basic',
      'carousel-vertical',
      'tab-bar-basic',
      'tab-bar-lens',
      'tabs-vertical',
      'select-search',
    });
    for (final component in names) {
      final states = {
        for (final spec in kTrialSpecs)
          if (spec.component == component) spec.state,
      };
      expect(states, containsAll(['idle', 'rebuild']));
    }
    const rounds = 3;
    final schedule = rotatedSchedule(kTrialSpecs, rounds);
    expect(schedule.length, kTrialSpecs.length * rounds);
    for (var round = 0; round < rounds; round++) {
      final slice = schedule.sublist(
        round * kTrialSpecs.length,
        (round + 1) * kTrialSpecs.length,
      );
      expect(slice.toSet().length, kTrialSpecs.length);
      if (round > 0) {
        expect(
          slice.first.id,
          isNot(
            schedule
                .sublist(
                  (round - 1) * kTrialSpecs.length,
                  round * kTrialSpecs.length,
                )
                .first
                .id,
          ),
        );
      }
    }
    // Carousel states cover idle, rebuild, autoplay, selection and pointer.
    expect(
      {
        for (final spec in kTrialSpecs)
          if (spec.component == 'carousel-basic') spec.state,
      },
      {'idle', 'rebuild', 'autoplay', 'selection', 'pointer'},
    );
    // Select covers idle, rebuild, open, query and selection.
    expect(
      {
        for (final spec in kTrialSpecs)
          if (spec.component == 'select-search') spec.state,
      },
      {'idle', 'rebuild', 'open', 'query', 'selection'},
    );
  });

  test(
    'percentiles match the nearest-rank convention used by Flutter apps',
    () {
      final values = [for (var i = 1; i <= 100; i++) i * 1000];
      expect(percentile(values, .50), 50000);
      expect(percentile(values, .95), 95000);
      expect(percentile(values, .99), 99000);
      expect(percentile(const [], .95), 0);
      expect(percentile(const [7], .99), 7);
    },
  );

  test('frame summary separates budget and tolerance misses', () {
    final summary = summarizeFrameDurations(
      buildUs: [4000, 10000, 18000, 17000],
      rasterUs: [9000, 17000, 16000, 18000],
      totalUs: [12000, 30000, 35000, 36000],
      budgetUs: 16667,
      toleranceUs: 17167,
    );
    expect(summary['frames'], 4);
    // Frame 1: build 10.0ms raster 17.0ms -> over 16.667, within +0.5ms.
    // Frame 2: build 18.0ms -> over both. Frame 3: raster 18.0ms -> over both.
    expect(summary['missedBudget'], 3);
    expect(summary['missedTolerance'], 2);
    expect(summary['buildOverBudget'], 2);
    expect(summary['rasterOverBudget'], 2);
    expect(summary['totalOverBudget'], 3);
    expect(summary['buildP50Us'], 10000);
    expect(summary['rasterP50Us'], 16000);
    expect(summary['totalP50Us'], 30000);
    expect(summary['rasterMaxUs'], 18000);
  });

  test('empty/idle window yields no percentile claims', () {
    final summary = summarizeFrameDurations(
      buildUs: const [],
      rasterUs: const [],
      totalUs: const [],
      budgetUs: 16667,
      toleranceUs: 17167,
    );
    expect(summary['frames'], 0);
    expect(summary['buildP95Us'], 0);
    expect(summary['rasterP95Us'], 0);
    expect(summary['totalP95Us'], 0);
    expect(summary['missedBudget'], 0);
  });

  test('mismatched duration lists are rejected', () {
    expect(
      () => summarizeFrameDurations(
        buildUs: const [1],
        rasterUs: const [1, 2],
        totalUs: const [1],
        budgetUs: 16667,
        toleranceUs: 17167,
      ),
      throwsArgumentError,
    );
  });
}
