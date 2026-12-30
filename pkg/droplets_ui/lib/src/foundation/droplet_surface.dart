import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_adaptive_quality.dart';
import 'droplet_diagnostics.dart';
import 'droplet_material.dart';
import 'droplet_backdrop_scope.dart';
import 'droplet_prefilter.dart';
import 'droplet_scene.dart';
import 'droplet_scene_capture_plan.dart';
import 'droplet_shader_programs.dart';
import 'droplet_source.dart';

/// A passive optical surface. Its child paints normally above the effect.
/// Arbitrary custom shapes use a clipped frosted fallback.
class DropletSurface extends StatefulWidget {
  const DropletSurface({
    super.key,
    required this.child,
    this.shape = const StadiumBorder(),
    this.padding,
    this.material,
    this.motion,
    this.source,
    this.renderer = .auto,
    this.quality,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final ShapeBorder shape;
  final EdgeInsetsGeometry? padding;
  final DropletMaterial? material;
  final DropletMotion? motion;
  final DropletImageSource? source;
  final DropletRenderMode renderer;
  final DropletQuality? quality;
  final Clip clipBehavior;

  /// Optionally prepares the optical program before displaying a surface.
  /// Standalone widgets load their own programs automatically. Set
  /// [explicitSource] for an image or scene-backed reflection profile.
  static Future<void> precache(
    DropletMaterial material, {
    bool explicitSource = false,
  }) async {
    if (!material.isSolid) {
      await DropletShaderPrograms.load(material, explicit: explicitSource);
      if (DropletShaderPrograms.canPrefilter(
        material,
        explicit: explicitSource,
      )) {
        await DropletShaderPrograms.load(
          material,
          explicit: explicitSource,
          prefiltered: true,
        );
      }
    }
  }

  @override
  State<DropletSurface> createState() => _DropletSurfaceState();
}

class _DropletSurfaceState extends State<DropletSurface> {
  String? _requestedAsset;
  ui.FragmentProgram? _loadedProgram;
  ui.FragmentShader? _explicitShader;
  ui.FragmentShader? _sceneShader;
  ui.Image? _image;
  SharedExplicitBlur? _explicitBlurred;
  PrefilterKey? _explicitBlurredKey;
  ui.Image? _explicitBlurInputImage;
  double? _explicitBlurInputRegionWidth;
  double? _explicitBlurInputRegionHeight;
  Size? _explicitBlurInputSize;
  double? _explicitBlurInputSigma;
  double? _explicitBlurInputGamma;
  ui.Image? _explicitBlurOutput;
  bool _explicitBlurCached = false;
  final _ExplicitBindCache _explicitBindCache = _ExplicitBindCache();
  late final Paint _explicitPaint = Paint();
  double? _fallbackBlurSigma;
  ui.ImageFilter? _fallbackBlurFilter;
  late final Paint _fallbackPaint = Paint();
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _replaceSource();
  }

  @override
  void didUpdateWidget(DropletSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.source?.image;
    if (!identical(next, oldWidget.source?.image) &&
        !(next != null && (_image?.isCloneOf(next) ?? false))) {
      _replaceSource();
    }
  }

  void _replaceSource() {
    final replacement = widget.source?.image.clone();
    _image?.dispose();
    _image = replacement;
    _releaseExplicitBlur();
    _explicitBindCache.invalidate();
  }

  void _releaseExplicitBlur() {
    _explicitBlurred?.release();
    _explicitBlurred = null;
    _explicitBlurredKey = null;
    _explicitBlurInputImage = null;
    _explicitBlurInputRegionWidth = null;
    _explicitBlurInputRegionHeight = null;
    _explicitBlurInputSize = null;
    _explicitBlurInputSigma = null;
    _explicitBlurInputGamma = null;
    _explicitBlurOutput = null;
    _explicitBlurCached = false;
  }

  ui.Image? _blurredForExplicit(
    ui.Image image,
    Rect region,
    Size size,
    double blurSigma,
    double gamma,
  ) {
    if (_explicitBlurCached &&
        identical(_explicitBlurInputImage, image) &&
        _explicitBlurInputRegionWidth == region.width &&
        _explicitBlurInputRegionHeight == region.height &&
        _explicitBlurInputSize == size &&
        _explicitBlurInputSigma == blurSigma &&
        _explicitBlurInputGamma == gamma) {
      return _explicitBlurOutput;
    }
    final resolved = _blurredForExplicitImpl(
      image,
      region,
      size,
      blurSigma,
      gamma,
    );
    _explicitBlurInputImage = image;
    _explicitBlurInputRegionWidth = region.width;
    _explicitBlurInputRegionHeight = region.height;
    _explicitBlurInputSize = size;
    _explicitBlurInputSigma = blurSigma;
    _explicitBlurInputGamma = gamma;
    _explicitBlurOutput = resolved;
    _explicitBlurCached = true;
    return resolved;
  }

  ui.Image? _blurredForExplicitImpl(
    ui.Image image,
    Rect region,
    Size size,
    double blurSigma,
    double gamma,
  ) {
    if (size.isEmpty || region.isEmpty || blurSigma <= 0.01) return null;
    final sx = region.width / size.width;
    final sy = region.height / size.height;
    final sigmaX = blurSigma * sx;
    final sigmaY = blurSigma * sy;
    final key = prefilterSigmaKey(sigmaX, sigmaY, gamma: gamma);
    if (_explicitBlurredKey == key && _explicitBlurred != null) {
      return _explicitBlurred!.image;
    }
    final next = SharedExplicitBlur.acquire(
      widget.source!.image,
      image,
      sigmaX,
      sigmaY,
      gamma: gamma,
    );
    _explicitBlurred?.release();
    _explicitBlurred = next;
    _explicitBlurredKey = next == null ? null : key;
    return next?.image;
  }

  void _retireShaders() {
    final previousExplicit = _explicitShader;
    final previousScene = _sceneShader;
    if (previousExplicit == null && previousScene == null) return;
    _explicitShader = _sceneShader = null;
    if (previousExplicit != null) {
      _explicitPaint.shader = null;
      _explicitBindCache.invalidate();
    }
    // The old painter may still be installed during this build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      previousExplicit?.dispose();
      previousScene?.dispose();
    });
  }

  void _ensureShader(String asset) {
    if (_requestedAsset != asset) {
      _requestedAsset = asset;
      _loadedProgram = DropletShaderPrograms.cachedAsset(asset);
      _loading = false;
      _failed = false;
      _retireShaders();
    }
    if (_loadedProgram != null || _loading || _failed) return;
    final cached = DropletShaderPrograms.cachedAsset(asset);
    if (cached != null) {
      _loadedProgram = cached;
      return;
    }
    _loading = true;
    final future = DropletShaderPrograms.loadAsset(asset);
    future
        .then((program) {
          if (!mounted || _requestedAsset != asset) return;
          setState(() {
            _loadedProgram = program;
            _loading = false;
          });
        })
        .catchError((Object error, StackTrace stack) {
          if (!mounted || _requestedAsset != asset) return;
          setState(() {
            _failed = true;
            _loading = false;
          });
          if (kDebugMode) {
            debugPrint('DropletSurface shader unavailable: $error');
          }
        });
  }

  @override
  void dispose() {
    _explicitShader?.dispose();
    _sceneShader?.dispose();
    _releaseExplicitBlur();
    _explicitBindCache.invalidate();
    _image?.dispose();
    super.dispose();
  }

  static const _stadiumRadii = BorderRadius.all(Radius.circular(100000));

  static bool _validRadius(Radius r) => r.x == r.y && r.x.isFinite && r.x >= 0;

  ui.ImageFilter _fallbackBlurFor(double sigma) {
    final cached = _fallbackBlurFilter;
    if (cached != null && _fallbackBlurSigma == sigma) return cached;
    final filter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma);
    _fallbackBlurSigma = sigma;
    _fallbackBlurFilter = filter;
    return filter;
  }

  BorderRadius? _radii(TextDirection direction) {
    final shape = widget.shape;
    if (shape is StadiumBorder) return _stadiumRadii;
    if (shape is RoundedRectangleBorder) {
      final radius = shape.borderRadius.resolve(direction);
      if (!_validRadius(radius.topLeft) ||
          !_validRadius(radius.topRight) ||
          !_validRadius(radius.bottomLeft) ||
          !_validRadius(radius.bottomRight)) {
        return null;
      }
      return radius;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = DropletTheme.of(context);
    final requested = widget.quality ?? theme.quality;
    final tier = DropletAdaptiveQuality.resolve(context, requested);
    final reduction = DropletAdaptiveQuality.effectReduction(
      context,
      requested,
    );
    final material = _reducedSurfaceMaterial(
      widget.material ?? theme.material,
      reduction,
    );
    // Keep the shared per-tier tap table identical for the GPU adapter.
    final quality = reduction >= 3 && material.blurSigma > .01
        ? (tier == DropletQuality.high
              ? DropletQuality.balanced
              : DropletQuality.efficient)
        : tier;
    final taps = switch (quality) {
      DropletQuality.efficient => 12.0,
      DropletQuality.balanced => 24.0,
      _ => 32.0,
    };
    final direction = Directionality.of(context);
    final radii = _radii(direction);
    final dpr =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final image = _image;
    final source = widget.source;
    final sceneSub =
        source == null &&
            (widget.renderer == .auto || widget.renderer == .explicit)
        ? DropletSceneFrame.subscribeSurface(context)
        : null;
    final scene = sceneSub?.frames;
    final region =
        widget.source?.rect ??
        (image == null
            ? null
            : Rect.fromLTWH(
                0,
                0,
                image.width.toDouble(),
                image.height.toDouble(),
              ));
    final validRegion =
        region != null &&
        image != null &&
        region.isFinite &&
        !region.isEmpty &&
        region.left >= 0 &&
        region.top >= 0 &&
        region.right <= image.width &&
        region.bottom <= image.height;
    final explicit =
        image != null &&
        source != null &&
        validRegion &&
        (widget.renderer == .auto || widget.renderer == .explicit);
    final live =
        (widget.renderer == .auto || widget.renderer == .backdrop) &&
        (source == null || widget.renderer == .backdrop) &&
        scene == null &&
        DropletCapabilities.supportsBackdrop;
    final optical =
        !material.isSolid &&
        radii != null &&
        (explicit || live || scene != null) &&
        !highContrast;
    final usePrefilter =
        (explicit || scene != null) &&
        DropletShaderPrograms.canPrefilter(material, explicit: true);
    // Release the lease even if the caller keeps the same source while
    // switching to clear glass, high contrast or the compositor.
    if ((!optical || !explicit || !usePrefilter) && _explicitBlurCached) {
      _releaseExplicitBlur();
      _explicitBindCache.invalidate();
    }
    // A bound sampler can retain an entire previous scene, even after its
    // Dart image handle was disposed. Retire it when leaving that renderer.
    if (!optical ||
        (_explicitShader != null && !explicit) ||
        (_sceneShader != null && scene == null)) {
      _retireShaders();
    }
    if (optical) {
      _ensureShader(
        DropletShaderPrograms.assetFor(
          material,
          explicit: explicit || scene != null,
          prefiltered: usePrefilter,
        ),
      );
    }
    final program = optical ? _loadedProgram : null;
    if (DropletDiagnostics.enabled &&
        widget.renderer == DropletRenderMode.explicit &&
        source != null &&
        !material.isSolid &&
        !highContrast &&
        (!explicit || program == null)) {
      DropletDiagnostics.count(DropletDiagnosticCounter.explicitFallback);
    }
    final padded = Padding(
      padding: widget.padding ?? EdgeInsets.zero,
      child: widget.child,
    );
    final content = widget.motion == null || widget.motion == theme.motion
        ? padded
        : DropletTheme(
            data: theme.copyWith(motion: widget.motion),
            child: padded,
          );
    Widget result;
    if (program != null && radii != null && explicit) {
      final shader = _explicitShader ??= program.fragmentShader();
      result = CustomPaint(
        painter: _ExplicitPainter(
          shader,
          _explicitPaint,
          image,
          region,
          radii,
          material,
          dpr,
          taps,
          usePrefilter ? _blurredForExplicit : null,
          _explicitBindCache,
        ),
        child: content,
      );
    } else if (program != null && radii != null && scene != null) {
      result = _ScenePaint(
        frame: scene,
        registry: sceneSub?.registry,
        shader: _sceneShader ??= program.fragmentShader(),
        radii: radii,
        material: material,
        dpr: dpr,
        taps: taps,
        prefiltered: usePrefilter,
        child: content,
      );
    } else if (program != null && radii != null && live) {
      result = _LiveBackdrop(
        program: program,
        material: material,
        radii: radii,
        dpr: dpr,
        taps: taps,
        view: View.of(context),
        backdropKey: DropletBackdropScope.of(context),
        child: content,
      );
    } else {
      // A fully transparent tint has no visible hue. Promoting transparent
      // black to opaque black can hide ordinary light-theme foregrounds.
      // Keep explicit nontransparent tint hues, but use a theme-neutral
      // opaque backer when there is no visible tint to preserve.
      final tint = highContrast
          ? material.tint.a == 0
                ? DropletTheme.brightnessOf(context) == Brightness.dark
                      ? const Color(0xFF000000)
                      : const Color(0xFFFFFFFF)
                : material.tint.withValues(alpha: 1)
          : material.tint;
      result = DecoratedBox(
        decoration: ShapeDecoration(color: tint, shape: widget.shape),
        child: content,
      );
      // On unsupported renderers a clear surface still has a modest frost.
      final sigma = material.isSolid
          ? 0.0
          : (material.blurSigma > 0 ? material.blurSigma : 3.0);
      if (sigma > 0 &&
          !highContrast &&
          image != null &&
          validRegion &&
          widget.renderer != .backdrop) {
        result = CustomPaint(
          painter: _FallbackImagePainter(
            image,
            region,
            sigma,
            _fallbackBlurFor(sigma),
            _fallbackPaint,
          ),
          child: result,
        );
      } else if (sigma > 0 && !highContrast) {
        result = BackdropFilter(
          filter: _fallbackBlurFor(sigma),
          backdropGroupKey: DropletBackdropScope.of(context),
          child: result,
        );
      }
    }
    final clipped = widget.clipBehavior == Clip.none
        ? result
        : ClipPath(
            clipper: ShapeBorderClipper(
              shape: widget.shape,
              textDirection: direction,
            ),
            clipBehavior: widget.clipBehavior,
            child: result,
          );
    final shape = widget.shape;
    if (shape is OutlinedBorder && shape.side != BorderSide.none) {
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: ShapeDecoration(shape: shape),
        child: clipped,
      );
    }
    final face = material.optics.face;
    if (program != null &&
        !highContrast &&
        _isEdgeFrost(material) &&
        face != null &&
        face.hairline > 0 &&
        face.share.isFinite &&
        face.share > 0) {
      return CustomPaint(
        foregroundPainter: _FaceHairlinePainter(
          shape,
          direction,
          radii,
          face,
          DropletTheme.brightnessOf(context),
        ),
        child: clipped,
      );
    }
    return clipped;
  }
}

