import 'package:flutter/widgets.dart';

import '../foundation/liquid_material.dart';
import '../foundation/liquid_merged_surface.dart';

/// Shared clear profile for the pinned input and layered search controls.
LiquidMaterial fieldMaterial(Brightness brightness) => LiquidMaterial(
  tint: brightness == Brightness.dark
      ? const Color(0xBD000000)
      : const Color(0xBDFFFFFF),
  blurSigma: 3.5,
  optics: const LiquidOptics(saturation: 2, light: .75, thickness: 20.16),
);

const fieldShadow = LiquidMergedShadow(
  opacity: .11484,
  softness: 34.0272,
  offset: 8.008,
  flush: true,
);
