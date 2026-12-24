import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../physics/liquid_motion.dart';
import '../theme/liquid_theme.dart';
import 'liquid_page_optics.dart';
import 'liquid_shader_programs.dart';
import 'liquid_source.dart';

/// An explicit-source optical Gather overlay over one live foreground.
///
/// [source] maps its complete image region to the field's logical viewport.
/// The caller supplies a fresh, composited snapshot of the intended page
/// (ideally opaque) and controls [frame], e.g. via PageGatherController.
/// No automatic capture, live backdrop, route mutation or global input
/// ownership is implied. The foreground stays at one element slot, and
/// the overlay never consumes a hit, focus or semantics.
///
/// The caller must provide constraints permitting the viewport's exact
/// size. A mismatched size, invalid source region, absent frame, disabled
/// motion or unavailable runtime shader displays the unchanged child.
/// Source crop taps are clamped to their safe texel-center bounds. A full
/// snapshot whose crop isn't aligned to its pixel grid cannot guarantee
/// exact parity with the original independently captured field.
///
/// The shader uses the original 16 golden-angle sample centers without
/// WebGL's custom mip chain (bilinear taps only). This is a real optical
/// warp/blur/split overlay, but not mip-filter or arbitrary-live parity.
class LiquidGatherSurface extends StatefulWidget {
  const LiquidGatherSurface({
    super.key,
    required this.field,
    required this.frame,
    required this.source,
    required this.child,
    this.enabled = true,
    this.motion,
  });

  final PageGatherField field;
  final PageGatherFrame? frame;
  final LiquidImageSource source;
  final Widget child;
  final bool enabled;
  final LiquidMotion? motion;

  static const shaderAsset = 'packages/liquid_ui/shaders/page_gather.frag';

  /// Optional preparation; the adapter must register the shader asset.
  static Future<void> precache() async {
    await LiquidShaderPrograms.loadAsset(shaderAsset);
  }

  @override
  State<LiquidGatherSurface> createState() => _LiquidGatherSurfaceState();
}

class _LiquidGatherSurfaceState extends State<LiquidGatherSurface> {
  late ui.Image _image;
  Future<ui.FragmentProgram>? _loading;
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _image = widget.source.image.clone();
  }

  @override
  void didUpdateWidget(LiquidGatherSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.source.image, widget.source.image)) {
      final next = widget.source.image.clone();
      final previous = _image;
      _image = next;
      // A previously submitted display list can still reference its image.
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    _image.dispose();
    super.dispose();
  }

  Rect? get _region {
    final region =
        widget.source.rect ??
        Rect.fromLTWH(0, 0, _image.width.toDouble(), _image.height.toDouble());
    if (_image.width * _image.height > pageMaxSourcePixels ||
        !region.isFinite ||
        region.isEmpty ||
        region.left < 0 ||
        region.top < 0 ||
        region.right > _image.width ||
        region.bottom > _image.height) {
      return null;
    }
    return region;
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    final frame = widget.frame;
    final size = Size(field.viewportWidth, field.viewportHeight);
    final media = MediaQuery.maybeOf(context);
    final motion = widget.motion ?? LiquidTheme.of(context).motion;
    final reduced =
        !motion.enabled ||
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
    final region = _region;
    final crop = field.bounds;
    final active =
        widget.enabled &&
        !reduced &&
        frame != null &&
        frame.front <= field.reach &&
        region != null &&
        crop != null &&
        field.shownRadius(frame) > 0;
    return SizedBox.fromSize(
      size: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: active
                    ? FutureBuilder<ui.FragmentProgram>(
                        future: _loading ??= LiquidShaderPrograms.loadAsset(
                          LiquidGatherSurface.shaderAsset,
                        ),
                        builder: (context, snapshot) {
                          final program = snapshot.data;
                          if (snapshot.hasError || program == null) {
                            // The child is the real fallback; never substitute
                            // a guessed tint or unrelated captured pixels.
                            return const SizedBox.expand();
                          }
                          return CustomPaint(
                            painter: _GatherPainter(
                              shader: _shader ??= program.fragmentShader(),
                              image: _image,
                              region: region!,
                              field: field,
                              frame: frame!,
                              crop: crop!,
                            ),
                          );
                        },
                      )
                    : const SizedBox.expand(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GatherPainter extends CustomPainter {
  const _GatherPainter({
    required this.shader,
    required this.image,
    required this.region,
    required this.field,
    required this.frame,
    required this.crop,
  });

  final ui.FragmentShader shader;
  final ui.Image image;
  final Rect region;
  final PageGatherField field;
  final PageGatherFrame frame;
  final PageRect crop;

  @override
  void paint(Canvas canvas, Size size) {
    // Refuse to map a stale source to different output dimensions.
    if (size.width != field.viewportWidth ||
        size.height != field.viewportHeight) {
      return;
    }
    final far = field.shownRadius(frame);
    if (far <= 0) return;
    final origin = Offset(field.origin.x, field.origin.y);
    final cropRect = Rect.fromLTWH(
      crop.left,
      crop.top,
      crop.width,
      crop.height,
    );
    final draw = cropRect.intersect(
      Rect.fromCircle(center: origin, radius: far + 1),
    );
    if (draw.isEmpty) return;
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final sx = region.width / size.width, sy = region.height / size.height;
    final left = region.left + cropRect.left * sx;
    final right = region.left + cropRect.right * sx;
    final top = region.top + cropRect.top * sy;
    final bottom = region.top + cropRect.bottom * sy;
    // Clamp to crop texel centers, not the entire source image's edges.
    // Degenerate subpixel crops collapse to their own midpoint.
    final ix = math.min(.5, (right - left) / 2);
    final iy = math.min(.5, (bottom - top) / 2);
    final keep = field.keep;
    final floats = <double>[
      size.width,
      size.height,
      region.left / iw,
      region.top / ih,
      region.width / iw,
      region.height / ih,
      (left + ix) / iw,
      (top + iy) / ih,
      (right - ix) / iw,
      (bottom - iy) / ih,
      origin.dx,
      origin.dy,
      field.span,
      field.reach,
      field.scale,
      field.crestWidth,
      frame.gather,
      frame.haze,
      frame.front,
      frame.ring,
      field.haze,
      if (keep == null) ...[
        0.0,
        0.0,
        0.0,
        0.0,
      ] else ...[
        keep.left + keep.width / 2,
        keep.top + keep.height / 2,
        keep.width / 2,
        keep.height / 2,
      ],
      field.keepRadius,
    ];
    for (var i = 0; i < floats.length; i++) {
      shader.setFloat(i, floats[i]);
    }
    shader.setImageSampler(0, image, filterQuality: FilterQuality.low);
    canvas.drawRect(draw, Paint()..shader = shader);
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_GatherPainter oldDelegate) =>
      shader != oldDelegate.shader ||
      image != oldDelegate.image ||
      region != oldDelegate.region ||
      field != oldDelegate.field ||
      frame != oldDelegate.frame ||
      crop != oldDelegate.crop;
}