/// Only automatic quality may request a reduction. Keep the original
/// material (including its identity) on the steady-state path.
DropletMaterial _reducedSurfaceMaterial(
  DropletMaterial material,
  int reduction,
) {
  if (reduction == 0) return material;
  final optics = material.optics;
  final clearPress = reduction >= 2 && optics.pressLight != null;
  if (optics.reflection == 0 && !clearPress) return material;
  return material.copyWith(
    optics: optics.copyWith(reflection: 0, clearPressLight: clearPress),
  );
}

// Engine shader filters receive the current render target, rather than a
// texture cropped to the glass. Recompute its candidate mapping during
// composition, not only paint: retained scrolling/translation can change the
// mapping while the render object's display list stays unchanged.
class _LiveBackdrop extends SingleChildRenderObjectWidget {
  const _LiveBackdrop({
    required this.program,
    required this.material,
    required this.radii,
    required this.dpr,
    required this.taps,
    required this.view,
    required this.backdropKey,
    required super.child,
  });
  final ui.FragmentProgram program;
  final DropletMaterial material;
  final BorderRadius radii;
  final double dpr, taps;
  final ui.FlutterView view;
  final BackdropKey? backdropKey;

  @override
  _RenderLiveBackdrop createRenderObject(BuildContext context) =>
      _RenderLiveBackdrop(
        program,
        material,
        radii,
        dpr,
        taps,
        view,
        backdropKey,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderLiveBackdrop renderObject,
  ) => renderObject.update(
    program,
    material,
    radii,
    dpr,
    taps,
    view,
    backdropKey,
  );
}

