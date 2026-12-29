import 'dart:math' as math;
import 'dart:ui' as ui;

/// Bytes per pixel in the retained RGBA prefilter images.
const int prefilterBytesPerPixel = 4;

// Crossing a downsampling threshold changes the texture dimensions, even
// for sigmas that round into the same quarter-texel bin.
int _divisor(double x, double y) {
  final sigma = math.max(x, y);
  return sigma >= 24
      ? 4
      : sigma >= 10
      ? 2
      : 1;
}

/// Gamma belongs to the key because the retained texture is power-encoded.
typedef PrefilterKey = (int, int, int, int);

const prefilterGammaAsset = 'packages/droplets_ui/shaders/prefilter_gamma.frag';
ui.FragmentProgram? _gammaProgram;
Future<void>? _gammaLoading;

/// Load once before a prefiltered face shader can become ready.
Future<void> warmUpPrefilterGamma() => _gammaLoading ??= () async {
  try {
    _gammaProgram = await ui.FragmentProgram.fromAsset(prefilterGammaAsset);
  } catch (_) {
    _gammaLoading = null;
    rethrow;
  }
}();

PrefilterKey prefilterSigmaKey(
  double sigmaX,
  double sigmaY, {
  double gamma = 1,
}) => (
  (sigmaX * 4).round(),
  (sigmaY * 4).round(),
  _divisor(sigmaX, sigmaY),
  (gamma * 10000).round(),
);

/// Resolves the downsampled output extent and RGBA byte cost for [sigmaX] and
/// [sigmaY] source texels without allocating pixels. Returns null when the
/// blur request is invalid or cannot satisfy [maxDimension] / [maxBytes].
({int width, int height, int bytes})? prefilteredBlurExtent(
  int sourceWidth,
  int sourceHeight,
  double sigmaX,
  double sigmaY, {
  int maxDimension = 1024,
  int? maxBytes,
}) {
  if (!sigmaX.isFinite ||
      !sigmaY.isFinite ||
      sigmaX <= 0.01 ||
      sigmaY <= 0.01 ||
      sourceWidth <= 0 ||
      sourceHeight <= 0 ||
      maxDimension <= 0 ||
      (maxBytes != null && maxBytes <= 0)) {
    return null;
  }
  final targetDivisor = _divisor(sigmaX, sigmaY);
  final capScale = math.min(
    1.0,
    maxDimension / math.max(sourceWidth, sourceHeight),
  );
  final scale = math.min(1.0 / targetDivisor, capScale);
  final width = math.max(
    math.min(sourceWidth, 16),
    (sourceWidth * scale).round(),
  );
  final height = math.max(
    math.min(sourceHeight, 16),
    (sourceHeight * scale).round(),
  );
  final bytes = width * height * prefilterBytesPerPixel;
  if (maxBytes != null && bytes > maxBytes) return null;
  return (width: width, height: height, bytes: bytes);
}

/// Builds a separable hardware-filtered Gaussian blur of [source] at an
/// appropriate downsampled resolution so frosted glass fragments sample the
/// blurred backdrop in a single bilinear texture read instead of 24–384 reads.
///
/// When [maxBytes] is supplied, the call fails closed without allocating an
/// image whose RGBA pixels would exceed that budget. The caller owns the
/// returned [ui.Image] and must dispose it deterministically.
ui.Image? createPrefilteredBlurImage(
  ui.Image source,
  double sigmaX,
  double sigmaY, {
  int maxDimension = 1024,
  int? maxBytes,
  double gamma = 1,
}) {
  if (!gamma.isFinite || gamma <= 0) return null;
  if ((gamma - 1).abs() > 0.00001) {
    return _createGammaBlur(
      source,
      sigmaX,
      sigmaY,
      gamma: gamma,
      maxDimension: maxDimension,
      maxBytes: maxBytes,
    );
  }
  final blur = _recordBlur(
    source,
    sigmaX,
    sigmaY,
    maxDimension,
    maxBytes: maxBytes,
  );
  if (blur == null) return null;
  try {
    return blur.picture.toImageSync(blur.width, blur.height);
  } catch (_) {
    return null;
  } finally {
    blur.picture.dispose();
  }
}

