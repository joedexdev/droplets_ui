import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';

void main() {
  testWidgets('disjoint group shares a stable key; nested groups isolate', (
    tester,
  ) async {
    const first = ValueKey('first');
    const second = ValueKey('second');
    const nested = ValueKey('nested');
    const ungrouped = ValueKey('ungrouped');
    final themes = <LiquidThemeData>[];

    Widget surface(Key key) => LiquidSurface(
      key: key,
      renderer: .fallback,
      child: Builder(
        builder: (context) {
          themes.add(LiquidTheme.of(context));
          return const SizedBox(width: 30, height: 30);
        },
      ),
    );

    Widget tree(LiquidQuality quality) => Directionality(
      textDirection: TextDirection.ltr,
      child: LiquidTheme(
        data: const LiquidThemeData(),
        child: Column(
          children: [
            LiquidGroup.disjoint(
              quality: quality,
              child: Column(
                children: [
                  surface(first),
                  surface(second),
                  LiquidGroup(child: surface(nested)),
                ],
              ),
            ),
            surface(ungrouped),
          ],
        ),
      ),
    );

    BackdropKey? keyOf(Key key) => tester
        .widget<BackdropFilter>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(BackdropFilter),
          ),
        )
        .backdropGroupKey;

    await tester.pumpWidget(tree(.efficient));
    final shared = keyOf(first);
    expect(shared, isNotNull);
    expect(keyOf(second), same(shared));
    expect(keyOf(nested), isNull);
    expect(keyOf(ungrouped), isNull);
    expect(
      themes.take(3).map((t) => t.quality),
      everyElement(LiquidQuality.efficient),
    );
    expect(themes.last.quality, LiquidQuality.auto);

    themes.clear();
    await tester.pumpWidget(tree(.reference));
    expect(keyOf(first), same(shared));
    expect(keyOf(second), same(shared));
    expect(
      themes.take(3).map((t) => t.quality),
      everyElement(LiquidQuality.reference),
    );
    expect(tester.takeException(), isNull);
  });
}