class _RenderLiveBackdrop extends RenderProxyBox {
  _RenderLiveBackdrop(
    this._program,
    this._material,
    this._radii,
    this._dpr,
    this._taps,
    this._view,
    this._backdropKey,
  );

  ui.FragmentProgram _program;
  DropletMaterial _material;
  BorderRadius _radii;
  double _dpr, _taps;
  ui.FlutterView _view;
  BackdropKey? _backdropKey;
  ui.ImageFilter? _filter;
  ui.FragmentShader? _shader, _retiredShader;

  ui.FragmentProgram? _boundProgram;
  DropletMaterial? _boundMaterial;
  BorderRadius? _boundRadii;
  double _boundDpr = 0;
  double _boundTaps = 0;
  Size? _boundSize;

  double _rootLeft = 0, _rootTop = 0, _rootWidth = 0, _rootHeight = 0;
  double _rootScaleX = 0, _rootScaleY = 0;
  bool _rootPresent = false, _rootValid = false;

  double _firstLeft = 0, _firstTop = 0, _firstWidth = 0, _firstHeight = 0;
  double _firstScaleX = 0, _firstScaleY = 0;
  bool _firstPresent = false, _firstValid = false;

  double _secondLeft = 0, _secondTop = 0, _secondWidth = 0, _secondHeight = 0;
  double _secondScaleX = 0, _secondScaleY = 0;
  bool _secondPresent = false, _secondValid = false;

  double _boundRootLeft = 0,
      _boundRootTop = 0,
      _boundRootWidth = 0,
      _boundRootHeight = 0;
  double _boundRootScaleX = 0, _boundRootScaleY = 0;
  bool _boundRootPresent = false, _boundRootValid = false;

  double _boundFirstLeft = 0,
      _boundFirstTop = 0,
      _boundFirstWidth = 0,
      _boundFirstHeight = 0;
  double _boundFirstScaleX = 0, _boundFirstScaleY = 0;
  bool _boundFirstPresent = false, _boundFirstValid = false;

  double _boundSecondLeft = 0,
      _boundSecondTop = 0,
      _boundSecondWidth = 0,
      _boundSecondHeight = 0;
  double _boundSecondScaleX = 0, _boundSecondScaleY = 0;
  bool _boundSecondPresent = false, _boundSecondValid = false;

  void update(
    ui.FragmentProgram program,
    DropletMaterial material,
    BorderRadius radii,
    double dpr,
    double taps,
    ui.FlutterView view,
    BackdropKey? backdropKey,
  ) {
    if (program == _program &&
        material == _material &&
        radii == _radii &&
        dpr == _dpr &&
        taps == _taps &&
        view == _view &&
        backdropKey == _backdropKey) {
      return;
    }
    _program = program;
    _material = material;
    _radii = radii;
    _dpr = dpr;
    _taps = taps;
    _view = view;
    _backdropKey = backdropKey;
    markNeedsPaint();
  }

  void _storeTarget(
    int slot,
    double left,
    double top,
    double width,
    double height,
    double scaleX,
    double scaleY, {
    required bool present,
    required bool valid,
  }) {
    if (slot == 0) {
      _rootLeft = left;
      _rootTop = top;
      _rootWidth = width;
      _rootHeight = height;
      _rootScaleX = scaleX;
      _rootScaleY = scaleY;
      _rootPresent = present;
      _rootValid = valid;
    } else if (slot == 1) {
      _firstLeft = left;
      _firstTop = top;
      _firstWidth = width;
      _firstHeight = height;
      _firstScaleX = scaleX;
      _firstScaleY = scaleY;
      _firstPresent = present;
      _firstValid = valid;
    } else {
      _secondLeft = left;
      _secondTop = top;
      _secondWidth = width;
      _secondHeight = height;
      _secondScaleX = scaleX;
      _secondScaleY = scaleY;
      _secondPresent = present;
      _secondValid = valid;
    }
  }

