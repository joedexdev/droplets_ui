import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_gpu/droplets_ui_gpu.dart';

const _scene = Size(280, 200);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(20)),
);
const _material = DropletMaterial(
  tint: Color(0x3DC2E5FF),
  blurSigma: 7,
  // Spatially varying frost exercises the quality-dependent sampling path.
  optics: DropletOptics(
    frostEdge: 1.5,
    magnify: .12,
    saturation: 1.5,
    thickness: 38.4,
  ),
);

Future<ui.Image> _source(int revision) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final paint = Paint();
  const colors = [
    Color(0xFF245A8A),
    Color(0xFFED8F45),
    Color(0xFF3AB791),
    Color(0xFFB94776),
    Color(0xFFF4E8D0),
  ];
  for (var y = 0; y < 400; y += 8) {
    for (var x = 0; x < 560; x += 12) {
      canvas.drawRect(
        Rect.fromLTWH(x.toDouble(), y.toDouble(), 12, 8),
        paint
          ..color = colors[(x ~/ 12 + 2 * (y ~/ 8) + revision) % colors.length],
      );
    }
  }
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 560, 10),
    paint..color = colors[revision % colors.length],
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(560, 400);
  } finally {
    picture.dispose();
  }
}

Rect _bounds(int index, int phase) {
  final n = phase % 13;
  return index == 0
      ? Rect.fromLTWH(24.0 + n * 2, 38.0 + n, 126.0 + n * 2, 94.0 - n)
      : Rect.fromLTWH(100.0 - n, 66.0 - n, 132.0 - n, 86.0 + n * 2);
}

Rect _region(Rect bounds) => Rect.fromLTRB(
  bounds.left * 2,
  bounds.top * 2,
  bounds.right * 2,
  bounds.bottom * 2,
);

class _Counter extends StatefulWidget {
  const _Counter(this.name);
  final String name;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  var count = 0;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => setState(() => count++),
    child: Center(child: Text('${widget.name}: $count')),
  );
}

