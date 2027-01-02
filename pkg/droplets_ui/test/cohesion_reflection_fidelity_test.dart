import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Color, Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';

// Same tint as DropletMaterial.clear (31/255).
const _clear = Color(0x1FFFFFFF);
const _transparent = Color(0x00FFFFFF);
const _tinted = Color(0xFF155DFC);

typedef _Pixels = ({Uint8List bytes, int width, int height});

int _red(_Pixels image, int x, int y) => image.bytes[(y * image.width + x) * 4];

Future<ui.Image> _sourceImage(
  WidgetTester tester, {
  required int width,
  required int height,
  required bool contrast,
  required List<Rect> insets,
}) async {
  final result = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      ui.Paint()
        ..color = contrast
            ? const ui.Color(0xFFFF0000)
            : const ui.Color(0xFF000000),
    );
    if (contrast) {
      for (final rect in insets) {
        canvas.drawRect(rect, ui.Paint()..color = const ui.Color(0xFF000000));
      }
    }
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, height);
    } finally {
      picture.dispose();
    }
  });
  return result!;
}

Future<_Pixels> _renderShader(
  WidgetTester tester, {
  required String asset,
  required int width,
  required int height,
  required List<double> uniforms,
  required ui.Image source,
}) async {
  final result = await tester.runAsync(() async {
    final program = await ui.FragmentProgram.fromAsset(asset);
    final shader = program.fragmentShader();
    try {
      for (var i = 0; i < uniforms.length; i++) {
        shader.setFloat(i, uniforms[i]);
      }
      shader.setImageSampler(0, source);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        ui.Paint()..shader = shader,
      );
      final picture = recorder.endRecording();
      final image = await picture.toImage(width, height);
      picture.dispose();
      try {
        final data = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        return (
          bytes: Uint8List.fromList(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          ),
          width: width,
          height: height,
        );
      } finally {
        image.dispose();
      }
    } finally {
      shader.dispose();
    }
  });
  return result!;
}

typedef _Shape = ({
  Offset center,
  Size half,
  double radius,
  Color tint,
  bool ownLook,
});

Future<_Pixels> _renderCohesion(
  WidgetTester tester, {
  required List<_Shape> shapes,
  required Color activeTint,
  required bool contrast,
}) async {
  const width = 160, height = 80;
  var minX = double.infinity, minY = double.infinity;
  var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
  for (final shape in shapes) {
    minX = minX < shape.center.dx - shape.half.width
        ? minX
        : shape.center.dx - shape.half.width;
    minY = minY < shape.center.dy - shape.half.height
        ? minY
        : shape.center.dy - shape.half.height;
    maxX = maxX > shape.center.dx + shape.half.width
        ? maxX
        : shape.center.dx + shape.half.width;
    maxY = maxY > shape.center.dy + shape.half.height
        ? maxY
        : shape.center.dy + shape.half.height;
  }
  final source = await _sourceImage(
    tester,
    width: width,
    height: height,
    contrast: contrast,
    insets: [
      for (final shape in shapes)
        Rect.fromLTRB(
          shape.center.dx - shape.half.width + 2,
          shape.center.dy - shape.half.height + 3,
          shape.center.dx + shape.half.width - 2,
          shape.center.dy + shape.half.height - 3,
        ),
    ],
  );
  try {
    final f = <double>[
      width.toDouble(),
      height.toDouble(),
      0,
      0,
      1,
      1,
      (minX + maxX) / 2,
      (minY + maxY) / 2,
      (maxX - minX) / 2,
      (maxY - minY) / 2,
      shapes.length.toDouble(),
      6,
      0,
      32,
    ];
    for (var i = 0; i < 5; i++) {
      if (i < shapes.length) {
        final shape = shapes[i];
        f.addAll([
          shape.center.dx,
          shape.center.dy,
          shape.half.width,
          shape.half.height,
          shape.radius,
          shape.radius,
          shape.radius,
          shape.radius,
        ]);
      } else {
        f.addAll(List.filled(8, 0));
      }
    }
    f.addAll([
      1, 0.12, 0, 0, // optics: default edge refraction, no thickness override
      activeTint.r, activeTint.g, activeTint.b, activeTint.a,
      1, 1, 1, 0, // saturation, light, dpr, frostMix
      0, 0, 0, 0, // shadow
      1.6, 1, 0.35, 2.2, // bend curve/depth, clear center/edge blur
      1, 0, 0, 0, // frost edge, cursor direction/mix
    ]);
    for (var i = 0; i < 5; i++) {
      final tint = i < shapes.length ? shapes[i].tint : null;
      f.addAll(tint == null ? [0, 0, 0, -1] : [tint.r, tint.g, tint.b, tint.a]);
    }
    for (var field = 1; field < 4; field++) {
      for (var i = 0; i < 5; i++) {
        if (field == 3) {
          f.addAll([i < shapes.length && shapes[i].ownLook ? 1 : 0, 0, 0, 0]);
        } else {
          f.addAll([0, 0, 1, 0]);
        }
      }
    }
    f.addAll([0, 0, 0, 0, 0]); // rim colour and width
    return await _renderShader(
      tester,
      asset: 'packages/droplets_ui/shaders/cohesion_edge_clear.frag',
      width: width,
      height: height,
      uniforms: f,
      source: source,
    );
  } finally {
    source.dispose();
  }
}

