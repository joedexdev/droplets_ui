import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui/src/foundation/droplet_cohesion_painter.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';

const _stage = Size(400, 320);

Future<ui.Image> _source(
  WidgetTester tester, {
  int w = 200,
  int h = 120,
}) async {
  final image = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final rect = Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, const [
          Color(0xFF102A43),
          Color(0xFFFFC857),
        ]),
    );
    canvas.drawCircle(
      Offset(w * .65, h * .4),
      w * .12,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(w, h);
    } finally {
      picture.dispose();
    }
  });
  return image!;
}

Widget _host(Widget child, {bool highContrast = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MediaQuery(
    data: MediaQueryData(devicePixelRatio: 1, highContrast: highContrast),
    child: Align(alignment: Alignment.topLeft, child: child),
  ),
);

Future<List<int>> _pixels(WidgetTester tester, GlobalKey boundaryKey) async {
  await tester.pump();
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return List<int>.from(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      image.dispose();
    }
  });
  return bytes!;
}

DropletCohesionPainter? _cohesionPainter(WidgetTester tester) {
  for (final paint in tester.widgetList<CustomPaint>(
    find.byType(CustomPaint),
  )) {
    final painter = paint.painter;
    if (painter is DropletCohesionPainter) return painter;
  }
  return null;
}

class _FrameProbe extends StatefulWidget {
  const _FrameProbe({required this.onFrame, this.legacy = false});
  final void Function(DropletSceneFrame?) onFrame;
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

  @override
  void dispose() {
    _frames?.removeListener(_emit);
    super.dispose();
  }

  void _emit() => widget.onFrame(_frames?.value);

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 80 && !ready(); i++) {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 15));
    });
    await tester.pump();
  }
  expect(ready(), isTrue, reason: 'Timed out waiting for scene capture');
}

