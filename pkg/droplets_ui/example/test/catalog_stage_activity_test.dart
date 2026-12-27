import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui_example/catalog_stage_activity.dart';

void main() {
  testWidgets('cache-extent preview only ticks while visible', (tester) async {
    final controller = ScrollController();
    var active = false;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            height: 100,
            child: ListView(
              controller: controller,
              scrollCacheExtent: const ScrollCacheExtent.pixels(1000),
              children: [
                const SizedBox(height: 300),
                CatalogStageActivity(
                  child: Builder(
                    builder: (context) {
                      active = TickerMode.valuesOf(context).enabled;
                      return const SizedBox(height: 60);
                    },
                  ),
                ),
                const SizedBox(height: 400),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(active, isFalse);
    controller.jumpTo(270);
    await tester.pumpAndSettle();
    expect(active, isTrue);
    controller.jumpTo(410);
    await tester.pumpAndSettle();
    expect(active, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('ancestor TickerMode also pauses a visible retained stage', (
    tester,
  ) async {
    var active = true;
    Widget stage({required bool enabled}) => Directionality(
      textDirection: TextDirection.ltr,
      child: TickerMode(
        enabled: enabled,
        child: CatalogStageActivity(
          child: Builder(
            builder: (context) {
              active = TickerMode.valuesOf(context).enabled;
              return const SizedBox(height: 60);
            },
          ),
        ),
      ),
    );
    await tester.pumpWidget(stage(enabled: false));
    await tester.pumpAndSettle();
    expect(active, isFalse);
    await tester.pumpWidget(stage(enabled: true));
    await tester.pumpAndSettle();
    expect(active, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