  void _target(
    RenderObject? ancestor,
    double ratio,
    double extentWidth,
    double extentHeight,
    int slot,
    bool present,
  ) {
    if (!attached ||
        !extentWidth.isFinite ||
        !extentHeight.isFinite ||
        extentWidth <= 0 ||
        extentHeight <= 0 ||
        !ratio.isFinite ||
        ratio <= 0) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.liveCandidateUnknown);
      }
      _storeTarget(slot, 0, 0, 0, 0, 0, 0, present: present, valid: false);
      return;
    }
    final transformSpan = DropletDiagnostics.enabled
        ? DropletDiagnostics.start()
        : null;
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.liveTransformCalls);
    }
    final m = getTransformTo(ancestor).storage;
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.finish(
        DropletDiagnosticTimer.liveTransformWall,
        transformSpan,
      );
    }
    const eps = 1e-8;
    var finite = true;
    for (var i = 0; i < 16; i++) {
      if (!m[i].isFinite) {
        finite = false;
        break;
      }
    }
    if (!finite ||
        m[0] <= 0 ||
        m[5] <= 0 ||
        m[1].abs() > eps ||
        m[4].abs() > eps ||
        m[3].abs() > eps ||
        m[7].abs() > eps ||
        (m[15] - 1).abs() > eps) {
      // The extent is known even when the transform cannot be represented.
      // Preserve it so an equal-size valid candidate cannot incorrectly win.
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(
          DropletDiagnosticCounter.liveCandidateUnsupported,
        );
      }
      _storeTarget(
        slot,
        0,
        0,
        extentWidth,
        extentHeight,
        0,
        0,
        present: present,
        valid: false,
      );
      return;
    }
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.liveCandidateValid);
    }
    _storeTarget(
      slot,
      m[12] * ratio,
      m[13] * ratio,
      extentWidth,
      extentHeight,
      m[0] * ratio,
      m[5] * ratio,
      present: present,
      valid: true,
    );
  }

  ui.ImageFilter? _resolveFilter() {
    if (!DropletDiagnostics.enabled) return _resolveFilterImpl();
    DropletDiagnostics.count(DropletDiagnosticCounter.liveResolve);
    final span = DropletDiagnostics.start();
    try {
      return _resolveFilterImpl();
    } finally {
      DropletDiagnostics.finish(DropletDiagnosticTimer.liveResolveWall, span);
    }
  }

  ui.ImageFilter? _resolveFilterImpl() {
    final physicalSize = _view.physicalSize;
    _target(
      null,
      _view.devicePixelRatio,
      physicalSize.width,
      physicalSize.height,
      0,
      true,
    );
    // Submitting even an identity filter under rotation can introduce an
    // extra resampling pass in the engine. The current optical mapping does
    // not support this geometry; omit the filter, not just its shading.
    if (_rootScaleX <= 0 || _rootScaleY <= 0) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.liveRootRejected);
      }
      return null;
    }
    _storeTarget(1, 0, 0, 0, 0, 0, 0, present: false, valid: false);
    _storeTarget(2, 0, 0, 0, 0, 0, 0, present: false, valid: false);
    var found = 0;
    RenderObject? ancestor = parent;
    while (ancestor != null && found < 2) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.liveAncestorVisits);
      }
      if (ancestor is RenderRepaintBoundary && ancestor.hasSize) {
        _target(
          ancestor,
          _dpr,
          (ancestor.size.width * _dpr).ceilToDouble(),
          (ancestor.size.height * _dpr).ceilToDouble(),
          found == 0 ? 1 : 2,
          true,
        );
        found++;
      }
      ancestor = ancestor.parent;
    }
    final hit =
        _filter != null &&
        _boundProgram == _program &&
        _boundMaterial == _material &&
        _boundRadii == _radii &&
        _boundDpr == _dpr &&
        _boundTaps == _taps &&
        _boundSize == size &&
        _boundRootPresent == _rootPresent &&
        _boundRootValid == _rootValid &&
        _boundRootLeft == _rootLeft &&
        _boundRootTop == _rootTop &&
        _boundRootWidth == _rootWidth &&
        _boundRootHeight == _rootHeight &&
        _boundRootScaleX == _rootScaleX &&
        _boundRootScaleY == _rootScaleY &&
        _boundFirstPresent == _firstPresent &&
        _boundFirstValid == _firstValid &&
        _boundFirstLeft == _firstLeft &&
        _boundFirstTop == _firstTop &&
        _boundFirstWidth == _firstWidth &&
        _boundFirstHeight == _firstHeight &&
        _boundFirstScaleX == _firstScaleX &&
        _boundFirstScaleY == _firstScaleY &&
        _boundSecondPresent == _secondPresent &&
        _boundSecondValid == _secondValid &&
        _boundSecondLeft == _secondLeft &&
        _boundSecondTop == _secondTop &&
        _boundSecondWidth == _secondWidth &&
        _boundSecondHeight == _secondHeight &&
        _boundSecondScaleX == _secondScaleX &&
        _boundSecondScaleY == _secondScaleY;
    if (hit) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.liveBindingHit);
      }
      return _filter!;
    }
    final bindSpan = DropletDiagnostics.enabled
        ? DropletDiagnostics.start()
        : null;
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.liveBindingMiss);
    }
    final shader = _program.fragmentShader();
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.liveShaderCreated);
    }
    _bind(shader, _material, _radii, _dpr, _taps, size: size, live: true);
    var slot = _material.optics.pressLight == null ? 42 : 53;
    shader
      ..setFloat(slot++, _rootLeft)
      ..setFloat(slot++, _rootTop)
      ..setFloat(slot++, _rootWidth)
      ..setFloat(slot++, _rootHeight)
      ..setFloat(slot++, _firstLeft)
      ..setFloat(slot++, _firstTop)
      ..setFloat(slot++, _firstWidth)
      ..setFloat(slot++, _firstHeight)
      ..setFloat(slot++, _secondLeft)
      ..setFloat(slot++, _secondTop)
      ..setFloat(slot++, _secondWidth)
      ..setFloat(slot++, _secondHeight)
      ..setFloat(slot++, _rootScaleX)
      ..setFloat(slot++, _rootScaleY)
      ..setFloat(slot++, _firstScaleX)
      ..setFloat(slot++, _firstScaleY)
      ..setFloat(slot++, _secondScaleX)
      ..setFloat(slot++, _secondScaleY);
    if (_isEdgeFrost(_material)) {
      _bindFace(shader, slot, _material.optics.face);
    }
    final next = ui.ImageFilter.shader(
      shader,
      filterQuality: FilterQuality.low,
    );
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.liveFilterCreated);
      DropletDiagnostics.finish(
        DropletDiagnosticTimer.liveBindAndFilterWall,
        bindSpan,
      );
    }
    // Keep the immediately preceding shader wrapper through the next
    // composition; never mutate uniforms belonging to a submitted filter.
    _retiredShader?.dispose();
    _retiredShader = _shader;
    _shader = shader;
    _filter = next;
    _boundProgram = _program;
    _boundMaterial = _material;
    _boundRadii = _radii;
    _boundDpr = _dpr;
    _boundTaps = _taps;
    _boundSize = size;
    _boundRootPresent = _rootPresent;
    _boundRootValid = _rootValid;
    _boundRootLeft = _rootLeft;
    _boundRootTop = _rootTop;
    _boundRootWidth = _rootWidth;
    _boundRootHeight = _rootHeight;
    _boundRootScaleX = _rootScaleX;
    _boundRootScaleY = _rootScaleY;
    _boundFirstPresent = _firstPresent;
    _boundFirstValid = _firstValid;
    _boundFirstLeft = _firstLeft;
    _boundFirstTop = _firstTop;
    _boundFirstWidth = _firstWidth;
    _boundFirstHeight = _firstHeight;
    _boundFirstScaleX = _firstScaleX;
    _boundFirstScaleY = _firstScaleY;
    _boundSecondPresent = _secondPresent;
    _boundSecondValid = _secondValid;
    _boundSecondLeft = _secondLeft;
    _boundSecondTop = _secondTop;
    _boundSecondWidth = _secondWidth;
    _boundSecondHeight = _secondHeight;
    _boundSecondScaleX = _secondScaleX;
    _boundSecondScaleY = _secondScaleY;
    return next;
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) {
      layer = null;
      return;
    }
    final mapped =
        (layer as _LiveBackdropLayer?) ?? _LiveBackdropLayer(_resolveFilter);
    mapped.backdropKey = _backdropKey;
    layer = mapped;
    context.pushLayer(mapped, super.paint, offset);
  }

  @override
  void dispose() {
    _shader?.dispose();
    _retiredShader?.dispose();
    super.dispose();
  }
}

