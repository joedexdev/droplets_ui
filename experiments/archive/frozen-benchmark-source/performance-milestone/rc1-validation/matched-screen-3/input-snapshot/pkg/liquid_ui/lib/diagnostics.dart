/// Opt-in renderer investigation utilities. Import separately from the
/// normal widget library; no instrumentation is enabled by default.
library;

import 'src/foundation/liquid_diagnostics.dart';

/// Bounded, isolate-local render and capture diagnostics. These counters are
/// Dart-side events, not hardware GPU timing or presented frame statistics.
/// Build with `--dart-define=LIQUID_PROFILE_DIAGNOSTICS=true` to enable.
abstract final class LiquidRenderDiagnostics {
  static const enabled = LiquidDiagnostics.enabled;

  /// Start a new observation window without cancelling in-flight captures.
  static void reset() => LiquidDiagnostics.reset();

  /// Copy the current aggregate report. Call outside measured hot paths.
  static Map<String, Object> snapshot() => LiquidDiagnostics.snapshot();
}
