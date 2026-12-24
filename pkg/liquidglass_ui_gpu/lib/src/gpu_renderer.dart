import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_gpu/gpu.dart' as gpu;
import 'package:liquidglass_ui/liquidglass_ui.dart';

import 'generated_surface_binding.dart';

/// Explicit-source, offscreen experimental transport for the full production
/// optical shader. This is deliberately not a LiquidRenderMode or a fallback.
final class LiquidGpuRenderer {
  LiquidGpuRenderer._(gpu.ShaderLibrary library)
    : _context = gpu.gpuContext,
      _fragment = library['SurfaceFragment']! {
    _pipeline = _context.createRenderPipeline(
      library['SurfaceVertex']!,
      _fragment,
    );
    _vertices = _context.createDeviceBufferWithCopy(
      ByteData.sublistView(_quad),
    );
  }

  static Future<gpu.ShaderLibrary>? _library;

  static Future<gpu.ShaderLibrary> _loadLibrary() async {
    final library = await gpu.ShaderLibrary.fromAsset(
      'packages/liquidglass_ui_gpu/shaders/production.shaderbundle',
    ).timeout(const Duration(seconds: 15));
    if (library == null) throw StateError('GPU shader bundle missing');
    return library;
  }

  /// Performs a real engine context/pipeline probe. An unsupported or disabled
  /// backend throws; callers must not infer GPU support from platform alone.
  static Future<LiquidGpuRenderer> load() async {
    final future = _library ??= _loadLibrary();
    try {
      return LiquidGpuRenderer._(await future);
    } catch (_) {
      if (identical(_library, future)) _library = null;
      rethrow;
    }
  }

