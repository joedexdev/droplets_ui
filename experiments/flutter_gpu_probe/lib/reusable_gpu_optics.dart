import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_gpu/gpu.dart' as gpu;

/// Isolated experiment for immutable GPU resource reuse on Flutter 3.50.
///
/// Input textures are retained through the documented fromImage shared-storage
/// contract. Pipeline and vertex buffer are immutable. Command buffers,
/// uniforms and output textures remain per draw: a published ui.Image can
/// still be referenced by the compositor after command completion.
final class ReusableGpuOptics {
  ReusableGpuOptics(gpu.ShaderLibrary library)
    : _context = gpu.gpuContext,
      _fragment = library['OpticsFragment']! {
    _pipeline = _context.createRenderPipeline(
      library['OpticsVertex']!,
      _fragment,
    );
    _vertices = _context.createDeviceBufferWithCopy(
      ByteData.sublistView(_quad),
    );
  }

  final gpu.GpuContext _context;
  final gpu.Shader _fragment;
  late final gpu.RenderPipeline _pipeline;
  late final gpu.DeviceBuffer _vertices;
  gpu.Texture? _input;
  bool _busy = false;
  bool _failed = false;
  bool _closed = false;

  static final _quad = Float32List.fromList([
    -1,
    1,
    0,
    0,
    -1,
    -1,
    0,
    1,
    1,
    1,
    1,
    0,
    1,
    1,
    1,
    0,
    -1,
    -1,
    0,
    1,
    1,
    -1,
    1,
    1,
  ]);

  void _checkIdle() {
    if (_closed || _failed || _busy) {
      throw StateError('GPU adapter is closed, failed or busy');
    }
  }

  /// Source must come from asynchronous toImage or another compatible GPU
  /// image. The original image handle may be disposed after successful import;
  /// the retained texture shares native storage independently.
  void setSource(ui.Image source) {
    _checkIdle();
    final next = gpu.Texture.fromImage(_context, source);
    if (!next.enableShaderReadUsage) {
      throw StateError('Input is not shader-readable');
    }
    _input = next;
  }

  Future<ui.Image> draw({
    required double center,
    double refraction = 24,
    double dispersion = .7,
  }) async {
    _checkIdle();
    final input = _input ?? (throw StateError('No source texture'));
    if (!center.isFinite ||
        center < 0 ||
        center > 1 ||
        !refraction.isFinite ||
        !dispersion.isFinite) {
      throw ArgumentError('Invalid optical parameters');
    }

    _busy = true;
    try {
      final target = _context.createTexture(
        gpu.StorageMode.devicePrivate,
        input.width,
        input.height,
      );
      final params = Float32List.fromList([
        input.width.toDouble(),
        input.height.toDouble(),
        center,
        refraction,
        dispersion,
        0,
        0,
        0,
      ]);
      // Fresh uniform allocation intentionally avoids a backend-dependent
      // mutable buffer hazard. Only immutable resources are reused.
      final uniforms = _context.createDeviceBufferWithCopy(
        ByteData.sublistView(params),
      );
      final commands = _context.createCommandBuffer();
      final pass = commands.createRenderPass(
        gpu.RenderTarget.singleColor(gpu.ColorAttachment(texture: target)),
      );
      pass
        ..bindPipeline(_pipeline)
        ..bindVertexBuffer(
          gpu.BufferView(
            _vertices,
            offsetInBytes: 0,
            lengthInBytes: _quad.lengthInBytes,
          ),
        )
        ..bindUniform(
          _fragment.getUniformSlot('Params'),
          gpu.BufferView(
            uniforms,
            offsetInBytes: 0,
            lengthInBytes: params.lengthInBytes,
          ),
        )
        ..bindTexture(
          _fragment.getUniformSlot('uInput'),
          input,
          sampler: gpu.SamplerOptions(
            minFilter: gpu.MinMagFilter.nearest,
            magFilter: gpu.MinMagFilter.nearest,
          ),
        )
        ..draw(6);
      final complete = Completer<bool>();
      commands.submit(completionCallback: complete.complete);
      if (!await complete.future.timeout(const Duration(seconds: 10))) {
        throw StateError('GPU command failed');
      }
      return target.asImage();
    } catch (_) {
      // After a timeout/failure we cannot infer that no commands are pending.
      // Disable reuse and let engine-owned wrappers retire naturally.
      _failed = true;
      rethrow;
    } finally {
      _busy = false;
    }
  }

  /// Retained wrappers are engine-owned. No native disposal API is exposed.
  /// Published images remain the caller's responsibility.
  void close() {
    if (_busy) throw StateError('Cannot close while drawing');
    _closed = true;
    _input = null;
  }
}
