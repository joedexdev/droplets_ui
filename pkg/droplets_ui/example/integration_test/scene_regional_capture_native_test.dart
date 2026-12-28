import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
// Internal scene test hooks (not exported publicly yet).
// ignore: implementation_imports
import 'package:droplets_ui/src/foundation/droplet_scene.dart';
// ignore: implementation_imports
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';

const _stage = Size(400, 320);
const _lensSize = Size(84, 56);
const _clear = DropletMaterial(
  tint: Color(0x22FFFFFF),
  optics: DropletOptics(refraction: 1.1, dispersion: .6, clearBlurEdge: 2),
);
const _frost = DropletMaterial(
  tint: Color(0x2255CCFF),
  blurSigma: 8,
  optics: DropletOptics(
    refraction: 1.0,
    dispersion: .5,
    frostEdge: 1.35,
    frostMix: .65,
  ),
);
const _prefilterFrost = DropletMaterial(
  tint: Color(0x2255CCFF),
  blurSigma: 6,
  optics: DropletOptics(
    refraction: 1.0,
    dispersion: .4,
    frostEdge: 1.0,
    frostMix: 1.0,
  ),
);

class _BgWidget extends StatelessWidget {
  const _BgWidget(this.revision);
  final int revision;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PatternBackground(revision));
}

class _PatternBackground extends CustomPainter {
  const _PatternBackground(this.revision);
  final int revision;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(size.width, size.height),
          revision == 0
              ? const [Color(0xFF1D3B68), Color(0xFFE08C34)]
              : const [Color(0xFF168C58), Color(0xFF6B28B5)],
        ),
    );
    for (var y = 0; y < size.height; y += 12) {
      for (var x = 0; x < size.width; x += 14) {
        canvas.drawRect(
          Rect.fromLTWH(x + .25, y + .5, 6, 4),
          Paint()
            ..color = Color.fromARGB(
              220,
              (x * 19 + y * 5 + revision * 73) % 256,
              (x * 7 + y * 17 + revision * 101) % 256,
              (x * 13 + y * 11 + revision * 37) % 256,
            ),
        );
      }
    }
    canvas.drawCircle(
      const Offset(210, 150),
      26,
      Paint()..color = const Color(0xFFE63020),
    );
  }

  @override
  bool shouldRepaint(_PatternBackground oldDelegate) =>
      oldDelegate.revision != revision;
}

class _FrameProbe extends StatefulWidget {
  const _FrameProbe({required this.onFrame});
  final void Function(DropletSceneFrame? frame) onFrame;

  @override
  State<_FrameProbe> createState() => _FrameProbeState();
}

class _FrameProbeState extends State<_FrameProbe> {
  ValueListenable<DropletSceneFrame?>? _frames;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = DropletSceneFrame.subscribeSurface(context)?.frames;
    if (!identical(next, _frames)) {
      _frames?.removeListener(_emit);
      _frames = next;
      _frames?.addListener(_emit);
      _emit();
    }
  }

  @override
  void didUpdateWidget(_FrameProbe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onFrame != oldWidget.onFrame) _emit();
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

class _Diff {
  final hist = List<int>.filled(256, 0);
  int count = 0, changed = 0, sum = 0, max = 0;

  void add(int a, int b) {
    final d = (a - b).abs();
    hist[d]++;
    count++;
    if (d != 0) changed++;
    sum += d;
    max = math.max(max, d);
  }

  double get mae => sum / count;
  int get p95 {
    var running = 0;
    final target = (count * 0.95).ceil();
    for (var i = 0; i < hist.length; i++) {
      running += hist[i];
      if (running >= target) return i;
    }
    return 0;
  }

  @override
  String toString() => 'n=$count changed=$changed mae=$mae p95=$p95 max=$max';
}

