import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'droplet_scene_capture_plan.dart';

/// Captures [plan.pixelCrop] directly from [layer] at exact integer pixel
/// origin and exact integer output dimensions, bypassing [OffsetLayer.toImage]'s
/// floating-point logical-bounds ceil rounding.
Future<ui.Image> captureOffsetLayerRegion(
  OffsetLayer layer,
  SceneRegionalCapturePlan plan,
) async {
  final crop = plan.pixelCrop;
  final ratio = plan.grid.ratio;
  final builder = ui.SceneBuilder();
  final transform = Matrix4.identity()
    ..translateByDouble(-crop.left, -crop.top, 0, 1)
    ..scaleByDouble(ratio, ratio, 1, 1)
    ..translateByDouble(-layer.offset.dx, -layer.offset.dy, 0, 1);
  builder.pushTransform(transform.storage);
  final scene = layer.buildScene(builder);
  try {
    return await scene.toImage(crop.width.toInt(), crop.height.toInt());
  } finally {
    scene.dispose();
  }
}
