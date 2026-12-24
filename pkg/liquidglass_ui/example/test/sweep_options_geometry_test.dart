import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/catalog_remaining_variants/sweep_options_demo.dart';

void main() {
  for (final width in <double>[680, 393]) {
    testWidgets(
      'Sweep options keeps Play centered with source palette pills at $width',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, 520);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xff171717),
            pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, animation, secondaryAnimation) =>
                  builder(context),
            ),
            home: const Center(child: SweepOptionsDemo()),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getCenter(find.text('Play')).dy, closeTo(260, 1));
        final pill = find.widgetWithText(LiquidActionTarget, 'Ocean');
        expect(tester.getSize(pill).height, 28);
        expect(
          tester.widget<LiquidActionTarget>(pill).style.shape!.resolve({}),
          isA<StadiumBorder>(),
        );
        final first = tester.getCenter(find.text('Kit'));
        final last = tester.getCenter(find.text('Mono'));
        if (width < 640) {
          expect(last.dy, greaterThan(first.dy));
        } else {
          expect(last.dy, first.dy);
        }
        await tester.tap(find.text('Candy'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<LiquidSweepSurface>(find.byType(LiquidSweepSurface))
              .palette
              ?.first,
          const Color(0xffff5ac8),
        );
        expect(tester.getCenter(find.text('Play')).dy, closeTo(260, 1));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