Future<Uint8List> _rgba(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

Future<Uint8List> _rgbaGpu(ui.Image image) async {
  final resolved = await DropletGpuRenderer.resolveForReadback(image);
  try {
    return await _rgba(resolved);
  } finally {
    resolved.dispose();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'overlapping resized GPU widgets converge under source and quality pressure',
    (tester) async {
      final sources = (await tester.runAsync(
        () async => [await _source(0), await _source(1), await _source(2)],
      ))!;
      final quality = DropletQualityController(
        minimum: .efficient,
        windowSize: 5,
        downWindows: 2,
        upWindows: 3,
      );
      final keys = [GlobalKey(), GlobalKey()];
      final boundary = GlobalKey();
      final errors = <Object>[];
      var phase = 0;
      var dpr = 1.0;
      ui.Image current = sources.first;
      DropletGpuRenderer? direct;
      final retained = <ui.Image>[];
      final initialBytes = <Uint8List>[];

      Widget app({List<ui.Image>? expected}) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(devicePixelRatio: dpr),
          child: DropletAdaptiveQuality(
            controller: quality,
            observeFrames: false,
            child: Center(
              child: RepaintBoundary(
                key: boundary,
                child: SizedBox.fromSize(
                  size: _scene,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RawImage(
                        image: current,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.none,
                      ),
                      for (var i = 0; i < 2; i++)
                        Positioned.fromRect(
                          rect: _bounds(i, phase),
                          child: expected == null
                              ? DropletGpuSurface(
                                  key: keys[i],
                                  // The parent rect must win over this larger preferred size.
                                  size: const Size(260, 180),
                                  source: DropletImageSource(
                                    current,
                                    rect: _region(_bounds(i, phase)),
                                  ),
                                  material: _material,
                                  shape: _shape,
                                  quality: i == 0 ? .auto : .reference,
                                  onGpuError: (e, _) => errors.add(e),
                                  child: _Counter(i == 0 ? 'A' : 'B'),
                                )
                              : DropletGpuFrame(
                                  image: expected[i],
                                  shape: _shape,
                                  child: Center(
                                    child: Text(i == 0 ? 'A: 0' : 'B: 1'),
                                  ),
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
      Finder frame(int i) => find.descendant(
        of: find.byKey(keys[i]),
        matching: find.byType(RawImage),
      );
      ui.Image? mountedImage(int i) {
        final f = frame(i);
        if (f.evaluate().isEmpty) return null;
        return tester.widget<RawImage>(f).image;
      }

      void geometry() {
        for (var i = 0; i < 2; i++) {
          expect(tester.getSize(find.byKey(keys[i])), _bounds(i, phase).size);
          final image = mountedImage(i);
          if (image != null) {
            expect(image.width, (_bounds(i, phase).width * dpr).round());
            expect(image.height, (_bounds(i, phase).height * dpr).round());
          }
        }
        expect(
          tester
              .getRect(find.byKey(keys[0]))
              .overlaps(tester.getRect(find.byKey(keys[1]))),
          isTrue,
        );
        expect(errors, isEmpty);
      }

      Future<void> settle() async {
        final limit = Stopwatch()..start();
        while ((mountedImage(0) == null || mountedImage(1) == null) &&
            errors.isEmpty &&
            limit.elapsed < const Duration(seconds: 30)) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump();
        }
        expect(errors, isEmpty);
        expect(frame(0), findsOneWidget);
        expect(frame(1), findsOneWidget);
        geometry();
      }

      Future<ui.Image> capture() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        return (await tester.runAsync(() => render.toImage(pixelRatio: dpr)))!;
      }

      Future<List<ui.Image>> compareCurrent() async {
        final frames = <ui.Image>[];
        try {
          direct ??= (await tester.runAsync(DropletGpuRenderer.load))!;
          direct!.setSource(current);
          for (var i = 0; i < 2; i++) {
            final rect = _bounds(i, phase);
            final expected = (await tester.runAsync(
              () => direct!.render(
                region: _region(rect),
                size: rect.size,
                dpr: dpr,
                shape: _shape,
                material: _material,
                quality: i == 0 ? quality.quality : .reference,
              ),
            ))!;
            frames.add(expected);
            final actual = mountedImage(i)!.clone();
            try {
              expect(
                (await tester.runAsync(() => _rgbaGpu(actual)))!,
                (await tester.runAsync(() => _rgbaGpu(expected)))!,
                reason:
                    'phase $phase, surface $i, DPR $dpr, quality ${quality.quality}',
              );
            } finally {
              actual.dispose();
            }
          }
          return frames;
        } catch (_) {
          for (final image in frames) {
            image.dispose();
          }
          rethrow;
        }
      }

      try {
        await tester.runAsync(
          () => DropletSurface.precache(_material, explicitSource: true),
        );
        await tester.pumpWidget(app());
        await settle();
        final overlap = tester
            .getRect(find.byKey(keys[0]))
            .intersect(tester.getRect(find.byKey(keys[1])));
        await tester.tapAt(overlap.center);
        await tester.pump();
        expect(find.text('A: 0'), findsOneWidget);
        expect(find.text('B: 1'), findsOneWidget);
        for (var i = 0; i < 2; i++) {
          final image = mountedImage(i)!.clone();
          retained.add(image);
          initialBytes.add((await tester.runAsync(() => _rgbaGpu(image)))!);
        }
        // Real asynchronous GPU work under 72 consecutive geometry/source
        // changes, including a DPR switch and deterministic policy pressure.
        // These are injected policy samples, not measured hardware frame times.
        for (var step = 1; step <= 72; step++) {
          final old = [for (var i = 0; i < 2; i++) mountedImage(i)?.clone()];
          try {
            phase = step;
            current = sources[step % sources.length];
            dpr = step < 36 ? 1 : 2;
            if (step <= 20) {
              quality.recordFrame(
                const Duration(milliseconds: 22),
                const Duration(milliseconds: 24),
              );
            }
            await tester.pumpWidget(
              app(),
              duration: const Duration(milliseconds: 16),
            );
            geometry();
            for (var i = 0; i < 2; i++) {
              final image = mountedImage(i);
              if (image != null && old[i] != null) {
                expect(
                  image.isCloneOf(old[i]!),
                  isFalse,
                  reason: 'stale GPU frame at phase $step',
                );
              }
            }
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
          } finally {
            for (final image in old) {
              image?.dispose();
            }
          }
        }
        expect(quality.quality, DropletQuality.efficient);
        await settle();
        final efficient = await compareCurrent();
        try {
          // Recover only auto. Hold geometry/source fixed to ensure quality
          // itself invalidates the adaptive result, but not the fixed sibling.
          final oldAuto = mountedImage(0)!.clone();
          final oldFixed = mountedImage(1)!.clone();
          try {
            for (var i = 0; i < 30; i++) {
              quality.recordFrame(
                const Duration(milliseconds: 1),
                const Duration(milliseconds: 1),
              );
            }
            expect(quality.quality, DropletQuality.high);
            await tester.pump();
            final now = mountedImage(0);
            if (now != null) expect(now.isCloneOf(oldAuto), isFalse);
            expect(mountedImage(1)!.isCloneOf(oldFixed), isTrue);
            await settle();
          } finally {
            oldAuto.dispose();
            oldFixed.dispose();
          }
          final recovered = await compareCurrent();
          try {
            final a = (await tester.runAsync(() => _rgbaGpu(efficient[0])))!;
            final b = (await tester.runAsync(() => _rgbaGpu(recovered[0])))!;
            expect(
              a,
              isNot(equals(b)),
              reason: 'adaptive frost actually changes rendered pixels',
            );
            expect(
              (await tester.runAsync(() => _rgbaGpu(efficient[1])))!,
              (await tester.runAsync(() => _rgbaGpu(recovered[1])))!,
            );
            expect(find.text('A: 0'), findsOneWidget);
            expect(find.text('B: 1'), findsOneWidget);
            for (var i = 0; i < 2; i++) {
              final image = retained[i];
              expect(
                (await tester.runAsync(() => _rgbaGpu(image)))!,
                initialBytes[i],
              );
            }
            final composed = await capture();
            await tester.pumpWidget(app(expected: recovered));
            final reference = await capture();
            try {
              expect(
                (await tester.runAsync(() => _rgba(composed)))!,
                (await tester.runAsync(() => _rgba(reference)))!,
                reason: 'overlapping GPU widgets match ordered composition of the exact current explicit images',
              );
            } finally {
              composed.dispose();
              reference.dispose();
            }
          } finally {
            await tester.pumpWidget(const SizedBox());
            for (final image in recovered) {
              image.dispose();
            }
          }
        } finally {
          for (final image in efficient) {
            image.dispose();
          }
        }
        expect(errors, isEmpty);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        direct?.close();
        quality.dispose();
        for (final image in retained) {
          image.dispose();
        }
        for (final image in sources) {
          image.dispose();
        }
      }
    },
  );
}
