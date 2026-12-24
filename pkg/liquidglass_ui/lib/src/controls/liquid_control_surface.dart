import 'package:flutter/widgets.dart';

import '../foundation/liquid_auto_merge.dart';
import '../foundation/liquid_material.dart';
import '../foundation/liquid_surface.dart';
import '../theme/liquid_theme.dart';

/// Paints a shared optical surface behind a native control. The control keeps
/// its own hit bounds, focus overlays, semantics, and selection handles.
class LiquidControlSurface extends StatelessWidget {
  const LiquidControlSurface({
    super.key,
    required this.child,
    this.material,
    this.shape = const StadiumBorder(),
    this.mergeRegistration,
    this.mergeGlassId,
    this.mergeEligible = false,
  });

  final Widget child;
  final LiquidMaterial? material;
  final ShapeBorder shape;
  final LiquidAutoMergeRegistration? mergeRegistration;
  final Object? mergeGlassId;
  final bool mergeEligible;

  @override
  Widget build(BuildContext context) {
    final surface = LiquidSurface(
      material: material,
      shape: shape,
      child: const SizedBox.expand(),
    );
    return Stack(
      // An identified cooperating control must share its actual native hit
      // bounds with the passive body, including tight caller constraints.
      // Keep the same layout when registration is temporarily unavailable.
      fit: mergeGlassId == null ? StackFit.loose : StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child:
                mergeRegistration?.body(
                  context,
                  eligible: mergeEligible,
                  glassId: mergeGlassId,
                  shape: shape,
                  material: material ?? LiquidTheme.of(context).material,
                  shadows: false,
                  child: surface,
                ) ??
                surface,
          ),
        ),
        child,
      ],
    );
  }
}
