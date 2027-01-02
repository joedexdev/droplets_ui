import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_gpu/gpu.dart' as gpu;
import 'package:droplets_ui/droplets_ui.dart';

// The opt-in companion uses the portable package's exact program selection.
// ignore: implementation_imports
import 'package:droplets_ui/src/foundation/droplet_shader_programs.dart';

import 'atlas_layout.dart';
import 'generated_surface_binding.dart';
import 'gpu_blur_kernel.dart';

typedef DropletGpuLensRequest = ({
  Rect region,
  Size size,
  ShapeBorder shape,
  DropletMaterial material,
  DropletQuality quality,
  TextDirection direction,
  Rect? viewportClamp,
});

typedef _Atlas = ({ui.Image image, List<Rect> tiles});

typedef _RetainedLensKey = ({
  Rect region,
  Size size,
  BorderRadius radii,
  DropletMaterial material,
  DropletQuality quality,
  Rect? viewportClamp,
});

typedef _BlurKey = (
  int left,
  int top,
  int right,
  int bottom,
  double sigmaX,
  double sigmaY,
  double gamma,
);

final class _Program {
  _Program(this.name, this.fragment, this.pipeline)
    : input = fragment.getUniformSlot('uInput'),
      blurred = fragment.getUniformSlot('uBlurred'),
      params = fragment.getUniformSlot('Params');

  final String name;
  final gpu.Shader fragment;
  final gpu.RenderPipeline pipeline;
  final gpu.UniformSlot input;
  final gpu.UniformSlot blurred;
  final gpu.UniformSlot params;
}

final class _BlurProgram {
  _BlurProgram(gpu.ShaderLibrary shaders, gpu.GpuContext context)
    : fragment = shaders['BlurPrefilter']!,
      pipeline = context.createRenderPipeline(
        shaders['SurfaceVertex']!,
        shaders['BlurPrefilter']!,
      ) {
    tex = fragment.getUniformSlot('uTex');
    params = fragment.getUniformSlot('BlurParams');
  }

  final gpu.Shader fragment;
  final gpu.RenderPipeline pipeline;
  late final gpu.UniformSlot tex;
  late final gpu.UniformSlot params;
}

final class _ScratchTexture {
  _ScratchTexture(this.texture);

  final gpu.Texture texture;
  int pending = 0;
  bool get inFlight => pending > 0;
}

final class _UniformBufferSlot {
  _UniformBufferSlot(this.buffer);

  final gpu.DeviceBuffer buffer;
  int pending = 0;
  bool get inFlight => pending > 0;
}

typedef _PreparedBlur = ({
  _BlurKey key,
  int width,
  int height,
  int tempWidth,
  int tempHeight,
  _ScratchTexture temp,
  _ScratchTexture blurred,
  Float32List pass1Params,
  Float32List pass2Params,
});

typedef _PreparedLens = ({
  int tileIndex,
  _Program program,
  bool prefilter,
  _ScratchTexture? blurred,
  int blurId,
  Float32List params,
});

/// Explicit-source, offscreen experimental transport for the full production
/// optical shader. This is deliberately not a DropletRenderMode or a fallback.
final class DropletGpuRenderer {
  DropletGpuRenderer._(this._shaders) : _context = gpu.gpuContext {
    _program('surface_edge_clear');
    _vertices = _context.createDeviceBufferWithCopy(
      ByteData.sublistView(_quad),
    );
    _vertexView = gpu.BufferView(
      _vertices,
      offsetInBytes: 0,
      lengthInBytes: _quad.lengthInBytes,
    );
  }

  static const int _maxBlurCacheEntries = 8;
  static const int _maxUniformRingSlots = 8;
  static const int _defaultUniformCapacity = 4096;
  static const int _maxScratchPoolEntries = 24;

  static final _programNameCache = <String, String>{};
  static String _programNameForAsset(String asset) {
    final cached = _programNameCache[asset];
    if (cached != null) return cached;
    final raw = asset.split('/').last.split('.').first;
    final name = raw == 'surface' ? 'SurfaceFragment' : raw;
    _programNameCache[asset] = name;
    return name;
  }

  static Future<gpu.ShaderLibrary>? _library;

  static Future<gpu.ShaderLibrary> _loadLibrary() async {
    final library = await gpu.ShaderLibrary.fromAsset(
      'packages/droplets_ui_gpu/shaders/production.shaderbundle',
    ).timeout(const Duration(seconds: 15));
    if (library == null) throw StateError('GPU shader bundle missing');
    return library;
  }

  /// Performs a real engine context/pipeline probe. An unsupported or disabled
  /// backend throws; callers must not infer GPU support from platform alone.
  static Future<DropletGpuRenderer> load() async {
    final future = _library ??= _loadLibrary();
    try {
      return DropletGpuRenderer._(await future);
    } catch (_) {
      if (identical(_library, future)) _library = null;
      rethrow;
    }
  }

  final gpu.GpuContext _context;
  final gpu.ShaderLibrary _shaders;
  final _programs = <String, _Program>{};
  _BlurProgram? _blurProgram;

  _Program _program(String name) => _programs.putIfAbsent(name, () {
    final fragment = _shaders[name]!;
    return _Program(
      name,
      fragment,
      _context.createRenderPipeline(_shaders['SurfaceVertex']!, fragment),
    );
  });

