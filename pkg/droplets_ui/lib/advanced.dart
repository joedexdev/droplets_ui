/// Explicit retained sources, quality policy and bounded renderer diagnostics.
///
/// Ordinary controls require only droplets_ui.dart and no initialization.
/// These exports name existing capabilities; they do not imply automatic
/// arbitrary-backdrop capture, group merging or hardware GPU timing.
library;

export 'src/foundation/droplet_adaptive_quality.dart'
    show DropletAdaptiveQuality, DropletQualityController;
export 'src/foundation/droplet_backdrop.dart'
    show
        DropletBackdrop,
        DropletBackdropSource,
        DropletBackdropRequest,
        DropletBackdropResult,
        DropletBackdropBuilder,
        DropletBackdropKind,
        DropletBackdropAvailability,
        DropletBackdropFreshness,
        DropletBackdropActualFreshness,
        DropletBackdropOwnership;
export 'src/foundation/droplet_scene.dart'
    show DropletScene, DropletSceneController;
export 'src/foundation/droplet_source.dart'
    show DropletImageSource, DropletRenderMode, DropletCapabilities;
export 'src/physics/droplet_motion.dart' show DropletQuality;
export 'src/foundation/droplet_material.dart'
    show DropletMaterial, DropletOptics, DropletBendMode;
export 'src/foundation/droplet_public_diagnostics.dart' show DropletDiagnostics;
