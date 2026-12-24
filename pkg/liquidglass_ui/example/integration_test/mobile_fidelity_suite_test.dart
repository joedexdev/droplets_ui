import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'group_auto_merge_native_test.dart' as fusion;
import 'tinted_glass_native_test.dart' as tinted;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('Own-color lighting', tinted.main);
  group('Fusion and native input', fusion.main);
}
