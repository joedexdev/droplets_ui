import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'optics_test.dart' as optics;
import 'reference_controls_native_suite_test.dart' as controls;
import 'surface_test.dart' as surfaces;
import 'tinted_glass_native_test.dart' as tinted;

// The controls suite already includes the scene, binding, fractional and
// nested menu fixtures. Compile once and run every fixture once.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('Optics', optics.main);
  group('Surfaces', surfaces.main);
  group('Tinted materials', tinted.main);
  group('Controls', controls.main);
}
