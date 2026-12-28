/// Opt-in renderer investigation utilities. Import separately from the
/// normal widget library; no instrumentation is enabled by default.
library;

import 'package:flutter/widgets.dart';

import 'src/foundation/droplet_auto_merge.dart';
import 'src/foundation/droplet_diagnostics.dart';

/// Bounded, isolate-local render and capture diagnostics. These counters are
/// Dart-side events, not hardware GPU timing or presented frame statistics.
/// Build with `--dart-define=LIQUID_PROFILE_DIAGNOSTICS=true` to enable.
abstract final class DropletRenderDiagnostics {
  static const enabled = DropletDiagnostics.enabled;

  /// Count passive button bodies replaced by the nearest optical union on
  /// its last paint. Query from a descendant after paint, outside build.
  /// No counters or frame callbacks are installed by this query.
  static int joinedBodiesOf(BuildContext context) =>
      context
          .findAncestorRenderObjectOfType<DropletAutoMergeRenderBox>()
          ?.lastSuppressedMembers ??
      0;

  /// Start a new observation window without cancelling in-flight captures.
  static void reset() => DropletDiagnostics.reset();

  /// Copy the current aggregate report. Call outside measured hot paths.
  static Map<String, Object> snapshot() => DropletDiagnostics.snapshot();
}
