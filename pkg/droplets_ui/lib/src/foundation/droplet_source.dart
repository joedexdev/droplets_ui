import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// Explicit source image. [rect] is the region, in image pixels, that maps to
/// the surface bounds. The caller must update the region when the lens moves.
/// The surface retains its own image handle until the source changes.
@immutable
final class DropletImageSource {
  const DropletImageSource(this.image, {this.rect});

  final ui.Image image;
  final ui.Rect? rect;

  ui.Rect get region =>
      rect ??
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

  /// Returns an independently owned image of this integral pixel region.
  ///
  /// Use this for a moving viewport into an already rendered background when
  /// filtering must clamp to the visible edges. It avoids scheduling a Flutter
  /// frame just to move and recapture that background. A partial region costs
  /// one offscreen draw. A full region only clones the image handle.
  ///
  /// Keep [image] alive through completion. Dispose the result after use.
  /// Supply a new background when its content changes. For a lens that needs
  /// to sample beyond its own bounds, crop the viewport once for all lenses
  /// and map their regions relative to that viewport.
  ///
  /// Aligning [rect]'s `left` and `top` to multiples of 8 physical pixels
  /// aligns with Impeller's 8×8 gradient dither grid; aligning to multiples
  /// of 16 also aligns Apple Silicon Metal's `MTLTextureCompressionTypeLossy`
  /// compression macroblocks.
  Future<ui.Image> cropToImage() async {
    final r = region;
    if (!isValid ||
        r.left != r.left.truncateToDouble() ||
        r.top != r.top.truncateToDouble() ||
        r.right != r.right.truncateToDouble() ||
        r.bottom != r.bottom.truncateToDouble()) {
      throw ArgumentError.value(
        r,
        'rect',
        'Expected an integral region inside the image',
      );
    }
    if (r.width == image.width && r.height == image.height) {
      return image.clone();
    }
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder, ui.Offset.zero & r.size).drawImage(
      image,
      -r.topLeft,
      ui.Paint()
        ..blendMode = ui.BlendMode.src
        ..filterQuality = ui.FilterQuality.none,
    );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(r.width.toInt(), r.height.toInt());
    } finally {
      picture.dispose();
    }
  }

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
enum DropletRenderMode { auto, backdrop, explicit, fallback }

/// Capabilities reported by the active Flutter engine.
abstract final class DropletCapabilities {
  static bool get supportsBackdrop => ui.ImageFilter.isShaderFilterSupported;
}
