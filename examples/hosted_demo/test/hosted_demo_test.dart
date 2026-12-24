import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_hosted_demo/main.dart' as demo;

void main() {
  testWidgets('published widget mounts inside a fresh WidgetsApp', (
    tester,
  ) async {
    demo.main();
    await tester.pumpAndSettle();
    expect(find.byType(LiquidButton), findsOneWidget);
    expect(find.text('Liquid Glass'), findsOneWidget);
  });
}
