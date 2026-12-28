import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../foundation/droplet_cohesion_surface.dart';
import '../foundation/droplet_merged_surface.dart';

/// Pinned glass-button-group.tsx:118–145, 170–199 and glass-layer.tsx:
/// 835–871 (54339a38f2c8df4fd52243ece1e813cc4eeeaa86, MIT).
/// A leaf group has ONE body, not one per action. A group of groups has
/// separate leaf bodies. The native foreground does not participate in
/// the SDF, so labels, separators and focus outlines stay legible.
@immutable
final class DropletButtonGroupGeometry {
  const DropletButtonGroupGeometry({
    required this.size,
    required this.axis,
    this.press = 0,
    this.hoverX = 0,
    this.hoverY = 0,
  });

  final Size size;
  final Axis axis;
  final double press, hoverX, hoverY;

  static const double pressScale = 1.08;
  static const double hoverGrow = .08;

  double get _scale => 1 + (pressScale - 1) * press.clamp(-.12, 1.15);

  Rect get body {
    final grow = size.height * hoverGrow;
    return Rect.fromCenter(
      center: size.center(Offset.zero),
      width: math.max(
        1.0,
        size.width * _scale + 2 * grow * hoverX.clamp(-.12, 1.15),
      ),
      height: math.max(
        1.0,
        size.height * _scale + 2 * grow * hoverY.clamp(-.12, 1.15),
      ),
    );
  }

  double get radius => math.min(
    body.shortestSide / 2,
    axis == Axis.vertical ? 24 * _scale : body.height / 2,
  );

  /// Reference stack shadow is scaled down to approximately one item.
  DropletMergedShadow get shadow {
    final factor = axis == Axis.vertical ? .35 : 1.0;
    final height = size.height * factor;
    return DropletMergedShadow(
      opacity: .10,
      softness: math.max(4.0, height * .24),
      offset: math.max(2.0, height * .10),
    );
  }

  /// A fixed envelope for a given native layout. It includes the maximum
  /// spring swell, AA and both shadow lobes. This does not change on a
  /// pointer animation, so one source region remains valid throughout.
  static Rect envelope(Size size, Axis axis) {
    final extreme = DropletButtonGroupGeometry(
      size: size,
      axis: axis,
      press: 1.15,
      hoverX: 1.15,
      hoverY: 1.15,
    );
    final shadow = extreme.shadow;
    final margin = 3 + 1.5 * shadow.softness + 1.6 * shadow.offset;
    return extreme.body.expandToInclude(Offset.zero & size).inflate(margin);
  }

  /// Map the bounded local canvas to an already captured scene. Both
  /// rectangles use the same fractional coordinates; no independent
  /// integer snapping of the source or output is permitted.
  static ({Rect bounds, Rect region})? sceneMapping({
    required Size size,
    required Axis axis,
    required Size sceneSize,
    required Size imageSize,
    required Offset sceneOffset,
  }) {
    if (!size.isFinite ||
        size.isEmpty ||
        !sceneSize.isFinite ||
        sceneSize.isEmpty ||
        !imageSize.isFinite ||
        imageSize.isEmpty ||
        !sceneOffset.isFinite) {
      return null;
    }
    final localScene = (Offset.zero & sceneSize).shift(-sceneOffset);
    if (localScene.left > 0 ||
        localScene.top > 0 ||
        localScene.right < size.width ||
        localScene.bottom < size.height) {
      return null;
    }
    final bounds = envelope(size, axis).intersect(localScene);
    final mapped = bounds.shift(sceneOffset);
    final sx = imageSize.width / sceneSize.width;
    final sy = imageSize.height / sceneSize.height;
    final region = Rect.fromLTRB(
      (mapped.left * sx).clamp(0.0, imageSize.width),
      (mapped.top * sy).clamp(0.0, imageSize.height),
      (mapped.right * sx).clamp(0.0, imageSize.width),
      (mapped.bottom * sy).clamp(0.0, imageSize.height),
    );
    return (bounds: bounds, region: region);
  }

  DropletCohesionGeometry geometry({Offset origin = Offset.zero}) {
    final rect = body.shift(-origin);
    return DropletCohesionGeometry(
      shapes: [
        DropletCohesionShape.roundedRect(
          rect,
          corners: BorderRadius.circular(radius),
        ),
      ],
      smoothness: 0,
      opticalFrame: rect,
    );
  }
}
