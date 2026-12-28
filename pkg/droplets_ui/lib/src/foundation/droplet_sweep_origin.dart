import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A kept action belongs to the live page, never to either wave texture.
class DropletSweepOrigin extends SingleChildRenderObjectWidget {
  const DropletSweepOrigin({super.key, this.resetKey, required super.child});
  final Object? resetKey;

  @override
  RenderSweepOrigin createRenderObject(BuildContext context) =>
      RenderSweepOrigin()..resetKey = resetKey;

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSweepOrigin renderObject,
  ) {
    renderObject.resetKey = resetKey;
  }
}

class RenderSweepOrigin extends RenderOpacity {
  Object? resetKey;

  Future<ui.Image> capturePage(RenderRepaintBoundary page, double ratio) {
    final current = layer;
    if (current is! OpacityLayer || !attached) {
      return page.toImage(pixelRatio: ratio);
    }
    // Scene composition is synchronous. Restore the live layer immediately,
    // before awaiting rasterization, without hiding or rebuilding the button.
    final alpha = current.alpha;
    try {
      current.alpha = 0;
      return page.toImage(pixelRatio: ratio);
    } finally {
      current.alpha = alpha;
    }
  }
}

/// Follow the contracting pill at paint time. A fixed hole the size of the
/// original two droplets leaves the surrounding grid visibly unwarped.
class SweepOriginClipper extends CustomClipper<Path> {
  const SweepOriginClipper(this.origin, this.page, {required this.inWave});
  final RenderSweepOrigin origin;
  final RenderBox page;
  final bool inWave;

  @override
  Path getClip(Size size) {
    final path = Path()..addRect(Offset.zero & size);
    if (!origin.attached || !page.attached || !origin.hasSize) return path;
    // Success activates the press and hover springs together. Allow their
    // combined overshoot without widening the gap during the pending gather.
    final rect = MatrixUtils.transformRect(
      origin.getTransformTo(page),
      Offset.zero & origin.size,
    ).inflate(inWave ? 11 : 3);
    if (rect.isEmpty || !rect.isFinite) return path;
    return path
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(rect.shortestSide / 2)),
      );
  }

  @override
  bool shouldReclip(SweepOriginClipper oldClipper) => true;
}
