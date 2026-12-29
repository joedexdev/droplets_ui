import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import 'droplet_cohesion_surface.dart';
import 'droplet_material.dart';
import 'droplet_merged_surface.dart' show DropletMergedShadow;

/// Internal shared explicit-image cohesion ABI. Both the explicit widget
/// and the automatic retained group use this exact painter.
@internal
class DropletCohesionPainter extends CustomPainter {
  const DropletCohesionPainter({
    required this.shader,
    required this.image,
    required this.region,
    required this.output,
    required this.geometry,
    required this.material,
    required this.shadow,
    required this.quality,
    required this.dpr,
    this.movingMaterials,
    this.cursorDirection,
    this.cursorMix = 0,
    this.rim = BorderSide.none,
    this.overflow = EdgeInsets.zero,
    this.blurredImage,
  });
  final BorderSide rim;
  final EdgeInsets overflow;
  final ui.FragmentShader shader;
  final ui.Image image;
  final ui.Image? blurredImage;
  final Rect region;
  final Size output;
  final DropletCohesionGeometry geometry;
  final DropletMaterial material;
  final DropletMergedShadow shadow;
  final DropletQuality quality;
  final double dpr;
  final List<DropletMaterial>? movingMaterials;
  final Offset? cursorDirection;
  final double cursorMix;

