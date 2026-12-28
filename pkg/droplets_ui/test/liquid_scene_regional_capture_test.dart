import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';
import 'package:droplets_ui/src/foundation/droplet_scene_capture_plan.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';

const _stage = Size(400, 320);
const _clear = DropletMaterial(
  tint: Color(0x22FFFFFF),
  optics: DropletOptics(refraction: 0.9, dispersion: 0.3),
);
const _prefilterFrost = DropletMaterial(
  tint: Color(0x2255CCFF),
  blurSigma: 6,
  optics: DropletOptics(
    refraction: 0.8,
    dispersion: 0.25,
    frostEdge: 1.0,
    frostMix: 1.0,
  ),
);

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 80 && !ready(); i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    });
    await tester.pump();
  }
  expect(ready(), isTrue, reason: 'Timed out waiting for scene capture');
}

class _FrameProbe extends StatefulWidget {
  const _FrameProbe({required this.onFrame, this.legacy = false});
  final void Function(DropletSceneFrame? frame) onFrame;
  final bool legacy;

  @override
  State<_FrameProbe> createState() => _FrameProbeState();
}

class _FrameProbeState extends State<_FrameProbe> {
  ValueListenable<DropletSceneFrame?>? _frames;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = widget.legacy
        ? DropletSceneFrame.maybeOf(context)
        : DropletSceneFrame.subscribeSurface(context)?.frames;
    if (!identical(next, _frames)) {
      _frames?.removeListener(_emit);
      _frames = next;
      _frames?.addListener(_emit);
      _emit();
    }
  }

  void _emit() => widget.onFrame(_frames?.value);

  @override
  void dispose() {
    _frames?.removeListener(_emit);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _NeighborReporter extends StatefulWidget {
  const _NeighborReporter();

  @override
  State<_NeighborReporter> createState() => _NeighborReporterState();
}

class _NeighborReporterState extends State<_NeighborReporter> {
  final _key = GlobalKey();
  void Function(Object key)? _remove;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _remove = DropletScene.neighborRemoverOf(context);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ro = _key.currentContext?.findRenderObject();
      if (ro is RenderBox && ro.hasSize) {
        DropletScene.reportNeighbor(
          context,
          this,
          ro,
          const BorderRadius.all(Radius.circular(12)),
          const Color(0xFFFF5500),
        );
      }
    });
  }

  @override
  void dispose() {
    _remove?.call(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SizedBox(key: _key, width: 32, height: 24);
}

void main() {
  testWidgets(
    'regional capture shrinks capture and prefilter blur dimensions',
    (tester) async {
      await tester.runAsync(() async {
        await DropletSurface.precache(_prefilterFrost, explicitSource: true);
      });
      expect(
        DropletShaderPrograms.canPrefilter(_prefilterFrost, explicit: true),
        isTrue,
      );
      final controller = DropletSceneController();
      addTearDown(controller.dispose);
      DropletSceneFrame? frame;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 1),
            child: Center(
              child: SizedBox.fromSize(
                size: _stage,
                child: DropletSceneRegionalConfig(
                  enabled: true,
                  bucketPixels: 32,
                  child: DropletScene(
                    controller: controller,
                    pixelRatio: 1,
                    background: const ColoredBox(color: Color(0xFF1F4B7A)),
                    child: Stack(
                      children: [
                        _FrameProbe(onFrame: (f) => frame = f),
                        const Positioned(
                          left: 160,
                          top: 120,
                          width: 64,
                          height: 48,
                          child: DropletSurface(
                            material: _prefilterFrost,
                            child: SizedBox.expand(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await _until(tester, () => frame != null && frame!.isRegional);
      final regional = frame!;
      expect(regional.isRegional, isTrue);
      final crop = controller.capturePixelSize!;
      expect(crop.width, lessThan(_stage.width));
      expect(crop.height, lessThan(_stage.height));
      expect(crop.width * crop.height, lessThan(_stage.width * _stage.height));

      ui.Image? blurred;
      await tester.runAsync(() async {
        blurred = regional.prefilteredForSigma(6);
      });
      expect(blurred, isNotNull);
      expect(blurred!.width, crop.width.toInt());
      expect(blurred!.height, crop.height.toInt());

      final witness = regional.diagnosticSourceWitness;
      // Diagnostics may be disabled in normal unit tests; only check if on.
      if (witness != null) {
        final plan = witness['capturePlan']! as Map;
        expect(plan['kind'], 'regional');
        expect(plan['regionalCaptureEnabled'], isTrue);
        expect(plan['bucketPixels'], 32);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('bucket reuse skips recapture inside bucket and recaptures out', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await DropletSurface.precache(_clear, explicitSource: true);
    });
    final controller = DropletSceneController();
    addTearDown(controller.dispose);
    DropletSceneFrame? frame;

    Widget buildAt(Offset origin) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: Center(
          child: SizedBox.fromSize(
            size: _stage,
            child: DropletSceneRegionalConfig(
              enabled: true,
              bucketPixels: 64,
              child: DropletScene(
                controller: controller,
                pixelRatio: 1,
                background: const ColoredBox(color: Color(0xFF285544)),
                child: Stack(
                  children: [
                    _FrameProbe(onFrame: (f) => frame = f),
                    Positioned(
                      left: origin.dx,
                      top: origin.dy,
                      width: 64,
                      height: 48,
                      child: const DropletSurface(
                        material: _clear,
                        child: SizedBox.expand(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(buildAt(const Offset(100, 100)));
    await _until(tester, () => frame != null && frame!.isRegional);
    final initialCount = controller.captureCount;
    final initialCrop = frame!.regionalPixelCrop!;

    // Small shift well within the 64-px bucket: zero extra captures.
    await tester.pumpWidget(buildAt(const Offset(102, 101)));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 15));
      });
      await tester.pump();
    }
    expect(controller.captureCount, initialCount);
    expect(frame!.regionalPixelCrop, initialCrop);

    // Jump outside the bucket: must recapture and update the crop.
    await tester.pumpWidget(buildAt(const Offset(260, 200)));
    await _until(
      tester,
      () =>
          controller.captureCount > initialCount &&
          frame!.isRegional &&
          frame!.regionalPixelCrop != initialCrop,
    );
    expect(frame!.regionalPixelCrop!.contains(const Offset(292, 224)), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('unsupported surfaces and scopes fail closed to full capture', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await DropletSurface.precache(_clear, explicitSource: true);
      await DropletSurface.precache(
        const DropletMaterial(
          tint: Color(0x22FFFFFF),
          optics: DropletOptics(bendMode: DropletBendMode.radial),
        ),
        explicitSource: true,
      );
      await DropletSurface.precache(
        const DropletMaterial(
          tint: Color(0x22FFFFFF),
          optics: DropletOptics(bendMode: DropletBendMode.bezel),
        ),
        explicitSource: true,
      );
      await DropletSurface.precache(
        const DropletMaterial(
          tint: Color(0x22FFFFFF),
          optics: DropletOptics(reflection: 0.4),
        ),
        explicitSource: true,
      );
    });

    final cases = <(String, Widget Function())>[
      (
        'radial',
        () => const Positioned(
          left: 140,
          top: 120,
          width: 64,
          height: 48,
          child: DropletSurface(
            material: DropletMaterial(
              tint: Color(0x22FFFFFF),
              optics: DropletOptics(bendMode: DropletBendMode.radial),
            ),
            child: SizedBox.expand(),
          ),
        ),
      ),
      (
        'bezel',
        () => const Positioned(
          left: 140,
          top: 120,
          width: 64,
          height: 48,
          child: DropletSurface(
            material: DropletMaterial(
              tint: Color(0x22FFFFFF),
              optics: DropletOptics(bendMode: DropletBendMode.bezel),
            ),
            child: SizedBox.expand(),
          ),
        ),
      ),
      (
        'reflection',
        () => const Positioned(
          left: 140,
          top: 120,
          width: 64,
          height: 48,
          child: DropletSurface(
            material: DropletMaterial(
              tint: Color(0x22FFFFFF),
              optics: DropletOptics(reflection: 0.4),
            ),
            child: SizedBox.expand(),
          ),
        ),
      ),
      (
        'rotated',
        () => Positioned(
          left: 140,
          top: 120,
          width: 64,
          height: 48,
          child: Transform.rotate(
            angle: 0.2,
            child: const DropletSurface(
              material: _clear,
              child: SizedBox.expand(),
            ),
          ),
        ),
      ),
      (
        'areaOver75',
        () => const Positioned(
          left: 20,
          top: 20,
          width: 360,
          height: 280,
          child: DropletSurface(material: _clear, child: SizedBox.expand()),
        ),
      ),
      (
        'neighbor',
        () => const Stack(
          children: [
            Positioned(
              left: 140,
              top: 120,
              width: 64,
              height: 48,
              child: DropletSurface(material: _clear, child: SizedBox.expand()),
            ),
            Positioned(left: 220, top: 120, child: _NeighborReporter()),
          ],
        ),
      ),
      (
        'legacyMaybeOf',
        () => Stack(
          children: [
            _FrameProbe(legacy: true, onFrame: (_) {}),
            const Positioned(
              left: 140,
              top: 120,
              width: 64,
              height: 48,
              child: DropletSurface(material: _clear, child: SizedBox.expand()),
            ),
          ],
        ),
      ),
      (
        'autoMergeButtons',
        () => Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropletButton(onPressed: () {}, child: const Text('A')),
              const SizedBox(width: 4),
              DropletButton(onPressed: () {}, child: const Text('B')),
            ],
          ),
        ),
      ),
    ];

    for (final (name, buildChild) in cases) {
      final controller = DropletSceneController();
      DropletSceneFrame? frame;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 1),
            child: Center(
              child: SizedBox.fromSize(
                size: _stage,
                child: DropletSceneRegionalConfig(
                  enabled: true,
                  bucketPixels: 32,
                  child: DropletScene(
                    controller: controller,
                    pixelRatio: 1,
                    background: const ColoredBox(color: Color(0xFF334455)),
                    child: Stack(
                      children: [
                        _FrameProbe(onFrame: (f) => frame = f),
                        buildChild(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _until(tester, () => frame != null);
      // Allow post-frame upgrade opportunity to run if it mistakenly tried.
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 15));
        });
        await tester.pump();
      }
      expect(frame!.isRegional, isFalse, reason: 'case=$name must fail closed');
      expect(
        controller.capturePixelSize,
        _stage,
        reason: 'case=$name must capture full stage',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }
  });

  testWidgets('rapid movement still publishes without starving', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await DropletSurface.precache(_clear, explicitSource: true);
    });
    final controller = DropletSceneController();
    addTearDown(controller.dispose);
    DropletSceneFrame? frame;

    Widget buildAt(Offset origin) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: Center(
          child: SizedBox.fromSize(
            size: _stage,
            child: DropletSceneRegionalConfig(
              enabled: true,
              bucketPixels: 32,
              child: DropletScene(
                controller: controller,
                pixelRatio: 1,
                background: const ColoredBox(color: Color(0xFF223344)),
                child: Stack(
                  children: [
                    _FrameProbe(onFrame: (f) => frame = f),
                    Positioned(
                      left: origin.dx,
                      top: origin.dy,
                      width: 64,
                      height: 48,
                      child: const DropletSurface(
                        material: _clear,
                        child: SizedBox.expand(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(buildAt(const Offset(16, 16)));
    await _until(tester, () => frame != null && frame!.isRegional);
    final before = controller.captureCount;

    for (final offset in [
      const Offset(280, 220),
      const Offset(20, 230),
      const Offset(290, 20),
      const Offset(160, 120),
    ]) {
      await tester.pumpWidget(buildAt(offset));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _until(
      tester,
      () =>
          controller.captureCount > before &&
          frame != null &&
          (!frame!.isRegional ||
              frame!.regionalPixelCrop!.contains(const Offset(192, 144))),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'bucketPixels null stays tight 16-px aligned, not coerced to 32',
    (tester) async {
      await tester.runAsync(() async {
        await DropletSurface.precache(_prefilterFrost, explicitSource: true);
      });
      final grid = SceneCaptureGrid.tryCreate(_stage, 1, maxPixels: 4000000)!;
      // Choose a lens position where at least one tight 16-px edge is an odd
      // multiple of 16 so bucketPixels: 32 must strictly expand past tight.
      var origin = const Offset(160, 120);
      const lensSize = Size(64, 48);
      Rect? expectedTight;
      Rect? expectedBucket32;
      for (var dx = 0.0; dx < 32.0; dx += 1.0) {
        final candidate = Offset(160 + dx, 120);
        final demand = SceneCaptureDemand(
          localSize: lensSize,
          sceneRect: candidate & lensSize,
          material: _prefilterFrost,
          devicePixelRatio: 1,
        );
        final tight = SceneRegionalCapturePlan.tryCreate(grid, [
          demand,
        ], bucketPixels: null);
        final b32 = SceneRegionalCapturePlan.tryCreate(grid, [
          demand,
        ], bucketPixels: 32);
        if (tight != null && b32 != null && tight.pixelCount < b32.pixelCount) {
          origin = candidate;
          expectedTight = tight.pixelCrop;
          expectedBucket32 = b32.pixelCrop;
          break;
        }
      }
      expect(expectedTight, isNotNull);
      expect(expectedBucket32, isNotNull);

      Future<({Rect crop, Object? witnessBucket})> captureWith(
        int? bucket,
      ) async {
        final controller = DropletSceneController();
        DropletSceneFrame? frame;
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: const MediaQueryData(devicePixelRatio: 1),
              child: Center(
                child: SizedBox.fromSize(
                  size: _stage,
                  child: DropletSceneRegionalConfig(
                    enabled: true,
                    bucketPixels: bucket,
                    child: DropletScene(
                      controller: controller,
                      pixelRatio: 1,
                      background: const ColoredBox(color: Color(0xFF1F4B7A)),
                      child: Stack(
                        children: [
                          _FrameProbe(onFrame: (f) => frame = f),
                          Positioned(
                            left: origin.dx,
                            top: origin.dy,
                            width: lensSize.width,
                            height: lensSize.height,
                            child: const DropletSurface(
                              material: _prefilterFrost,
                              child: SizedBox.expand(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await _until(tester, () => frame != null && frame!.isRegional);
        final crop = frame!.regionalPixelCrop!;
        final witness = frame!.diagnosticSourceWitness;
        final witnessBucket = witness == null
            ? 'disabled'
            : (witness['capturePlan']! as Map)['bucketPixels'];
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
        return (crop: crop, witnessBucket: witnessBucket);
      }

      final tightRes = await captureWith(null);
      final b32Res = await captureWith(32);

      expect(tightRes.crop, expectedTight);
      expect(b32Res.crop, expectedBucket32);
      expect(
        tightRes.crop.width * tightRes.crop.height,
        lessThan(b32Res.crop.width * b32Res.crop.height),
      );
      expect(tightRes.crop.left % 16, 0);
      expect(tightRes.crop.top % 16, 0);
      expect(tightRes.crop.right % 16, 0);
      expect(tightRes.crop.bottom % 16, 0);
      if (tightRes.witnessBucket != 'disabled') {
        expect(tightRes.witnessBucket, isNull);
        expect(b32Res.witnessBucket, 32);
      }
    },
  );

  testWidgets(
    'public DropletScene regionalCapture uses 64-px bucket and fails closed',
    (tester) async {
      await tester.runAsync(() async {
        await DropletSurface.precache(_prefilterFrost, explicitSource: true);
        await DropletSurface.precache(_clear, explicitSource: true);
      });
      final grid = SceneCaptureGrid.tryCreate(_stage, 1, maxPixels: 4000000)!;
      const lensSize = Size(64, 48);
      final expected = SceneRegionalCapturePlan.tryCreate(grid, const [
        SceneCaptureDemand(
          localSize: lensSize,
          sceneRect: Rect.fromLTWH(160, 120, 64, 48),
          material: _prefilterFrost,
          devicePixelRatio: 1,
        ),
      ], bucketPixels: 64)!;
      final controller = DropletSceneController();
      addTearDown(controller.dispose);
      DropletSceneFrame? frame;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 1),
            child: Center(
              child: SizedBox.fromSize(
                size: _stage,
                child: DropletScene(
                  controller: controller,
                  pixelRatio: 1,
                  regionalCapture: true,
                  background: const ColoredBox(color: Color(0xFF1F4B7A)),
                  child: Stack(
                    children: [
                      _FrameProbe(onFrame: (f) => frame = f),
                      const Positioned(
                        left: 160,
                        top: 120,
                        width: 64,
                        height: 48,
                        child: DropletSurface(
                          material: _prefilterFrost,
                          child: SizedBox.expand(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await _until(tester, () => frame != null && frame!.isRegional);
      expect(frame!.regionalPixelCrop, expected.pixelCrop);
      expect(controller.capturePixelSize, expected.pixelCrop.size);
      ui.Image? blurred;
      await tester.runAsync(() async {
        blurred = frame!.prefilteredForSigma(6);
      });
      expect(blurred, isNotNull);
      expect(blurred!.width, expected.pixelCrop.width.toInt());
      expect(blurred!.height, expected.pixelCrop.height.toInt());

      final witness = frame!.diagnosticSourceWitness;
      if (witness != null) {
        final plan = witness['capturePlan']! as Map;
        expect(plan['bucketPixels'], 64);
      }

      // Introducing a legacy maybeOf consumer must fail closed to full capture.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 1),
            child: Center(
              child: SizedBox.fromSize(
                size: _stage,
                child: DropletScene(
                  controller: controller,
                  pixelRatio: 1,
                  regionalCapture: true,
                  background: const ColoredBox(color: Color(0xFF1F4B7A)),
                  child: Stack(
                    children: [
                      _FrameProbe(onFrame: (f) => frame = f),
                      _FrameProbe(legacy: true, onFrame: (_) {}),
                      const Positioned(
                        left: 160,
                        top: 120,
                        width: 64,
                        height: 48,
                        child: DropletSurface(
                          material: _clear,
                          child: SizedBox.expand(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _until(tester, () => frame != null && !frame!.isRegional);
      expect(controller.capturePixelSize, _stage);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('toggling regionalCapture rebuilds cleanly between modes', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await DropletSurface.precache(_clear, explicitSource: true);
    });
    final controller = DropletSceneController();
    addTearDown(controller.dispose);
    DropletSceneFrame? frame;

    Widget buildScene(bool regional) => Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: Center(
          child: SizedBox.fromSize(
            size: _stage,
            child: DropletScene(
              controller: controller,
              pixelRatio: 1,
              regionalCapture: regional,
              background: const ColoredBox(color: Color(0xFF285544)),
              child: Stack(
                children: [
                  _FrameProbe(onFrame: (f) => frame = f),
                  const Positioned(
                    left: 160,
                    top: 120,
                    width: 64,
                    height: 48,
                    child: DropletSurface(
                      material: _clear,
                      child: SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpWidget(buildScene(false));
    await _until(tester, () => frame != null && !frame!.isRegional);
    expect(controller.capturePixelSize, _stage);

    await tester.pumpWidget(buildScene(true));
    await _until(tester, () => frame != null && frame!.isRegional);
    expect(
      controller.capturePixelSize!.width * controller.capturePixelSize!.height,
      lessThan(_stage.width * _stage.height),
    );

    await tester.pumpWidget(buildScene(false));
    await _until(tester, () => frame != null && !frame!.isRegional);
    expect(controller.capturePixelSize, _stage);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('DropletScene.painted keeps regionalCapture false', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await DropletSurface.precache(_clear, explicitSource: true);
    });
    final scene = DropletScene.painted(
      painter: _SolidPainter(),
      child: const SizedBox.shrink(),
    );
    expect(scene.regionalCapture, isFalse);
    DropletSceneFrame? frame;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 1),
          child: Center(
            child: SizedBox.fromSize(
              size: _stage,
              child: DropletScene.painted(
                painter: _SolidPainter(),
                pixelRatio: 1,
                child: Stack(
                  children: [
                    _FrameProbe(onFrame: (f) => frame = f),
                    const Positioned(
                      left: 160,
                      top: 120,
                      width: 64,
                      height: 48,
                      child: DropletSurface(
                        material: _clear,
                        child: SizedBox.expand(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _until(tester, () => frame != null);
    expect(frame!.isRegional, isFalse);
    expect(frame!.image.width, _stage.width.toInt());
    expect(frame!.image.height, _stage.height.toInt());
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _SolidPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF123456),
    );
  }

  @override
  bool shouldRepaint(_SolidPainter oldDelegate) => false;
}
