import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui_gpu/src/gpu_retry_gate.dart';

void main() {
  test('failed context load blocks even if source changed', () {
    final gate = GpuRetryGate();
    expect(
      gate.recordFailure(
        phase: GpuAttemptPhase.loading,
        enableRevision: gate.enableRevision,
        currentGeneration: false,
        timedOut: false,
      ),
      isTrue,
    );
    expect(gate.blocked, isTrue);
    gate.reenable();
    expect(gate.blocked, isFalse);
  });

  test('obsolete import error does not poison latest source', () {
    final gate = GpuRetryGate();
    expect(
      gate.recordFailure(
        phase: GpuAttemptPhase.importing,
        enableRevision: gate.enableRevision,
        currentGeneration: false,
        timedOut: false,
      ),
      isFalse,
    );
    expect(gate.blocked, isFalse);
    expect(
      gate.recordFailure(
        phase: GpuAttemptPhase.importing,
        enableRevision: gate.enableRevision,
        currentGeneration: true,
        timedOut: false,
      ),
      isTrue,
    );
    expect(gate.blocked, isTrue);
  });

  test('old enable session load failure cannot cancel an explicit retry', () {
    final gate = GpuRetryGate();
    final old = gate.enableRevision;
    gate.reenable();
    expect(
      gate.recordFailure(
        phase: GpuAttemptPhase.loading,
        enableRevision: old,
        currentGeneration: false,
        timedOut: true,
      ),
      isFalse,
    );
    expect(gate.blocked, isFalse);
  });

  test('unresolved native submission timeout blocks even after re-enable', () {
    final gate = GpuRetryGate();
    final old = gate.enableRevision;
    gate.reenable();
    expect(
      gate.recordFailure(
        phase: GpuAttemptPhase.rendering,
        enableRevision: old,
        currentGeneration: false,
        timedOut: true,
      ),
      isTrue,
    );
    expect(gate.blocked, isTrue);
    gate.reenable();
    expect(gate.blocked, isTrue);
  });
}
