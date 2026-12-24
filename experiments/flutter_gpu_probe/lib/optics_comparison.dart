import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_gpu/gpu.dart' as gpu;

const width = 512;
const height = 288;

Future<ui.Image> createFixture() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint();
  const colors = [
    ui.Color(0xFFCF3C35),
    ui.Color(0xFF168A80),
    ui.Color(0xFF4846A6),
    ui.Color(0xFFF5AA2D),
  ];
  for (var y = 0; y < 2; y++) {
    for (var x = 0; x < 2; x++) {
      canvas.drawRect(
        ui.Rect.fromLTWH(x * width / 2, y * height / 2, width / 2, height / 2),
        paint..color = colors[y * 2 + x],
      );
    }
  }
  for (var x = 8.0; x < width; x += 16) {
    canvas.drawRect(
      ui.Rect.fromLTWH(x, 0, 2, height.toDouble()),
      paint..color = const ui.Color(0xFFFFFFFF),
    );
  }
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

Future<ui.Image> runtimeOptics(
  ui.FragmentProgram program,
  ui.Image source,
  bool flip,
) async {
  final shader = program.fragmentShader()
    ..setFloat(0, width.toDouble())
    ..setFloat(1, height.toDouble())
    ..setFloat(2, 0.5)
    ..setFloat(3, 24)
    ..setFloat(4, 0.7)
    ..setFloat(5, flip ? 1 : 0)
    ..setImageSampler(0, source);
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    const ui.Rect.fromLTWH(0, 0, 512, 288),
    ui.Paint()..shader = shader,
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
    shader.dispose();
  }
}

Future<ui.Image> gpuOptics(
  gpu.ShaderLibrary library,
  ui.Image source, {
  required bool flip,
  required bool flipOutput,
  required bool linear,
}) async {
  final context = gpu.gpuContext;
  final input = gpu.Texture.fromImage(context, source);
  final target = context.createTexture(
    gpu.StorageMode.devicePrivate,
    width,
    height,
  );
  final vertex = library['OpticsVertex']!;
  final fragment = library['OpticsFragment']!;
  final pipeline = context.createRenderPipeline(vertex, fragment);
  final top = flipOutput ? 1.0 : 0.0;
  final bottom = 1 - top;
  final vertices = Float32List.fromList([
    -1,
    1,
    0,
    top,
    -1,
    -1,
    0,
    bottom,
    1,
    1,
    1,
    top,
    1,
    1,
    1,
    top,
    -1,
    -1,
    0,
    bottom,
    1,
    -1,
    1,
    bottom,
  ]);
  final vertexBuffer = context.createDeviceBufferWithCopy(
    ByteData.sublistView(vertices),
  );
  final params = Float32List.fromList([
    width.toDouble(),
    height.toDouble(),
    0.5,
    24,
    0.7,
    flip ? 1 : 0,
    0,
    0,
  ]);
  final paramBuffer = context.createDeviceBufferWithCopy(
    ByteData.sublistView(params),
  );
  final commands = context.createCommandBuffer();
  final pass = commands.createRenderPass(
    gpu.RenderTarget.singleColor(gpu.ColorAttachment(texture: target)),
  );
  pass
    ..bindPipeline(pipeline)
    ..bindVertexBuffer(
      gpu.BufferView(
        vertexBuffer,
        offsetInBytes: 0,
        lengthInBytes: vertices.lengthInBytes,
      ),
    )
    ..bindUniform(
      fragment.getUniformSlot('Params'),
      gpu.BufferView(
        paramBuffer,
        offsetInBytes: 0,
        lengthInBytes: params.lengthInBytes,
      ),
    )
    ..bindTexture(
      fragment.getUniformSlot('uInput'),
      input,
      sampler: gpu.SamplerOptions(
        minFilter: linear ? gpu.MinMagFilter.linear : gpu.MinMagFilter.nearest,
        magFilter: linear ? gpu.MinMagFilter.linear : gpu.MinMagFilter.nearest,
      ),
    )
    ..draw(6);
  final complete = Completer<bool>();
  commands.submit(completionCallback: complete.complete);
  if (!await complete.future.timeout(const Duration(seconds: 10))) {
    throw StateError('GPU optical draw failed');
  }
  return target.asImage();
}

Future<ByteData> rgba(ui.Image image) async =>
    (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;

bool sameCorners(ByteData a, ByteData b) {
  for (final (x, y) in [(20, 20), (490, 20), (20, 260), (490, 260)]) {
    final offset = (y * width + x) * 4;
    for (var c = 0; c < 4; c++) {
      if ((a.getUint8(offset + c) - b.getUint8(offset + c)).abs() > 3) {
        return false;
      }
    }
  }
  return true;
}

({double mae, int p95}) errorMetrics(ByteData a, ByteData b) {
  final histogram = List<int>.filled(256, 0);
  var sum = 0;
  var count = 0;
  for (var y = 75; y < 213; y++) {
    for (var x = 130; x < 382; x++) {
      final offset = (y * width + x) * 4;
      for (var c = 0; c < 3; c++) {
        final error = (a.getUint8(offset + c) - b.getUint8(offset + c)).abs();
        sum += error;
        count++;
        histogram[error]++;
      }
    }
  }
  var cumulative = 0;
  var p95 = 255;
  for (var i = 0; i < histogram.length; i++) {
    cumulative += histogram[i];
    if (cumulative >= count * 0.95) {
      p95 = i;
      break;
    }
  }
  return (mae: sum / count, p95: p95);
}

/// Only adapter orientation and sampling mode are varied. The optical code,
/// fixture, dimensions and material parameters are identical.
Future<Map<String, Object>> compareOptics() async {
  final source = await createFixture();
  try {
    final baseline = await rgba(source);
    final runtime = await ui.FragmentProgram.fromAsset(
      'shaders/runtime_optics.frag',
    );
    final library = (await gpu.ShaderLibrary.fromAsset(
      'shaders/optics.shaderbundle',
    ))!;
    ByteData? reference;
    bool? runtimeFlip;
    for (final flip in [false, true]) {
      final image = await runtimeOptics(runtime, source, flip);
      try {
        final data = await rgba(image);
        if (sameCorners(baseline, data) &&
            errorMetrics(baseline, data).mae > 0.1) {
          reference = data;
          runtimeFlip = flip;
          break;
        }
      } finally {
        image.dispose();
      }
    }
    if (reference == null) {
      throw StateError(
        'Runtime optical reference did not pass orientation and distortion checks',
      );
    }
    Map<String, Object>? best;
    for (final outputFlip in [false, true]) {
      for (final inputFlip in [false, true]) {
        for (final linear in [false, true]) {
          final output = await gpuOptics(
            library,
            source,
            flip: inputFlip,
            flipOutput: outputFlip,
            linear: linear,
          );
          try {
            final data = await rgba(output);
            if (!sameCorners(baseline, data)) continue;
            final error = errorMetrics(reference, data);
            if (best == null || error.mae < (best['mae']! as double)) {
              best = {
                'mae': error.mae,
                'p95': error.p95,
                'inputFlip': inputFlip,
                'outputFlip': outputFlip,
                'linear': linear,
                'runtimeFlip': runtimeFlip!,
              };
            }
          } finally {
            output.dispose();
          }
        }
      }
    }
    if (best == null) throw StateError('No correctly oriented GPU output');
    return best;
  } finally {
    source.dispose();
  }
}
