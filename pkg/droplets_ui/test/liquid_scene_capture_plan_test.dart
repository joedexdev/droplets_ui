import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_scene_capture_plan.dart';

const _clear = DropletMaterial(
  tint: Color(0x1FFFFFFF),
  optics: DropletOptics.none,
);

SceneCaptureDemand demand(
  Rect rect, {
  DropletMaterial material = _clear,
  Size size = const Size(100, 60),
  double dpr = 2,
}) => SceneCaptureDemand(
  localSize: size,
  sceneRect: rect,
  material: material,
  devicePixelRatio: dpr,
);

SceneCaptureGrid grid(double ratio) => SceneCaptureGrid.tryCreate(
  const Size(800, 600),
  ratio,
  maxPixels: 4000000,
)!;

// Compare the actual two neighboring texel indices of a clamped linear
// sampler, expressed in full texture coordinates. Deliberately test
// asymmetric fractions and both true texture edges.
List<int> neighbors(double coordinate, int extent, int origin) {
  final lower = (coordinate - .5).floor();
  return [
    lower.clamp(0, extent - 1).toInt() + origin,
    (lower + 1).clamp(0, extent - 1).toInt() + origin,
  ];
}

void main() {
  test('production full-source plan retains established integer grids', () {
    for (final ratio in [1.0, 1.25, 1.5, 2.0]) {
      const size = Size(320, 224);
      final plan = SceneFullCapturePlan.tryCreate(
        size,
        ratio,
        maxPixels: 4000000,
      )!;
      expect(plan.ratio, ratio);
      expect(plan.pixelSize, size * ratio);
      expect(plan.matches(size, ratio, 4000000), isTrue);
      expect(plan.matches(size, ratio, 3999999), isFalse);
      expect(plan.matches(size, ratio + .25, 4000000), isFalse);
      expect(plan.matches(const Size(321, 224), ratio, 4000000), isFalse);
      expect(plan.acceptsImageSize(size * ratio), isTrue);
      expect(
        plan.acceptsImageSize(
          Size(plan.pixelSize.width + 1, plan.pixelSize.height),
        ),
        isFalse,
      );
      expect(plan.estimatedRgbaBytes, plan.pixelCount * 4);
    }
  });

  test('production plan solves thin-scene ceil budget before allocating', () {
    // The old area-only candidate produced 1x2 for a budget of one texel.
    for (final size in [const Size(1, 4), const Size(4, 1)]) {
      final plan = SceneFullCapturePlan.tryCreate(size, 3, maxPixels: 1)!;
      expect(plan.pixelSize, const Size(1, 1));
      expect(plan.ratio, .25);
      expect(plan.estimatedRgbaBytes, 4);
    }
    final long = SceneFullCapturePlan.tryCreate(
      const Size(20000, 1),
      1,
      maxPixels: 4000000,
    )!;
    expect(long.pixelSize, const Size(8192, 1));
    expect(long.pixelCount, 8192);
  });

  test('logical mapping uses capture scale, not rounded texture extent', () {
    final plan = SceneFullCapturePlan.tryCreate(
      const Size(100, 60),
      1.25,
      maxPixels: 7000,
    )!;
    expect(plan.ratio, 64 / 60);
    expect(plan.pixelSize, const Size(107, 64));
    final full = plan.pixelRegionFor(const Rect.fromLTWH(0, 0, 100, 60))!;
    expect(full.right, closeTo(100 * 64 / 60, 1e-10));
    expect(full.bottom, 64);
    expect(full.right, lessThan(plan.pixelSize.width));
    final region = plan.pixelRegionFor(const Rect.fromLTRB(15, 10, 75, 45))!;
    expect(region.left, 16);
    expect(region.top, closeTo(10 * 64 / 60, 1e-10));
    expect(region.right, 80);
    expect(region.bottom, 48);
    expect(plan.pixelRegionFor(const Rect.fromLTRB(15, 10, 100.1, 45)), isNull);
    expect(plan.pixelRegionFor(Rect.zero), isNull);
    final thin = SceneFullCapturePlan.tryCreate(
      const Size(4, 1),
      3,
      maxPixels: 1,
    )!;
    expect(
      thin.pixelRegionFor(const Rect.fromLTWH(0, 0, 4, 1)),
      const Rect.fromLTWH(0, 0, 1, .25),
    );
  });

  test('full-source plan bounds rounded allocations at fractional sizes', () {
    for (final size in [
      const Size(240.125, 160.75),
      const Size(.125, 320.75),
      const Size(320.75, .125),
      const Size(800, 600),
    ]) {
      for (final ratio in [.25, 1.0, 1.25, 2.0, 3.0]) {
        for (final budget in [1, 7, 7200, 4000000]) {
          final plan = SceneFullCapturePlan.tryCreate(
            size,
            ratio,
            maxPixels: budget,
          )!;
          expect(plan.ratio, greaterThan(0));
          expect(plan.ratio, lessThanOrEqualTo(ratio));
          expect(
            plan.pixelSize,
            Size(
              (size.width * plan.ratio).ceilToDouble(),
              (size.height * plan.ratio).ceilToDouble(),
            ),
          );
          expect(plan.pixelCount, inInclusiveRange(1, budget));
          expect(plan.pixelSize.width, lessThanOrEqualTo(8192));
          expect(plan.pixelSize.height, lessThanOrEqualTo(8192));
        }
      }
    }
    expect(SceneFullCapturePlan.tryCreate(Size.zero, 1, maxPixels: 1), isNull);
    expect(
      SceneFullCapturePlan.tryCreate(
        const Size(20, 20),
        double.infinity,
        maxPixels: 400,
      ),
      isNull,
    );
    expect(
      SceneFullCapturePlan.tryCreate(const Size(20, 20), 1, maxPixels: 0),
      isNull,
    );
  });

  test('rejects grids with rounded allocation, invalid ratio or budget', () {
    expect(
      SceneCaptureGrid.tryCreate(
        const Size(801, 601),
        1.25,
        maxPixels: 4000000,
      ),
      isNull,
    );
    expect(
      SceneCaptureGrid.tryCreate(const Size(800, 600), 2, maxPixels: 1000000),
      isNull,
    );
    expect(
      SceneCaptureGrid.tryCreate(
        const Size(800, 600),
        double.nan,
        maxPixels: 4000000,
      ),
      isNull,
    );
    expect(grid(1.25).pixelSize, const Size(1000, 750));
  });

  test('outward texel snapping preserves clamped linear neighbors', () {
    for (final ratio in [1.0, 1.25, 2.0]) {
      final g = grid(ratio);
      for (final rect in [
        const Rect.fromLTWH(104.25, 90.75, 130, 45),
        const Rect.fromLTWH(0, 0, 130, 45),
        const Rect.fromLTWH(670, 555, 130, 45),
      ]) {
        final d = demand(
          rect,
          material: const DropletMaterial(
            tint: Color(0x66FFFFFF),
            blurSigma: 7,
            optics: DropletOptics(
              refraction: .3,
              clearBlurEdge: 2,
              frostEdge: 1.5,
            ),
          ),
        );
        final plan = SceneRegionalCapturePlan.tryCreate(g, [d])!;
        final crop = plan.pixelCrop;
        final mapped = plan.regionFor(d)!;
        expect(crop.left, crop.left.floorToDouble());
        expect(crop.top, crop.top.floorToDouble());
        expect(crop.right, crop.right.ceilToDouble());
        expect(crop.bottom, crop.bottom.ceilToDouble());
        expect(crop.left % SceneRegionalCapturePlan.phaseAlignmentPixels, 0);
        expect(crop.top % SceneRegionalCapturePlan.phaseAlignmentPixels, 0);
        if (crop.right < g.pixelSize.width) {
          expect(crop.right % SceneRegionalCapturePlan.phaseAlignmentPixels, 0);
        }
        if (crop.bottom < g.pixelSize.height) {
          expect(
            crop.bottom % SceneRegionalCapturePlan.phaseAlignmentPixels,
            0,
          );
        }
        expect(
          plan.pixelCount,
          lessThan(g.pixelSize.width * g.pixelSize.height),
        );
        // Exercise both axes over the entire conservatively expanded
        // draw/sample range, including samples outside the true scene.
        final reach = d.localReach!;
        for (final fx in [
          -reach / 100,
          -.001,
          .137,
          .91,
          1.001,
          1 + reach / 100,
        ]) {
          final full = (rect.left + rect.width * fx) * ratio;
          final local = mapped.left + mapped.width * fx;
          expect(local + crop.left, closeTo(full, 1e-9));
          expect(
            neighbors(local, crop.width.toInt(), crop.left.toInt()),
            neighbors(full, g.pixelSize.width.toInt(), 0),
          );
        }
        for (final fy in [
          -reach / 60,
          -.001,
          .237,
          .81,
          1.001,
          1 + reach / 60,
        ]) {
          final full = (rect.top + rect.height * fy) * ratio;
          final local = mapped.top + mapped.height * fy;
          expect(local + crop.top, closeTo(full, 1e-9));
          expect(
            neighbors(local, crop.height.toInt(), crop.top.toInt()),
            neighbors(full, g.pixelSize.height.toInt(), 0),
          );
        }
      }
    }
  });

  test(
    'bleed accounts for actual edge optical footprint and partial frost',
    () {
      const rect = Rect.fromLTWH(300, 200, 100, 60);
      final clear = demand(rect);
      const optics = DropletOptics(
        refraction: 2,
        dispersion: 4,
        frostEdge: 4,
        frostMix: .5,
      );
      final frosted = demand(
        rect,
        material: const DropletMaterial(
          tint: Color(0x66FFFFFF),
          blurSigma: 20,
          optics: optics,
        ),
      );
      expect(clear.localReach, .5);
      // 60/120 * 44 * 2 = 44 bend, 80 effective sigma; the frost
      // footprint dominates the chromatically split sharp branch.
      expect(frosted.localReach, closeTo(.5 + 44 + 2.9 * 80, 1e-9));
      final sharp = demand(
        rect,
        material: DropletMaterial(
          tint: const Color(0x66FFFFFF),
          blurSigma: 20,
          optics: optics.copyWith(frostMix: 0),
        ),
      );
      expect(sharp.localReach, closeTo(.5 + 44 * 2.4, 1e-9));
      final lod = demand(
        rect,
        material: const DropletMaterial(
          tint: Color(0x66FFFFFF),
          optics: DropletOptics(refraction: 0, clearBlur: 8),
        ),
      );
      expect(lod.localReach, greaterThan(clear.localReach!));
    },
  );

  test('fails closed on unsupported contributors and uneconomic unions', () {
    final g = grid(1);
    const rect = Rect.fromLTWH(100, 100, 100, 60);
    final good = demand(rect);
    final radial = demand(
      rect,
      material: const DropletMaterial(
        tint: Color(0x1FFFFFFF),
        optics: DropletOptics(bendMode: DropletBendMode.radial),
      ),
    );
    final reflection = demand(
      rect,
      material: const DropletMaterial(
        tint: Color(0x1FFFFFFF),
        optics: DropletOptics(reflection: .1),
      ),
    );
    expect(SceneRegionalCapturePlan.tryCreate(g, [good, radial]), isNull);
    expect(SceneRegionalCapturePlan.tryCreate(g, [good, reflection]), isNull);
    expect(
      SceneRegionalCapturePlan.tryCreate(g, [
        demand(const Rect.fromLTWH(-1, 0, 100, 60)),
      ]),
      isNull,
    );
    expect(
      SceneRegionalCapturePlan.tryCreate(g, [
        demand(const Rect.fromLTWH(0, 0, 100, 60)),
        demand(const Rect.fromLTWH(700, 540, 100, 60)),
      ]),
      isNull,
    );
    expect(SceneRegionalCapturePlan.tryCreate(g, []), isNull);
    // Origin alignment to 8 px can push a borderline tight crop past the
    // area guard; verify fail-closed rejection.
    final small = SceneCaptureGrid.tryCreate(
      const Size(100, 100),
      1,
      maxPixels: 10000,
    )!;
    // Unaligned required rect for clear demand (dpr=2, reach=0.5, +2 texels ->
    // padding 2.5 => floor(left-2.5)=left-3, ceil(right+2.5)=right+3):
    // sceneRect = (10, 10, 80, 80) -> tight (7, 7, 93, 93) = 86*86 = 7396
    // (< 7500), 8-px aligned (0, 0, 93, 93) = 8649 (>= 7500).
    final border = demand(
      const Rect.fromLTWH(10, 10, 80, 80),
      size: const Size(80, 80),
      dpr: 2,
    );
    expect(SceneRegionalCapturePlan.tryCreate(small, [border]), isNull);
  });

  test(
    'retains geometry only, rejects outdated pixels and escaped demands',
    () {
      final g = grid(1.25);
      final initial = demand(const Rect.fromLTWH(200, 200, 100, 60));
      final plan = SceneRegionalCapturePlan.tryCreate(g, [
        initial,
      ], travelPixels: 16)!;
      final near = demand(const Rect.fromLTWH(206, 204, 100, 60));
      final far = demand(const Rect.fromLTWH(300, 200, 100, 60));
      expect(plan.covers([near]), isTrue);
      expect(plan.covers([far]), isFalse);
      expect(plan.regionFor(far), isNull);
      final expanded = demand(
        initial.sceneRect,
        material: DropletMaterial.frosted,
      );
      expect(plan.covers([expanded]), isFalse);
      final ticket = SceneRegionalCaptureTicket(
        plan: plan,
        contentRevision: 17,
        configurationRevision: 3,
      );
      bool publish({
        SceneCaptureGrid? currentGrid,
        List<SceneCaptureDemand>? current,
        int content = 17,
        int configuration = 3,
        Size? actualSize,
      }) => ticket.canPublish(
        currentGrid: currentGrid ?? g,
        currentDemands: current ?? [near],
        currentContentRevision: content,
        currentConfigurationRevision: configuration,
        actualImageSize: actualSize ?? plan.pixelCrop.size,
      );
      expect(publish(), isTrue);
      expect(publish(current: [far]), isFalse);
      expect(publish(current: [near, far]), isFalse);
      expect(publish(current: []), isFalse);
      expect(publish(content: 18), isFalse);
      expect(publish(configuration: 4), isFalse);
      expect(publish(currentGrid: grid(2)), isFalse);
      expect(
        publish(
          actualSize: Size(plan.pixelCrop.width + 1, plan.pixelCrop.height),
        ),
        isFalse,
      );
    },
  );

  test('one crop covers all nearby demands with independent mappings', () {
    final g = grid(2);
    final a = demand(const Rect.fromLTWH(100.25, 100.5, 100, 60));
    final b = demand(const Rect.fromLTWH(225.5, 115.25, 80, 90));
    final plan = SceneRegionalCapturePlan.tryCreate(g, [a, b])!;
    final reversed = SceneRegionalCapturePlan.tryCreate(g, [b, a])!;
    expect(plan.pixelCrop, reversed.pixelCrop);
    expect(plan.covers([a, b]), isTrue);
    final regionA = plan.regionFor(a)!;
    final regionB = plan.regionFor(b)!;
    expect(regionB.topLeft - regionA.topLeft, const Offset(250.5, 29.5));
    expect(regionA.size, const Size(200, 120));
    expect(regionB.size, const Size(160, 180));
    expect(plan.logicalCrop.width * g.ratio, plan.pixelCrop.width);
  });
}
