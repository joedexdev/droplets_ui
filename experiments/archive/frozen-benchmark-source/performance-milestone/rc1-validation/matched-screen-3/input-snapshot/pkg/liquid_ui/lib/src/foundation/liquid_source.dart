import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// Explicit source image. [rect] is the region, in image pixels, that maps to
/// the surface bounds. The caller must update the region when the lens moves.
/// The surface retains its own image handle until the source changes.
@immutable
final class LiquidImageSource {
  const LiquidImageSource(this.image, {this.rect});

  final ui.Image image;
  final ui.Rect? rect;

  ui.Rect get region =>
      rect ??
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

  bool get isValid {
    final r = region;
    return r.isFinite &&
        !r.isEmpty &&
        r.left >= 0 &&
        r.top >= 0 &&
        r.right <= image.width &&
        r.bottom <= image.height;
  }
}

/// Renderer preference. Auto selects explicit images when supplied, then
/// a supported live filter, otherwise a portable frosted fallback.
enum LiquidRenderMode { auto, backdrop, explicit, fallback }

/// Capabilities reported by the active Flutter engine.
abstract final class LiquidCapabilities {
  static bool get supportsBackdrop => ui.ImageFilter.isShaderFilterSupported;
}