class _LiveBackdropLayer extends BackdropFilterLayer {
  _LiveBackdropLayer(this.resolve);
  final ui.ImageFilter? Function() resolve;

  // A retained ancestor can move without repainting this lens. Let Flutter
  // submit the shared key for disjoint inputs, while resolving each lens's
  // own positional uniforms on every composition.
  @override
  bool get alwaysNeedsAddToScene => true;

  // BackdropFilterLayer setters normally mark a retained layer dirty.
  // Layer forbids marking an always-composited layer dirty a second time.
  @override
  void markNeedsAddToScene() {}

  @override
  void addToScene(ui.SceneBuilder builder) {
    filter = resolve();
    if (filter == null) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.liveBackdropSkip);
      }
      engineLayer = null;
      addChildrenToScene(builder);
      return;
    }
    super.addToScene(builder);
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.liveBackdropPush);
    }
  }
}

// Paint-time mapping preserves ordinary layout/scroll offsets without measuring
// in build or introducing per-surface asynchronous snapshots. The frame's
// background handle is retained by each render object until its next update.
class _ScenePaint extends SingleChildRenderObjectWidget {
  const _ScenePaint({
    required this.frame,
    required this.registry,
    required this.shader,
    required this.radii,
    required this.material,
    required this.dpr,
    required this.taps,
    required this.prefiltered,
    required super.child,
  });
  final ValueListenable<DropletSceneFrame?> frame;
  final DropletSceneDemandRegistry? registry;
  final ui.FragmentShader shader;
  final BorderRadius radii;
  final DropletMaterial material;
  final double dpr, taps;
  final bool prefiltered;

  @override
  _RenderScenePaint createRenderObject(BuildContext context) =>
      _RenderScenePaint(
        frame,
        registry,
        shader,
        radii,
        material,
        dpr,
        taps,
        prefiltered,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderScenePaint renderObject,
  ) => renderObject.update(
    frame,
    registry,
    shader,
    radii,
    material,
    dpr,
    taps,
    prefiltered,
  );
}

class _RenderScenePaint extends RenderProxyBox {
  _RenderScenePaint(
    this._frames,
    this._registry,
    this._shader,
    this._radii,
    this._material,
    this._dpr,
    this._taps,
    this._prefiltered,
  ) {
    _frame = _frames.value;
    _image = _frame?.image.clone();
  }

  ValueListenable<DropletSceneFrame?> _frames;
  DropletSceneDemandRegistry? _registry;
  DropletSceneFrame? _frame;
  ui.Image? _image;
  ui.Image? _blurred;
  double? _blurredSigma;
  double? _blurredGamma;
  Object? _boundStatic;
  Rect? _boundRegion;
  final Paint _paint = Paint();
  final Paint _tintPaint = Paint();
  ui.FragmentShader _shader;
  BorderRadius _radii;
  DropletMaterial _material;
  double _dpr, _taps;
  bool _prefiltered;

  void update(
    ValueListenable<DropletSceneFrame?> frame,
    DropletSceneDemandRegistry? registry,
    ui.FragmentShader shader,
    BorderRadius radii,
    DropletMaterial material,
    double dpr,
    double taps,
    bool prefiltered,
  ) {
    if (frame == _frames &&
        identical(registry, _registry) &&
        shader == _shader &&
        radii == _radii &&
        material == _material &&
        dpr == _dpr &&
        taps == _taps &&
        prefiltered == _prefiltered) {
      return;
    }
    if (!identical(registry, _registry)) {
      if (attached) _registry?.detach(this);
      _registry = registry;
      if (attached) _registry?.attach(this);
    }
    if (frame != _frames) {
      if (attached) _frames.removeListener(_frameChanged);
      _frames = frame;
      _frameChanged();
      if (attached) _frames.addListener(_frameChanged);
    }
    final nextGamma = material.optics.face?.gamma ?? 1.0;
    if (!prefiltered ||
        material.blurSigma != _blurredSigma ||
        nextGamma != _blurredGamma) {
      _blurred?.dispose();
      _blurred = null;
      _blurredSigma = null;
      _blurredGamma = null;
    }
    _shader = shader;
    _radii = radii;
    _material = material;
    _dpr = dpr;
    _taps = taps;
    _prefiltered = prefiltered;
    markNeedsPaint();
  }

