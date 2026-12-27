import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_gpu/droplets_ui_gpu.dart';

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
        LiquidGpuAtlasScope(
          enabled: false,
          source: LiquidImageSource(source),
          onGpuError: (error, stack) =>
              fail('Disabled scope attempted GPU work: $error'),
          child: LiquidGpuSurface(
            size: size,
            material: LiquidMaterial.clear,
            shape: const StadiumBorder(),
            child: _StateProbe(key: probeKey, onTap: () => outerTaps++),
          ),
        ),
      );
      try {
        await tester.pumpWidget(build(const Size(96, 64)));
        expect(
          tester.widget<LiquidSurface>(find.byType(LiquidSurface)).renderer,
          LiquidRenderMode.fallback,
        );
        expect(find.byType(LiquidGpuFrame), findsNothing);
        expect(find.byType(RawImage), findsNothing);
        await tester.tap(find.text('probe'));
        expect(probeKey.currentState!.taps, 1);
        expect(outerTaps, 1);

        await tester.pumpWidget(build(const Size(120, 72)));
        expect(probeKey.currentState!.taps, 1);
        expect(
          tester.widget<LiquidSurface>(find.byType(LiquidSurface)).renderer,
          LiquidRenderMode.fallback,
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
            LiquidGpuAtlasScope(
              source: LiquidImageSource(source),
              onGpuError: (error, stack) => errors.add(error),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LiquidGpuSurface(
                    size: const Size(64, 64),
                    shape: const CircleBorder(),
                    material: LiquidMaterial.clear,
                    onGpuError: _recordNothing,
                    child: const SizedBox.expand(),
                  ),
                  MediaQuery(
                    data: const MediaQueryData(
                      devicePixelRatio: 1,
                      highContrast: true,
                    ),
                    child: LiquidGpuSurface(
                      size: const Size(64, 64),
                      shape: const StadiumBorder(),
                      material: LiquidMaterial.clear,
                      onGpuError: _recordNothing,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  LiquidGpuSurface(
                    size: const Size(64, 64),
                    shape: const StadiumBorder(),
                    material: const LiquidMaterial.solid(Color(0xFF112233)),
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
        expect(find.byType(LiquidSurface), findsNWidgets(3));
        expect(find.byType(LiquidGpuFrame), findsNothing);
        expect(find.byType(RawImage), findsNothing);
        for (final surface in tester.widgetList<LiquidSurface>(
          find.byType(LiquidSurface),
        )) {
          expect(surface.renderer, LiquidRenderMode.fallback);
        }
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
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
          LiquidGpuAtlasScope(
            source: LiquidImageSource(scopeSource),
            onGpuError: (error, stack) => scopeErrors++,
            child: LiquidGpuSurface(
              size: const Size(64, 64),
              source: LiquidImageSource(memberSource),
              shape: const StadiumBorder(),
              material: LiquidMaterial.clear,
              onGpuError: (error, stack) {},
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      final surface = tester.widget<LiquidSurface>(find.byType(LiquidSurface));
      expect(surface.renderer, LiquidRenderMode.explicit);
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
      LiquidGpuAtlasScope(
        key: scopeKey,
        source: LiquidImageSource(source),
        onGpuError: (error, stack) => errors.add(error),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LiquidGpuSurface(
              key: firstKey,
              size: const Size(64, 48),
              shape: const StadiumBorder(),
              material: LiquidMaterial.clear,
              child: const SizedBox.expand(),
            ),
            LiquidGpuSurface(
              key: secondKey,
              size: const Size(48, 64),
              shape: const StadiumBorder(),
              material: LiquidMaterial.clear,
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