/// Applies the power before the Gaussian once per cache entry. The caller
/// decodes after sampling, so each surface still needs one blurred read.
ui.Image? _createGammaBlur(
  ui.Image source,
  double sigmaX,
  double sigmaY, {
  required double gamma,
  required int maxDimension,
  int? maxBytes,
}) {
  final extent = prefilteredBlurExtent(
    source.width,
    source.height,
    sigmaX,
    sigmaY,
    maxDimension: maxDimension,
    maxBytes: maxBytes,
  );
  final program = _gammaProgram;
  if (extent == null || program == null) return null;
  final shader = program.fragmentShader()
    ..setFloat(0, extent.width.toDouble())
    ..setFloat(1, extent.height.toDouble())
    ..setFloat(2, gamma)
    ..setImageSampler(0, source);
  final recorder = ui.PictureRecorder();
  ui.Image? encoded;
  ui.Picture? picture;
  ({ui.Picture picture, int width, int height})? blur;
  try {
    ui.Canvas(recorder).drawRect(
      ui.Rect.fromLTWH(0, 0, extent.width.toDouble(), extent.height.toDouble()),
      ui.Paint()..shader = shader,
    );
    picture = recorder.endRecording();
    encoded = picture.toImageSync(extent.width, extent.height);
    blur = _recordBlur(
      encoded,
      sigmaX * extent.width / source.width,
      sigmaY * extent.height / source.height,
      maxDimension,
      maxBytes: maxBytes,
      fixedExtent: extent,
    );
    return blur?.picture.toImageSync(extent.width, extent.height);
  } catch (_) {
    return null;
  } finally {
    blur?.picture.dispose();
    picture?.dispose();
    encoded?.dispose();
    shader.dispose();
  }
}

/// Resolves backing storage before the companion GPU renderer imports it.
Future<ui.Image?> createGpuPrefilteredBlurImage(
  ui.Image source,
  double sigmaX,
  double sigmaY, {
  int? maxBytes,
}) async {
  final blur = _recordBlur(source, sigmaX, sigmaY, 1024, maxBytes: maxBytes);
  if (blur == null) return null;
  try {
    return await blur.picture.toImage(blur.width, blur.height);
  } finally {
    blur.picture.dispose();
  }
}

({ui.Picture picture, int width, int height})? _recordBlur(
  ui.Image source,
  double sigmaX,
  double sigmaY,
  int maxDimension, {
  int? maxBytes,
  ({int width, int height, int bytes})? fixedExtent,
}) {
  final extent =
      fixedExtent ??
      prefilteredBlurExtent(
        source.width,
        source.height,
        sigmaX,
        sigmaY,
        maxDimension: maxDimension,
        maxBytes: maxBytes,
      );
  if (extent == null) return null;
  final dstW = extent.width;
  final dstH = extent.height;
  final sx = dstW / source.width;
  final sy = dstH / source.height;
  final srcRect = ui.Rect.fromLTWH(
    0,
    0,
    source.width.toDouble(),
    source.height.toDouble(),
  );
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, dstW.toDouble(), dstH.toDouble()),
  );
  // Apply downscale via the canvas CTM and specify sigma in source texels so
  // Skia/Impeller transforms the blur kernel consistently with the downscale.
  canvas.scale(sx, sy);
  final blurPaint = ui.Paint()
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: sigmaX,
      sigmaY: sigmaY,
      tileMode: ui.TileMode.clamp,
    );
  canvas.saveLayer(srcRect, blurPaint);
  canvas.drawImage(
    source,
    ui.Offset.zero,
    ui.Paint()..filterQuality = ui.FilterQuality.low,
  );
  canvas.restore();
  return (picture: recorder.endRecording(), width: dstW, height: dstH);
}

/// Only actively sampled images are indexed. Dropping a live entry from
/// the index cannot free its texture and would let a later sibling allocate
/// a duplicate. The final release always disposes the image immediately.
final class SharedExplicitBlur {
  SharedExplicitBlur._(this._siblings, this._key, this.image);

  static final _sources = Expando<Map<PrefilterKey, SharedExplicitBlur>>();
  final Map<PrefilterKey, SharedExplicitBlur> _siblings;
  final PrefilterKey _key;
  final ui.Image image;
  int _users = 1;

  static SharedExplicitBlur? acquire(
    ui.Image sourceKey,
    ui.Image retainedSource,
    double sigmaX,
    double sigmaY, {
    double gamma = 1,
  }) {
    if (!gamma.isFinite ||
        gamma <= 0 ||
        !sigmaX.isFinite ||
        !sigmaY.isFinite ||
        sigmaX <= .01 ||
        sigmaY <= .01) {
      return null;
    }
    final siblings = _sources[sourceKey] ??= {};
    final key = prefilterSigmaKey(sigmaX, sigmaY, gamma: gamma);
    final cached = siblings[key];
    if (cached != null) {
      cached._users++;
      return cached;
    }
    final image = createPrefilteredBlurImage(
      retainedSource,
      sigmaX,
      sigmaY,
      gamma: gamma,
    );
    if (image == null) return null;
    return siblings[key] = SharedExplicitBlur._(siblings, key, image);
  }

  void release() {
    if (_users == 0 || --_users != 0) return;
    _siblings.remove(_key);
    image.dispose();
  }
}
