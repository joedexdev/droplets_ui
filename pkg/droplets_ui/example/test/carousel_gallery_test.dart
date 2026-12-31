import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_variants/carousel_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/carousel_vertical_demo.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final demo in const [CarouselBasicDemo(), CarouselVerticalDemo()]) {
    testWidgets(
      '${demo.runtimeType} starts on the second slide and can select another',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(child: SizedBox(width: 360, child: demo)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        double page() => tester
            .widget<DropletCarousel>(find.byType(DropletCarousel))
            .controller!
            .page!;
        expect(page(), 1);
        await tester.tap(find.bySemanticsLabel('Slide 3'));
        await tester.pumpAndSettle();
        expect(page(), 2);
        await tester.drag(
          find.byType(PageView),
          demo is CarouselVerticalDemo
              ? const Offset(0, 210)
              : const Offset(210, 0),
        );
        await tester.pumpAndSettle();
        expect(page(), 1);
      },
    );
  }
}
