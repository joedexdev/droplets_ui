import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import 'droplet_adaptive_quality.dart';
import 'droplet_cohesion_painter.dart';
import 'droplet_material.dart';
import 'droplet_merged_surface.dart' show DropletMergedShadow;
import 'droplet_prefilter.dart';
import 'droplet_shader_programs.dart';
import 'droplet_source.dart';

typedef _CohesionPrograms = ({
  ui.FragmentProgram legacy,
  ui.FragmentProgram? prefiltered,
});

/// Axis-aligned rounded rectangle (including a circle). Coordinates are in
/// the output canvas, not relative to another independently painted widget.
@immutable
final class DropletCohesionShape {
  DropletCohesionShape.roundedRect(
    this.bounds, {
    this.corners = BorderRadius.zero,
  }) {
    if (!bounds.isFinite ||
        bounds.isEmpty ||
        _radii.any((r) => !r.x.isFinite || r.x < 0 || r.x != r.y)) {
      throw ArgumentError(
        'Cohesion shapes require finite nonempty bounds and circular corner radii.',
      );
    }
  }

  factory DropletCohesionShape.circle({
    required Offset center,
    required double radius,
  }) {
    if (!center.isFinite || !radius.isFinite || radius <= 0) {
      throw ArgumentError('Invalid cohesion circle.');
    }
    return DropletCohesionShape.roundedRect(
      Rect.fromCircle(center: center, radius: radius),
      corners: BorderRadius.circular(radius),
    );
  }

  final Rect bounds;
  final BorderRadius corners;
  List<Radius> get _radii => [
    corners.topLeft,
    corners.topRight,
    corners.bottomRight,
    corners.bottomLeft,
  ];
  List<double> get _clampedRadii =>
      _radii.map((r) => math.min(r.x, bounds.shortestSide / 2)).toList();

  double distanceTo(Offset point) {
    final p = point - bounds.center;
    final r = _clampedRadii[p.dx < 0 ? (p.dy < 0 ? 0 : 3) : (p.dy < 0 ? 1 : 2)];
    final qx = p.dx.abs() - bounds.width / 2 + r;
    final qy = p.dy.abs() - bounds.height / 2 + r;
    return Offset(math.max(qx, 0.0), math.max(qy, 0.0)).distance +
        math.min(math.max(qx, qy), 0.0) -
        r;
  }

  static DropletCohesionShape lerp(
    DropletCohesionShape a,
    DropletCohesionShape b,
    double t,
  ) => DropletCohesionShape.roundedRect(
    Rect.lerp(a.bounds, b.bounds, t)!,
    corners: BorderRadius.lerp(a.corners, b.corners, t)!,
  );

  @override
  bool operator ==(Object other) =>
      other is DropletCohesionShape &&
      bounds == other.bounds &&
      corners == other.corners;
  @override
  int get hashCode => Object.hash(bounds, corners);
}

/// Ordered fold of 1–5 primitives. Polynomial smooth-min is continuous but
/// not associative: preserve order/shape identity during animation. Zero
/// smoothness gives a hard union. No per-shape material interpolation.
@immutable
final class DropletCohesionGeometry {
  DropletCohesionGeometry({
    required Iterable<DropletCohesionShape> shapes,
    required this.smoothness,
    Rect? opticalFrame,
  }) : shapes = List.unmodifiable(shapes),
       _explicitFrame = opticalFrame {
    if (this.shapes.isEmpty ||
        this.shapes.length > maxShapes ||
        !smoothness.isFinite ||
        smoothness < 0 ||
        (opticalFrame != null &&
            (!opticalFrame.isFinite || opticalFrame.isEmpty))) {
      throw ArgumentError(
        'Cohesion requires 1–5 shapes, finite nonnegative smoothness and a valid optical frame.',
      );
    }
  }
  static const maxShapes = 5;
  final List<DropletCohesionShape> shapes;
  final double smoothness;
  final Rect? _explicitFrame;

