import 'package:flutter/widgets.dart';

import '../physics/liquid_motion.dart';
import 'liquid_material.dart';
import 'liquid_source.dart';
import 'liquid_surface.dart';

/// A glass panel that leaves content padding and composition to the caller.
class LiquidCard extends StatelessWidget {
  const LiquidCard({
    super.key,
    required this.child,
    this.margin,
    this.shape = const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(24)),
    ),
    this.material,
    this.source,
    this.renderer = .auto,
    this.quality,
  });

  final Widget child;
  final EdgeInsetsGeometry? margin;
  final ShapeBorder shape;
  final LiquidMaterial? material;
  final LiquidImageSource? source;
  final LiquidRenderMode renderer;
  final LiquidQuality? quality;

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin ?? EdgeInsets.zero,
    child: LiquidSurface(
      shape: shape,
      material: material,
      source: source,
      renderer: renderer,
      quality: quality,
      child: child,
    ),
  );
}
