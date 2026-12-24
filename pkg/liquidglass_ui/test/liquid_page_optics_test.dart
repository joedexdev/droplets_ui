import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/src/foundation/liquid_page_optics.dart';
import 'package:liquidglass_ui/src/foundation/liquid_page_optics_controller.dart';

const _origin = (x: 196.5, y: 426.0);
PageGatherField _gather() =>
    PageGatherField(viewportWidth: 393, viewportHeight: 852, origin: _origin);
PageWaveField _wave([PageWaveFrom from = PageWaveFrom.bottom]) =>
    PageWaveField(width: 393, height: 852, origin: _origin, from: from);
PageOpticalSource _source({double width = 393, Object? identity}) =>
    PageOpticalSource(
      identity: identity ?? Object(),
      logicalWidth: width,
      logicalHeight: 852,
      pixelWidth: 786,
      pixelHeight: 1704,
    );
Future<void> _flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('standalone timed gather retargets only compatible ownership', () {
    final controller = PageGatherController();
    final field = _gather(), source = _source();
    expect(controller.start(field: field, source: source), isTrue);
    controller.tick(const Duration(milliseconds: 180));
    expect(controller.frame.gather, .25);
    expect(controller.start(field: field, source: source), isTrue);
    expect(controller.frame.gather, .25);
    controller.tick(const Duration(milliseconds: 180));
    expect(controller.frame.gather, closeTo(.4375, 1e-12));
    final fresh = _source();
    expect(controller.start(field: field, source: fresh), isTrue);
    expect(controller.frame.gather, 0);
    controller.tick(const Duration(milliseconds: 1460));
    expect(controller.active, isFalse);
    expect(controller.source, isNull);
    expect(
      controller.start(field: field, source: source, reducedMotion: true),
      isFalse,
    );
    controller.dispose();
  });

  test('manual gather clamps and freezes source explicitly', () {
    final controller = PageGatherController();
    final field = _gather();
    final first = _source(), fresh = _source();
    controller.start(field: field, source: first, mode: PageGatherMode.manual);
    controller.lean(2.5);
    controller.ripple(.25, 3);
    expect(controller.frame.gather, 2);
    expect(controller.frame.haze, 1);
    expect(controller.frame.ring, 2);
    expect(controller.frame.front, field.reach * .25);
    expect(controller.replaceSource(first), isFalse);
    expect(controller.replaceSource(fresh), isTrue);
    controller.freezeSource();
    expect(controller.replaceSource(_source()), isFalse);
    expect(controller.source, same(fresh));
    controller.cancel();
    expect(controller.frame.gather, 0);
    expect(controller.frame.ring, 0);
    expect(controller.source, isNull);
    expect(controller.sourceFrozen, isFalse);
    expect(() => controller.lean(1), throwsStateError);
    controller.start(field: field, source: first, mode: PageGatherMode.manual);
    expect(controller.replaceSource(_source(width: 394)), isFalse);
    expect(controller.active, isFalse);
    controller.dispose();
  });

  test('gather exact upstream pull, crest, zero support and kept hole', () {
    final field = PageGatherField(
      viewportWidth: 1200,
      viewportHeight: 1000,
      origin: (x: 600, y: 500),
    );
    final frame = PageGatherFrame(gather: 1, haze: 0);
    final sample = field.sample((x: 789, y: 500), frame);
    expect(sample.source.x, closeTo(789 + 189 * .16 / math.e, 1e-10));
    expect(sample.source.y, 500);
    expect(sample.blur, 0);
    expect(sample.shown, 1);
    expect(field.sample((x: 600, y: 500), frame).shown, 0);
    expect(field.sample((x: 1090, y: 500), frame).shown, 0);
    final ripple = field.sample((
      x: 800,
      y: 500,
    ), PageGatherFrame(gather: 0, haze: 0, front: 200, ring: 1));
    final trough = math.exp(-math.pow(2.6 / 1.4, 2));
    expect(ripple.source.x, closeTo(800 - (22 - trough * 8) * .7, 1e-10));
    expect(ripple.split.x, closeTo(1.4, 1e-10));
    expect(ripple.blur, greaterThan(0));
    final kept = PageGatherField(
      viewportWidth: 1200,
      viewportHeight: 1000,
      origin: (x: 600, y: 500),
      keep: (left: 770, top: 480, width: 60, height: 40),
      keepRadius: 10,
    );
    expect(kept.sample((x: 800, y: 500), frame).shown, 0);
    expect(kept.sample((x: 850, y: 500), frame).shown, greaterThan(0));
  });

  test('gather crop clamp, pixel budget, visible-radius bound and spiral', () {
    final field = PageGatherField(
      viewportWidth: 1200,
      viewportHeight: 900,
      origin: (x: 600, y: 450),
      span: 120,
      above: 350,
    );
    expect(field.bounds, (
      left: 462.0,
      top: 350.0,
      width: 276.0,
      height: 238.0,
    ));
    final src = PageOpticalSource(
      identity: Object(),
      logicalWidth: 1200,
      logicalHeight: 900,
      pixelWidth: 2400,
      pixelHeight: 1800,
    );
    expect(field.sampleUv(src, (x: 0, y: 0)), (x: 462 / 1200, y: 350 / 900));
    expect(field.sampleUv(src, (x: 1000, y: 1000)), (
      x: 738 / 1200,
      y: 588 / 900,
    ));
    expect(() => field.sampleUv(_source(), (x: 0, y: 0)), throwsArgumentError);
    final blank = PageGatherFrame(gather: 0, haze: 0);
    expect(field.shownRadius(blank), 0);
    final weak = PageGatherFrame(gather: .04, haze: .04);
    final far = field.shownRadius(weak);
    // Check the conservative optimization across actual sampled positions.
    for (var x = 463.0; x < 738; x++) {
      if ((x - 600).abs() > far + 1) {
        expect(field.sample((x: x, y: 450), weak).shown, 0);
      }
    }
    expect(pageGatherBlurOffsets(.399).length, 1);
    final taps = pageGatherBlurOffsets(16);
    expect(taps.length, 16);
    expect(taps.first, (x: 0.0, y: 0.0));
    expect(taps[1].x, closeTo(math.cos(2.39996) * 4, 1e-10));
    expect(
      taps[15].y,
      closeTo(math.sin(15 * 2.39996) * math.sqrt(15 / 16) * 16, 1e-10),
    );
    expect(pageGatherLod(20, 2), 3);
    expect(
      () => PageOpticalSource(
        identity: Object(),
        logicalWidth: 1000,
        logicalHeight: 1000,
        pixelWidth: 4000,
        pixelHeight: 4000,
      ),
      throwsArgumentError,
    );
  });

  test('gather timeline uses wall clock and continuous analytic peak', () {
    const reach = 483.0;
    final half = PageGatherFrame.at(
      const Duration(milliseconds: 180),
      reach,
      from: .2,
    )!;
    expect(half.gather, closeTo(.4, 1e-12));
    final peak = PageGatherFrame.at(const Duration(milliseconds: 360), reach)!;
    expect(peak.gather, 1);
    expect(peak.front, closeTo(.08 * reach, 1e-12));
    expect(peak.ring, 0);
    final release = PageGatherFrame.at(
      const Duration(milliseconds: 470),
      reach,
    )!;
    expect(release.gather, .25);
    expect(
      release.front,
      closeTo((.08 + .92 * (1 - math.pow(.9, 2.4))) * reach, 1e-9),
    );
    expect(release.ring, greaterThan(0));
    expect(
      PageGatherFrame.at(const Duration(milliseconds: 580), reach)!.gather,
      0,
    );
    expect(
      PageGatherFrame.at(const Duration(milliseconds: 1460), reach),
      isNull,
    );
    expect(
      () => PageGatherFrame(gather: double.nan, haze: 0),
      throwsArgumentError,
    );
  });

  test('wave front preserves pinned launch geometry and clears viewport', () {
    final side = _wave();
    expect(side.scale, 1);
    final launch = side.at(Duration.zero);
    expect(launch.origin, (x: 196.5, y: 852.0));
    expect(launch.radius, 20);
    expect(launch.spine, 152.5);
    expect(launch.squash, 1);
    expect(launch.energy, 0);
    final end = side.at(const Duration(seconds: 3, milliseconds: 120));
    expect(end.hasCleared, isTrue);
    expect(end.done, isTrue);
    expect(end.spine, 0);
    expect(end.squash, 1.4);
    final ring = _wave(PageWaveFrom.center);
    final start = ring.at(Duration.zero);
    expect(start.origin, _origin);
    expect(start.radius, 29);
    expect(start.hold, 29);
    expect(start.spine, 0);
    expect(ring.duration, 3.93);
    expect(ring.at(const Duration(milliseconds: 3930)).done, isTrue);
    final weights = waveBlurMix(12.5, 7, 18);
    expect(weights.near, 1);
    expect(weights.far, .5);
  });

  test('mirrored wave samples match and ring keeps its source center', () {
    final bottom = _wave(PageWaveFrom.bottom);
    final top = _wave(PageWaveFrom.top);
    const elapsed = Duration(milliseconds: 220);
    final a = bottom.sample((x: 190, y: 650), bottom.at(elapsed));
    final b = top.sample((x: 190, y: 202), top.at(elapsed));
    expect(a.source.x, closeTo(b.source.x, 1e-9));
    expect(a.source.y, closeTo(852 - b.source.y, 1e-9));
    expect(a.split.x, closeTo(b.split.x, 1e-9));
    expect(a.split.y, closeTo(-b.split.y, 1e-9));
    expect(a.blur, closeTo(b.blur, 1e-9));
    expect(a.oldCover, closeTo(b.oldCover, 1e-9));
    expect(a.ownership, closeTo(b.ownership, 1e-9));
    expect(a.bandAlpha, closeTo(b.bandAlpha, 1e-9));
    expect(bottom.sampleUv(_source(), (x: -10, y: 900)), (
      x: .5 / 393,
      y: 851.5 / 852,
    ));
    final ring = _wave(PageWaveFrom.center);
    final held = ring.sample(_origin, ring.at(elapsed));
    expect(held.source, _origin);
    expect(held.blur, 0);
    expect(held.split, (x: 0.0, y: 0.0));
    expect(held.bandAlpha, 0);
    final done = ring.sample(_origin, ring.at(const Duration(seconds: 4)));
    expect(done.ownership, 0);
    expect(done.source, _origin);
  });

  test(
    'sweep waits for work, strikes, turns exactly once, then releases',
    () async {
      final controller = PageSweepController();
      final work = Completer<void>(), turn = Completer<PageOpticalSource>();
      final old = _source(), next = _source();
      var workCalls = 0, changeCalls = 0;
      expect(
        controller.start(
          gather: _gather(),
          wave: _wave(),
          oldSource: old,
          work: () {
            workCalls++;
            return work.future;
          },
          change: () {
            changeCalls++;
            return turn.future;
          },
        ),
        isTrue,
      );
      expect(
        controller.start(
          gather: _gather(),
          wave: _wave(),
          oldSource: old,
          work: () {
            workCalls++;
          },
          change: () {
            changeCalls++;
            return next;
          },
        ),
        isFalse,
      );
      controller.tick(const Duration(milliseconds: 1500));
      expect(controller.phase, PageSweepPhase.waiting);
      expect(controller.lean.gather, 1.35);
      expect(changeCalls, 0);
      work.complete();
      await _flush();
      controller.tick(const Duration(milliseconds: 1600));
      expect(controller.phase, PageSweepPhase.strike);
      controller.tick(const Duration(milliseconds: 1800));
      expect(controller.phase, PageSweepPhase.turning);
      expect(controller.lean.gather, 1.8);
      expect(controller.changeInvoked, isTrue);
      expect(changeCalls, 1);
      turn.complete(next);
      await _flush();
      controller.tick(const Duration(milliseconds: 1810));
      expect(controller.phase, PageSweepPhase.wave);
      expect(controller.oldSource, same(old));
      expect(controller.newSource, same(next));
      controller.tick(const Duration(milliseconds: 1870));
      expect(controller.lean.gather, closeTo(1.8 * .75 * .75, 1e-10));
      expect(controller.releaseOld(), isTrue);
      expect(controller.oldSource, isNull);
      expect(controller.lean.gather, 0);
      expect(controller.newSource, same(next));
      controller.tick(const Duration(seconds: 6));
      expect(controller.phase, PageSweepPhase.completed);
      expect(controller.newSource, isNull);
      expect(changeCalls, 1);
      expect(workCalls, 1);
      controller.dispose();
    },
  );

  test('late change drops the field without retrying navigation', () async {
    final controller = PageSweepController();
    final change = Completer<PageOpticalSource>();
    var calls = 0;
    controller.start(
      gather: _gather(),
      wave: _wave(),
      oldSource: _source(),
      work: () {},
      change: () {
        calls++;
        return change.future;
      },
    );
    await _flush();
    controller.tick(const Duration(milliseconds: 1500));
    controller.tick(const Duration(milliseconds: 1700));
    controller.tick(const Duration(milliseconds: 1901));
    expect(controller.phase, PageSweepPhase.lateTurn);
    expect(controller.oldSource, isNull);
    expect(controller.gatherField, isNull);
    expect(controller.front, isNull);
    change.complete(_source());
    await _flush();
    controller.tick(const Duration(milliseconds: 2000));
    expect(controller.phase, PageSweepPhase.fallback);
    expect(calls, 1);
    controller.dispose();
  });

  test(
    'reduced motion, stale work, failure and disposal are deterministic',
    () async {
      final controller = PageSweepController();
      final stale = Completer<void>();
      var changes = 0, workCalls = 0;
      bool start(FutureOr<void> Function() work, {bool reduced = false}) =>
          controller.start(
            gather: _gather(),
            wave: _wave(),
            oldSource: _source(),
            work: work,
            reducedMotion: reduced,
            change: () {
              changes++;
              return _source();
            },
          );
      expect(
        start(() {
          workCalls++;
        }, reduced: true),
        isFalse,
      );
      expect(workCalls, 0);
      expect(start(() => stale.future), isTrue);
      controller.cancel();
      expect(controller.phase, PageSweepPhase.cancelled);
      final live = Completer<void>();
      expect(start(() => live.future), isTrue);
      stale.completeError(StateError('old run'));
      await _flush();
      controller.tick(const Duration(seconds: 2));
      expect(controller.phase, PageSweepPhase.waiting);
      expect(controller.error, isNull);
      live.completeError(StateError('live run'));
      await _flush();
      expect(controller.phase, PageSweepPhase.failed);
      expect(controller.error, isA<StateError>());
      expect(changes, 0);
      final pending = Completer<void>();
      expect(start(() => pending.future), isTrue);
      controller.dispose();
      pending.complete();
      await _flush();
      expect(controller.phase, PageSweepPhase.cancelled);
      expect(changes, 0);
      expect(() => start(() {}), throwsStateError);
    },
  );

  test(
    'incompatible captured viewport does not present a fake transition',
    () async {
      final controller = PageSweepController();
      controller.start(
        gather: _gather(),
        wave: _wave(),
        oldSource: _source(),
        work: () {},
        change: () => _source(width: 394),
      );
      await _flush();
      controller.tick(const Duration(milliseconds: 1500));
      expect(
        () => controller.tick(const Duration(milliseconds: 1499)),
        throwsArgumentError,
      );
      controller.tick(const Duration(milliseconds: 1700));
      await _flush();
      controller.tick(const Duration(milliseconds: 1710));
      expect(controller.changeInvoked, isTrue);
      expect(controller.phase, PageSweepPhase.fallback);
      expect(controller.newSource, isNull);
      controller.dispose();
    },
  );

  test(
    'cancelled in-flight turn blocks duplicate changes until settled',
    () async {
      final controller = PageSweepController();
      final pending = Completer<PageOpticalSource>();
      var calls = 0;
      bool start() => controller.start(
        gather: _gather(),
        wave: _wave(),
        oldSource: _source(),
        work: () {},
        change: () {
          calls++;
          return pending.future;
        },
      );
      expect(start(), isTrue);
      await _flush();
      controller.tick(const Duration(milliseconds: 1500));
      controller.tick(const Duration(milliseconds: 1700));
      expect(controller.changeInFlight, isTrue);
      controller.cancel();
      expect(start(), isFalse);
      pending.completeError(StateError('cancelled change'));
      await _flush();
      expect(controller.changeInFlight, isFalse);
      expect(controller.phase, PageSweepPhase.cancelled);
      expect(controller.error, isNull);
      expect(calls, 1);
      expect(start(), isTrue);
      controller.dispose();
    },
  );
}
