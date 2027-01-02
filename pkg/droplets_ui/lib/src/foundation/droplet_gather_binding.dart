import 'dart:math' as math;
import 'dart:ui' as ui;

import 'droplet_page_optics.dart';

void bindGatherShader(
  ui.FragmentShader shader,
  ui.Image image,
  ui.Size size,
  ui.Rect? region,
  PageGatherField field,
  PageGatherFrame frame,
  PageRect crop,
) {
  final iw = image.width.toDouble(), ih = image.height.toDouble();
  final source = region ?? ui.Rect.fromLTWH(0, 0, iw, ih);
  final sx = source.width / size.width, sy = source.height / size.height;
  final left = source.left + crop.left * sx;
  final right = source.left + (crop.left + crop.width) * sx;
  final top = source.top + crop.top * sy;
  final bottom = source.top + (crop.top + crop.height) * sy;
  // Clamp to crop texel centers, not the entire source image's edges.
  // Degenerate subpixel crops collapse to their own midpoint.
  final ix = math.min(.5, (right - left) / 2);
  final iy = math.min(.5, (bottom - top) / 2);
  final keep = field.keep;
  final floats = <double>[
    size.width,
    size.height,
    source.left / iw,
    source.top / ih,
    source.width / iw,
    source.height / ih,
    (left + ix) / iw,
    (top + iy) / ih,
    (right - ix) / iw,
    (bottom - iy) / ih,
    field.origin.x,
    field.origin.y,
    field.span,
    field.reach,
    field.scale,
    field.crestWidth,
    frame.gather,
    frame.haze,
    frame.front,
    frame.ring,
    field.haze,
    keep == null ? 0.0 : keep.left + keep.width / 2,
    keep == null ? 0.0 : keep.top + keep.height / 2,
    keep == null ? 0.0 : keep.width / 2,
    keep == null ? 0.0 : keep.height / 2,
    field.keepRadius,
  ];
  for (var i = 0; i < floats.length; i++) {
    shader.setFloat(i, floats[i]);
  }
  shader.setImageSampler(0, image, filterQuality: ui.FilterQuality.low);
}