({_Diff inside, _Diff outside}) _compare(
  Uint8List a,
  Uint8List b,
  int width,
  int height,
  Rect lens,
  double ratio,
) {
  final inside = _Diff(), outside = _Diff();
  final bounds = Rect.fromLTRB(
    lens.left * ratio,
    lens.top * ratio,
    lens.right * ratio,
    lens.bottom * ratio,
  ).inflate(2);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final hit = bounds.contains(Offset(x + .5, y + .5));
      final i = (y * width + x) * 4;
      for (var c = 0; c < 4; c++) {
        (hit ? inside : outside).add(a[i + c], b[i + c]);
      }
    }
  }
  return (inside: inside, outside: outside);
}

Future<Uint8List> _snapshot(
  WidgetTester tester,
  GlobalKey key,
  double ratio,
) async {
  return (await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await boundary.toImage(pixelRatio: ratio);
    try {
      final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      return Uint8List.fromList(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      img.dispose();
    }
  }))!;
}

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 120 && !ready(); i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pump();
  }
  expect(ready(), isTrue, reason: 'Timed out waiting for DropletScene');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final ratio in [1.0, 1.25, 2.0]) {
    testWidgets(
      'DropletScene regional bucket32 matches full source at DPR $ratio',
      (tester) async {
        tester.view.devicePixelRatio = ratio;
        tester.view.physicalSize = const Size(480, 400) * ratio;
        addTearDown(tester.view.reset);

        await tester.runAsync(() async {
          await DropletSurface.precache(_clear, explicitSource: true);
          await DropletSurface.precache(_frost, explicitSource: true);
          await DropletSurface.precache(_prefilterFrost, explicitSource: true);
        });
        expect(
          DropletShaderPrograms.canPrefilter(_prefilterFrost, explicit: true),
          isTrue,
        );

        Future<({Uint8List pixels, DropletSceneFrame frame, int captures})>
        renderScene({
          required bool regional,
          required DropletMaterial material,
          required Offset origin,
          required int revision,
          required DropletSceneController controller,
          required GlobalKey outKey,
          int? minCaptures,
        }) async {
          DropletSceneFrame? frame;
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: MediaQuery(
                data: MediaQueryData(devicePixelRatio: ratio),
                child: Center(
                  child: RepaintBoundary(
                    key: outKey,
                    child: SizedBox.fromSize(
                      size: _stage,
                      child: DropletSceneRegionalConfig(
                        enabled: regional,
                        bucketPixels: 32,
                        child: DropletScene(
                          controller: controller,
                          pixelRatio: ratio,
                          background: revision == 0
                              ? const _BgWidget(0)
                              : const _BgWidget(1),
                          child: Stack(
                            children: [
                              _FrameProbe(onFrame: (f) => frame = f),
                              Positioned(
                                left: origin.dx,
                                top: origin.dy,
                                width: _lensSize.width,
                                height: _lensSize.height,
                                child: DropletSurface(
                                  material: material,
                                  child: const SizedBox.expand(),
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
            ),
          );
          await _until(
            tester,
            () =>
                frame != null &&
                (!regional || frame!.isRegional) &&
                (minCaptures == null || controller.captureCount >= minCaptures),
          );
          await tester.pump();
          final pixels = await _snapshot(tester, outKey, ratio);
          return (
            pixels: pixels,
            frame: frame!,
            captures: controller.captureCount,
          );
        }

        final w = (_stage.width * ratio).toInt();
        final h = (_stage.height * ratio).toInt();

        for (final (name, material) in [
          ('clear', _clear),
          ('frost', _frost),
          ('prefilter-frost', _prefilterFrost),
        ]) {
          final fullController = DropletSceneController();
          final regController = DropletSceneController();
          final outKey = GlobalKey();
          const origin = Offset(140.25, 110.5);
          try {
            final full = await renderScene(
              regional: false,
              material: material,
              origin: origin,
              revision: 0,
              controller: fullController,
              outKey: outKey,
            );
            Size? fullBlurSize;
            if (name == 'prefilter-frost') {
              fullBlurSize = await tester.runAsync<Size?>(() async {
                final b = full.frame.prefilteredForSigma(6);
                return b == null
                    ? null
                    : Size(b.width.toDouble(), b.height.toDouble());
              });
            }
            final reg = await renderScene(
              regional: true,
              material: material,
              origin: origin,
              revision: 0,
              controller: regController,
              outKey: outKey,
            );
            Size? regBlurSize;
            if (name == 'prefilter-frost') {
              regBlurSize = await tester.runAsync<Size?>(() async {
                final b = reg.frame.prefilteredForSigma(6);
                return b == null
                    ? null
                    : Size(b.width.toDouble(), b.height.toDouble());
              });
            }
            expect(full.frame.isRegional, isFalse);
            expect(reg.frame.isRegional, isTrue);
            expect(
              reg.frame.image.width * reg.frame.image.height,
              lessThan(full.frame.image.width * full.frame.image.height),
            );
            final diff = _compare(
              full.pixels,
              reg.pixels,
              w,
              h,
              origin & _lensSize,
              ratio,
            );
            debugPrint(
              'SCENE_REGIONAL dpr=$ratio $name '
              'crop=${reg.frame.image.width}x${reg.frame.image.height}/${w}x$h '
              'inside=(${diff.inside}) outside=(${diff.outside})',
            );
            expect(diff.inside.mae, lessThanOrEqualTo(0.1));
            expect(diff.inside.p95, lessThanOrEqualTo(1));
            expect(diff.inside.max, lessThanOrEqualTo(2));
            expect(diff.outside.max, 0);

            if (name == 'prefilter-frost') {
              // Confirm prefilter blur operates on the cropped image dimensions.
              expect(fullBlurSize, isNotNull);
              expect(regBlurSize, isNotNull);
              expect(
                regBlurSize!.width * regBlurSize.height,
                lessThan(fullBlurSize!.width * fullBlurSize.height),
              );
              // Test intra-bucket move (0 extra captures), crossing recapture,
              // and background invalidation freshness.
              final capturesBefore = regController.captureCount;
              const movedInside = Offset(141.25, 111.5);
              await renderScene(
                regional: true,
                material: material,
                origin: movedInside,
                revision: 0,
                controller: regController,
                outKey: outKey,
              );
              expect(regController.captureCount, capturesBefore);

              const crossed = Offset(260, 200);
              final crossedReg = await renderScene(
                regional: true,
                material: material,
                origin: crossed,
                revision: 0,
                controller: regController,
                outKey: outKey,
                minCaptures: capturesBefore + 1,
              );
              expect(regController.captureCount, greaterThan(capturesBefore));
              final crossedFull = await renderScene(
                regional: false,
                material: material,
                origin: crossed,
                revision: 0,
                controller: fullController,
                outKey: outKey,
              );
              final crossedDiff = _compare(
                crossedFull.pixels,
                crossedReg.pixels,
                w,
                h,
                crossed & _lensSize,
                ratio,
              );
              debugPrint(
                'SCENE_REGIONAL dpr=$ratio crossed '
                'inside=(${crossedDiff.inside}) outside=(${crossedDiff.outside})',
              );
              expect(crossedDiff.inside.mae, lessThanOrEqualTo(0.1));
              expect(crossedDiff.inside.p95, lessThanOrEqualTo(1));
              expect(crossedDiff.inside.max, lessThanOrEqualTo(2));
              expect(crossedDiff.outside.max, 0);

              final revBefore = regController.captureCount;
              final freshReg = await renderScene(
                regional: true,
                material: material,
                origin: crossed,
                revision: 1,
                controller: regController,
                outKey: outKey,
                minCaptures: revBefore + 1,
              );
              expect(regController.captureCount, greaterThan(revBefore));
              final fullRevBefore = fullController.captureCount;
              final freshFull = await renderScene(
                regional: false,
                material: material,
                origin: crossed,
                revision: 1,
                controller: fullController,
                outKey: outKey,
                minCaptures: fullRevBefore + 1,
              );
              final freshDiff = _compare(
                freshFull.pixels,
                freshReg.pixels,
                w,
                h,
                crossed & _lensSize,
                ratio,
              );
              final changed = _compare(
                crossedFull.pixels,
                freshReg.pixels,
                w,
                h,
                crossed & _lensSize,
                ratio,
              );
              debugPrint(
                'SCENE_REGIONAL dpr=$ratio fresh '
                'inside=(${freshDiff.inside}) outside=(${freshDiff.outside}) '
                'deltaFromOld=${changed.inside.mae}',
              );
              expect(changed.inside.mae, greaterThan(1));
              expect(freshDiff.inside.mae, lessThanOrEqualTo(0.1));
              expect(freshDiff.inside.p95, lessThanOrEqualTo(1));
              expect(freshDiff.inside.max, lessThanOrEqualTo(2));
              expect(freshDiff.outside.max, 0);
            }
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            fullController.dispose();
            regController.dispose();
          }
        }
      },
    );

    testWidgets(
      'public DropletScene(regionalCapture: true) matches full source at DPR $ratio',
      (tester) async {
        tester.view.devicePixelRatio = ratio;
        tester.view.physicalSize = const Size(480, 400) * ratio;
        addTearDown(tester.view.reset);

        await tester.runAsync(() async {
          await DropletSurface.precache(_prefilterFrost, explicitSource: true);
        });

        final fullController = DropletSceneController();
        final regController = DropletSceneController();
        final outKey = GlobalKey();
        const origin = Offset(140.25, 110.5);

        Future<({Uint8List pixels, DropletSceneFrame frame, Size? blurSize})>
        renderPublic(bool regional, DropletSceneController controller) async {
          DropletSceneFrame? frame;
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: MediaQuery(
                data: MediaQueryData(devicePixelRatio: ratio),
                child: Center(
                  child: RepaintBoundary(
                    key: outKey,
                    child: SizedBox.fromSize(
                      size: _stage,
                      child: DropletScene(
                        controller: controller,
                        pixelRatio: ratio,
                        regionalCapture: regional,
                        background: const _BgWidget(0),
                        child: Stack(
                          children: [
                            _FrameProbe(onFrame: (f) => frame = f),
                            Positioned(
                              left: origin.dx,
                              top: origin.dy,
                              width: _lensSize.width,
                              height: _lensSize.height,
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
          await _until(
            tester,
            () => frame != null && (!regional || frame!.isRegional),
          );
          await tester.pump();
          final blurSize = await tester.runAsync<Size?>(() async {
            final b = frame!.prefilteredForSigma(6);
            return b == null
                ? null
                : Size(b.width.toDouble(), b.height.toDouble());
          });
          final pixels = await _snapshot(tester, outKey, ratio);
          return (pixels: pixels, frame: frame!, blurSize: blurSize);
        }

        try {
          final w = (_stage.width * ratio).toInt();
          final h = (_stage.height * ratio).toInt();
          final full = await renderPublic(false, fullController);
          final reg = await renderPublic(true, regController);
          expect(full.frame.isRegional, isFalse);
          expect(reg.frame.isRegional, isTrue);
          expect(reg.blurSize, isNotNull);
          expect(full.blurSize, isNotNull);
          expect(
            reg.blurSize!.width * reg.blurSize!.height,
            lessThan(full.blurSize!.width * full.blurSize!.height),
          );
          final diff = _compare(
            full.pixels,
            reg.pixels,
            w,
            h,
            origin & _lensSize,
            ratio,
          );
          debugPrint(
            'SCENE_REGIONAL_PUBLIC dpr=$ratio prefilter-frost '
            'crop=${reg.frame.image.width}x${reg.frame.image.height}/${w}x$h '
            'inside=(${diff.inside}) outside=(${diff.outside})',
          );
          expect(diff.inside.mae, lessThanOrEqualTo(0.1));
          expect(diff.inside.p95, lessThanOrEqualTo(1));
          expect(diff.inside.max, lessThanOrEqualTo(2));
          expect(diff.outside.max, 0);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          fullController.dispose();
          regController.dispose();
        }
      },
    );
  }
}
