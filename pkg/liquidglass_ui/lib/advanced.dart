/// Explicit retained sources, quality policy and bounded renderer diagnostics.
///
/// Ordinary controls require only liquidglass_ui.dart and no initialization.
/// These exports name existing capabilities; they do not imply automatic
/// arbitrary-backdrop capture, group merging or hardware GPU timing.
library;

export 'src/foundation/liquid_adaptive_quality.dart'
    show LiquidAdaptiveQuality, LiquidQualityController;
export 'src/foundation/liquid_backdrop.dart'
    show
        LiquidBackdrop,
        LiquidBackdropSource,
        LiquidBackdropRequest,
        LiquidBackdropResult,
        LiquidBackdropBuilder,
        LiquidBackdropKind,
        LiquidBackdropAvailability,
        LiquidBackdropFreshness,
        LiquidBackdropActualFreshness,
        LiquidBackdropOwnership;
export 'src/foundation/liquid_scene.dart'
    show LiquidScene, LiquidSceneController;
export 'src/foundation/liquid_source.dart'
    show LiquidImageSource, LiquidRenderMode, LiquidCapabilities;
export 'src/physics/liquid_motion.dart' show LiquidQuality;
export 'src/foundation/liquid_material.dart'
    show LiquidMaterial, LiquidOptics, LiquidBendMode;
export 'src/foundation/liquid_public_diagnostics.dart' show LiquidDiagnostics;
