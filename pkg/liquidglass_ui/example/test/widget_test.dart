import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui_example/main.dart';

void main() {
  testWidgets('gallery and optical lab have a visible navigation path', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('Light, motion, depth'), findsOneWidget);
    await tester.tap(find.text('Optical lab'));
    await tester.pump();
    expect(find.text('Liquid UI · optical lab'), findsOneWidget);
    expect(find.text('Baseline'), findsOneWidget);
    expect(find.textContaining('Shader filter:'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
