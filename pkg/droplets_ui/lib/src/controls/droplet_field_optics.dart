import 'package:flutter/widgets.dart';

import '../foundation/droplet_material.dart';
import '../foundation/droplet_merged_surface.dart';

/// Shared clear profile for the pinned input and layered search controls.
DropletMaterial fieldMaterial(Brightness brightness) => DropletMaterial(
  tint: brightness == Brightness.dark
      ? const Color(0xBD000000)
      : const Color(0xBDFFFFFF),
  blurSigma: 3.5,
  optics: const DropletOptics(saturation: 2, light: .75, thickness: 20.16),
);

const fieldShadow = DropletMergedShadow(
  opacity: .11484,
  softness: 34.0272,
  offset: 8.008,
  flush: true,
);
