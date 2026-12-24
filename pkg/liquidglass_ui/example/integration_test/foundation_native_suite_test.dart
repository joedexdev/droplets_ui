import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'scene_fractional_optics_test.dart' as fractional;
import 'scene_incremental_binding_test.dart' as incremental;
import 'scene_test.dart' as scene;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('Scene', scene.main);
  group('Retained binding', incremental.main);
  group('Fractional', fractional.main);
}
