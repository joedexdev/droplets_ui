import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';

/// Paints a shared optical surface behind a native control. The control keeps
/// its own hit bounds, focus overlays, semantics, and selection handles.
class LiquidControlSurface extends StatelessWidget {
  const LiquidControlSurface({
    super.key,
    required this.child,
    this.material,
    this.shape = const StadiumBorder(),
  });

  final Widget child;
  final LiquidMaterial? material;
  final ShapeBorder shape;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: LiquidSurface(
            material: material,
            shape: shape,
            child: const SizedBox.expand(),
          ),
        ),
      ),
      child,
    ],
  );
}
