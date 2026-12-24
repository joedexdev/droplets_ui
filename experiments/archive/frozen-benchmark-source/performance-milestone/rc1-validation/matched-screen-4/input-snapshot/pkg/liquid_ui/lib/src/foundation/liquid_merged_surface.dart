import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'liquid_material.dart';
import 'liquid_source.dart';

/// Two shapes in a single optical field, in output-local logical coordinates.
/// The circle may be placed at any angle relative to the rounded rectangle.
/// A positive [smoothness] makes the polynomial SDF union continuous; zero
/// uses a hard union. This is a single material, not two overlapping surfaces.
@immutable
final class LiquidMergedGeometry {
  const LiquidMergedGeometry({
    required this.body,
    required this.corners,
    required this.circleCenter,
    required this.circleRadius,
    required this.smoothness,
    this.fieldBand,
  });

  final Rect body;
  final BorderRadius corners;
  final Offset circleCenter;
  final double circleRadius, smoothness;

  /// Optional independent body-only refraction field width in logical pixels.
  /// Zero uses the union for both refraction and the visible silhouette.
  /// Null derives a field only when corners are shallower than the bend.
  final double? fieldBand;

  /// Conservative bounds of the union (excludes AA and exterior shadow).
  Rect get bounds => body
      .expandToInclude(
        Rect.fromCircle(center: circleCenter, radius: circleRadius),
      )
      .inflate(smoothness / 4);
}

/// Tight and ambient shadow parameters from the shared optical caster.
/// Distances are logical pixels; [opacity] is the pre-gamma strength.
@immutable
final class LiquidMergedShadow {
  const LiquidMergedShadow({
    this.opacity = 0,
    this.softness = 12,
    this.offset = 6,
    this.flush = false,
  });
  final double opacity, softness, offset;
  final bool flush;

  static const none = LiquidMergedShadow();
}

/// Bounded clear-edge optical overlay for a rounded rectangle and circle.
///
/// [outputSize] is the entire local paint canvas, including any padding for
/// the circle, smooth union, antialiasing and shadow. The geometry is not
/// resized to this canvas. [source] maps its image region to that full canvas.
/// The caller updates the region when the canvas moves; source samples may
/// extend beyond the mapped region, clamped to the full image. Exterior pixels
/// are transparent or premultiplied black shadow, never a copy of the source.
///
/// Scene-backed usage requires a caller-supplied snapshot and matching region
/// (e.g. a background shared with other explicit surfaces). This primitive
/// does not automatically capture a LiquidScene or read previous glass
/// layers. To use ordered composition, supply the already composed image.
/// The widget intentionally supports only clear edge optics; unsupported
/// material features fail explicitly. The optional child paints unmodified
/// above the overlay. No layout-dependent implicit shape or backdrop filter.
class LiquidMergedSurface extends StatefulWidget {
  const LiquidMergedSurface({
    super.key,
    required this.outputSize,
    required this.geometry,
    required this.source,
    this.material = LiquidMaterial.clear,
    this.shadow = LiquidMergedShadow.none,
    this.child,
  });

  final Size outputSize;
  final LiquidMergedGeometry geometry;
  final LiquidImageSource source;
  final LiquidMaterial material;
  final LiquidMergedShadow shadow;
  final Widget? child;

  @override
  State<LiquidMergedSurface> createState() => _LiquidMergedSurfaceState();
}

