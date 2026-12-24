import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_gpu/gpu.dart' as gpu;
import 'package:vector_math/vector_math.dart' as vm;

void main() => runApp(const MyApp());

/// Synthetic image only. Readback belongs to this experiment, never production.
Future<Map<String, Object>> probe() async {
  final context = gpu.gpuContext;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(const Color(0xFFFF0000), BlendMode.src);
  canvas.drawRect(
    const Rect.fromLTWH(0, 8, 16, 8),
    Paint()..color = const Color(0xFF00FF00),
  );
  final picture = recorder.endRecording();
  final source = await picture.toImage(16, 16);
  picture.dispose();
  ui.Image? roundtrip;
  ui.Image? targetImage;
  try {
    final imported = gpu.Texture.fromImage(context, source);
    roundtrip = imported.asImage();
    final expected = await source.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    final actual = await roundtrip.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (actual == null || expected == null) {
      throw StateError('Missing image bytes');
    }
    if (actual.lengthInBytes != expected.lengthInBytes) {
      throw StateError('Unexpected byte length');
    }
    for (var i = 0; i < expected.lengthInBytes; i++) {
      if (expected.getUint8(i) != actual.getUint8(i)) {
        throw StateError('Round-trip mismatch at byte $i');
      }
    }

    final target = context.createTexture(gpu.StorageMode.devicePrivate, 16, 16);
    final commands = context.createCommandBuffer();
    commands.createRenderPass(
      gpu.RenderTarget.singleColor(
        gpu.ColorAttachment(
          texture: target,
          clearValue: vm.Vector4(0, 0, 1, 1),
        ),
      ),
    );
    final completion = Completer<bool>();
    commands.submit(completionCallback: completion.complete);
    if (!await completion.future.timeout(const Duration(seconds: 10))) {
      throw StateError('GPU command did not complete successfully');
    }
    targetImage = target.asImage();
    final bytes = await targetImage.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (bytes == null) throw StateError('Missing GPU output');
    for (var i = 0; i < bytes.lengthInBytes; i += 4) {
      if (bytes.getUint8(i) != 0 ||
          bytes.getUint8(i + 1) != 0 ||
          bytes.getUint8(i + 2) != 255 ||
          bytes.getUint8(i + 3) != 255) {
        throw StateError(
          'GPU render target did not contain expected blue at byte $i',
        );
      }
    }
    return {
      'shaderFilterSupported': ui.ImageFilter.isShaderFilterSupported,
      'importedSize': '${imported.width}x${imported.height}',
      'roundtrip': 'byte-exact',
      'renderTarget': 'blue clear verified',
    };
  } finally {
    targetImage?.dispose();
    roundtrip?.dispose();
    source.dispose();
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  String result = 'Running native texture probe…';
  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final value = await probe();
      debugPrint('GPU_PROBE: $value');
      if (mounted) setState(() => result = value.toString());
    } catch (error) {
      debugPrint('GPU_PROBE_FAILED: $error');
      if (mounted) setState(() => result = 'GPU probe failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: const Color(0xFF182335),
      child: Center(
        child: Text(
          result,
          style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 20),
        ),
      ),
    ),
  );
}
