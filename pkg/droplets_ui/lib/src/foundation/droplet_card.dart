import 'package:flutter/widgets.dart';

import '../physics/droplet_motion.dart';
import '../theme/droplet_theme.dart';
import 'droplet_material.dart';
import 'droplet_source.dart';
import 'droplet_surface.dart';

/// A stationary radial glass panel. Without an explicit or inherited material,
/// its optical profile follows the reference card (not the button profile).
/// Content padding and composition remain the caller's responsibility.
class DropletCard extends StatelessWidget {
  const DropletCard({
    super.key,
    required this.child,
    this.margin,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(28)),
    ),
    this.material,
    this.source,
    this.renderer = .auto,
    this.quality,
    this.shadows = true,
    this.clipBehavior = Clip.antiAlias,
  });

  final Widget child;
  final EdgeInsetsGeometry? margin;
  final ShapeBorder shape;
  final DropletMaterial? material;
  final DropletImageSource? source;
  final DropletRenderMode renderer;
  final DropletQuality? quality;
  final bool shadows;
  final Clip clipBehavior;

  /// Pinned glass-card.tsx CARD_OPTICS, TINT, DARK and BLUR. The radial
  /// program approximates the original mip footprint, rather than using an
  /// ordinary edge-profile button surface or a decorative blurred plate.
  static DropletMaterial referenceMaterial(Brightness brightness) =>
      DropletMaterial(
        tint: brightness == Brightness.dark
            ? const Color.from(
                alpha: .62,
                red: 40 / 255,
                green: 40 / 255,
                blue: 40 / 255,
              )
            : const Color.from(alpha: .85, red: 1, green: 1, blue: 1),
        blurSigma: 3,
        optics: const DropletOptics(
          bendMode: .radial,
          bendDepth: .7,
          bendCurve: 12,
          refraction: 1,
          dispersion: 0,
          magnify: 0,
          light: 0,
          saturation: 1.5,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final brightness = DropletTheme.brightnessOf(context);
    final inherited = DropletTheme.maybeOf(context)?.material;
    final resolved = material ?? inherited ?? referenceMaterial(brightness);
    final direction = Directionality.of(context);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final cardShape = shape;
    final hasExplicitBorder =
        cardShape is OutlinedBorder && cardShape.side != BorderSide.none;
    final rim =
        !highContrast &&
        !resolved.isSolid &&
        !hasExplicitBorder &&
        brightness == Brightness.dark &&
        resolved.optics.bendMode == DropletBendMode.radial;
    Widget surface = DropletSurface(
      shape: shape,
      material: resolved,
      source: source,
      renderer: renderer,
      quality: quality,
      clipBehavior: clipBehavior,
      child: child,
    );
    if (rim) {
      surface = CustomPaint(
        foregroundPainter: _CardRim(shape, direction),
        child: surface,
      );
    }
    if (shadows && !highContrast) {
      // Both soft layers paint strictly outside the body. Keep the extended
      // raster bounded and out of the source-sampling coordinate system.
      surface = Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -112,
            top: -112,
            right: -112,
            bottom: -112,
            child: IgnorePointer(
              child: CustomPaint(painter: _CardShadow(shape, direction)),
            ),
          ),
          surface,
        ],
      );
    }
    return Padding(padding: margin ?? EdgeInsets.zero, child: surface);
  }
}

class _CardShadow extends CustomPainter {
  const _CardShadow(this.shape, this.direction);
  final ShapeBorder shape;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(112);
    if (rect.isEmpty) return;
    final path = shape.getOuterPath(rect, textDirection: direction);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        path,
      ),
    );
    final paint = Paint()
      ..color = const Color.from(alpha: .08, red: 0, green: 0, blue: 0);
    // CSS blur radius / 2 is the Gaussian sigma; backend raster kernels may
    // differ, so this is not a claim of byte-identical exterior shadows.
    canvas.drawPath(
      path.shift(const Offset(0, 16.5)),
      paint..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.drawPath(
      path.shift(const Offset(0, 26.4)),
      paint..maskFilter = const MaskFilter.blur(BlurStyle.normal, 27.95),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CardShadow oldDelegate) =>
      shape != oldDelegate.shape || direction != oldDelegate.direction;
}

class _CardRim extends CustomPainter {
  const _CardRim(this.shape, this.direction);
  final ShapeBorder shape;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    final path = shape.getOuterPath(
      Offset.zero & size,
      textDirection: direction,
    );
    canvas.save();
    canvas.clipPath(path);
    final paint = Paint()..style = PaintingStyle.stroke;
    canvas.drawPath(
      path,
      paint
        ..strokeWidth = 1.9
        ..color = const Color.from(alpha: .45, red: 1, green: 1, blue: 1),
    );
    canvas.drawPath(
      path,
      paint
        ..strokeWidth = .2
        ..color = const Color.from(alpha: .17, red: 0, green: 0, blue: 0),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CardRim oldDelegate) =>
      shape != oldDelegate.shape || direction != oldDelegate.direction;
}