  _BlurProgram _getBlurProgram() =>
      _blurProgram ??= _BlurProgram(_shaders, _context);

  final _blurCache = <_BlurKey, _ScratchTexture>{};
  final _scratchPool = <_ScratchTexture>[];
  final _uniformRing = <_UniformBufferSlot>[];
  Uint8List _uniformStaging = Uint8List(_defaultUniformCapacity);
  gpu.GpuImageSurface? _surface;

  _Atlas? _retained;
  double? _retainedDpr;
  List<_RetainedLensKey>? _retainedKeys;

  void _dropAtlas() {
    _retained?.image.dispose();
    _retained = null;
    _retainedDpr = null;
    _retainedKeys = null;
  }

  late final gpu.DeviceBuffer _vertices;
  late final gpu.BufferView _vertexView;
  ui.Image? _source;
  gpu.Texture? _texture;
  bool _failed = false;
  bool _closed = false;

  static final _linearSampler = gpu.SamplerOptions(
    minFilter: gpu.MinMagFilter.linear,
    magFilter: gpu.MinMagFilter.linear,
  );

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

  void _checkReady() {
    if (_failed || _closed) {
      throw StateError('GPU candidate is failed or closed');
    }
  }

  /// Import once per source generation. The GPU wrapper and retained image
  /// independently keep the immutable source storage alive.
  void setSource(ui.Image image) {
    _checkReady();
    if (_source?.isCloneOf(image) ?? false) return;
    final texture = gpu.Texture.fromImage(_context, image);
    if (!texture.enableShaderReadUsage || texture.sampleCount != 1) {
      throw UnsupportedError(
        'Source must be a sampleable single-sample texture',
      );
    }
    final retained = image.clone();
    _source?.dispose();
    _dropAtlas();
    for (final entry in _blurCache.values) {
      _recycleScratch(entry);
    }
    _blurCache.clear();
    _source = retained;
    _texture = texture;
  }

  static bool _validCorner(Radius r) => r.x == r.y && r.x.isFinite && r.x >= 0;

  static BorderRadius _radii(ShapeBorder shape, TextDirection direction) {
    if (shape is StadiumBorder) return BorderRadius.circular(100000);
    if (shape is! RoundedRectangleBorder) {
      throw UnsupportedError(
        'Only production rounded/stadium profiles supported',
      );
    }
    final radii = shape.borderRadius.resolve(direction);
    if (!_validCorner(radii.topLeft) ||
        !_validCorner(radii.topRight) ||
        !_validCorner(radii.bottomRight) ||
        !_validCorner(radii.bottomLeft)) {
      throw UnsupportedError('Non-circular corner geometry unsupported');
    }
    return radii;
  }

  static bool _validRegion(ui.Image source, Rect r) =>
      r.isFinite &&
      !r.isEmpty &&
      r.left >= 0 &&
      r.top >= 0 &&
      r.right <= source.width &&
      r.bottom <= source.height;

  static ({double x, double y}) _outwardBlurReach(
    DropletMaterial material,
    Size size,
    Rect region,
  ) {
    final o = material.optics;
    final pxX = region.width / size.width;
    final pxY = region.height / size.height;
    final unit = math.max(size.height / 120.0, 0.001);
    final refract = 44.0 * unit * o.refraction;
    if (o.bendMode == DropletBendMode.bezel) {
      final pull = o.bezelDepth * refract / math.max(88.0 * unit, 0.001);
      final spread = pull.abs() * o.dispersion.abs() * 0.2 * 0.7778;
      final zoomOutX = o.bezelZoom < 1.0
          ? 0.5 * size.width * (1.0 / math.max(o.bezelZoom, 0.01) - 1.0)
          : 0.0;
      final zoomOutY = o.bezelZoom < 1.0
          ? 0.5 * size.height * (1.0 / math.max(o.bezelZoom, 0.01) - 1.0)
          : 0.0;
      final outX =
          zoomOutX +
          spread +
          (pull < 0 ? -pull : math.max(0.0, pull - size.width));
      final outY =
          zoomOutY +
          spread +
          (pull < 0 ? -pull : math.max(0.0, pull - size.height));
      return (x: outX * pxX, y: outY * pxY);
    }
    final magOutX = o.magnify < 0
        ? 0.5 * size.width * (1.0 / math.max(1.0 + o.magnify, 0.01) - 1.0)
        : 0.0;
    final magOutY = o.magnify < 0
        ? 0.5 * size.height * (1.0 / math.max(1.0 + o.magnify, 0.01) - 1.0)
        : 0.0;
    var outX =
        magOutX +
        (refract < 0 ? -refract : math.max(0.0, refract - size.width));
    var outY =
        magOutY +
        (refract < 0 ? -refract : math.max(0.0, refract - size.height));
    final face = o.face;
    if (isSurfaceEdgeFrost(material) && face != null) {
      final faceOuter = faceBlurOutset(face, size);
      outX = math.max(outX, faceOuter);
      outY = math.max(outY, faceOuter);
    }
    return (x: outX * pxX, y: outY * pxY);
  }

