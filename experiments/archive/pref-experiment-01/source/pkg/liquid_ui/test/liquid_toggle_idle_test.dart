import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_ui/liquid_ui.dart';

void main() {
  testWidgets('changing switch availability leaves resting springs idle', (
    tester,
  ) async {
    Future<void> mount(bool enabled) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(),
          child: Wrap(
            children: [
              for (var i = 0; i < 32; i++)
                LiquidSwitch(
                  value: i.isEven,
                  onChanged: enabled ? (_) {} : null,
                ),
            ],
          ),
        ),
      ),
    );
    await mount(true);
    await tester.pumpAndSettle();
    await mount(false);
    final ticks = tester.binding.transientCallbackCount;
    debugPrint('SWITCH_IDLE disableTicks=$ticks');
    expect(ticks, 0);
    await mount(true);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('resting checkboxes only observe pointers for live reflections', (
    tester,
  ) async {
    final router = GestureBinding.instance.pointerRouter;
    final initial = router.debugGlobalRouteCount;
    Future<void> mount(LiquidMotion motion, {bool contrast = false}) =>
        tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: MediaQuery(
              data: MediaQueryData(highContrast: contrast),
              child: Wrap(
                children: [
                  for (var i = 0; i < 32; i++)
                    LiquidCheckbox(
                      value: i.isEven,
                      onChanged: (_) {},
                      motion: motion,
                    ),
                ],
              ),
            ),
          ),
        );

    await mount(LiquidMotion.elastic);
    final ticks = tester.binding.transientCallbackCount;
    expect(router.debugGlobalRouteCount - initial, 32);
    await mount(LiquidMotion.none);
    final inactive = router.debugGlobalRouteCount - initial;
    debugPrint('CHECKBOX_IDLE mountTicks=$ticks inactiveRoutes=$inactive');
    expect(inactive, 0);
    expect(ticks, 0);
    await mount(LiquidMotion.elastic, contrast: true);
    expect(router.debugGlobalRouteCount, initial);
    await mount(LiquidMotion.elastic);
    expect(router.debugGlobalRouteCount, initial + 32);
    await tester.pumpWidget(const SizedBox());
    expect(router.debugGlobalRouteCount, initial);
  });
}
