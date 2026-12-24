import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

const _output = String.fromEnvironment('LIQUID_RESULT_DIR');
const _size = Size(320, 224);

Future<ui.Image> _source(double dpr) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(dpr);
  canvas.drawColor(const Color(0xff283c65), BlendMode.src);
  for (var x = 0; x < 320; x += 8) {
    canvas.drawRect(
      Rect.fromLTWH(x.toDouble(), 0, 4, 224),
      Paint()..color = const Color(0xfff5bf61),
    );
  }
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 320, 54),
    Paint()..color = const Color(0xffe03050),
  );
  canvas.drawRect(
    const Rect.fromLTWH(0, 170, 320, 54),
    Paint()..color = const Color(0xff30b0d0),
  );
  canvas.drawRect(
    const Rect.fromLTWH(70, 90, 60, 22),
    Paint()..color = const Color(0xff00ff60),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      (_size.width * dpr).round(),
      (_size.height * dpr).round(),
    );
  } finally {
    picture.dispose();
  }
}

Future<ByteData> _pixels(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('inspect actual shader filter coordinates and capture extent', (
    tester,
  ) async {
    if (!LiquidCapabilities.supportsBackdrop) {
      markTestSkipped('Engine does not support shader filters');
      return;
    }
    final program = (await tester.runAsync(
      () => ui.FragmentProgram.fromAsset('shaders/live_mapping.frag'),
    ))!;
    final reports = <Map<String, Object?>>[];
    for (final dpr in [1.0, 2.0]) {
      tester.view.devicePixelRatio = dpr;
      tester.view.physicalSize = Size(640 * dpr, 480 * dpr);
      final source = (await tester.runAsync(() => _source(dpr)))!;
      try {
        for (final bounds in [
          const Rect.fromLTWH(50, 52, 220, 120),
          const Rect.fromLTWH(24, 84, 180, 72),
        ]) {
          final results = <String, Object?>{
            'dpr': dpr,
            'bounds': bounds.toString(),
          };
          for (var mode = 0; mode < 3; mode++) {
            final shader = program.fragmentShader()
              ..setFloat(2, mode.toDouble());
            final key = GlobalKey();
            try {
              await tester.pumpWidget(
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Center(
                    child: RepaintBoundary(
                      key: key,
                      child: SizedBox.fromSize(
                        size: _size,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            RawImage(
                              image: source,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.none,
                            ),
                            Positioned.fromRect(
                              rect: bounds,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: BackdropFilter(
                                  filter: ui.ImageFilter.shader(
                                    shader,
                                    filterQuality: FilterQuality.low,
                                  ),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
              await tester.pumpAndSettle();
              final image = (await tester.runAsync(
                () =>
                    (key.currentContext!.findRenderObject()!
                            as RenderRepaintBoundary)
                        .toImage(pixelRatio: dpr),
              ))!;
              try {
                final result = (await tester.runAsync(() async {
                  final raw = await _pixels(image);
                  final baseline = await _pixels(source);
                  List<int> rgb(double x, double y) {
                    final i =
                        ((y * dpr).floor() * image.width + (x * dpr).floor()) *
                        4;
                    return [for (var c = 0; c < 3; c++) raw.getUint8(i + c)];
                  }

                  var sum = 0, n = 0;
                  for (
                    var y = ((bounds.top + 25) * dpr).ceil();
                    y < ((bounds.bottom - 25) * dpr).floor();
                    y++
                  ) {
                    for (
                      var x = ((bounds.left + 25) * dpr).ceil();
                      x < ((bounds.right - 25) * dpr).floor();
                      x++
                    ) {
                      for (var c = 0; c < 3; c++) {
                        final i = (y * image.width + x) * 4 + c;
                        sum += (raw.getUint8(i) - baseline.getUint8(i)).abs();
                        n++;
                      }
                    }
                  }
                  if (_output.isNotEmpty) {
                    await Directory(_output).create(recursive: true);
                    final png = (await image.toByteData(
                      format: ui.ImageByteFormat.png,
                    ))!;
                    await File(
                      '$_output/mapping-${dpr.toInt()}-${bounds.width.toInt()}-$mode.png',
                    ).writeAsBytes(
                      png.buffer.asUint8List(
                        png.offsetInBytes,
                        png.lengthInBytes,
                      ),
                    );
                  }
                  return {
                    'center': rgb(bounds.center.dx, bounds.center.dy),
                    'nearLeft': rgb(bounds.left + 25, bounds.center.dy),
                    'nearTop': rgb(bounds.center.dx, bounds.top + 25),
                    'identityInteriorMae': sum / n,
                  };
                }))!;
                results['mode$mode'] = result;
              } finally {
                image.dispose();
              }
            } finally {
              await tester.pumpWidget(const SizedBox());
              shader.dispose();
            }
          }
          reports.add(results);
          debugPrint('LIVE_MAPPING $results');
        }
      } finally {
        source.dispose();
      }
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    if (_output.isNotEmpty) {
      await File('$_output/live-mapping.json')
          .writeAsString(const JsonEncoder.withIndent('  ').convert(reports));
    }
  });
}