  // Bound dimensions before converting to machine integers or multiplying.
  // Otherwise huge finite extents can overflow the integer area check.
  static bool _validExtent(double width, double height) =>
      width.isFinite &&
      height.isFinite &&
      width >= 1 - 1e-6 &&
      height >= 1 - 1e-6 &&
      width <= atlasMaxDimension + 1e-6 &&
      height <= atlasMaxDimension + 1e-6 &&
      (width - width.roundToDouble()).abs() <= 1e-6 &&
      (height - height.roundToDouble()).abs() <= 1e-6 &&
      width.roundToDouble() * height.roundToDouble() <= atlasMaxPixels;

  static bool _isIntegral(double value) =>
      value.isFinite && (value - value.roundToDouble()).abs() <= 1e-6;

  static bool _validViewportClamp(ui.Image source, Rect? viewportClamp) {
    if (viewportClamp == null) return true;
    if (!viewportClamp.isFinite || viewportClamp.isEmpty) return false;
    final l = viewportClamp.left;
    final t = viewportClamp.top;
    final r = viewportClamp.right;
    final b = viewportClamp.bottom;
    return _isIntegral(l) &&
        _isIntegral(t) &&
        _isIntegral(r) &&
        _isIntegral(b) &&
        l >= -1e-6 &&
        t >= -1e-6 &&
        r <= source.width + 1e-6 &&
        b <= source.height + 1e-6 &&
        r - l >= 1 - 1e-6 &&
        b - t >= 1 - 1e-6;
  }

  static int _alignUp(int value, int alignment) => alignment > 0
      ? ((value + alignment - 1) ~/ alignment) * alignment
      : value;

