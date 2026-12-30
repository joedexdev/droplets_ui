import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_hosted_demo/main.dart' as demo;

void main() {
  testWidgets('published glass scene and button render in a WidgetsApp', (
    tester,
  ) async {
    demo.main();
    await tester.pumpAndSettle();
    expect(find.byType(DropletScene), findsOneWidget);
    expect(find.byType(DropletButton), findsOneWidget);
    expect(find.text('Droplets UI'), findsOneWidget);
    final loaded = await tester.runAsync(() async {
      final program = await ui.FragmentProgram.fromAsset(
        'packages/droplets_ui/shaders/surface_edge_clear.frag',
      );
      final shader = program.fragmentShader();
      shader.dispose();
      return true;
    });
    expect(loaded, isTrue);
    expect(tester.takeException(), isNull);
  });
}
