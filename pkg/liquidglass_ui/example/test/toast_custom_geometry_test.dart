import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui_example/catalog_demos/reference_button_stage.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/toast_custom_demo.dart';

void main() {
  for (final width in [680.0, 393.0]) {
    testWidgets(
      'custom toast trigger preserves its empty reply slot at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 520);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xff151719),
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, animation, secondaryAnimation) =>
                  builder(context),
            ),
            home: const Center(child: ToastCustomDemo()),
          ),
        );
        await tester.pumpAndSettle();
        final button = find.text('New message');
        final initial = tester.getCenter(button);
        final center = tester.getCenter(find.byType(ReferenceButtonStage));
        // React centers the whole button + 16 px gap + reserved 20 px reply row.
        expect(initial.dy, closeTo(center.dy - 18, 1));
        await tester.tap(button);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Hollis Grant'), findsOneWidget);
        await tester.tap(find.text('Reply'));
        await tester.pumpAndSettle();
        expect(find.text('Replying to Hollis Grant'), findsOneWidget);
        expect(tester.getCenter(button), initial);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
}
