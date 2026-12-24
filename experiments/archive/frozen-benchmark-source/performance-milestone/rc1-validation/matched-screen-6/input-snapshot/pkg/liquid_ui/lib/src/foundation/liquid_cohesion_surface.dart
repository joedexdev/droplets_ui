import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../physics/liquid_motion.dart';
import 'liquid_adaptive_quality.dart';
import 'liquid_material.dart';
import 'liquid_merged_surface.dart' show LiquidMergedShadow;
import 'liquid_shader_programs.dart';
import 'liquid_source.dart';

/// Axis-aligned rounded rectangle (including a circle). Coordinates are in
/// the output canvas, not relative to another independently painted widget.
@immutable
final class LiquidCohesionShape {
  LiquidCohesionShape.roundedRect(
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

  factory LiquidCohesionShape.circle({
    required Offset center,
    required double radius,
  }) {
    if (!center.isFinite || !radius.isFinite || radius <= 0) {
      throw ArgumentError('Invalid cohesion circle.');
    }
    return LiquidCohesionShape.roundedRect(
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

  static LiquidCohesionShape lerp(
    LiquidCohesionShape a,
    LiquidCohesionShape b,
    double t,
  ) => LiquidCohesionShape.roundedRect(
    Rect.lerp(a.bounds, b.bounds, t)!,
    corners: BorderRadius.lerp(a.corners, b.corners, t)!,
  );

  @override
  bool operator ==(Object other) =>
      other is LiquidCohesionShape &&
      bounds == other.bounds &&
      corners == other.corners;
  @override
  int get hashCode => Object.hash(bounds, corners);
}

/// Ordered fold of 1–4 primitives. Polynomial smooth-min is continuous but
/// not associative: preserve order/shape identity during animation. Zero
/// smoothness gives a hard union. No per-shape material interpolation.
@immutable
final class LiquidCohesionGeometry {
  LiquidCohesionGeometry({
    required Iterable<LiquidCohesionShape> shapes,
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
        'Cohesion requires 1–4 shapes, finite nonnegative smoothness and a valid optical frame.',
      );
    }
  }
  static const maxShapes = 4;
  final List<LiquidCohesionShape> shapes;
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
  static LiquidCohesionGeometry lerp(
    LiquidCohesionGeometry a,
    LiquidCohesionGeometry b,
    double t,
  ) {
    if (a.shapes.length != b.shapes.length) {
      throw ArgumentError(
        'Cohesion interpolation requires equal ordered shape counts.',
      );
    }
    if (t == 0) return a;
    if (t == 1) return b;
    return LiquidCohesionGeometry(
      shapes: List.generate(
        a.shapes.length,
        (i) => LiquidCohesionShape.lerp(a.shapes[i], b.shapes[i], t),
      ),
      smoothness: ui.lerpDouble(a.smoothness, b.smoothness, t)!,
      opticalFrame: Rect.lerp(a.opticalFrame, b.opticalFrame, t),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LiquidCohesionGeometry &&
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
/// reference; auto participates in a surrounding [LiquidAdaptiveQuality]
/// scope and otherwise uses high, consistently with ordinary surfaces.
/// Provide sufficient padding in outputSize for antialiasing and shadow.
/// The output clips to its requested bounds; its painter is passive, even
/// across the bridges. Children retain their normal hit testing/semantics.
/// Supply new geometry values to animate without recapturing the source.
/// While a shader is loading or unavailable, and in high-contrast mode, a
/// hard-union tint is drawn instead. This is not a refractive/cohesive optical
/// substitute. [precache] reports shader load failures to callers that require
/// optical rendering before displaying the widget.
class LiquidCohesionSurface extends StatefulWidget {
  const LiquidCohesionSurface({
    super.key,
    required this.outputSize,
    required this.geometry,
    required this.source,
    this.material = LiquidMaterial.clear,
    this.shadow = LiquidMergedShadow.none,
    this.quality = LiquidQuality.reference,
    this.child,
  });

  final Size outputSize;
  final LiquidCohesionGeometry geometry;
  final LiquidImageSource source;
  final LiquidMaterial material;
  final LiquidMergedShadow shadow;
  final LiquidQuality quality;
  final Widget? child;

  static String _asset(LiquidMaterial material) {
    final o = material.optics;
    if (material.isSolid ||
        o.bendMode != LiquidBendMode.edge ||
        o.reflection != 0 ||
        o.pressLight != null) {
      throw ArgumentError(
        'Cohesion supports clear/frosted edge materials without reflection or press light.',
      );
    }
    return 'packages/liquid_ui/shaders/cohesion_edge_${material.blurSigma > .01 ? 'frost' : 'clear'}.frag';
  }

  static Future<ui.FragmentProgram> _load(String asset) =>
      LiquidShaderPrograms.loadAsset(asset);

  static Future<void> precache(LiquidMaterial material) async {
    await _load(_asset(material));
  }

  @override
  State<LiquidCohesionSurface> createState() => _LiquidCohesionSurfaceState();
}

class _LiquidCohesionSurfaceState extends State<LiquidCohesionSurface> {
  late ui.Image _image;
  late String _asset;
  late Future<ui.FragmentProgram> _loading;
  Object? _reportedError;
  final _shaders = <ui.FragmentProgram, ui.FragmentShader>{};

  @override
  void initState() {
    super.initState();
    _asset = LiquidCohesionSurface._asset(widget.material);
    _loading = LiquidCohesionSurface._load(_asset);
    _image = widget.source.image.clone();
  }

  @override
  void didUpdateWidget(LiquidCohesionSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    final asset = LiquidCohesionSurface._asset(widget.material);
    if (asset != _asset) {
      _asset = asset;
      _loading = LiquidCohesionSurface._load(asset);
      _reportedError = null;
    }
    if (!identical(widget.source.image, oldWidget.source.image)) {
      final next = widget.source.image.clone();
      final previous = _image;
      _image = next;
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  @override
  void dispose() {
    for (final shader in _shaders.values) {
      shader.dispose();
    }
    _image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quality = LiquidAdaptiveQuality.resolve(context, widget.quality);
    final output = widget.outputSize;
    final region =
        widget.source.rect ??
        Rect.fromLTWH(0, 0, _image.width.toDouble(), _image.height.toDouble());
    final s = widget.shadow;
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
        s.offset < 0) {
      throw ArgumentError('Invalid cohesion output, image region or shadow.');
    }
    final dpr =
        MediaQuery.maybeOf(context)?.devicePixelRatio ??
        View.of(context).devicePixelRatio;
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    return SizedBox.fromSize(
      size: output,
      child: FutureBuilder<ui.FragmentProgram>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasError &&
              !identical(_reportedError, snapshot.error)) {
            _reportedError = snapshot.error;
            if (kDebugMode) {
              debugPrint(
                'LiquidCohesionSurface shader unavailable: ${snapshot.error}',
              );
            }
          }
          // FutureBuilder can retain the previous profile's data while the
          // next program loads. Never bind that program using the new profile.
          final program =
              snapshot.connectionState == ConnectionState.done && !highContrast
              ? snapshot.data
              : null;
          if (program == null) {
            return CustomPaint(
              painter: _CohesionTintPainter(
                widget.geometry,
                highContrast
                    ? widget.material.tint.withValues(alpha: 1)
                    : widget.material.tint,
              ),
              child: widget.child ?? const SizedBox.expand(),
            );
          }
          final shader = _shaders.putIfAbsent(program, program.fragmentShader);
          return CustomPaint(
            painter: _CohesionPainter(
              shader: shader,
              image: _image,
              region: region,
              output: output,
              geometry: widget.geometry,
              material: widget.material,
              shadow: s,
              quality: quality,
              dpr: dpr,
            ),
            child: widget.child ?? const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

/// Deliberately degraded: one hard union avoids double tint at overlaps.
/// No refraction, smooth bridge or optical shadow is implied.
class _CohesionTintPainter extends CustomPainter {
  const _CohesionTintPainter(this.geometry, this.color);

  final LiquidCohesionGeometry geometry;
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

class _CohesionPainter extends CustomPainter {
  const _CohesionPainter({
    required this.shader,
    required this.image,
    required this.region,
    required this.output,
    required this.geometry,
    required this.material,
    required this.shadow,
    required this.quality,
    required this.dpr,
  });
  final ui.FragmentShader shader;
  final ui.Image image;
  final Rect region;
  final Size output;
  final LiquidCohesionGeometry geometry;
  final LiquidMaterial material;
  final LiquidMergedShadow shadow;
  final LiquidQuality quality;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    if (size != output) {
      throw FlutterError('Cohesion requires outputSize $output, got $size.');
    }
    final frame = geometry.opticalFrame;
    final o = material.optics;
    final tint = material.tint;
    final taps = switch (quality) {
      .efficient => 12.0,
      .balanced || .auto => 24.0,
      .high || .reference => 32.0,
    };
    // 70 floats, independent from ordinary and two-shape merged programs:
    // output2 + source/frame/group12 + 4*(body4+radii4) + 6*vec4.
    final values = <double>[
      size.width,
      size.height,
      region.left / image.width,
      region.top / image.height,
      region.width / image.width,
      region.height / image.height,
      frame.center.dx,
      frame.center.dy,
      frame.width / 2,
      frame.height / 2,
      geometry.shapes.length.toDouble(),
      geometry.smoothness,
      material.blurSigma,
      taps,
      for (var i = 0; i < LiquidCohesionGeometry.maxShapes; i++)
        if (i < geometry.shapes.length) ...[
          geometry.shapes[i].bounds.center.dx,
          geometry.shapes[i].bounds.center.dy,
          geometry.shapes[i].bounds.width / 2,
          geometry.shapes[i].bounds.height / 2,
          ...geometry.shapes[i]._clampedRadii,
        ] else
          ...List<double>.filled(8, 0),
      o.refraction,
      o.dispersion,
      o.magnify,
      o.thickness,
      tint.r,
      tint.g,
      tint.b,
      tint.a,
      o.saturation,
      o.light,
      dpr,
      o.frostMix,
      shadow.opacity,
      shadow.softness,
      shadow.offset,
      shadow.flush ? 1 : 0,
      o.bendCurve,
      o.bendDepth,
      o.clearBlur,
      o.clearBlurEdge,
      o.frostEdge,
      0,
      0,
      0,
    ];
    for (var i = 0; i < values.length; i++) {
      shader.setFloat(i, values[i]);
    }
    shader.setImageSampler(0, image, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool hitTest(Offset position) => false;
  @override
  bool shouldRepaint(_CohesionPainter old) =>
      shader != old.shader ||
      image != old.image ||
      region != old.region ||
      output != old.output ||
      geometry != old.geometry ||
      material != old.material ||
      shadow != old.shadow ||
      quality != old.quality ||
      dpr != old.dpr;
}