  Rect get rawBounds =>
      shapes.map((s) => s.bounds).reduce((a, b) => a.expandToInclude(b));

  /// Stable caller-provided reference frame is useful during motion. Its
  /// height determines design unit; center sets common light/magnification.
  Rect get opticalFrame => _explicitFrame ?? rawBounds;

  /// Conservative union bound, excluding AA and external shadow. Each fold
  /// can extend up to k/4 beyond the previous minimum.
  Rect get bounds => rawBounds.inflate((shapes.length - 1) * smoothness / 4);

  double distanceTo(Offset p) {
    var d = shapes.first.distanceTo(p);
    for (final s in shapes.skip(1)) {
      final b = s.distanceTo(p);
      if (smoothness == 0) {
        d = math.min(d, b);
      } else {
        final h = (.5 + .5 * (b - d) / smoothness).clamp(0.0, 1.0);
        d = b * (1 - h) + d * h - smoothness * h * (1 - h);
      }
    }
    return d;
  }

  /// Analytic coverage, excluding AA/shadow. Use for custom gesture regions;
  /// the painting primitive itself is passive.
  bool contains(Offset p) => distanceTo(p) <= 0;

  /// Same ordered shape count only; callers control animation timing.
  static DropletCohesionGeometry lerp(
    DropletCohesionGeometry a,
    DropletCohesionGeometry b,
    double t,
  ) {
    if (a.shapes.length != b.shapes.length) {
      throw ArgumentError(
        'Cohesion interpolation requires equal ordered shape counts.',
      );
    }
    if (t == 0) return a;
    if (t == 1) return b;
    return DropletCohesionGeometry(
      shapes: List.generate(
        a.shapes.length,
        (i) => DropletCohesionShape.lerp(a.shapes[i], b.shapes[i], t),
      ),
      smoothness: ui.lerpDouble(a.smoothness, b.smoothness, t)!,
      opticalFrame: Rect.lerp(a.opticalFrame, b.opticalFrame, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is DropletCohesionGeometry &&
      smoothness == other.smoothness &&
      opticalFrame == other.opticalFrame &&
      listEquals(shapes, other.shapes);
  @override
  int get hashCode =>
      Object.hash(smoothness, opticalFrame, Object.hashAll(shapes));
}

/// One bounded, continuous optical overlay, suitable for a group of controls
/// whose foreground children paint independently above the common glass.
/// Explicit source maps its image region to [outputSize]; the image may be a
/// caller-owned scene snapshot or an already composed previous layer. The
/// group does not capture implicitly, share across canvases, or blend
/// different materials. Clear/frosted edge only; press, radial, bezel,
/// reflection and solid materials are rejected. [quality] defaults to
/// reference; auto participates in a surrounding [DropletAdaptiveQuality]
/// scope and otherwise uses high, consistently with ordinary surfaces.
/// Set extendShadow to reserve paint overflow around a tight field without
/// changing its sampling region, child layout or hit bounds. By default the
/// output clips to its requested bounds. Its painter is passive, even
/// across the bridges. Children retain their normal hit testing/semantics.
/// Supply new geometry values to animate without recapturing the source.
/// While a shader is loading or unavailable, and in high-contrast mode, a
/// hard-union tint is drawn instead. This is not a refractive/cohesive optical
/// substitute. [precache] reports shader load failures to callers that require
/// optical rendering before displaying the widget.
class DropletCohesionSurface extends StatefulWidget {
  /// [rim] paints one inside line along the optical union, including bridges.
  /// Its width is in logical pixels. Zero width and [BorderStyle.none] disable
  /// it. Stroke alignment is fixed and the flat fallback omits the line.
  const DropletCohesionSurface({
    super.key,
    required this.outputSize,
    required this.geometry,
    required this.source,
    this.material = DropletMaterial.clear,
    this.shadow = DropletMergedShadow.none,
    this._extendShadow = false,
    this.quality = DropletQuality.reference,
    this.cursorDirection,
    this.cursorMix = 0,
    this.prefilterFrost = false,
    this._rim = BorderSide.none,
    this.child,
  });

  final BorderSide _rim;
  final bool _extendShadow;
  final Size outputSize;
  final DropletCohesionGeometry geometry;
  final DropletImageSource source;
  final DropletMaterial material;
  final DropletMergedShadow shadow;
  final DropletQuality quality;
  final Offset? cursorDirection;
  final double cursorMix;

  /// Opt into the cached shared Gaussian prefilter for a default frosted edge
  /// (`frostEdge == 1`, pure frost, no reflection or press light). Unsupported
  /// materials and failed leases keep the exact legacy frost shader.
  final bool prefilterFrost;
  final Widget? child;

  static String _asset(DropletMaterial material) {
    final o = material.optics;
    if (material.isSolid ||
        o.bendMode != DropletBendMode.edge ||
        o.reflection != 0 ||
        o.pressLight != null) {
      throw ArgumentError(
        'Cohesion supports clear/frosted edge materials without reflection or press light.',
      );
    }
    return 'packages/droplets_ui/shaders/cohesion_edge_${material.isTinted
        ? 'tinted'
        : material.blurSigma > .01
        ? 'frost'
        : 'clear'}.frag';
  }

  static const _prefilteredFrostAsset =
      'packages/droplets_ui/shaders/cohesion_edge_frost_prefiltered.frag';

  static bool _canPrefilter(DropletMaterial material) {
    if (material.isSolid || material.isTinted || material.blurSigma <= .01) {
      return false;
    }
    final o = material.optics;
    return o.bendMode == DropletBendMode.edge &&
        o.reflection == 0 &&
        o.pressLight == null &&
        (o.frostEdge - 1.0).abs() <= 0.001 &&
        o.frostMix >= 0.9999;
  }

  static String? _prefilterAsset(DropletMaterial material) =>
      _canPrefilter(material) ? _prefilteredFrostAsset : null;

  static Future<ui.FragmentProgram> _load(String asset) =>
      DropletShaderPrograms.loadAsset(asset);

  static Future<ui.FragmentProgram?> _tryLoad(String? asset) async {
    if (asset == null) return null;
    try {
      return await _load(asset);
    } catch (_) {
      return null;
    }
  }

  static Future<_CohesionPrograms> _loadPrograms(
    String legacyAsset,
    String? prefilterAsset,
  ) async {
    final legacy = _load(legacyAsset);
    final prefiltered = _tryLoad(prefilterAsset);
    return (legacy: await legacy, prefiltered: await prefiltered);
  }

  static Future<void> precache(DropletMaterial material) async {
    final legacy = _load(_asset(material));
    final prefilter = _prefilterAsset(material);
    if (prefilter == null) {
      await legacy;
      return;
    }
    await Future.wait<void>([
      legacy.then((_) {}),
      _tryLoad(prefilter).then((_) {}),
    ]);
  }

  @override
  State<DropletCohesionSurface> createState() => _DropletCohesionSurfaceState();
}

class _DropletCohesionSurfaceState extends State<DropletCohesionSurface> {
  late ui.Image _image;
  late String _asset;
  String? _prefilterAsset;
  late Future<_CohesionPrograms> _loading;
  Object? _reportedError;
  final _shaders = <ui.FragmentProgram, ui.FragmentShader>{};
  SharedExplicitBlur? _blurLease;
  ui.Image? _blurSourceKey;
  ui.Image? _blurImage;
  Rect? _blurRegion;
  Size? _blurOutput;
  DropletMaterial? _blurMaterial;
  double? _blurDpr;

  @override
  void initState() {
    super.initState();
    _asset = DropletCohesionSurface._asset(widget.material);
    _prefilterAsset = widget.prefilterFrost
        ? DropletCohesionSurface._prefilterAsset(widget.material)
        : null;
    _loading = DropletCohesionSurface._loadPrograms(_asset, _prefilterAsset);
    _image = widget.source.image.clone();
  }

  void _releaseBlur() {
    _blurLease?.release();
    _blurLease = null;
    _blurImage = null;
    _blurRegion = null;
    _blurOutput = null;
    _blurMaterial = null;
    _blurDpr = null;
  }

  SharedExplicitBlur? _blurFor(
    Rect region,
    Size output,
    double dpr,
    bool enabled,
  ) {
    if (!enabled) {
      _releaseBlur();
      return null;
    }
    final suppliedKey = widget.source.image;
    final sourceKey = _blurSourceKey != null && _image.isCloneOf(suppliedKey)
        ? _blurSourceKey!
        : suppliedKey;
    if (_blurLease != null &&
        identical(_blurImage, _image) &&
        _blurRegion == region &&
        _blurOutput == output &&
        _blurMaterial == widget.material &&
        _blurDpr == dpr) {
      return _blurLease;
    }
    final sigmaX = widget.material.blurSigma * region.width / output.width;
    final sigmaY = widget.material.blurSigma * region.height / output.height;
    final next = SharedExplicitBlur.acquire(
      sourceKey,
      _image,
      sigmaX,
      sigmaY,
      gamma: 1,
    );
    if (next == null) {
      _releaseBlur();
      return null;
    }
    _blurLease?.release();
    _blurLease = next;
    _blurSourceKey = sourceKey;
    _blurImage = _image;
    _blurRegion = region;
    _blurOutput = output;
    _blurMaterial = widget.material;
    _blurDpr = dpr;
    return next;
  }

  @override
  void didUpdateWidget(DropletCohesionSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final asset = DropletCohesionSurface._asset(widget.material);
    final prefilter = widget.prefilterFrost
        ? DropletCohesionSurface._prefilterAsset(widget.material)
        : null;
    if (asset != _asset || prefilter != _prefilterAsset) {
      _asset = asset;
      _prefilterAsset = prefilter;
      _loading = DropletCohesionSurface._loadPrograms(asset, prefilter);
      _reportedError = null;
      _releaseBlur();
    }
    if (!identical(widget.source.image, oldWidget.source.image) &&
        !_image.isCloneOf(widget.source.image)) {
      _releaseBlur();
      _blurSourceKey = null;
      final next = widget.source.image.clone();
      final previous = _image;
      _image = next;
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  @override
  void dispose() {
    _releaseBlur();
    for (final shader in _shaders.values) {
      shader.dispose();
    }
    _image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tier = DropletAdaptiveQuality.resolve(context, widget.quality);
    final reduction = DropletAdaptiveQuality.effectReduction(
      context,
      widget.quality,
    );
    final quality = reduction >= 3 && widget.material.blurSigma > .01
        ? (tier == DropletQuality.high
              ? DropletQuality.balanced
              : DropletQuality.efficient)
        : tier;
    final output = widget.outputSize;
    final region =
        widget.source.rect ??
        Rect.fromLTWH(0, 0, _image.width.toDouble(), _image.height.toDouble());
    final s = widget.shadow;
    if (!widget._rim.width.isFinite || widget._rim.width < 0) {
      throw ArgumentError.value(widget._rim.width, 'rim.width');
    }
    if (!output.isFinite ||
        output.isEmpty ||
        !region.isFinite ||
        region.isEmpty ||
        region.left < 0 ||
        region.top < 0 ||
        region.right > _image.width ||
        region.bottom > _image.height ||
        !s.opacity.isFinite ||
        s.opacity < 0 ||
        s.opacity > 1 ||
        !s.softness.isFinite ||
        s.softness <= 0 ||
        !s.offset.isFinite ||
        (widget._extendShadow &&
            s.opacity > 0 &&
            !(1.5 * s.softness + 1.6 * s.offset + output.longestSide)
                .isFinite) ||
        s.offset < 0) {
      throw ArgumentError('Invalid cohesion output, image region or shadow.');
    }
    final dpr =
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final legacyCached = highContrast
        ? null
        : DropletShaderPrograms.cachedAsset(_asset);
    final prefilterCached = highContrast || _prefilterAsset == null
        ? null
        : DropletShaderPrograms.cachedAsset(_prefilterAsset!);
    Widget tinted() => CustomPaint(
      painter: _CohesionTintPainter(
        widget.geometry,
        highContrast
            ? widget.material.tint.withValues(alpha: 1)
            : widget.material.tint,
      ),
      child: const SizedBox.expand(),
    );
    Widget optical(ui.FragmentProgram program, {ui.Image? blurredImage}) {
      final shader = _shaders.putIfAbsent(program, program.fragmentShader);
      final expand = widget._extendShadow && s.opacity > 0;
      final reach = expand ? (1.5 * s.softness + 1).ceilToDouble() : 0.0;
      final below = expand ? reach + (1.6 * s.offset).ceilToDouble() : 0.0;
      final painter = DropletCohesionPainter(
        overflow: EdgeInsets.fromLTRB(reach, reach, reach, below),
        shader: shader,
        image: _image,
        blurredImage: blurredImage,
        region: region,
        output: output,
        geometry: widget.geometry,
        material: widget.material,
        shadow: s,
        quality: quality,
        dpr: dpr,
        cursorDirection: reduction >= 2 ? null : widget.cursorDirection,
        cursorMix: widget.cursorMix,
        rim: widget._rim,
      );
      const child = SizedBox.expand();
      if (!expand) return CustomPaint(painter: painter, child: child);
      return Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          Positioned(
            left: -reach,
            right: -reach,
            top: -reach,
            bottom: -below,
            child: IgnorePointer(child: CustomPaint(painter: painter)),
          ),
          child,
        ],
      );
    }

    Widget resolve(_CohesionPrograms? bundle) {
      if (highContrast) return tinted();
      final legacy = bundle?.legacy ?? legacyCached;
      final prefiltered = bundle?.prefiltered ?? prefilterCached;
      if (legacy == null) return tinted();
      if (prefiltered != null) {
        final lease = _blurFor(region, output, dpr, true);
        if (lease != null) {
          return optical(prefiltered, blurredImage: lease.image);
        }
      } else {
        _blurFor(region, output, dpr, false);
      }
      return optical(legacy);
    }

    final Widget background;
    if (highContrast) {
      _releaseBlur();
      background = tinted();
    } else if (legacyCached != null &&
        (_prefilterAsset == null || prefilterCached != null)) {
      background = resolve((
        legacy: legacyCached,
        prefiltered: prefilterCached,
      ));
    } else {
      background = FutureBuilder<_CohesionPrograms>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasError &&
              !identical(_reportedError, snapshot.error)) {
            _reportedError = snapshot.error;
            if (kDebugMode) {
              debugPrint(
                'DropletCohesionSurface shader unavailable: ${snapshot.error}',
              );
            }
          }
          // FutureBuilder can retain the previous profile's data while the
          // next program loads. Never bind that program using the new profile.
          final bundle = snapshot.connectionState == ConnectionState.done
              ? snapshot.data
              : null;
          return resolve(bundle);
        },
      );
    }
    // Keep the editor in the same element slot while the program loads,
    // high contrast changes or a shadow animates to zero.
    return SizedBox.fromSize(
      size: output,
      child: widget.child == null
          ? background
          : Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [background, widget.child!],
            ),
    );
  }
}

/// Deliberately degraded: one hard union avoids double tint at overlaps.
/// No refraction, smooth bridge or optical shadow is implied.
class _CohesionTintPainter extends CustomPainter {
  const _CohesionTintPainter(this.geometry, this.color);

  final DropletCohesionGeometry geometry;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    Path? union;
    for (final shape in geometry.shapes) {
      final path = Path()..addRRect(shape.corners.toRRect(shape.bounds));
      union = union == null
          ? path
          : Path.combine(PathOperation.union, union, path);
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(union!, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_CohesionTintPainter old) =>
      geometry != old.geometry || color != old.color;
}
