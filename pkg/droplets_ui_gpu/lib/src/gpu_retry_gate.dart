/// Internal retry policy, separate from the GPU transport so that failure
/// ordering can be tested deterministically without pretending to render.
enum GpuAttemptPhase { loading, importing, rendering }

final class GpuRetryGate {
  int _enableRevision = 0;
  bool _failed = false;
  bool _unresolvedSubmission = false;

  int get enableRevision => _enableRevision;
  bool get blocked => _failed || _unresolvedSubmission;

  void reenable() {
    _enableRevision++;
    _failed = false;
    // A timeout does not cancel a native command. Never submit another
    // command from this widget instance after an unresolved submission.
  }

  bool recordFailure({
    required GpuAttemptPhase phase,
    required int enableRevision,
    required bool currentGeneration,
    required bool timedOut,
  }) {
    if (phase == GpuAttemptPhase.rendering && timedOut) {
      _unresolvedSubmission = true;
      return true;
    }
    if (enableRevision != _enableRevision) return false;
    // Context/library failure is not a property of the source pixels.
    // A stream of changing images must not repeatedly retry a disabled GPU.
    if (phase != GpuAttemptPhase.loading && !currentGeneration) return false;
    _failed = true;
    return true;
  }
}
