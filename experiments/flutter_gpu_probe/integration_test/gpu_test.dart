import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:liquid_gpu_probe/main.dart';
import 'package:liquid_gpu_probe/optics_comparison.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native GPU image interop and offscreen clear', (tester) async {
    final result = await tester.runAsync(probe);
    expect(result, isNotNull);
    expect(result!['roundtrip'], 'byte-exact');
    expect(result['renderTarget'], 'blue clear verified');
  });
  testWidgets('matched optical shader comparison', (tester) async {
    final result = await tester.runAsync(compareOptics);
    expect(result, isNotNull);
    // A diagnostic measurement; full upstream fidelity is a separate gate.
    // The PRD's initial numerical tolerances are deliberately retained.
    debugPrint('GPU_OPTICS_COMPARISON: $result');
    expect(result!['mae'], lessThanOrEqualTo(3.0));
    expect(result['p95'], lessThanOrEqualTo(10));
  });
}