  /// Geometry/material eligibility only, not a hardware capability probe.
  static bool supportsRequest({
    required ui.Image source,
    required Rect region,
    required Size size,
    required double dpr,
    required ShapeBorder shape,
    required DropletMaterial material,
    TextDirection direction = TextDirection.ltr,
    Rect? viewportClamp,
  }) {
    if (material.isSolid ||
        (material.optics.pressLight != null &&
            material.optics.bendMode != .edge) ||
        !size.isFinite ||
        size.isEmpty ||
        !dpr.isFinite ||
        dpr <= 0 ||
        !_validRegion(source, region) ||
        !_validViewportClamp(source, viewportClamp)) {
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

  /// Resolves [image] into a handle safe for CPU readback via [ui.Image.toByteData].
  /// On Metal/Vulkan, returns a clone. On GLES, resolves through a raster-queue
  /// [ui.Picture.toImage] pass so readback executes on the raster EGL context.
  /// The caller owns and must dispose the returned handle.
  static Future<ui.Image> resolveForReadback(ui.Image image) async {
    if (gpu.gpuContext.doesSupportFramebufferRenderMipmap) {
      return image.clone();
    }
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
        .drawImage(image, Offset.zero, Paint()..blendMode = BlendMode.src);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(image.width, image.height);
    } finally {
      picture.dispose();
    }
  }

  /// Caller owns the returned image. [region] is in input texture pixels.
  /// [size] and corner radii are logical pixels; use exact integer physical
  /// extents. Caller must clip to the same shape and position foreground
  /// content above the output.
  Future<ui.Image> render({
    required Rect region,
    required Size size,
    required double dpr,
    required ShapeBorder shape,
    required DropletMaterial material,
    required DropletQuality quality,
    TextDirection direction = TextDirection.ltr,
    Rect? viewportClamp,
  }) async {
    final atlas = await renderBatch(
      lenses: [
        (
          region: region,
          size: size,
          shape: shape,
          material: material,
          quality: quality,
          direction: direction,
          viewportClamp: viewportClamp,
        ),
      ],
      dpr: dpr,
    );
    return atlas.image;
  }

  /// Draws independent lenses from the current source in one pass. The caller
  /// owns the image. Tiles are in request order and measured in image pixels.
  /// All lenses use the same style and DPR. The packed output must fit within
  /// 4096 pixels per side and 4M pixels total.
  /// [retain] keeps one completed atlas for repeated identical requests.
  /// Changing the source or calling without retention releases that handle.
  Future<({ui.Image image, List<Rect> tiles})> renderAtlas({
    required List<({Rect region, Size size})> lenses,
    required double dpr,
    required ShapeBorder shape,
    required DropletMaterial material,
    required DropletQuality quality,
    bool retain = false,
    TextDirection direction = TextDirection.ltr,
    Rect? viewportClamp,
  }) {
    return renderBatch(
      lenses: [
        for (final lens in lenses)
          (
            region: lens.region,
            size: lens.size,
            shape: shape,
            material: material,
            quality: quality,
            direction: direction,
            viewportClamp: viewportClamp,
          ),
      ],
      dpr: dpr,
      retain: retain,
    );
  }

  void _recycleScratch(_ScratchTexture entry) {
    if (_scratchPool.any((e) => identical(e, entry))) return;
    if (_scratchPool.length >= _maxScratchPoolEntries) {
      _scratchPool.removeWhere((e) => !e.inFlight);
    }
    if (_scratchPool.length < _maxScratchPoolEntries) {
      _scratchPool.add(entry);
    }
  }

  _ScratchTexture _acquireScratch(int width, int height) {
    for (final entry in _scratchPool) {
      if (!entry.inFlight &&
          entry.texture.width == width &&
          entry.texture.height == height) {
        entry.pending = 1;
        return entry;
      }
    }
    if (_scratchPool.length >= _maxScratchPoolEntries) {
      _scratchPool.removeWhere((entry) => !entry.inFlight);
    }
    final texture = _context.createTexture(
      gpu.StorageMode.devicePrivate,
      width,
      height,
      enableRenderTargetUsage: true,
      enableShaderReadUsage: true,
    );
    final entry = _ScratchTexture(texture)..pending = 1;
    _scratchPool.add(entry);
    return entry;
  }

  _ScratchTexture _acquireBlurTarget(int width, int height) {
    for (var i = 0; i < _scratchPool.length; i++) {
      final entry = _scratchPool[i];
      if (!entry.inFlight &&
          entry.texture.width == width &&
          entry.texture.height == height) {
        _scratchPool.removeAt(i);
        entry.pending = 1;
        return entry;
      }
    }
    final texture = _context.createTexture(
      gpu.StorageMode.devicePrivate,
      width,
      height,
      enableRenderTargetUsage: true,
      enableShaderReadUsage: true,
    );
    return _ScratchTexture(texture)..pending = 1;
  }

  _UniformBufferSlot? _acquireUniformSlot(int requiredBytes) {
    _UniformBufferSlot? best;
    for (final slot in _uniformRing) {
      if (!slot.inFlight && slot.buffer.sizeInBytes >= requiredBytes) {
        if (best == null || slot.buffer.sizeInBytes < best.buffer.sizeInBytes) {
          best = slot;
        }
      }
    }
    if (best != null) {
      best.pending = 1;
      return best;
    }
    final capacity = math.max(requiredBytes, _defaultUniformCapacity);
    if (_uniformRing.length < _maxUniformRingSlots) {
      final slot = _UniformBufferSlot(
        _context.createDeviceBuffer(gpu.StorageMode.hostVisible, capacity),
      )..pending = 1;
      _uniformRing.add(slot);
      return slot;
    }
    for (var i = 0; i < _uniformRing.length; i++) {
      if (!_uniformRing[i].inFlight) {
        final slot = _UniformBufferSlot(
          _context.createDeviceBuffer(gpu.StorageMode.hostVisible, capacity),
        )..pending = 1;
        _uniformRing[i] = slot;
        return slot;
      }
    }
    return null;
  }

  _ScratchTexture? _lookupBlur(_BlurKey key) {
    final cached = _blurCache.remove(key);
    if (cached != null) {
      _blurCache[key] = cached;
    }
    return cached;
  }

  void _storeBlur(_BlurKey key, _ScratchTexture entry) {
    final replaced = _blurCache.remove(key);
    if (replaced != null && !identical(replaced, entry)) {
      _recycleScratch(replaced);
    }
    _blurCache[key] = entry;
    while (_blurCache.length > _maxBlurCacheEntries) {
      final evicted = _blurCache.remove(_blurCache.keys.first);
      if (evicted != null && !identical(evicted, entry)) {
        _recycleScratch(evicted);
      }
    }
  }

  /// Renders a heterogeneous batch of lenses into one atlas with a single
  /// command buffer submission. Blur prefilter passes and atlas draws are
  /// encoded together and submitted with zero wait.
  ///
  /// The caller owns the returned image. Tiles are returned in request order
  /// and measured in image pixels.
  Future<({ui.Image image, List<Rect> tiles})> renderBatch({
    required List<DropletGpuLensRequest> lenses,
    required double dpr,
    bool retain = false,
  }) async {
    _checkReady();
    final source = _source ?? (throw StateError('Set source first'));
    final input = _texture!;
    if (lenses.isEmpty || lenses.length > 64) {
      throw RangeError.range(lenses.length, 1, 64, 'lenses.length');
    }
    if (!dpr.isFinite || dpr <= 0) {
      throw ArgumentError.value(dpr, 'dpr', 'Must be finite and positive');
    }

    if (retain &&
        _retained != null &&
        _retainedDpr == dpr &&
        _retainedKeys != null &&
        _retainedKeys!.length == lenses.length) {
      var matched = true;
      for (var i = 0; i < lenses.length; i++) {
        final lens = lenses[i];
        final prev = _retainedKeys![i];
        if (lens.region != prev.region ||
            lens.size != prev.size ||
            lens.material != prev.material ||
            lens.quality != prev.quality ||
            lens.viewportClamp != prev.viewportClamp) {
          matched = false;
          break;
        }
        final BorderRadius radii;
        try {
          radii = _radii(lens.shape, lens.direction);
        } on UnsupportedError {
          matched = false;
          break;
        }
        if (radii != prev.radii) {
          matched = false;
          break;
        }
      }
      if (matched) {
        final cached = _retained!;
        return (image: cached.image.clone(), tiles: cached.tiles);
      }
    }

    final keys = <_RetainedLensKey>[];
    final sizes = <({int width, int height})>[];
    final parameters = <Float32List>[];
    final prefilters = <bool>[];
    final programNames = <String>[];
    final blurKeys = <_BlurKey?>[];
    final canUseFullBacking = <bool>[];

    for (final lens in lenses) {
      final material = lens.material;
      if (material.isSolid) {
        throw UnsupportedError('Solid material needs no GPU optics');
      }
      if (material.optics.pressLight != null &&
          material.optics.bendMode != .edge) {
        throw UnsupportedError('Press lighting requires edge optics');
      }
      final radii = _radii(lens.shape, lens.direction);
      if (!_validRegion(source, lens.region) ||
          !lens.size.isFinite ||
          lens.size.isEmpty ||
          !_validViewportClamp(source, lens.viewportClamp)) {
        throw ArgumentError(
          'Invalid explicit source mapping, viewport clamp, or output geometry',
        );
      }
      final w = lens.size.width * dpr;
      final h = lens.size.height * dpr;
      if (!_validExtent(w, h)) {
        throw UnsupportedError(
          'Expected integral extents within 4096 per side and 4M pixels',
        );
      }
      final taps = switch (lens.quality) {
        DropletQuality.efficient => 12.0,
        DropletQuality.balanced => 24.0,
        _ => 32.0,
      };
      final prefilter = DropletShaderPrograms.canPrefilter(
        material,
        explicit: true,
      );
      final edgeFrost = isSurfaceEdgeFrost(material);
      var blurGamma = 1.0;
      if (prefilter && edgeFrost) {
        final rawGamma = material.optics.face?.gamma ?? 1.0;
        if (!rawGamma.isFinite || rawGamma <= 0) {
          throw ArgumentError('Invalid face gamma');
        }
        blurGamma = (rawGamma - 1.0).abs() > 0.001 ? rawGamma : 1.0;
      }
      final params = packSurface(
        material,
        radii,
        dpr,
        taps,
        image: source,
        region: lens.region,
        size: lens.size,
        viewportClamp: lens.viewportClamp,
        faceGammaOverride: prefilter && edgeFrost ? blurGamma : null,
      );
      for (var j = 0; j < params.length; j++) {
        if (!params[j].isFinite) {
          throw ArgumentError('Nonfinite material');
        }
      }
      final asset = DropletShaderPrograms.assetFor(
        material,
        explicit: true,
        prefiltered: prefilter,
      );
      programNames.add(_programNameForAsset(asset));
      prefilters.add(prefilter);
      parameters.add(params);
      sizes.add((width: w.round(), height: h.round()));
      keys.add((
        region: lens.region,
        size: lens.size,
        radii: radii,
        material: material,
        quality: lens.quality,
        viewportClamp: lens.viewportClamp,
      ));
      if (prefilter) {
        final vp = lens.viewportClamp;
        final vpLeft = vp == null ? 0 : vp.left.round();
        final vpTop = vp == null ? 0 : vp.top.round();
        final vpRight = vp == null ? source.width : vp.right.round();
        final vpBottom = vp == null ? source.height : vp.bottom.round();
        final sigmaX =
            material.blurSigma * (lens.region.width / lens.size.width);
        final sigmaY =
            material.blurSigma * (lens.region.height / lens.size.height);
        blurKeys.add((
          vpLeft,
          vpTop,
          vpRight,
          vpBottom,
          sigmaX,
          sigmaY,
          blurGamma,
        ));
        var canUseFull = false;
        if (vp != null && material.optics.bendMode != DropletBendMode.radial) {
          final reach = _outwardBlurReach(material, lens.size, lens.region);
          canUseFull = canReuseFullBackingBlur(
            backingWidth: source.width,
            backingHeight: source.height,
            viewportClamp: vp,
            region: lens.region,
            sigmaX: sigmaX,
            sigmaY: sigmaY,
            outwardReachX: reach.x,
            outwardReachY: reach.y,
          );
        }
        canUseFullBacking.add(canUseFull);
      } else {
        blurKeys.add(null);
        canUseFullBacking.add(false);
      }
    }

    final snapshot = retain
        ? List<_RetainedLensKey>.of(keys, growable: false)
        : null;
    _dropAtlas();

    final (:width, :height, :tiles) = layoutAtlas(sizes);
    var coveredArea = 0;
    for (final s in sizes) {
      coveredArea += s.width * s.height;
    }
    final fullyCovered = coveredArea == width * height;

    final leasedScratch = <_ScratchTexture>[];
    final leasedBuffers = <_UniformBufferSlot>[];
    void submitWithLeases(
      gpu.CommandBuffer commands,
      List<_ScratchTexture> textures,
      _UniformBufferSlot? uniformSlot,
    ) {
      for (final texture in textures) {
        texture.pending++;
      }
      if (uniformSlot != null) uniformSlot.pending++;
      var released = false;
      void release() {
        if (released) return;
        released = true;
        for (final texture in textures) {
          texture.pending--;
        }
        if (uniformSlot != null) uniformSlot.pending--;
      }

      try {
        commands.submit(
          completionCallback: (success) {
            release();
            if (!success) _failed = true;
          },
        );
      } catch (_) {
        release();
        rethrow;
      }
    }

    gpu.GpuImageSurfaceFrame? frame;
    var framePresented = false;
    try {
      final requiresViewportKey = <_BlurKey>{};
      for (var i = 0; i < blurKeys.length; i++) {
        final key = blurKeys[i];
        if (key != null && !canUseFullBacking[i]) {
          requiresViewportKey.add(key);
        }
      }
      for (var i = 0; i < blurKeys.length; i++) {
        if (!canUseFullBacking[i]) continue;
        final rawKey = blurKeys[i]!;
        final fullKey = (
          0,
          0,
          source.width,
          source.height,
          rawKey.$5,
          rawKey.$6,
          rawKey.$7,
        );
        if (rawKey == fullKey) continue;
        if (!requiresViewportKey.contains(rawKey) ||
            (_blurCache.containsKey(fullKey) &&
                !_blurCache.containsKey(rawKey))) {
          blurKeys[i] = fullKey;
          final params = parameters[i];
          final vpBase = params.length - 8;
          params[vpBase + 4] = 0;
          params[vpBase + 5] = 0;
          params[vpBase + 6] = 1;
          params[vpBase + 7] = 1;
        }
      }

      // Prepare unique blur passes and resolve cached blur textures.
      final blurIds = <_BlurKey, int>{};
      final blurTextures = <_BlurKey, _ScratchTexture>{};
      final pendingBlurs = <_PreparedBlur>[];
      for (final key in blurKeys) {
        if (key == null || blurIds.containsKey(key)) continue;
        blurIds[key] = blurIds.length;
        final cached = _lookupBlur(key);
        if (cached != null) {
          cached.pending++;
          leasedScratch.add(cached);
          blurTextures[key] = cached;
          continue;
        }
        final (vpLeft, vpTop, vpRight, vpBottom, sigmaX, sigmaY, blurGamma) =
            key;
        final vpW = vpRight - vpLeft;
        final vpH = vpBottom - vpTop;
        final vpRect = Rect.fromLTWH(
          vpLeft.toDouble(),
          vpTop.toDouble(),
          vpW.toDouble(),
          vpH.toDouble(),
        );
        final dims = computeGpuBlurDimensions(vpW, vpH, sigmaX, sigmaY);
        final tempDims = computeGpuBlurTempDimensions(vpW, vpH, dims);
        final mapping = computeGpuViewportMapping(
          backingWidth: source.width,
          backingHeight: source.height,
          viewportClamp: vpRect,
        );
        final temp = _acquireScratch(tempDims.width, tempDims.height);
        leasedScratch.add(temp);
        final blurred = _acquireBlurTarget(dims.width, dims.height);
        leasedScratch.add(blurred);
        _storeBlur(key, blurred);
        blurTextures[key] = blurred;
        final sigmaDestX = (impellerScaleSigma(sigmaX) * (tempDims.width / vpW))
            .clamp(0.0, 500.0);
        final sigmaDestY = (impellerScaleSigma(sigmaY) * (dims.height / vpH))
            .clamp(0.0, 500.0);
        final pass1Params = packBlurPassParams(
          sigmaDest: sigmaDestX,
          uvStepX: (vpW / tempDims.width) / source.width,
          uvStepY: 0.0,
          uvOriginX: vpLeft / source.width,
          uvOriginY: vpTop / source.height,
          uvScaleX: vpW / source.width,
          uvScaleY: vpH / source.height,
          clampMinX: mapping.clampMinX,
          clampMinY: mapping.clampMinY,
          clampMaxX: mapping.clampMaxX,
          clampMaxY: mapping.clampMaxY,
          gamma: blurGamma,
        );
        final pass2Params = packBlurPassParams(
          sigmaDest: sigmaDestY,
          uvStepX: 0.0,
          uvStepY: 1.0 / dims.height,
          uvOriginX: 0.0,
          uvOriginY: 0.0,
          uvScaleX: 1.0,
          uvScaleY: 1.0,
          clampMinX: 0.5 / tempDims.width,
          clampMinY: 0.5 / tempDims.height,
          clampMaxX: 1.0 - 0.5 / tempDims.width,
          clampMaxY: 1.0 - 0.5 / tempDims.height,
        );
        pendingBlurs.add((
          key: key,
          width: dims.width,
          height: dims.height,
          tempWidth: tempDims.width,
          tempHeight: tempDims.height,
          temp: temp,
          blurred: blurred,
          pass1Params: pass1Params,
          pass2Params: pass2Params,
        ));
      }

      // Resolve programs and prepare draw order sorted by (program.name, blurId).
      final preparedLenses = <_PreparedLens>[
        for (var i = 0; i < lenses.length; i++)
          (
            tileIndex: i,
            program: _program(programNames[i]),
            prefilter: prefilters[i],
            blurred: blurKeys[i] == null ? null : blurTextures[blurKeys[i]!],
            blurId: blurKeys[i] == null ? -1 : blurIds[blurKeys[i]!]!,
            params: parameters[i],
          ),
      ];
      var needsSort = false;
      if (preparedLenses.length > 1) {
        final firstProgram = preparedLenses[0].program;
        final firstBlurId = preparedLenses[0].blurId;
        for (var i = 1; i < preparedLenses.length; i++) {
          if (!identical(preparedLenses[i].program, firstProgram) ||
              preparedLenses[i].blurId != firstBlurId) {
            needsSort = true;
            break;
          }
        }
      }
      if (needsSort) {
        preparedLenses.sort((a, b) {
          final byProgram = a.program.name.compareTo(b.program.name);
          if (byProgram != 0) return byProgram;
          return a.blurId.compareTo(b.blurId);
        });
      }

      // Pack all uniform slices into a completion-gated ring buffer when aligned,
      // falling back to individual fresh buffers when alignment == 0 and >1 upload.
      final allUniforms = <Float32List>[
        for (final blur in pendingBlurs) ...[
          blur.pass1Params,
          blur.pass2Params,
        ],
        for (final lens in preparedLenses) lens.params,
      ];
      final alignment = allUniforms.length > 1
          ? _context.minimumUniformByteAlignment
          : 0;
      final uniformViews = <gpu.BufferView>[];
      if (allUniforms.length == 1 || alignment > 0) {
        final offsets = <int>[];
        var cursor = 0;
        for (var i = 0; i < allUniforms.length; i++) {
          final bytes = allUniforms[i].lengthInBytes;
          offsets.add(cursor);
          cursor += i + 1 < allUniforms.length
              ? _alignUp(bytes, alignment)
              : bytes;
        }
        final totalBytes = cursor;
        if (totalBytes > _uniformStaging.length) {
          var nextCapacity = _uniformStaging.length;
          while (nextCapacity < totalBytes) {
            nextCapacity *= 2;
          }
          _uniformStaging = Uint8List(nextCapacity);
        }
        final packed = _uniformStaging;
        for (var i = 0; i < allUniforms.length; i++) {
          packed.setRange(
            offsets[i],
            offsets[i] + allUniforms[i].lengthInBytes,
            Uint8List.sublistView(allUniforms[i]),
          );
        }
        final packedData = ByteData.sublistView(packed, 0, totalBytes);
        final uniformSlot = _acquireUniformSlot(totalBytes);
        final gpu.DeviceBuffer buffer;
        if (uniformSlot != null) {
          leasedBuffers.add(uniformSlot);
          buffer = uniformSlot.buffer;
          if (!buffer.overwrite(packedData, destinationOffsetInBytes: 0)) {
            throw StateError('Failed to overwrite GPU uniform buffer');
          }
          buffer.flush(offsetInBytes: 0, lengthInBytes: totalBytes);
        } else {
          buffer = _context.createDeviceBufferWithCopy(packedData);
        }
        for (var i = 0; i < allUniforms.length; i++) {
          uniformViews.add(
            gpu.BufferView(
              buffer,
              offsetInBytes: offsets[i],
              lengthInBytes: allUniforms[i].lengthInBytes,
            ),
          );
        }
      } else {
        for (final data in allUniforms) {
          uniformViews.add(
            gpu.BufferView(
              _context.createDeviceBufferWithCopy(ByteData.sublistView(data)),
              offsetInBytes: 0,
              lengthInBytes: data.lengthInBytes,
            ),
          );
        }
      }

      // On Flutter 3.50.4, flutter_gpu's RenderPass has no end() method: each
      // CommandBuffer must own a single RenderPass because Metal opens the
      // encoder in createRenderPass and only ends it in submit(). Submitting
      // passes back-to-back with zero wait preserves strict FIFO queue order
      // on Metal, Vulkan (also avoiding Adreno #154046), and GLES.
      final sharedUniformSlot = leasedBuffers.isEmpty
          ? null
          : leasedBuffers.single;
      var uniformIndex = 0;
      if (pendingBlurs.isNotEmpty) {
        final blurProgram = _getBlurProgram();
        for (final blur in pendingBlurs) {
          final pass1View = uniformViews[uniformIndex++];
          final pass2View = uniformViews[uniformIndex++];
          final hVp = gpu.Viewport(
            x: 0,
            y: 0,
            width: blur.tempWidth,
            height: blur.tempHeight,
          );
          final hScissor = gpu.Scissor(
            x: 0,
            y: 0,
            width: blur.tempWidth,
            height: blur.tempHeight,
          );
          final vVp = gpu.Viewport(
            x: 0,
            y: 0,
            width: blur.width,
            height: blur.height,
          );
          final vScissor = gpu.Scissor(
            x: 0,
            y: 0,
            width: blur.width,
            height: blur.height,
          );
          final hCommands = _context.createCommandBuffer();
          hCommands.createRenderPass(
              gpu.RenderTarget.singleColor(
                gpu.ColorAttachment(
                  texture: blur.temp.texture,
                  loadAction: gpu.LoadAction.dontCare,
                  storeAction: gpu.StoreAction.store,
                ),
              ),
            )
            ..bindPipeline(blurProgram.pipeline)
            ..bindVertexBuffer(_vertexView)
            ..bindTexture(blurProgram.tex, input, sampler: _linearSampler)
            ..bindUniform(blurProgram.params, pass1View)
            ..setViewport(hVp)
            ..setScissor(hScissor)
            ..draw(6);
          submitWithLeases(hCommands, [blur.temp], sharedUniformSlot);

          final vCommands = _context.createCommandBuffer();
          vCommands.createRenderPass(
              gpu.RenderTarget.singleColor(
                gpu.ColorAttachment(
                  texture: blur.blurred.texture,
                  loadAction: gpu.LoadAction.dontCare,
                  storeAction: gpu.StoreAction.store,
                ),
              ),
            )
            ..bindPipeline(blurProgram.pipeline)
            ..bindVertexBuffer(_vertexView)
            ..bindTexture(
              blurProgram.tex,
              blur.temp.texture,
              sampler: _linearSampler,
            )
            ..bindUniform(blurProgram.params, pass2View)
            ..setViewport(vVp)
            ..setScissor(vScissor)
            ..draw(6);
          submitWithLeases(vCommands, [
            blur.temp,
            blur.blurred,
          ], sharedUniformSlot);
        }
      }

      final surface = _surface;
      if (surface == null) {
        _surface = _context.createImageSurface(
          width,
          height,
          format: gpu.PixelFormat.r8g8b8a8UNormInt,
        );
      } else if (surface.width != width || surface.height != height) {
        surface.resize(width, height);
      }
      frame = _surface!.acquireNextFrame();
      final commands = _context.createCommandBuffer();
      final atlasPass = commands.createRenderPass(
        gpu.RenderTarget.singleColor(
          gpu.ColorAttachment(
            texture: frame.colorTexture,
            loadAction: fullyCovered
                ? gpu.LoadAction.dontCare
                : gpu.LoadAction.clear,
            storeAction: gpu.StoreAction.store,
          ),
        ),
      );
      atlasPass.bindVertexBuffer(_vertexView);

      _Program? lastProgram;
      gpu.Texture? lastBlurred;
      for (final item in preparedLenses) {
        final uniformView = uniformViews[uniformIndex++];
        final tile = tiles[item.tileIndex];
        final x = tile.left.toInt();
        final y = tile.top.toInt();
        final w = tile.width.toInt();
        final h = tile.height.toInt();
        if (!identical(item.program, lastProgram)) {
          // flutter_gpu keys RenderPass binding maps by each shader's native
          // UniformStruct*/TextureBinding* pointer; switching programs without
          // clearBindings() lets an earlier shader's slot overwrite this one.
          atlasPass
            ..clearBindings()
            ..bindVertexBuffer(_vertexView)
            ..bindPipeline(item.program.pipeline)
            ..bindTexture(item.program.input, input, sampler: _linearSampler);
          lastProgram = item.program;
          lastBlurred = null;
        }
        if (item.prefilter && !identical(item.blurred?.texture, lastBlurred)) {
          atlasPass.bindTexture(
            item.program.blurred,
            item.blurred!.texture,
            sampler: _linearSampler,
          );
          lastBlurred = item.blurred!.texture;
        }
        atlasPass
          ..setViewport(gpu.Viewport(x: x, y: y, width: w, height: h))
          ..setScissor(gpu.Scissor(x: x, y: y, width: w, height: h))
          ..bindUniform(item.program.params, uniformView)
          ..draw(6);
      }

      frame.present(commands);
      framePresented = true;

      final atlasBlurLeases = <_ScratchTexture>[];
      for (final lens in preparedLenses) {
        final blurred = lens.blurred;
        if (blurred != null &&
            !atlasBlurLeases.any((entry) => identical(entry, blurred))) {
          atlasBlurLeases.add(blurred);
        }
      }
      submitWithLeases(commands, atlasBlurLeases, sharedUniformSlot);

      final image = _surface!.currentImage;
      if (image == null) {
        throw StateError('GPU image surface produced no current image');
      }
      final atlas = (image: image, tiles: tiles);
      if (retain) {
        _retained = (image: image.clone(), tiles: tiles);
        _retainedDpr = dpr;
        _retainedKeys = snapshot;
      }
      return atlas;
    } catch (_) {
      if (frame != null && !framePresented) {
        frame.discard();
      }
      _failed = true;
      rethrow;
    } finally {
      for (final scratch in leasedScratch) {
        scratch.pending--;
      }
      for (final buffer in leasedBuffers) {
        buffer.pending--;
      }
    }
  }

  void close() {
    _closed = true;
    _dropAtlas();
    _blurCache.clear();
    _scratchPool.clear();
    _uniformRing.clear();
    _surface = null;
    _source?.dispose();
    _source = null;
    _texture = null;
  }
}

/// Same shape clip and Flutter child composition as a standalone production
/// DropletSurface, but consuming an already completed explicit GPU frame.
/// No asynchronous request or automatic renderer selection occurs here.
class DropletGpuFrame extends StatelessWidget {
  const DropletGpuFrame({
    super.key,
    required this.image,
    this.tile,
    required this.shape,
    required this.child,
  });

  final ui.Image image;

  /// Physical source pixels for a tile returned by [DropletGpuRenderer.renderAtlas]
  /// or [DropletGpuRenderer.renderBatch].
  final Rect? tile;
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
        if (tile case final rect?)
          CustomPaint(painter: _AtlasTilePainter(image, rect))
        else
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

class _AtlasTilePainter extends CustomPainter {
  const _AtlasTilePainter(this.image, this.tile);

  final ui.Image image;
  final Rect tile;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(
      image,
      tile,
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  @override
  bool shouldRepaint(_AtlasTilePainter old) =>
      old.image != image || old.tile != tile;
}
