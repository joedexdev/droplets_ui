import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';
import 'package:droplets_ui/src/foundation/droplet_source.dart';
import 'package:droplets_ui/src/foundation/droplet_surface.dart';
import 'package:droplets_ui/src/physics/droplet_motion.dart';

const _stage = Size(320, 224);
const _body = Size(220, 120);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(59.5)),
);
const _identity = DropletMaterial(
  tint: Color(0x00000000),
  optics: DropletOptics.none,
);
const _edge = DropletMaterial(
  tint: Color(0x1FFFFFFF),
  optics: DropletOptics(thickness: 50.4),
);

Future<ui.Image> _source(double ratio) async {
  final w = (_stage.width * ratio).round(), h = (_stage.height * ratio).round();
  final data = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      data[i] = 20 + ((x * 73 + (x ~/ 3) * 41) % 216);
      data[i + 1] = 20 + ((y * 59 + (y ~/ 5) * 31) % 216);
      data[i + 2] = 20 + ((x * 19 + y * 37 + (x ~/ 7) * 23) % 216);
      data[i + 3] = 255;
    }
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(data);
  try {
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    try {
      final codec = await descriptor.instantiateCodec();
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}

Future<Uint8List> _capture(
  WidgetTester tester,
  GlobalKey key,
  double ratio,
) async => (await tester.runAsync(() async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: ratio);
  try {
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    return Uint8List.fromList(
      bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
  } finally {
    image.dispose();
  }
}))!;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('fractional scene sampling matches the accepted explicit path', (
    tester,
  ) async {
    final failures = <String>[];
    for (final ratio in [1.0, 1.5, 2.0]) {
      final source = (await tester.runAsync(() => _source(ratio)))!;
      final controller = DropletSceneController();
      final stageKey = GlobalKey();
      final probeKey = GlobalKey();
      final background = RawImage(
        image: source,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.none,
      );
      ui.Image? retained;
      Widget host(
        Rect rect,
        DropletMaterial material, {
        bool explicit = false,
      }) => Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(devicePixelRatio: ratio),
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: stageKey,
              child: SizedBox.fromSize(
                size: _stage,
                child: DropletScene(
                  controller: controller,
                  pixelRatio: ratio,
                  background: background,
                  child: Builder(
                    key: probeKey,
                    builder: (context) => Stack(
                      children: [
                        Positioned.fromRect(
                          rect: rect,
                          child: DropletSurface(
                            material: material,
                            quality: DropletQuality.reference,
                            renderer: DropletRenderMode.explicit,
                            shape: _shape,
                            source: explicit
                                ? DropletImageSource(
                                    retained!,
                                    rect: Rect.fromLTRB(
                                      rect.left * ratio,
                                      rect.top * ratio,
                                      rect.right * ratio,
                                      rect.bottom * ratio,
                                    ),
                                  )
                                : null,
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
      );
      try {
        await tester.runAsync(
          () => DropletShaderPrograms.load(_edge, explicit: true),
        );
        final initial = const Offset(30, 40) & _body;
        await tester.pumpWidget(host(initial, _identity));
        for (var i = 0; i < 80 && controller.captureCount == 0; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
        }
        expect(controller.captureCount, 1);
        await tester.pumpAndSettle();
        final frame = DropletSceneFrame.maybeOf(probeKey.currentContext!)!
            .value!;
        retained = frame.image.clone();
        expect(retained.width, (_stage.width * ratio).round());
        expect(retained.height, (_stage.height * ratio).round());
        for (final material in [_identity, _edge]) {
          for (final shift in [
            Offset.zero,
            const Offset(.25, .75),
            const Offset(.5, .5),
            const Offset(.75, .25),
          ]) {
            final rect = initial.shift(shift);
            await tester.pumpWidget(host(rect, material));
            controller.invalidateGeometry();
            await tester.pumpAndSettle();
            final shared = await _capture(tester, stageKey, ratio);
            await tester.pumpWidget(host(rect, material, explicit: true));
            await tester.pumpAndSettle();
            final explicit = await _capture(tester, stageKey, ratio);
            final interior = <int>[];
            var exterior = 0, max = 0, sum = 0;
            final width = (_stage.width * ratio).round();
            final height = (_stage.height * ratio).round();
            final inner = RRect.fromRectAndRadius(
              rect.deflate(3),
              const Radius.circular(56.5),
            );
            final outer = RRect.fromRectAndRadius(
              rect.inflate(3),
              const Radius.circular(62.5),
            );
            for (var y = 0; y < height; y++) {
              for (var x = 0; x < width; x++) {
                final p = Offset((x + .5) / ratio, (y + .5) / ratio);
                final i = (y * width + x) * 4;
                for (var c = 0; c < 3; c++) {
                  final d = (shared[i + c] - explicit[i + c]).abs();
                  if (inner.contains(p)) {
                    interior.add(d);
                    sum += d;
                    if (d > max) max = d;
                  } else if (!outer.contains(p) && d > exterior) {
                    exterior = d;
                  }
                }
              }
            }
            interior.sort();
            final p95 = interior[(interior.length * .95).floor()];
            final mae = sum / interior.length;
            final label =
                'dpr=$ratio shift=$shift optical=${material == _edge}';
            debugPrint(
              'SCENE_FRACTIONAL $label mae=$mae p95=$p95 max=$max exterior=$exterior',
            );
            if (p95 > 1 || max > 1 || exterior > 1) {
              failures.add(
                '$label mae=$mae p95=$p95 max=$max exterior=$exterior',
              );
            }
            expect(
              controller.captureCount,
              1,
              reason: 'Retargeting geometry must not recapture the unchanged background.',
            );
          }
        }
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        retained?.dispose();
        source.dispose();
        controller.dispose();
      }
    }
    expect(
      failures,
      isEmpty,
      reason: 'Scene must reproduce the accepted explicit raster mapping.',
    );
  });
}