  final gpu.GpuContext _context;
  final gpu.Shader _fragment;
  late final gpu.RenderPipeline _pipeline;
  late final gpu.DeviceBuffer _vertices;
  ui.Image? _source;
  gpu.Texture? _texture;
  bool _busy = false, _failed = false, _closed = false;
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
    if (_busy || _failed || _closed) {
      throw StateError('GPU candidate is busy, failed or closed');
    }
  }

  /// Import once per source generation. The GPU wrapper and retained image
  /// independently keep the immutable source storage alive.
  void setSource(ui.Image image) {
    _checkIdle();
    final texture = gpu.Texture.fromImage(_context, image);
    if (!texture.enableShaderReadUsage || texture.sampleCount != 1) {
      throw UnsupportedError(
        'Source must be a sampleable single-sample texture',
      );
    }
    final retained = image.clone();
    _source?.dispose();
    _source = retained;
    _texture = texture;
  }

  static BorderRadius _radii(ShapeBorder shape, TextDirection direction) {
    if (shape is StadiumBorder) return BorderRadius.circular(100000);
    if (shape is! RoundedRectangleBorder) {
      throw UnsupportedError(
        'Only production rounded/stadium profiles supported',
      );
    }
    final radii = shape.borderRadius.resolve(direction);
    if ([
      radii.topLeft,
      radii.topRight,
      radii.bottomRight,
      radii.bottomLeft,
    ].any((r) => r.x != r.y || !r.x.isFinite || r.x < 0)) {
      throw UnsupportedError('Non-circular corner geometry unsupported');
    }
    return radii;
  }

  // Bound dimensions before converting to machine integers or multiplying.
  // Otherwise huge finite extents can overflow the integer area check.
  static bool _validExtent(double width, double height) =>
      width.isFinite &&
      height.isFinite &&
      width >= 1 - 1e-6 &&
      height >= 1 - 1e-6 &&
      width <= 4000000 + 1e-6 &&
      height <= 4000000 + 1e-6 &&
      (width - width.roundToDouble()).abs() <= 1e-6 &&
      (height - height.roundToDouble()).abs() <= 1e-6 &&
      width.roundToDouble() * height.roundToDouble() <= 4000000;

  /// Geometry/material eligibility only, not a hardware capability probe.
  static bool supportsRequest({
    required ui.Image source,
    required Rect region,
    required Size size,
    required double dpr,
    required ShapeBorder shape,
    required LiquidMaterial material,
    TextDirection direction = TextDirection.ltr,
  }) {
    if (material.isSolid ||
        material.optics.pressLight != null ||
        !size.isFinite ||
        size.isEmpty ||
        !dpr.isFinite ||
        dpr <= 0 ||
        !LiquidImageSource(source, rect: region).isValid) {
      return false;
    }
    final w = size.width * dpr, h = size.height * dpr;
    if (!_validExtent(w, h)) {
      return false;
    }
    try {
      _radii(shape, direction);
      return true;
    } on UnsupportedError {
      return false;
    }
  }

  /// Caller owns the returned image. [region] is in input texture pixels.
  /// [size] and corner radii are logical pixels; use exact integer physical
  /// extents for this initial candidate. Caller must clip to the same shape
  /// and position foreground content above the output.
  Future<ui.Image> render({
    required Rect region,
    required Size size,
    required double dpr,
    required ShapeBorder shape,
    required LiquidMaterial material,
    required LiquidQuality quality,
    TextDirection direction = TextDirection.ltr,
  }) async {
    _checkIdle();
    final source = _source ?? (throw StateError('Set source first'));
    final input = _texture!;
    if (material.isSolid) {
      throw UnsupportedError('Solid material needs no GPU optics');
    }
    if (material.optics.pressLight != null) {
      throw UnsupportedError(
        'Press-light profile requires the portable renderer',
      );
    }
    if (!LiquidImageSource(source, rect: region).isValid ||
        !size.isFinite ||
        size.isEmpty ||
        !dpr.isFinite ||
        dpr <= 0) {
      throw ArgumentError('Invalid explicit source mapping or output geometry');
    }
    final physicalW = size.width * dpr;
    final physicalH = size.height * dpr;
    if (!_validExtent(physicalW, physicalH)) {
      throw UnsupportedError(
        'Only integral output extents within 4M pixels supported',
      );
    }
    final radii = _radii(shape, direction);
    final taps = switch (quality) {
      LiquidQuality.efficient => 12.0,
      LiquidQuality.balanced => 24.0,
      _ => 32.0,
    };
    final params = packSurface(
      material,
      radii,
      dpr,
      taps,
      image: source,
      region: region,
      size: size,
    );
    if (params.any((v) => !v.isFinite)) {
      throw ArgumentError('Nonfinite material');
    }
    _busy = true;
    try {
      final target = _context.createTexture(
        gpu.StorageMode.devicePrivate,
        physicalW.round(),
        physicalH.round(),
      );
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
            minFilter: gpu.MinMagFilter.linear,
            magFilter: gpu.MinMagFilter.linear,
          ),
        )
        ..draw(6);
      final completed = Completer<bool>();
      commands.submit(
        completionCallback: (success) {
          // Native error reporting can race a synchronous submit failure.
          // Ignore a redundant completion instead of throwing asynchronously.
          if (!completed.isCompleted) completed.complete(success);
        },
      );
      if (!await completed.future.timeout(const Duration(seconds: 10))) {
        throw StateError('GPU surface command failed');
      }
      return target.asImage();
    } catch (_) {
      _failed = true;
      rethrow;
    } finally {
      _busy = false;
    }
  }

  void close() {
    if (_busy) throw StateError('Cannot close while drawing');
    _closed = true;
    _source?.dispose();
    _source = null;
    _texture = null;
  }
}

/// Same shape clip and Flutter child composition as a standalone production
/// LiquidSurface, but consuming an already completed explicit GPU frame.
/// No asynchronous request or automatic renderer selection occurs here.
class LiquidGpuFrame extends StatelessWidget {
  const LiquidGpuFrame({
    super.key,
    required this.image,
    required this.shape,
    required this.child,
  });

  final ui.Image image;
  final ShapeBorder shape;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: ShapeBorderClipper(
      shape: shape,
      textDirection: Directionality.of(context),
    ),
    child: Stack(
      fit: StackFit.expand,
      children: [
        RawImage(
          image: image,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.low,
        ),
        child,
      ],
    ),
  );
}