  @override
  void paint(Canvas canvas, Size actual) {
    final size = output;
    if ((actual.width - size.width - overflow.horizontal).abs() > 1e-6 ||
        (actual.height - size.height - overflow.vertical).abs() > 1e-6) {
      throw FlutterError('Cohesion requires outputSize $output, got $actual.');
    }
    final frame = geometry.opticalFrame;
    final o = material.optics;
    final tint = material.tint;
    final taps = switch (quality) {
      .efficient => 12.0,
      .balanced || .auto => 24.0,
      .high || .reference => 32.0,
    };
    // 83 floats (+80 on clear) in the cohesion ABI. Rim color and width
    // follow the optional per-member uniforms on all three programs.
    var slot = 0;
    shader
      ..setFloat(slot++, size.width)
      ..setFloat(slot++, size.height)
      ..setFloat(slot++, region.left / image.width)
      ..setFloat(slot++, region.top / image.height)
      ..setFloat(slot++, region.width / image.width)
      ..setFloat(slot++, region.height / image.height)
      ..setFloat(slot++, frame.center.dx)
      ..setFloat(slot++, frame.center.dy)
      ..setFloat(slot++, frame.width / 2)
      ..setFloat(slot++, frame.height / 2)
      ..setFloat(slot++, geometry.shapes.length.toDouble())
      ..setFloat(slot++, geometry.smoothness)
      ..setFloat(slot++, material.blurSigma)
      ..setFloat(slot++, taps);
    for (var i = 0; i < DropletCohesionGeometry.maxShapes; i++) {
      if (i < geometry.shapes.length) {
        final shape = geometry.shapes[i];
        final b = shape.bounds;
        final maxR = b.shortestSide / 2;
        shader
          ..setFloat(slot++, b.center.dx)
          ..setFloat(slot++, b.center.dy)
          ..setFloat(slot++, b.width / 2)
          ..setFloat(slot++, b.height / 2)
          ..setFloat(slot++, math.min(shape.corners.topLeft.x, maxR))
          ..setFloat(slot++, math.min(shape.corners.topRight.x, maxR))
          ..setFloat(slot++, math.min(shape.corners.bottomRight.x, maxR))
          ..setFloat(slot++, math.min(shape.corners.bottomLeft.x, maxR));
      } else {
        for (var j = 0; j < 8; j++) {
          shader.setFloat(slot++, 0);
        }
      }
    }
    final dir = cursorDirection;
    final len = dir == null ? 0.0 : dir.distance;
    final aimX = len > 0.001 ? dir!.dx / len : 0.0;
    final aimY = len > 0.001 ? dir!.dy / len : 0.0;
    final aimMix = len > 0.001 ? cursorMix.clamp(0.0, 1.0) : 0.0;
    shader
      ..setFloat(slot++, o.refraction)
      ..setFloat(slot++, o.dispersion)
      ..setFloat(slot++, o.magnify)
      ..setFloat(slot++, o.thickness)
      ..setFloat(slot++, tint.r)
      ..setFloat(slot++, tint.g)
      ..setFloat(slot++, tint.b)
      ..setFloat(slot++, tint.a)
      ..setFloat(slot++, o.saturation)
      ..setFloat(slot++, o.light)
      ..setFloat(slot++, dpr)
      ..setFloat(slot++, o.frostMix)
      ..setFloat(slot++, shadow.opacity)
      ..setFloat(slot++, shadow.softness)
      ..setFloat(slot++, shadow.offset)
      ..setFloat(
        slot++,
        (shadow.flush ? 1.0 : 0.0) + (overflow == EdgeInsets.zero ? 0 : 2),
      )
      ..setFloat(slot++, o.bendCurve)
      ..setFloat(slot++, o.bendDepth)
      ..setFloat(slot++, o.clearBlur)
      ..setFloat(slot++, o.clearBlurEdge)
      ..setFloat(slot++, o.frostEdge)
      ..setFloat(slot++, aimX)
      ..setFloat(slot++, aimY)
      ..setFloat(slot++, aimMix)
      ..setImageSampler(0, image, filterQuality: FilterQuality.low);
    final blurred = blurredImage;
    if (blurred != null) {
      shader.setImageSampler(1, blurred, filterQuality: FilterQuality.low);
    }
    if (!material.isTinted && material.blurSigma <= .01) {
      for (var field = 0; field < 4; field++) {
        for (var i = 0; i < 5; i++) {
          final m = movingMaterials != null && i < movingMaterials!.length
              ? movingMaterials![i]
              : null;
          if (field == 0) {
            final tint = m?.tint;
            shader
              ..setFloat(slot++, tint?.r ?? 0)
              ..setFloat(slot++, tint?.g ?? 0)
              ..setFloat(slot++, tint?.b ?? 0)
              ..setFloat(slot++, tint?.a ?? -1);
          } else if (field == 3) {
            shader
              ..setFloat(slot++, m?.isTinted == true ? 1 : 0)
              ..setFloat(slot++, 0)
              ..setFloat(slot++, 0)
              ..setFloat(slot++, 0);
          } else {
            final light = field == 1
                ? m?.optics.pressLight?.glow ??
                      (i == 0 ? o.pressLight?.glow : null)
                : m?.optics.pressLight?.white ??
                      (i == 0 ? o.pressLight?.white : null);
            final origin = i < geometry.shapes.length
                ? geometry.shapes[i].bounds.center - frame.center
                : Offset.zero;
            final center = origin + (light?.center ?? Offset.zero);
            shader
              ..setFloat(slot++, center.dx)
              ..setFloat(slot++, center.dy)
              ..setFloat(slot++, light?.radius ?? 1)
              ..setFloat(slot++, light?.amount ?? 0);
          }
        }
      }
    }
    final color = rim.color;
    shader
      ..setFloat(slot++, color.r)
      ..setFloat(slot++, color.g)
      ..setFloat(slot++, color.b)
      ..setFloat(slot++, color.a)
      ..setFloat(slot++, rim.style == BorderStyle.none ? 0 : rim.width);
    if (overflow == EdgeInsets.zero) {
      canvas.drawRect(Offset.zero & size, _paint..shader = shader);
    } else {
      canvas.save();
      canvas.translate(overflow.left, overflow.top);
      canvas.drawRect(
        Offset(-overflow.left, -overflow.top) & actual,
        _paint..shader = shader,
      );
      canvas.restore();
    }
  }

  static final Paint _paint = Paint();

  @override
  bool hitTest(Offset position) => false;
  @override
  bool shouldRepaint(DropletCohesionPainter old) =>
      shader != old.shader ||
      image != old.image ||
      blurredImage != old.blurredImage ||
      region != old.region ||
      output != old.output ||
      geometry != old.geometry ||
      material != old.material ||
      overflow != old.overflow ||
      shadow != old.shadow ||
      rim != old.rim ||
      quality != old.quality ||
      dpr != old.dpr ||
      movingMaterials != old.movingMaterials ||
      cursorDirection != old.cursorDirection ||
      cursorMix != old.cursorMix;
}