  void _frameChanged() {
    final frame = _frames.value;
    if (identical(frame, _frame)) return;
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.sceneFrameChanged);
    }
    final next = frame?.image.clone();
    if (attached) _frame?.geometryChanges?.removeListener(markNeedsPaint);
    _image?.dispose();
    _image = next;
    _blurred?.dispose();
    _blurred = null;
    _blurredSigma = null;
    _blurredGamma = null;
    _frame = frame;
    _boundStatic = null;
    _boundRegion = null;
    if (attached) frame?.geometryChanges?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  Rect? _sourceRegion(DropletSceneFrame frame, ui.Image image) {
    if (!DropletDiagnostics.enabled) return _sourceRegionImpl(frame, image);
    DropletDiagnostics.count(DropletDiagnosticCounter.sceneRegionResolve);
    final span = DropletDiagnostics.start();
    try {
      final result = _sourceRegionImpl(frame, image);
      if (result == null) {
        DropletDiagnostics.count(DropletDiagnosticCounter.sceneRegionRejected);
      }
      return result;
    } finally {
      DropletDiagnostics.finish(DropletDiagnosticTimer.sceneRegionWall, span);
    }
  }

  Rect? _sourceRegionImpl(DropletSceneFrame frame, ui.Image image) {
    final boundary = frame.boundary;
    if (!boundary.attached ||
        !boundary.hasSize ||
        boundary.size != frame.logicalSize ||
        boundary.owner != owner) {
      _registry?.report(this, null);
      return null;
    }
    // Explicit mapping supports translation and positive axis-aligned scale.
    // Rotation, shear, perspective and flipped axes cannot use a rectangular
    // sampler mapping without additional shader transforms.
    final transform = getTransformTo(boundary);
    final m = transform.storage;
    const eps = 1e-8;
    if (m[0] <= 0 ||
        m[5] <= 0 ||
        m[1].abs() > eps ||
        m[4].abs() > eps ||
        m[3].abs() > eps ||
        m[7].abs() > eps ||
        (m[15] - 1).abs() > eps) {
      _registry?.report(this, null);
      return null;
    }
    final rect = MatrixUtils.transformRect(transform, Offset.zero & size);
    // Default full-source scenes pass no demand registry. Creating a
    // SceneCaptureDemand (including localReach math) is only needed for
    // regional pickup or regional frame mapping.
    if (_registry != null || frame.isRegional) {
      final demand = SceneCaptureDemand(
        localSize: size,
        sceneRect: rect,
        material: _material,
        devicePixelRatio: _dpr,
      );
      final eligible = demand.localReach != null;
      _registry?.report(this, eligible ? demand : null);
      if (frame.isRegional) {
        final mapped = eligible ? frame.regionForDemand(demand) : null;
        if (mapped == null) {
          _registry?.requestCoverageRecapture();
          return null;
        }
        return mapped;
      }
    }
    final sx = image.width / frame.logicalSize.width;
    final sy = image.height / frame.logicalSize.height;
    final region = Rect.fromLTRB(
      rect.left * sx,
      rect.top * sy,
      rect.right * sx,
      rect.bottom * sy,
    );
    if (!region.isFinite ||
        region.isEmpty ||
        !region.overlaps(
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        )) {
      return null;
    }
    return region;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!size.isEmpty) {
      if (DropletDiagnostics.enabled) {
        DropletDiagnostics.count(DropletDiagnosticCounter.scenePaint);
      }
      final canvas = context.canvas;
      final frame = _frame, image = _image;
      final region = frame == null || image == null
          ? null
          : _sourceRegion(frame, image);
      if (region != null && image != null && frame != null) {
        ui.Image sampledImage = image;
        if (_material.optics.reflection > 0) {
          final withNeighbors = frame.imageWithNeighbors();
          if (withNeighbors != null) sampledImage = withNeighbors;
        }
        ui.Image? blurred;
        final gamma = _material.optics.face?.gamma ?? 1.0;
        var decodeGamma = gamma;
        if (_prefiltered) {
          if (_blurred == null ||
              _blurredSigma != _material.blurSigma ||
              _blurredGamma != gamma) {
            _blurred?.dispose();
            _blurred = frame
                .prefilteredForSigma(_material.blurSigma, gamma: gamma)
                ?.clone();
            _blurredSigma = _blurred == null ? null : _material.blurSigma;
            _blurredGamma = _blurred == null ? null : gamma;
          }
          if (_blurred == null) decodeGamma = 1.0;
          blurred = _blurred ?? sampledImage;
        }
        final binding = (
          _shader,
          sampledImage,
          blurred,
          size,
          _radii,
          _material,
          _dpr,
          _taps,
          decodeGamma,
        );
        final fullBind = _boundStatic != binding;
        if (fullBind || _boundRegion != region) {
          final bindSpan = DropletDiagnostics.enabled
              ? DropletDiagnostics.start()
              : null;
          if (DropletDiagnostics.enabled) {
            DropletDiagnostics.count(DropletDiagnosticCounter.sceneBindingMiss);
          }
          if (fullBind) {
            _bind(
              _shader,
              _material,
              _radii,
              _dpr,
              _taps,
              image: sampledImage,
              blurredImage: blurred,
              region: region,
              size: size,
              faceGammaOverride: decodeGamma,
            );
            _boundStatic = binding;
            _paint.shader = _shader;
            if (DropletDiagnostics.enabled) {
              DropletDiagnostics.count(DropletDiagnosticCounter.sceneFullBind);
            }
          } else {
            // Same per-surface shader, retained image and static uniforms.
            // Match the full binder's arithmetic and float ABI exactly.
            final w = sampledImage.width.toDouble();
            final h = sampledImage.height.toDouble();
            _shader.setFloat(4, region.left / w);
            _shader.setFloat(5, region.top / h);
            _shader.setFloat(6, region.width / w);
            _shader.setFloat(7, region.height / h);
            if (DropletDiagnostics.enabled) {
              DropletDiagnostics.count(
                DropletDiagnosticCounter.sceneRegionBind,
              );
            }
          }
          _boundRegion = region;
          if (DropletDiagnostics.enabled) {
            DropletDiagnostics.finish(
              DropletDiagnosticTimer.sceneBindWall,
              bindSpan,
            );
          }
        } else if (DropletDiagnostics.enabled) {
          DropletDiagnostics.count(DropletDiagnosticCounter.sceneBindingHit);
        }
        canvas.save();
        canvas.translate(offset.dx, offset.dy);
        // The enclosing antialiased shape owns edge coverage. As with the
        // explicit painter, drawPaint avoids fractional tight-rect runtime
        // shader raster remapping while preserving local sample coordinates.
        canvas.drawPaint(_paint);
        if (DropletDiagnostics.enabled) {
          DropletDiagnostics.count(DropletDiagnosticCounter.sceneOpticalDraw);
          frame.recordDiagnosticOpticalDraw(region);
        }
        canvas.restore();
      } else {
        // Never show an unrelated portion of the captured background.
        _tintPaint.color = _material.tint;
        canvas.drawRect(offset & size, _tintPaint);
        if (DropletDiagnostics.enabled) {
          DropletDiagnostics.count(DropletDiagnosticCounter.sceneTintDraw);
        }
      }
    }
    super.paint(context, offset);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _registry?.attach(this);
    _frame?.geometryChanges?.addListener(markNeedsPaint);
    _frames.addListener(_frameChanged);
    _frameChanged();
  }

  @override
  void detach() {
    _registry?.detach(this);
    _frames.removeListener(_frameChanged);
    _frame?.geometryChanges?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void dispose() {
    _registry?.detach(this);
    _blurred?.dispose();
    _image?.dispose();
    super.dispose();
  }
}

bool _isEdgeFrost(DropletMaterial material) =>
    !material.isSolid &&
    !material.isTinted &&
    material.blurSigma > .01 &&
    material.optics.bendMode == .edge;