class _LiquidMergedSurfaceState extends State<LiquidMergedSurface> {
  static Future<ui.FragmentProgram>? _program;
  late final Future<ui.FragmentProgram> _loading;
  late ui.Image _image;
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _image = widget.source.image.clone();
    _loading = _program ??= ui.FragmentProgram.fromAsset(
      'packages/liquid_ui/shaders/merged_edge.frag',
    );
  }

  @override
  void didUpdateWidget(LiquidMergedSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.source.image, widget.source.image)) {
      final next = widget.source.image.clone();
      _shader?.dispose();
      _shader = null;
      _image.dispose();
      _image = next;
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    _image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.material.optics;
    final g = widget.geometry;
    final s = widget.shadow;
    final output = widget.outputSize;
    final region =
        widget.source.rect ??
        Rect.fromLTWH(0, 0, _image.width.toDouble(), _image.height.toDouble());
    final radii = [
      g.corners.topLeft,
      g.corners.topRight,
      g.corners.bottomRight,
      g.corners.bottomLeft,
    ];
    if (widget.material.isSolid ||
        widget.material.blurSigma != 0 ||
        o.bendMode != LiquidBendMode.edge ||
        o.reflection != 0) {
      throw ArgumentError(
        'LiquidMergedSurface supports clear edge optics without reflection.',
      );
    }
    if (!output.isFinite ||
        output.isEmpty ||
        !g.body.isFinite ||
        g.body.isEmpty ||
        !g.circleCenter.isFinite ||
        !g.circleRadius.isFinite ||
        g.circleRadius <= 0 ||
        !g.smoothness.isFinite ||
        g.smoothness < 0 ||
        (g.fieldBand != null && (!g.fieldBand!.isFinite || g.fieldBand! < 0)) ||
        radii.any((r) => !r.x.isFinite || r.x < 0 || r.x != r.y) ||
        !s.opacity.isFinite ||
        s.opacity < 0 ||
        s.opacity > 1 ||
        !s.softness.isFinite ||
        s.softness <= 0 ||
        !s.offset.isFinite ||
        s.offset < 0 ||
        !region.isFinite ||
        region.isEmpty ||
        region.left < 0 ||
        region.top < 0 ||
        region.right > _image.width ||
        region.bottom > _image.height) {
      throw ArgumentError(
        'Invalid bounded merged surface geometry, shadow, or source.',
      );
    }
    final dpr =
        MediaQuery.maybeOf(context)?.devicePixelRatio ??
        View.of(context).devicePixelRatio;
    return SizedBox.fromSize(
      size: output,
      child: FutureBuilder<ui.FragmentProgram>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            throw FlutterError(
              'Merged optical shader failed: ${snapshot.error}',
            );
          }
          final program = snapshot.data;
          if (program == null) return widget.child ?? const SizedBox.expand();
          final shader = _shader ??= program.fragmentShader();
          return CustomPaint(
            painter: _MergedPainter(
              shader: shader,
              image: _image,
              region: region,
              geometry: g,
              output: output,
              material: widget.material,
              shadow: s,
              dpr: dpr,
            ),
            child: widget.child ?? const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _MergedPainter extends CustomPainter {
  const _MergedPainter({
    required this.shader,
    required this.image,
    required this.region,
    required this.geometry,
    required this.output,
    required this.material,
    required this.shadow,
    required this.dpr,
  });

  final ui.FragmentShader shader;
  final ui.Image image;
  final Rect region;
  final LiquidMergedGeometry geometry;
  final Size output;
  final LiquidMaterial material;
  final LiquidMergedShadow shadow;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    if (size != output) {
      throw FlutterError(
        'LiquidMergedSurface requires its requested outputSize; got $size instead of $output.',
      );
    }
    final g = geometry;
    final o = material.optics;
    final tint = material.tint;
    final unit = g.body.height / 120;
    final nominalBand = 50.4 * unit * .35 * o.bendDepth;
    final maxRadius = math.min(g.body.width, g.body.height) / 2;
    final corners = [
      g.corners.topLeft.x,
      g.corners.topRight.x,
      g.corners.bottomRight.x,
      g.corners.bottomLeft.x,
    ].map((r) => math.min(r, maxRadius)).toList();
    final field =
        g.fieldBand ??
        (corners.any((r) => r < nominalBand) ? nominalBand : 0.0);
    // 38 floats: output(2), source/body/corners/circle/optics/tint/look/
    // shadow/tuning(4 each). Independent ABI; ordinary surfaces unchanged.
    final values = <double>[
      size.width,
      size.height,
      region.left / image.width,
      region.top / image.height,
      region.width / image.width,
      region.height / image.height,
      g.body.center.dx,
      g.body.center.dy,
      g.body.width / 2,
      g.body.height / 2,
      ...corners,
      g.circleCenter.dx,
      g.circleCenter.dy,
      g.circleRadius,
      g.smoothness,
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
      field,
      shadow.opacity,
      shadow.softness,
      shadow.offset,
      shadow.flush ? 1 : 0,
      o.bendCurve,
      o.bendDepth,
      o.clearBlur,
      o.clearBlurEdge,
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
  bool shouldRepaint(_MergedPainter old) =>
      shader != old.shader ||
      image != old.image ||
      region != old.region ||
      geometry != old.geometry ||
      output != old.output ||
      material != old.material ||
      shadow != old.shadow ||
      dpr != old.dpr;
}