void main() {
  testWidgets(
    'cohesion prefilter lease survives clone updates and releases on high contrast',
    (tester) async {
      const material = DropletMaterial.frosted;
      await tester.runAsync(() => DropletCohesionSurface.precache(material));
      final source = await _source(tester);
      final clone = source.clone();
      addTearDown(() {
        source.dispose();
        clone.dispose();
      });
      const output = Size(100, 70);
      const region = Rect.fromLTWH(0, 0, 200, 120);
      final geometry = DropletCohesionGeometry(
        shapes: [
          DropletCohesionShape.roundedRect(
            Offset.zero & output,
            corners: BorderRadius.circular(18),
          ),
        ],
        smoothness: 6,
      );
      final boundaryKey = GlobalKey();

      Widget surface(ui.Image image) => _host(
        RepaintBoundary(
          key: boundaryKey,
          child: SizedBox.fromSize(
            size: output,
            child: DropletCohesionSurface(
              outputSize: output,
              geometry: geometry,
              source: DropletImageSource(image, rect: region),
              material: material,
              prefilterFrost: true,
            ),
          ),
        ),
      );

      await tester.pumpWidget(surface(source));
      await tester.pumpAndSettle();
      final initial = _cohesionPainter(tester)!.blurredImage!;
      expect(initial.debugDisposed, isFalse);
      final pixelsBefore = await _pixels(tester, boundaryKey);

      // Install an image allocation observer after the first paint. The
      // prefilter extent is 100x60 (sigma 20x17.14 source texels / divisor 2).
      final created = <ui.Image>[];
      final previous = ui.Image.onCreate;
      ui.Image.onCreate = (image) {
        previous?.call(image);
        if (image.width == 100 && image.height == 60) created.add(image);
      };
      addTearDown(() => ui.Image.onCreate = previous);

      // A clone of the same underlying image is not a new source.
      await tester.pumpWidget(surface(clone));
      await tester.pump();
      expect(created, isEmpty);
      expect(_cohesionPainter(tester)!.blurredImage, same(initial));
      expect(initial.debugDisposed, isFalse);
      expect(
        listEquals(await _pixels(tester, boundaryKey), pixelsBefore),
        isTrue,
      );

      // High contrast paints only the tint fallback and drops the lease.
      await tester.pumpWidget(
        _host(
          RepaintBoundary(
            key: boundaryKey,
            child: SizedBox.fromSize(
              size: output,
              child: DropletCohesionSurface(
                outputSize: output,
                geometry: geometry,
                source: DropletImageSource(clone, rect: region),
                material: material,
                prefilterFrost: true,
              ),
            ),
          ),
          highContrast: true,
        ),
      );
      await tester.pump();
      expect(_cohesionPainter(tester), isNull);
      expect(initial.debugDisposed, isTrue);
      expect(created, isEmpty);

      // Returning to normal contrast reacquires the same cached blur and
      // produces identical pixels.
      await tester.pumpWidget(surface(clone));
      await tester.pumpAndSettle();
      expect(created, hasLength(1));
      final restored = _cohesionPainter(tester)!.blurredImage!;
      expect(restored, isNot(same(initial)));
      expect(restored.debugDisposed, isFalse);
      expect(
        listEquals(await _pixels(tester, boundaryKey), pixelsBefore),
        isTrue,
      );

      await tester.pumpWidget(const SizedBox.shrink());
      expect(restored.debugDisposed, isTrue);
    },
  );

  testWidgets(
    'cohesion prefilter sibling sharing survives clone and high-contrast restore',
    (tester) async {
      const material = DropletMaterial.frosted;
      await tester.runAsync(() => DropletCohesionSurface.precache(material));
      final source = await _source(tester);
      final clone = source.clone();
      addTearDown(() {
        source.dispose();
        clone.dispose();
      });
      const output = Size(100, 70);
      const region = Rect.fromLTWH(0, 0, 200, 120);
      final geometry = DropletCohesionGeometry(
        shapes: [
          DropletCohesionShape.roundedRect(
            Offset.zero & output,
            corners: BorderRadius.circular(18),
          ),
        ],
        smoothness: 6,
      );

      Widget surface(Key key, ui.Image image, {bool highContrast = false}) =>
          MediaQuery(
            data: MediaQueryData(
              devicePixelRatio: 1,
              highContrast: highContrast,
            ),
            child: SizedBox.fromSize(
              size: output,
              child: DropletCohesionSurface(
                key: key,
                outputSize: output,
                geometry: geometry,
                source: DropletImageSource(image, rect: region),
                material: material,
                prefilterFrost: true,
              ),
            ),
          );

      Widget pair({
        bool aContrast = false,
        ui.Image? aImage,
        bool omitA = false,
      }) => _host(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!omitA)
              surface(
                const ValueKey('A'),
                aImage ?? source,
                highContrast: aContrast,
              ),
            surface(const ValueKey('B'), source),
          ],
        ),
      );

      List<DropletCohesionPainter> painters() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((p) => p.painter)
          .whereType<DropletCohesionPainter>()
          .toList();

      await tester.pumpWidget(pair());
      await tester.pumpAndSettle();
      final initial = painters().map((p) => p.blurredImage!).toSet().single;
      expect(initial.debugDisposed, isFalse);

      final created = <ui.Image>[];
      final previous = ui.Image.onCreate;
      ui.Image.onCreate = (image) {
        previous?.call(image);
        if (image.width == 100 && image.height == 60) created.add(image);
      };
      addTearDown(() => ui.Image.onCreate = previous);

      // A moves to a clone and shares B's existing blur entry.
      await tester.pumpWidget(pair(aImage: clone));
      await tester.pump();
      expect(created, isEmpty);
      expect(painters().map((p) => p.blurredImage!).toSet(), {initial});

      // A drops its lease for high contrast; B keeps the shared image alive.
      await tester.pumpWidget(pair(aImage: clone, aContrast: true));
      await tester.pump();
      expect(painters(), hasLength(1));
      expect(initial.debugDisposed, isFalse);
      expect(created, isEmpty);

      // A restores with the same clone source and must share B's blur
      // rather than allocate a duplicate under the clone identity.
      await tester.pumpWidget(pair(aImage: clone));
      await tester.pump();
      expect(created, isEmpty);
      expect(painters().map((p) => p.blurredImage!).toSet(), {initial});

      // Replacing with an independent image allocates a fresh blur and drops
      // the retained clone key.
      final other = await _source(tester);
      addTearDown(other.dispose);
      await tester.pumpWidget(
        _host(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              surface(const ValueKey('A'), other),
              surface(const ValueKey('B'), other),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(created, hasLength(1));
      final replacement = painters().map((p) => p.blurredImage!).toSet().single;
      expect(replacement, isNot(same(initial)));
      expect(initial.debugDisposed, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(replacement.debugDisposed, isTrue);
    },
  );

  testWidgets(
    'settled bottom sheet registers as a legacy scene consumer across regional toggle',
    (tester) async {
      const material = DropletMaterial(
        tint: Color(0x22FFFFFF),
        optics: DropletOptics(refraction: .8, dispersion: .25),
      );
      await tester.runAsync(() async {
        await DropletSurface.precache(material, explicitSource: true);
      });
      final controller = DropletSceneController();
      addTearDown(controller.dispose);
      DropletSceneFrame? frame;
      const openKey = ValueKey('open-sheet');

      Widget tree(bool regional) => _host(
        Center(
          child: SizedBox.fromSize(
            size: _stage,
            child: DropletScene(
              controller: controller,
              pixelRatio: 1,
              regionalCapture: regional,
              background: const ColoredBox(color: Color(0xFF334455)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _FrameProbe(onFrame: (f) => frame = f),
                  Positioned.fill(
                    child: WidgetsApp(
                      color: const Color(0x00000000),
                      pageRouteBuilder: <T>(settings, builder) =>
                          PageRouteBuilder<T>(
                            settings: settings,
                            pageBuilder: (context, _, _) => builder(context),
                          ),
                      home: Builder(
                        builder: (context) => Center(
                          child: GestureDetector(
                            key: openKey,
                            onTap: () {
                              showDropletModalBottomSheet<void>(
                                context: context,
                                builder: (_) => const SizedBox(
                                  width: 200,
                                  height: 80,
                                  child: Center(child: Text('Sheet body')),
                                ),
                              );
                            },
                            child: const SizedBox(
                              width: 100,
                              height: 40,
                              child: Center(child: Text('Open sheet')),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(tree(false));
      await _until(tester, () => frame != null);
      expect(frame!.isRegional, isFalse);

      await tester.tap(find.byKey(openKey));
      await tester.pumpAndSettle();
      expect(find.text('Sheet body'), findsOneWidget);

      final before = controller.captureCount;
      await tester.pumpWidget(tree(true));
      await _until(tester, () => controller.captureCount > before);
      await tester.pump();
      expect(frame!.isRegional, isFalse);
      expect(controller.capturePixelSize, _stage);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'default full scene skips regional demands; enabling regional fails closed for legacy',
    (tester) async {
      const material = DropletMaterial(
        tint: Color(0x22FFFFFF),
        optics: DropletOptics(refraction: .8, dispersion: .25),
      );
      await tester.runAsync(() async {
        await DropletSurface.precache(material, explicitSource: true);
      });
      final controller = DropletSceneController();
      addTearDown(controller.dispose);
      DropletSceneFrame? frame;

      Widget buildScene({
        required double left,
        required bool regional,
        bool legacyProbe = false,
      }) => _host(
        Center(
          child: SizedBox.fromSize(
            size: _stage,
            child: DropletScene(
              controller: controller,
              pixelRatio: 1,
              regionalCapture: regional,
              background: const ColoredBox(color: Color(0xFF1F4B7A)),
              child: Stack(
                children: [
                  _FrameProbe(onFrame: (f) => frame = f),
                  if (legacyProbe) _FrameProbe(legacy: true, onFrame: (_) {}),
                  Positioned(
                    left: left,
                    top: 120,
                    width: 64,
                    height: 48,
                    child: const DropletSurface(
                      material: material,
                      child: SizedBox.expand(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildScene(left: 100, regional: false));
      await _until(tester, () => frame != null);
      expect(frame!.isRegional, isFalse);
      final before = controller.captureCount;

      // Geometry-only moves in the default full-source scene stay on the
      // retained capture without scheduling a recapture.
      for (final left in [116.0, 132.0, 148.0]) {
        await tester.pumpWidget(buildScene(left: left, regional: false));
        await tester.pump();
      }
      expect(controller.captureCount, before);

      // Enabling regional capture with a legacy maybeOf consumer must still
      // rebuild and fail closed to full-source capture.
      await tester.pumpWidget(
        buildScene(left: 148, regional: true, legacyProbe: true),
      );
      await _until(tester, () => controller.captureCount > before);
      await tester.pump();
      expect(frame!.isRegional, isFalse);
      expect(controller.capturePixelSize, _stage);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
