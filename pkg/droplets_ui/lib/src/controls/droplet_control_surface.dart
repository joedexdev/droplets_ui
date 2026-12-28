import 'package:flutter/widgets.dart';

import '../foundation/droplet_auto_merge.dart';
import '../foundation/droplet_material.dart';
import '../foundation/droplet_surface.dart';
import '../theme/droplet_theme.dart';

/// Paints a shared optical surface behind a native control. The control keeps
/// its own hit bounds, focus overlays, semantics, and selection handles.
class DropletControlSurface extends StatelessWidget {
  const DropletControlSurface({
    super.key,
    required this.child,
    this.material,
    this.shape = const StadiumBorder(),
    this.mergeRegistration,
    this.mergeGlassId,
    this.mergeEligible = false,
  });

  final Widget child;
  final DropletMaterial? material;
  final ShapeBorder shape;
  final DropletAutoMergeRegistration? mergeRegistration;
  final Object? mergeGlassId;
  final bool mergeEligible;

  @override
  Widget build(BuildContext context) {
    final surface = DropletSurface(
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
                  material: material ?? DropletTheme.of(context).material,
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
