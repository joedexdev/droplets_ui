import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_merged_surface.dart';

/// Shared input and search control face for the surrounding page.
DropletMaterial fieldMaterial(Brightness brightness) =>
    DropletMaterial.frostedFor(brightness);

// Control shadows in the reference use y=7, sigma=2.2, alpha=.012.
// The merged shader sums two lobes and takes a falloff radius, not sigma.
const fieldShadow = DropletMergedShadow(
  opacity: .006,
  softness: 6.6,
  offset: 7,
  flush: true,
);