void _bindFace(
  ui.FragmentShader shader,
  int slot,
  DropletFaceProfile? face, {
  double? gammaOverride,
}) {
  if (face == null) {
    shader
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 1)
      ..setFloat(slot++, 1)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, -1)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0)
      ..setFloat(slot++, 0);
    return;
  }
  final dye = face.dye;
  // Release-safe clamp: non-finite values fall back to full face (legacy).
  final share = face.share.isFinite ? face.share.clamp(0.0, 1.0) : 1.0;
  shader
    ..setFloat(slot++, face.lift)
    ..setFloat(slot++, face.gain)
    ..setFloat(slot++, face.curve)
    ..setFloat(slot++, face.saturation)
    ..setFloat(slot++, gammaOverride ?? face.gamma)
    ..setFloat(slot++, face.shine)
    ..setFloat(slot++, face.sheen)
    ..setFloat(slot++, face.follow)
    ..setFloat(slot++, 1)
    ..setFloat(slot++, face.kitLight)
    ..setFloat(slot++, face.spill)
    ..setFloat(slot++, 1.0 - share)
    ..setFloat(slot++, dye?.r ?? 0)
    ..setFloat(slot++, dye?.g ?? 0)
    ..setFloat(slot++, dye?.b ?? 0)
    ..setFloat(slot++, dye?.a ?? 0);
}

// Float ABI: input size(2), logical size(2), source(4), corners(4),
// optics(4), look(4), tint(4), tuning(4), options(2),
// profile(4), detail(4), environment(4), optional press(11),
// optional live(18), optional edge-frost face(16).
void _bind(
  ui.FragmentShader shader,
  DropletMaterial material,
  BorderRadius radii,
  double dpr,
  double taps, {
  ui.Image? image,
  ui.Image? blurredImage,
  Rect? region,
  Size? size,
  bool live = false,
  double? faceGammaOverride,
}) {
  final o = material.optics;
  final tint = material.tint;
  final source = region ?? const Rect.fromLTWH(0, 0, 1, 1);
  final w = image?.width.toDouble() ?? 1;
  final h = image?.height.toDouble() ?? 1;
  shader
    ..setFloat(0, w)
    ..setFloat(1, h)
    ..setFloat(2, size?.width ?? 0)
    ..setFloat(3, size?.height ?? 0)
    ..setFloat(4, source.left / w)
    ..setFloat(5, source.top / h)
    ..setFloat(6, source.width / w)
    ..setFloat(7, source.height / h)
    ..setFloat(8, radii.topLeft.x)
    ..setFloat(9, radii.topRight.x)
    ..setFloat(10, radii.bottomRight.x)
    ..setFloat(11, radii.bottomLeft.x)
    ..setFloat(12, o.refraction)
    ..setFloat(13, o.dispersion)
    ..setFloat(14, o.magnify)
    ..setFloat(15, o.thickness)
    ..setFloat(16, material.blurSigma)
    ..setFloat(17, o.saturation)
    ..setFloat(18, o.light)
    ..setFloat(19, dpr)
    ..setFloat(20, tint.r)
    ..setFloat(21, tint.g)
    ..setFloat(22, tint.b)
    ..setFloat(23, tint.a)
    ..setFloat(24, o.bendCurve)
    ..setFloat(25, o.bendDepth)
    ..setFloat(26, o.frostMix)
    ..setFloat(27, 0)
    ..setFloat(28, taps)
    ..setFloat(29, 0)
    ..setFloat(30, o.bendMode.index.toDouble())
    ..setFloat(31, o.bezelDepth)
    ..setFloat(32, o.bezelZoom)
    ..setFloat(33, o.bezelShine)
    ..setFloat(34, o.clearBlur)
    ..setFloat(35, o.clearBlurEdge)
    ..setFloat(36, o.frostEdge)
    ..setFloat(37, image != null ? o.reflection : 0)
    ..setFloat(38, 0)
    ..setFloat(39, 0)
    ..setFloat(40, o.reflectionReach)
    ..setFloat(41, 0);
  var nextSlot = 42;
  if (o.pressLight case final press? when o.bendMode == .edge) {
    final direction = press.normalizedDirection;
    shader
      ..setFloat(42, direction.dx)
      ..setFloat(43, direction.dy)
      ..setFloat(44, press.directionalMix)
      ..setFloat(45, press.glow.center.dx)
      ..setFloat(46, press.glow.center.dy)
      ..setFloat(47, press.glow.radius)
      ..setFloat(48, press.glow.amount)
      ..setFloat(49, press.white.center.dx)
      ..setFloat(50, press.white.center.dy)
      ..setFloat(51, press.white.radius)
      ..setFloat(52, press.white.amount);
    nextSlot = 53;
  }
  if (!live && _isEdgeFrost(material)) {
    _bindFace(shader, nextSlot, o.face, gammaOverride: faceGammaOverride);
  }
  if (image != null) {
    shader.setImageSampler(0, image, filterQuality: FilterQuality.low);
  }
  if (blurredImage != null) {
    shader.setImageSampler(1, blurredImage, filterQuality: FilterQuality.low);
  }
}

final class _ExplicitBindCache {
  Object? _boundStatic;
  Rect? _boundRegion;

  void invalidate() {
    _boundStatic = null;
    _boundRegion = null;
  }
}

class _ExplicitPainter extends CustomPainter {
  const _ExplicitPainter(
    this.shader,
    this.paintObject,
    this.image,
    this.region,
    this.radii,
    this.material,
    this.dpr,
    this.taps,
    this.resolveBlurred,
    this.cache,
  );
  final ui.FragmentShader shader;
  final Paint paintObject;
  final ui.Image image;
  final Rect region;
  final BorderRadius radii;
  final DropletMaterial material;
  final double dpr;
  final double taps;
  final ui.Image? Function(ui.Image, Rect, Size, double, double)?
  resolveBlurred;
  final _ExplicitBindCache cache;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bindSpan = DropletDiagnostics.enabled
        ? DropletDiagnostics.start()
        : null;
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.explicitPaint);
    }
    final prefiltered = resolveBlurred != null;
    final gamma = material.optics.face?.gamma ?? 1.0;
    final resolved = prefiltered
        ? resolveBlurred!(image, region, size, material.blurSigma, gamma)
        : null;
    final decodeGamma = (prefiltered && resolved == null) ? 1.0 : gamma;
    final blurred = prefiltered ? (resolved ?? image) : null;
    final binding = (
      shader,
      image,
      blurred,
      size,
      radii,
      material,
      dpr,
      taps,
      decodeGamma,
    );
    final fullBind = cache._boundStatic != binding;
    if (fullBind || cache._boundRegion != region) {
      if (fullBind) {
        _bind(
          shader,
          material,
          radii,
          dpr,
          taps,
          image: image,
          blurredImage: blurred,
          region: region,
          size: size,
          faceGammaOverride: decodeGamma,
        );
        cache._boundStatic = binding;
        paintObject.shader = shader;
      } else {
        // Same per-surface shader, retained image and static uniforms.
        // Match the full binder's arithmetic and float ABI exactly.
        final w = image.width.toDouble();
        final h = image.height.toDouble();
        shader
          ..setFloat(4, region.left / w)
          ..setFloat(5, region.top / h)
          ..setFloat(6, region.width / w)
          ..setFloat(7, region.height / h);
      }
      cache._boundRegion = region;
    }
    if (DropletDiagnostics.enabled) {
      DropletDiagnostics.count(DropletDiagnosticCounter.explicitBind);
      DropletDiagnostics.finish(
        DropletDiagnosticTimer.explicitBindWall,
        bindSpan,
      );
    }
    // DropletSurface's enclosing ShapeBorder ClipPath owns coverage. A tight
    // drawRect can quantize fragment-local coordinates on Windows at fractional
    // placements, even when its geometry extends beyond the clip. Clipped
    // drawPaint preserves the nominal shader mapping without a DPR bias.
    canvas.drawPaint(paintObject);
  }

  @override
  bool shouldRepaint(_ExplicitPainter oldDelegate) =>
      shader != oldDelegate.shader ||
      image != oldDelegate.image ||
      region != oldDelegate.region ||
      radii != oldDelegate.radii ||
      material != oldDelegate.material ||
      dpr != oldDelegate.dpr ||
      taps != oldDelegate.taps ||
      (resolveBlurred != null) != (oldDelegate.resolveBlurred != null);
}

