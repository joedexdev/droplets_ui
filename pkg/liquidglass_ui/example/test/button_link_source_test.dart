import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:liquidglass_ui_example/docs_main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/catalog_variants/button_link_demo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('Geist')
      ..addFont(rootBundle.load('assets/fonts/Geist.ttf'));
    await font.load();
  });
  testWidgets('source landmarks stay centered and native link round-trips', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    for (final w in [680.0, 393.0]) {
      tester.view.physicalSize = Size(w, 520);
      await tester.pumpWidget(
        LiquidDocsApp(
          homeBuilder: (_) => const Center(child: ButtonLinkDemo()),
        ),
      );
      await tester.pumpAndSettle();
      final title = tester.getRect(find.text('Start building')),
          sub = tester.getRect(
            find.text('Everything you need is in the docs.'),
          ),
          cta = find.widgetWithText(LiquidButton, 'Read the docs'),
          button = tester.getRect(cta);
      expect(button.width, closeTo(176.703125, 1));
      expect(title.top, closeTo(190, 1));
      expect(sub.top, closeTo(234, 1));
      expect(button.top, closeTo(282, 1));
      expect(button.height, closeTo(48, 1));
      expect(button.center.dx, closeTo(w / 2, 1));
      await tester.tap(cta);
      await tester.pumpAndSettle();
      expect(find.text('Local guide'), findsOneWidget);
      await tester.tap(find.text('Return to example'));
      await tester.pumpAndSettle();
      expect(cta, findsOneWidget);
    }
  });
}
