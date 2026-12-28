import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'droplet_material.dart';
import 'droplet_shader_programs.dart';
import 'droplet_source.dart';

/// Two shapes in a single optical field, in output-local logical coordinates.
/// The circle may be placed at any angle relative to the rounded rectangle.
/// A positive [smoothness] makes the polynomial SDF union continuous; zero
/// uses a hard union. This is a single material, not two overlapping surfaces.
@immutable
final class DropletMergedGeometry {
  const DropletMergedGeometry({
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
final class DropletMergedShadow {
  const DropletMergedShadow({
    this.opacity = 0,
    this.softness = 12,
    this.offset = 6,
    this.flush = false,
  });
  final double opacity, softness, offset;
  final bool flush;

  static const none = DropletMergedShadow();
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
/// does not automatically capture a DropletScene or read previous glass
/// layers. To use ordered composition, supply the already composed image.
/// The widget intentionally supports only clear edge optics; unsupported
/// material features fail explicitly. The optional child paints unmodified
/// above the overlay. No layout-dependent implicit shape or backdrop filter.
class DropletMergedSurface extends StatefulWidget {
  const DropletMergedSurface({
    super.key,
    required this.outputSize,
    required this.geometry,
    required this.source,
    this.material = DropletMaterial.clear,
    this.shadow = DropletMergedShadow.none,
    this.child,
  });

  final Size outputSize;
  final DropletMergedGeometry geometry;
  final DropletImageSource source;
  final DropletMaterial material;
  final DropletMergedShadow shadow;
  final Widget? child;

  @override
  State<DropletMergedSurface> createState() => _DropletMergedSurfaceState();
}

class _DropletMergedSurfaceState extends State<DropletMergedSurface> {
  static const _asset = 'packages/droplets_ui/shaders/merged_edge.frag';
  ui.FragmentProgram? _program;
  Future<ui.FragmentProgram>? _loading;
  late ui.Image _image;
  ui.FragmentShader? _shader;
  final Paint _paint = Paint();

  @override
  void initState() {
    super.initState();
    _image = widget.source.image.clone();
    _program = DropletShaderPrograms.cachedAsset(_asset);
    if (_program == null) {
      _loading = DropletShaderPrograms.loadAsset(_asset);
    }
  }

  @override
  void didUpdateWidget(DropletMergedSurface oldWidget) {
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
    bool validRadius(Radius r) => r.x.isFinite && r.x >= 0 && r.x == r.y;
    if (widget.material.isSolid ||
        widget.material.blurSigma != 0 ||
        o.bendMode != DropletBendMode.edge ||
        o.reflection != 0) {
      throw ArgumentError(
        'DropletMergedSurface supports clear edge optics without reflection.',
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
        !validRadius(g.corners.topLeft) ||
        !validRadius(g.corners.topRight) ||
        !validRadius(g.corners.bottomRight) ||
        !validRadius(g.corners.bottomLeft) ||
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
        MediaQuery.maybeDevicePixelRatioOf(context) ??
        View.of(context).devicePixelRatio;
    Widget paintWith(ui.FragmentProgram program) {
      final shader = _shader ??= program.fragmentShader();
      return CustomPaint(
        painter: _MergedPainter(
          shader: shader,
          paintObject: _paint,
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
    }

    final cached = _program ?? DropletShaderPrograms.cachedAsset(_asset);
    if (cached != null) {
      _program = cached;
      return SizedBox.fromSize(size: output, child: paintWith(cached));
    }
    return SizedBox.fromSize(
      size: output,
      child: FutureBuilder<ui.FragmentProgram>(
        future: _loading ??= DropletShaderPrograms.loadAsset(_asset),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            throw FlutterError(
              'Merged optical shader failed: ${snapshot.error}',
            );
          }
          final program = snapshot.data;
          if (program == null) return widget.child ?? const SizedBox.expand();
          _program = program;
          return paintWith(program);
        },
      ),
    );
  }
}

class _MergedPainter extends CustomPainter {
  const _MergedPainter({
    required this.shader,
    required this.paintObject,
    required this.image,
    required this.region,
    required this.geometry,
    required this.output,
    required this.material,
    required this.shadow,
    required this.dpr,
  });

  final ui.FragmentShader shader;
  final Paint paintObject;
  final ui.Image image;
  final Rect region;
  final DropletMergedGeometry geometry;
  final Size output;
  final DropletMaterial material;
  final DropletMergedShadow shadow;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    if (size != output) {
      throw FlutterError(
        'DropletMergedSurface requires its requested outputSize; got $size instead of $output.',
      );
    }
    final g = geometry;
    final o = material.optics;
    final tint = material.tint;
    final unit = g.body.height / 120;
    final nominalBand = 50.4 * unit * .35 * o.bendDepth;
    final maxRadius = math.min(g.body.width, g.body.height) / 2;
    final c0 = math.min(g.corners.topLeft.x, maxRadius);
    final c1 = math.min(g.corners.topRight.x, maxRadius);
    final c2 = math.min(g.corners.bottomRight.x, maxRadius);
    final c3 = math.min(g.corners.bottomLeft.x, maxRadius);
    final field =
        g.fieldBand ??
        ((c0 < nominalBand ||
                c1 < nominalBand ||
                c2 < nominalBand ||
                c3 < nominalBand)
            ? nominalBand
            : 0.0);
    // 38 floats: output(2), source/body/corners/circle/optics/tint/look/
    // shadow/tuning(4 each). Independent ABI; ordinary surfaces unchanged.
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, region.left / image.width)
      ..setFloat(3, region.top / image.height)
      ..setFloat(4, region.width / image.width)
      ..setFloat(5, region.height / image.height)
      ..setFloat(6, g.body.center.dx)
      ..setFloat(7, g.body.center.dy)
      ..setFloat(8, g.body.width / 2)
      ..setFloat(9, g.body.height / 2)
      ..setFloat(10, c0)
      ..setFloat(11, c1)
      ..setFloat(12, c2)
      ..setFloat(13, c3)
      ..setFloat(14, g.circleCenter.dx)
      ..setFloat(15, g.circleCenter.dy)
      ..setFloat(16, g.circleRadius)
      ..setFloat(17, g.smoothness)
      ..setFloat(18, o.refraction)
      ..setFloat(19, o.dispersion)
      ..setFloat(20, o.magnify)
      ..setFloat(21, o.thickness)
      ..setFloat(22, tint.r)
      ..setFloat(23, tint.g)
      ..setFloat(24, tint.b)
      ..setFloat(25, tint.a)
      ..setFloat(26, o.saturation)
      ..setFloat(27, o.light)
      ..setFloat(28, dpr)
      ..setFloat(29, field)
      ..setFloat(30, shadow.opacity)
      ..setFloat(31, shadow.softness)
      ..setFloat(32, shadow.offset)
      ..setFloat(33, shadow.flush ? 1 : 0)
      ..setFloat(34, o.bendCurve)
      ..setFloat(35, o.bendDepth)
      ..setFloat(36, o.clearBlur)
      ..setFloat(37, o.clearBlurEdge)
      ..setImageSampler(0, image, filterQuality: FilterQuality.low);
    paintObject.shader = shader;
    canvas.drawRect(Offset.zero & size, paintObject);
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
