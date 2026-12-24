import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui_example/main.dart';

const width = 512;
const height = 288;

Future<ui.Image> fixture() async {
  final recorder = ui.PictureRecorder();
  paintFixture(Canvas(recorder), const Size(512, 288));
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

Future<ByteData> pixels(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

List<int> pixel(ByteData data, int x, int y) =>
    List.generate(4, (channel) => data.getUint8((y * width + x) * 4 + channel));

void configure(ui.FragmentShader shader, {required bool flip}) {
  shader
    ..setFloat(0, width.toDouble())
    ..setFloat(1, height.toDouble())
    ..setFloat(2, 0.5)
    ..setFloat(3, 24)
    ..setFloat(4, 0.7)
    ..setFloat(5, flip ? 1 : 0);
}

bool correctCorners(ByteData expected, ByteData actual) {
  for (final (x, y) in [(20, 20), (490, 20), (20, 260), (490, 260)]) {
    final a = pixel(expected, x, y);
    final b = pixel(actual, x, y);
    for (var i = 0; i < 4; i++) {
      if ((a[i] - b[i]).abs() > 3) return false;
    }
  }
  return true;
}

int changedLensPixels(ByteData expected, ByteData actual) {
  var count = 0;
  for (var y = 90; y < 198; y++) {
    for (var x = 140; x < 372; x++) {
      final a = pixel(expected, x, y);
      final b = pixel(actual, x, y);
      if ((a[0] - b[0]).abs() > 12 ||
          (a[1] - b[1]).abs() > 12 ||
          (a[2] - b[2]).abs() > 12) {
        count++;
      }
    }
  }
  return count;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('explicit runtime shader preserves orientation and bends input', (
    tester,
  ) async {
    final result = await tester.runAsync(() async {
      final source = await fixture();
      final program = await ui.FragmentProgram.fromAsset('shaders/optics.frag');
      try {
        final expected = await pixels(source);
        for (final flip in [false, true]) {
          final shader = program.fragmentShader();
          configure(shader, flip: flip);
          shader.setImageSampler(0, source);
          final recorder = ui.PictureRecorder();
          Canvas(recorder).drawRect(
            const Rect.fromLTWH(0, 0, 512, 288),
            Paint()..shader = shader,
          );
          final picture = recorder.endRecording();
          final output = await picture.toImage(width, height);
          try {
            final actual = await pixels(output);
            final changed = changedLensPixels(expected, actual);
            if (correctCorners(expected, actual) && changed > 100) {
              debugPrint('OPTICS_EXPLICIT flip=$flip changed=$changed');
              return true;
            }
          } finally {
            output.dispose();
            picture.dispose();
            shader.dispose();
          }
        }
        return false;
      } finally {
        source.dispose();
      }
    });
    expect(result, true);
  });

  testWidgets('engine-bound backdrop input bends real painted content', (
    tester,
  ) async {
    if (!ui.ImageFilter.isShaderFilterSupported) {
      markTestSkipped('ImageFilter.shader unsupported on actual backend');
      return;
    }
    final program = await tester.runAsync(
      () => ui.FragmentProgram.fromAsset('shaders/optics.frag'),
    );
    final key = GlobalKey();
    final source = await tester.runAsync(fixture);
    final expected = await tester.runAsync(() => pixels(source!));
    var passed = false;
    try {
      for (final flip in [false, true]) {
        final shader = program!.fragmentShader();
        configure(shader, flip: flip);
        try {
          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: RepaintBoundary(
                  key: key,
                  child: SizedBox(
                    width: 512,
                    height: 288,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(painter: const FixturePainter()),
                        ClipRect(
                          child: BackdropFilter(
                            filter: ui.ImageFilter.shader(shader),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final output = await tester.runAsync(() => boundary.toImage());
          try {
            final actual = await tester.runAsync(() => pixels(output!));
            final changed = changedLensPixels(expected!, actual!);
            if (correctCorners(expected, actual) && changed > 100) {
              debugPrint('OPTICS_BACKDROP flip=$flip changed=$changed');
              passed = true;
            }
          } finally {
            output?.dispose();
          }
        } finally {
          await tester.pumpWidget(const SizedBox());
          shader.dispose();
        }
        if (passed) break;
      }
    } finally {
      source?.dispose();
    }
    expect(passed, true);
  });
}
