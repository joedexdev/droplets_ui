import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_gpu/droplets_ui_gpu.dart';
import 'package:droplets_ui_gpu/src/gpu_atlas_scope.dart'
    show
        DropletGpuAtlasMember,
        DropletGpuAtlasScopeController,
        GpuAtlasBatchRenderer;

Future<ui.Image> _solidImage(WidgetTester tester, Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(color, BlendMode.src);
  final picture = recorder.endRecording();
  final image = (await tester.runAsync(() => picture.toImage(64, 64)))!;
  picture.dispose();
  return image;
}

Widget _frame(Widget child) => MediaQuery(
  data: const MediaQueryData(devicePixelRatio: 1),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: child),
  ),
);

class _StateProbe extends StatefulWidget {
  const _StateProbe({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  State<_StateProbe> createState() => _StateProbeState();
}

class _StateProbeState extends State<_StateProbe> {
  int taps = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () {
      setState(() => taps++);
      widget.onTap();
    },
    child: const Center(child: Text('probe')),
  );
}

void main() {
  testWidgets(
    'disabled scope preserves portable fallback and foreground state',
    (tester) async {
      final source = await _solidImage(tester, const Color(0xFF224466));
      final probeKey = GlobalKey<_StateProbeState>();
      var outerTaps = 0;
      Widget build(Size size) => _frame(
        DropletGpuAtlasScope(
          enabled: false,
          source: DropletImageSource(source),
          onGpuError: (error, stack) =>
              fail('Disabled scope attempted GPU work: $error'),
          child: DropletGpuSurface(
            size: size,
            material: DropletMaterial.clear,
            shape: const StadiumBorder(),
            child: _StateProbe(key: probeKey, onTap: () => outerTaps++),
          ),
        ),
      );
      try {
        await tester.pumpWidget(build(const Size(96, 64)));
        expect(
          tester.widget<DropletSurface>(find.byType(DropletSurface)).renderer,
          DropletRenderMode.fallback,
        );
        expect(find.byType(DropletGpuFrame), findsNothing);
        expect(find.byType(RawImage), findsNothing);
        await tester.tap(find.text('probe'));
        expect(probeKey.currentState!.taps, 1);
        expect(outerTaps, 1);

        await tester.pumpWidget(build(const Size(120, 72)));
        expect(probeKey.currentState!.taps, 1);
        expect(
          tester.widget<DropletSurface>(find.byType(DropletSurface)).renderer,
          DropletRenderMode.fallback,
        );
        await tester.tap(find.text('probe'));
        expect(probeKey.currentState!.taps, 2);
        expect(outerTaps, 2);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        source.dispose();
      }
    },
  );

  testWidgets(
    'unsupported geometry, high contrast and solid members stay portable without GPU errors',
    (tester) async {
      final source = await _solidImage(tester, const Color(0xFF224466));
      final errors = <Object>[];
      try {
        await tester.pumpWidget(
          _frame(
            DropletGpuAtlasScope(
              source: DropletImageSource(source),
              onGpuError: (error, stack) => errors.add(error),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropletGpuSurface(
                    size: const Size(64, 64),
                    shape: const CircleBorder(),
                    material: DropletMaterial.clear,
                    onGpuError: _recordNothing,
                    child: const SizedBox.expand(),
                  ),
                  MediaQuery(
                    data: const MediaQueryData(
                      devicePixelRatio: 1,
                      highContrast: true,
                    ),
                    child: DropletGpuSurface(
                      size: const Size(64, 64),
                      shape: const StadiumBorder(),
                      material: DropletMaterial.clear,
                      onGpuError: _recordNothing,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  DropletGpuSurface(
                    size: const Size(64, 64),
                    shape: const StadiumBorder(),
                    material: const DropletMaterial.solid(Color(0xFF112233)),
                    onGpuError: _recordNothing,
                    child: const SizedBox.expand(),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        expect(errors, isEmpty);
        expect(find.byType(DropletSurface), findsNWidgets(3));
        expect(find.byType(DropletGpuFrame), findsNothing);
        expect(find.byType(RawImage), findsNothing);
        for (final surface in tester.widgetList<DropletSurface>(
          find.byType(DropletSurface),
        )) {
          expect(surface.renderer, DropletRenderMode.fallback);
        }
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        source.dispose();
      }
    },
  );

  testWidgets('null-rect member source uses full image inside cropped scope', (
    tester,
  ) async {
    final source = await _solidImage(tester, const Color(0xFF224466));
    const crop = Rect.fromLTWH(8, 8, 32, 32);
    try {
      await tester.pumpWidget(
        _frame(
          DropletGpuAtlasScope(
            source: DropletImageSource(source, rect: crop),
            onGpuError: (error, stack) {},
            child: DropletGpuSurface(
              size: const Size(64, 64),
              source: DropletImageSource(source),
              shape: const StadiumBorder(),
              material: DropletMaterial.clear,
              onGpuError: (error, stack) {},
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      final surface = tester.widget<DropletSurface>(
        find.byType(DropletSurface),
      );
      expect(surface.renderer, DropletRenderMode.explicit);
      expect(surface.source!.image.isCloneOf(source), isTrue);
      expect(surface.source!.region, const Rect.fromLTWH(0, 0, 64, 64));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
      source.dispose();
    }
  });

  testWidgets(
    're-added member is rendered again after an in-flight batch skips it',
    (tester) async {
      final source = await _solidImage(tester, const Color(0xFF224466));
      final renderer = _FakeAtlasRenderer();
      final controller = DropletGpuAtlasScopeController(
        DropletImageSource(source),
        enabled: true,
        onGpuError: null,
        loadRenderer: () async => renderer,
      );
      final member = _RecordingAtlasMember();
      final request = (
        region: const Rect.fromLTWH(0, 0, 64, 64),
        size: const Size(64, 64),
        shape: const StadiumBorder(),
        material: DropletMaterial.clear,
        quality: DropletQuality.reference,
        direction: TextDirection.ltr,
        viewportClamp: null,
      );
      Future<void> pumpFrame() async {
        tester.binding.scheduleFrame();
        await tester.pump();
      }

      try {
        controller.updateDpr(1);
        controller.syncMember(member, request, 1);
        await pumpFrame();
        await pumpFrame();
        expect(renderer.batchCalls, 1);
        expect(renderer.pending, hasLength(1));

        controller.removeMember(member);
        controller.syncMember(member, request, 1);
        renderer.pending.single.complete((
          image: source.clone(),
          tiles: const [Rect.fromLTWH(0, 0, 64, 64)],
        ));
        await tester.pump();
        await pumpFrame();
        await pumpFrame();

        expect(renderer.batchCalls, 2);
        expect(renderer.pending, hasLength(2));
        expect(member.publishes, 0);

        renderer.pending.last.complete((
          image: source.clone(),
          tiles: const [Rect.fromLTWH(0, 0, 64, 64)],
        ));
        await tester.pump();
        await pumpFrame();
        await pumpFrame();
        expect(member.publishes, 1);
      } finally {
        for (final batch in renderer.pending) {
          if (!batch.isCompleted) {
            batch.complete((
              image: source.clone(),
              tiles: const [Rect.fromLTWH(0, 0, 64, 64)],
            ));
          }
        }
        controller.dispose();
        await pumpFrame();
        source.dispose();
      }
    },
  );

  testWidgets('distinct-source member bypasses scope safely', (tester) async {
    final scopeSource = await _solidImage(tester, const Color(0xFF224466));
    final memberSource = await _solidImage(tester, const Color(0xFF662244));
    var scopeErrors = 0;
    try {
      await tester.pumpWidget(
        _frame(
          DropletGpuAtlasScope(
            source: DropletImageSource(scopeSource),
            onGpuError: (error, stack) => scopeErrors++,
            child: DropletGpuSurface(
              size: const Size(64, 64),
              source: DropletImageSource(memberSource),
              shape: const StadiumBorder(),
              material: DropletMaterial.clear,
              onGpuError: (error, stack) {},
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      final surface = tester.widget<DropletSurface>(
        find.byType(DropletSurface),
      );
      expect(surface.renderer, DropletRenderMode.explicit);
      expect(surface.source!.image.isCloneOf(memberSource), isTrue);
      expect(surface.source!.image.isCloneOf(scopeSource), isFalse);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(scopeErrors, 0);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
      scopeSource.dispose();
      memberSource.dispose();
    }
  });

  testWidgets('unmounting and remounting scope and members disposes cleanly', (
    tester,
  ) async {
    final source = await _solidImage(tester, const Color(0xFF224466));
    final errors = <Object>[];
    Widget scene(Key scopeKey, Key firstKey, Key secondKey) => _frame(
      DropletGpuAtlasScope(
        key: scopeKey,
        source: DropletImageSource(source),
        onGpuError: (error, stack) => errors.add(error),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropletGpuSurface(
              key: firstKey,
              size: const Size(64, 48),
              shape: const StadiumBorder(),
              material: DropletMaterial.clear,
              child: const SizedBox.expand(),
            ),
            DropletGpuSurface(
              key: secondKey,
              size: const Size(48, 64),
              shape: const StadiumBorder(),
              material: DropletMaterial.clear,
              child: const SizedBox.expand(),
            ),
          ],
        ),
      ),
    );
    try {
      await tester.pumpWidget(
        scene(
          const ValueKey('scope-1'),
          const ValueKey('member-1a'),
          const ValueKey('member-1b'),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(
        scene(
          const ValueKey('scope-1'),
          const ValueKey('member-2a'),
          const ValueKey('member-2b'),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(
        scene(
          const ValueKey('scope-2'),
          const ValueKey('member-3a'),
          const ValueKey('member-3b'),
        ),
      );
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 20));
      source.dispose();
    }
  });
}

void _recordNothing(Object error, StackTrace stack) {}

typedef _PendingAtlasBatch = Completer<({ui.Image image, List<Rect> tiles})>;

final class _FakeAtlasRenderer implements GpuAtlasBatchRenderer {
  final pending = <_PendingAtlasBatch>[];
  int batchCalls = 0;

  @override
  void setSource(ui.Image image) {}

  @override
  Future<({ui.Image image, List<Rect> tiles})> renderBatch({
    required List<DropletGpuLensRequest> lenses,
    required double dpr,
    bool retain = false,
  }) {
    batchCalls++;
    final completer = _PendingAtlasBatch();
    pending.add(completer);
    return completer.future;
  }

  @override
  void close() {}
}

final class _RecordingAtlasMember implements DropletGpuAtlasMember {
  int publishes = 0;

  @override
  void atlasPublish(
    ui.Image image,
    Rect tile,
    DropletGpuLensRequest request,
    int sourceRevision,
    int generation,
  ) {
    publishes++;
    image.dispose();
  }

  @override
  void atlasClear() {}
}
