import 'droplet_diagnostics.dart' as internal;

/// Read-only observation of actual, bounded Dart-side renderer events.
///
/// Build with --dart-define=LIQUID_PROFILE_DIAGNOSTICS=true to collect them.
/// Disabled instrumentation reports only {'enabled': false}. No GPU
/// execution time, presented-frame count or memory usage is inferred.
abstract final class DropletDiagnostics {
  static const bool enabled = internal.DropletDiagnostics.enabled;

  /// An immutable, detached snapshot of the current observation window.
  /// The snapshot's schema and limitations are described in its fields.
  /// Call outside measured hot paths; this allocates a copy of aggregates.
  static Map<String, Object> snapshot() =>
      _freeze(internal.DropletDiagnostics.snapshot());

  static Map<String, Object> _freeze(Map<String, Object> values) =>
      Map<String, Object>.unmodifiable({
        for (final entry in values.entries)
          entry.key: entry.value is Map<String, Object>
              ? _freeze(entry.value as Map<String, Object>)
              : entry.value,
      });
}