class _FaceHairlinePainter extends CustomPainter {
  const _FaceHairlinePainter(
    this.shape,
    this.direction,
    this.radii,
    this.face,
    this.brightness,
  );
  final ShapeBorder shape;
  final TextDirection direction;
  final BorderRadius? radii;
  final DropletFaceProfile face;
  final Brightness brightness;

  // Upstream faceHairline (engine.ts:1286-1288): 0.85 logical px stroke just
  // outside the rim (d in [0, 0.85]), modulated by mix(cap, 1, 1 - |n.y|).
  // Straight vertical sides keep full flank alpha along their entire height;
  // corner arcs evaluate normalY = sin(theta). Uses a brightness-derived
  // page luma estimate (0.93 light, 0.08 dark clamped at 0.35 inside
  // hairlineAlpha).
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty ||
        face.hairline <= 0 ||
        !face.share.isFinite ||
        face.share <= 0) {
      return;
    }
    final pageLuma = brightness == Brightness.dark ? 0.08 : 0.93;
    final capAlpha = face.hairlineAlpha(pageLuma: pageLuma, normalY: 1.0);
    final flankAlpha = face.hairlineAlpha(pageLuma: pageLuma, normalY: 0.0);
    if (capAlpha <= 0 && flankAlpha <= 0) return;
    final rect = (Offset.zero & size).inflate(0.425);
    final resolved = radii;
    if (resolved == null) {
      final path = shape.getOuterPath(rect, textDirection: direction);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85
        ..shader = ui.Gradient.linear(
          Offset(0, rect.top),
          Offset(0, rect.bottom),
          [
            Color.from(alpha: capAlpha, red: 0, green: 0, blue: 0),
            Color.from(alpha: flankAlpha, red: 0, green: 0, blue: 0),
            Color.from(alpha: capAlpha, red: 0, green: 0, blue: 0),
          ],
          const [0.0, 0.5, 1.0],
        );
      canvas.drawPath(path, paint);
      return;
    }
    final maxR = rect.shortestSide * 0.5;
    final tl = math.min(resolved.topLeft.x + 0.425, maxR);
    final tr = math.min(resolved.topRight.x + 0.425, maxR);
    final br = math.min(resolved.bottomRight.x + 0.425, maxR);
    final bl = math.min(resolved.bottomLeft.x + 0.425, maxR);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85
      ..strokeCap = StrokeCap.butt;
    if (capAlpha > 0) {
      paint.color = Color.from(alpha: capAlpha, red: 0, green: 0, blue: 0);
      if (rect.right - tr > rect.left + tl) {
        canvas.drawLine(
          Offset(rect.left + tl, rect.top),
          Offset(rect.right - tr, rect.top),
          paint,
        );
      }
      if (rect.right - br > rect.left + bl) {
        canvas.drawLine(
          Offset(rect.left + bl, rect.bottom),
          Offset(rect.right - br, rect.bottom),
          paint,
        );
      }
    }
    if (flankAlpha > 0) {
      paint.color = Color.from(alpha: flankAlpha, red: 0, green: 0, blue: 0);
      if (rect.bottom - bl > rect.top + tl) {
        canvas.drawLine(
          Offset(rect.left, rect.top + tl),
          Offset(rect.left, rect.bottom - bl),
          paint,
        );
      }
      if (rect.bottom - br > rect.top + tr) {
        canvas.drawLine(
          Offset(rect.right, rect.top + tr),
          Offset(rect.right, rect.bottom - br),
          paint,
        );
      }
    }
    void drawArc(Offset center, double radius, double start, double sweep) {
      if (radius <= 0) return;
      const segments = 6;
      for (var i = 0; i < segments; i++) {
        final a0 = start + sweep * (i / segments);
        final a1 = start + sweep * ((i + 1) / segments);
        final mid = (a0 + a1) * 0.5;
        final alpha = face.hairlineAlpha(
          pageLuma: pageLuma,
          normalY: math.sin(mid),
        );
        if (alpha <= 0) continue;
        paint.color = Color.from(alpha: alpha, red: 0, green: 0, blue: 0);
        canvas.drawLine(
          Offset(
            center.dx + radius * math.cos(a0),
            center.dy + radius * math.sin(a0),
          ),
          Offset(
            center.dx + radius * math.cos(a1),
            center.dy + radius * math.sin(a1),
          ),
          paint,
        );
      }
    }

    drawArc(Offset(rect.left + tl, rect.top + tl), tl, math.pi, math.pi / 2);
    drawArc(
      Offset(rect.right - tr, rect.top + tr),
      tr,
      -math.pi / 2,
      math.pi / 2,
    );
    drawArc(Offset(rect.right - br, rect.bottom - br), br, 0, math.pi / 2);
    drawArc(
      Offset(rect.left + bl, rect.bottom - bl),
      bl,
      math.pi / 2,
      math.pi / 2,
    );
  }

  @override
  bool shouldRepaint(_FaceHairlinePainter oldDelegate) =>
      shape != oldDelegate.shape ||
      direction != oldDelegate.direction ||
      radii != oldDelegate.radii ||
      face != oldDelegate.face ||
      brightness != oldDelegate.brightness;
}

class _FallbackImagePainter extends CustomPainter {
  const _FallbackImagePainter(
    this.image,
    this.region,
    this.sigma,
    this.imageFilter,
    this.paintObject,
  );
  final ui.Image image;
  final Rect region;
  final double sigma;
  final ui.ImageFilter imageFilter;
  final Paint paintObject;

  @override
  void paint(Canvas canvas, Size size) {
    paintObject
      ..imageFilter = imageFilter
      ..filterQuality = FilterQuality.low;
    canvas.drawImageRect(image, region, Offset.zero & size, paintObject);
  }

  @override
  bool shouldRepaint(_FallbackImagePainter oldDelegate) =>
      image != oldDelegate.image ||
      region != oldDelegate.region ||
      sigma != oldDelegate.sigma ||
      imageFilter != oldDelegate.imageFilter;
}
