import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget host(Widget child) => WidgetsApp(
  color: const Color(0xff18314f),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: Center(child: SizedBox(width: 280, child: child)),
);

void main() {
  testWidgets('a gallery step changes both the active slide and caption', (
    tester,
  ) async {
    final pages = <int>[];
    await tester.pumpWidget(
      host(
        DropletGalleryCarousel(
          itemCount: 3,
          itemBuilder: (_, i) => Text('Slide $i'),
          captionBuilder: (_, i) => Text('Caption $i'),
          onPageChanged: pages.add,
        ),
      ),
    );
    expect(find.text('Caption 0'), findsOneWidget);
    await tester.tap(find.text('›'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(pages.last, 1);
    expect(find.text('Caption 1'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    await tester.tap(find.text('›'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('›'));
    await tester.pumpAndSettle();
    expect(pages, [1, 2, 0]);
    expect(find.text('Caption 0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
