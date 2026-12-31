import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final axis in Axis.values) {
    testWidgets('mouse drag pages on the $axis axis and stops when idle', (
      tester,
    ) async {
      final pages = DropletCarouselController();
      addTearDown(pages.dispose);
      final changes = <int>[];
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox.square(
              dimension: 300,
              child: DropletCarousel.builder(
                controller: pages,
                itemCount: 3,
                scrollDirection: axis,
                onPageChanged: changes.add,
                itemBuilder: (_, index) =>
                    ColoredBox(color: Color(0xff000000 + index * 0x00333333)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final start = tester.getCenter(find.byType(PageView));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: start);
      await mouse.down(start);
      await tester.pump();
      await mouse.moveBy(
        axis == Axis.horizontal ? const Offset(-230, 0) : const Offset(0, -230),
      );
      await tester.pump(const Duration(milliseconds: 160));
      await mouse.up();
      await tester.pumpAndSettle();
      expect(pages.page, closeTo(1, .01));
      expect(changes, [1]);
      await mouse.removePointer();
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('default paging keeps PageView scrollbar suppression', (
    tester,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ScrollConfiguration(
          behavior: const _VisibleScrollbar(),
          child: SizedBox(
            width: 300,
            height: 300,
            child: DropletCarousel.builder(
              itemCount: 3,
              itemBuilder: (_, _) => const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('inherited-scrollbar')), findsNothing);
  });

  testWidgets('an explicit ScrollBehavior controls mouse policy', (
    tester,
  ) async {
    const behavior = ScrollBehavior();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 300,
          height: 300,
          child: DropletCarousel.builder(
            scrollBehavior: behavior,
            itemCount: 1,
            itemBuilder: (_, _) => const SizedBox.expand(),
          ),
        ),
      ),
    );
    expect(
      tester.widget<PageView>(find.byType(PageView)).scrollBehavior,
      same(behavior),
    );
  });
}

class _VisibleScrollbar extends ScrollBehavior {
  const _VisibleScrollbar();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => KeyedSubtree(key: const ValueKey('inherited-scrollbar'), child: child);
}