Future<_Pixels> _renderSingleBodyReflection(
  WidgetTester tester, {
  required double reflection,
  required bool contrast,
}) async {
  const width = 120, height = 48;
  final source = await _sourceImage(
    tester,
    width: width,
    height: height,
    contrast: contrast,
    insets: [const Rect.fromLTRB(2, 3, 118, 45)],
  );
  try {
    final f = <double>[
      width.toDouble(), height.toDouble(), // input size
      width.toDouble(), height.toDouble(), // logical size
      0, 0, 1, 1, // source
      24, 24, 24, 24, // corners
      1, 0.12, 0, 0, // optics
      0, 1, 1, 1, // blurSigma, saturation, light, dpr
      _clear.r, _clear.g, _clear.b, _clear.a,
      1.6, 1, 0, 0, // bend curve/depth, frost mix, reserved
      32, 0, // taps, flip
      0, 0, 1, 0, // edge bend mode
      0.35, 2.2, 1, reflection, // clear blur, frost edge, reflection weight
      0, 0, 0, 0, // environment
    ];
    return await _renderShader(
      tester,
      asset: 'packages/droplets_ui/shaders/surface_edge_clear_reflection.frag',
      width: width,
      height: height,
      uniforms: f,
      source: source,
    );
  } finally {
    source.dispose();
  }
}

void main() {
  testWidgets(
    'member-mode clear cohesion matches single-body reflection at one tint weight',
    (tester) async {
      final shapes = <_Shape>[
        (
          center: const Offset(80, 40),
          half: const Size(60, 24),
          radius: 24,
          tint: _clear,
          ownLook: false,
        ),
      ];
      final fullContrast = await _renderSingleBodyReflection(
        tester,
        reflection: 1.0,
        contrast: true,
      );
      final fullFlat = await _renderSingleBodyReflection(
        tester,
        reflection: 1.0,
        contrast: false,
      );
      final expectedContrast = await _renderSingleBodyReflection(
        tester,
        reflection: 1 - _clear.a,
        contrast: true,
      );
      final expectedFlat = await _renderSingleBodyReflection(
        tester,
        reflection: 1 - _clear.a,
        contrast: false,
      );
      final fullDelta = _red(fullContrast, 60, 1) - _red(fullFlat, 60, 1);
      final expectedDelta =
          _red(expectedContrast, 60, 1) - _red(expectedFlat, 60, 1);
      expect(fullDelta, greaterThan(100));
      expect(expectedDelta, lessThan(fullDelta));
      expect(expectedDelta / fullDelta, closeTo(1 - _clear.a, 0.02));

      _Pixels? referenceContrast;
      for (final active in [_transparent, _clear, _tinted]) {
        final contrast = await _renderCohesion(
          tester,
          shapes: shapes,
          activeTint: active,
          contrast: true,
        );
        final flat = await _renderCohesion(
          tester,
          shapes: shapes,
          activeTint: active,
          contrast: false,
        );
        final delta = _red(contrast, 80, 17) - _red(flat, 80, 17);
        expect(delta, closeTo(expectedDelta, 1));
        referenceContrast ??= contrast;
        expect(
          contrast.bytes,
          referenceContrast.bytes,
          reason: 'Member-mode output must not depend on active moving tint.',
        );
      }
    },
  );

  testWidgets('opaque moving tint does not suppress clear neighbor mirror', (
    tester,
  ) async {
    final shapes = <_Shape>[
      (
        center: const Offset(42, 40),
        half: const Size(30, 24),
        radius: 24,
        tint: _clear,
        ownLook: false,
      ),
      (
        center: const Offset(118, 40),
        half: const Size(30, 24),
        radius: 24,
        tint: _tinted,
        ownLook: true,
      ),
    ];
    final expectedContrast = await _renderCohesion(
      tester,
      shapes: shapes,
      activeTint: _transparent,
      contrast: true,
    );
    final expectedFlat = await _renderCohesion(
      tester,
      shapes: shapes,
      activeTint: _transparent,
      contrast: false,
    );
    final expectedDelta =
        _red(expectedContrast, 42, 17) - _red(expectedFlat, 42, 17);
    expect(expectedDelta, greaterThan(100));

    for (final active in [_clear, _tinted]) {
      final contrast = await _renderCohesion(
        tester,
        shapes: shapes,
        activeTint: active,
        contrast: true,
      );
      final flat = await _renderCohesion(
        tester,
        shapes: shapes,
        activeTint: active,
        contrast: false,
      );
      expect(
        _red(contrast, 42, 17) - _red(flat, 42, 17),
        closeTo(expectedDelta, 1),
      );
      expect(
        contrast.bytes,
        expectedContrast.bytes,
        reason: 'Opaque moving member must not alter the shared field.',
      );
    }
  });

  testWidgets('opaque tinted member mirrors nothing', (tester) async {
    final shapes = <_Shape>[
      (
        center: const Offset(80, 40),
        half: const Size(60, 24),
        radius: 24,
        tint: _tinted,
        ownLook: false,
      ),
    ];
    final contrast = await _renderCohesion(
      tester,
      shapes: shapes,
      activeTint: _tinted,
      contrast: true,
    );
    final flat = await _renderCohesion(
      tester,
      shapes: shapes,
      activeTint: _tinted,
      contrast: false,
    );
    expect(_red(contrast, 80, 17), _red(flat, 80, 17));
    expect(_red(contrast, 80, 18), _red(flat, 80, 18));
  });
}
