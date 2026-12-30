import 'dart:ui' as ui;

import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_merged_surface.dart';
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';
import 'package:droplets_ui/src/foundation/droplet_source.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _geometry = DropletMergedGeometry(
  body: Rect.fromLTWH(20, 20, 60, 40),
  corners: BorderRadius.all(Radius.circular(12)),
  circleCenter: Offset(80, 40),
  circleRadius: 10,
  smoothness: 4,
);
Future<ui.Image> _source(Color color) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(color, BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(100, 80);
  } finally {
    picture.dispose();
  }
}

Widget _host(
  ui.Image image,
  GlobalKey key, {
  DropletMaterial material = DropletMaterial.clear,
}) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(
    child: RepaintBoundary(
      key: key,
      child: SizedBox(
        width: 100,
        height: 80,
        child: DropletMergedSurface(
          outputSize: const Size(100, 80),
          geometry: _geometry,
          source: DropletImageSource(image),
          material: material,
        ),
      ),
    ),
  ),
);
void main() {
  test('merged union bounds include the circle and smooth band', () {
    expect(_geometry.bounds, const Rect.fromLTRB(19, 19, 91, 61));
    expect(DropletMergedShadow.none.opacity, 0);
  });
  testWidgets(
    'merged shader keeps transparent exterior and owns source clones',
    (tester) async {
      await tester.runAsync(
        () => DropletShaderPrograms.loadAsset(
          'packages/droplets_ui/shaders/merged_edge.frag',
        ),
      );
      final source = await tester.runAsync(
        () => _source(const Color(0xff36965a)),
      );
      final key = GlobalKey();
      await tester.pumpWidget(_host(source!, key));
      source.dispose();
      await tester.pumpAndSettle();
      Future<void> checkPixels({required bool green}) async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final output = await tester.runAsync(
          () => boundary.toImage(pixelRatio: 1),
        );
        final data = await tester.runAsync(() => output!.toByteData());
        expect(data!.getUint8((2 * 100 + 2) * 4 + 3), 0);
        expect(data.getUint8((40 * 100 + 50) * 4 + 3), greaterThan(240));
        final center = (40 * 100 + 50) * 4;
        final red = data.getUint8(center),
            greenChannel = data.getUint8(center + 1);
        expect(
          green ? greenChannel - red : red - greenChannel,
          greaterThan(20),
        );
        output!.dispose();
      }

      await checkPixels(green: true);
      final next = await tester.runAsync(
        () => _source(const Color(0xffb83d53)),
      );
      await tester.pumpWidget(_host(next!, key));
      next.dispose();
      await tester.pumpAndSettle();
      await checkPixels(green: false);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'merged surface rejects unsupported frosted material explicitly',
    (tester) async {
      final source = await tester.runAsync(
        () => _source(const Color(0xff36965a)),
      );
      await tester.pumpWidget(
        _host(source!, GlobalKey(), material: DropletMaterial.frosted),
      );
      expect(tester.takeException(), isArgumentError);
      await tester.pumpWidget(const SizedBox.shrink());
      source.dispose();
    },
  );
}
