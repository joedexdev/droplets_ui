import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui_widgets_consumer/main.dart';

void main() {
  test('resolved consumer has no extracted design system or optional GPU', () {
    final config = jsonDecode(
      File('.dart_tool/package_config.json').readAsStringSync(),
    ) as Map;
    final names = {for (final p in config['packages'] as List) p['name']};
    expect(names, containsAll(['liquidglass_ui', 'flutter']));
    for (final forbidden in ['material_ui', 'cupertino_ui', 'liquidglass_ui_gpu']) {
      expect(names, isNot(contains(forbidden)), reason: forbidden);
    }
  });
  testWidgets(
    'ordinary import opens a real popup and displays a notification',
    (tester) async {
      await tester.pumpWidget(const ConsumerApp());
      await tester.tap(find.text('Account menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show notice'));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
