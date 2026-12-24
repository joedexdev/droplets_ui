import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_example/catalog_variants/slide_to_confirm_compact_demo.dart';
import 'package:liquidglass_ui_example/catalog_variants/slide_to_confirm_mirror_demo.dart';
import 'package:flutter/widgets.dart';
import 'package:liquidglass_ui_example/catalog_choice.dart';

const _thumb = ValueKey('slide-confirm-thumb');

Widget _host(Widget demo, double width, {bool dark = false}) => WidgetsApp(
  color: const Color(0xff171717),
  builder: (context, _) => LiquidBrightness(
    brightness: dark ? Brightness.dark : Brightness.light,
    child: MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: Center(
        child: SizedBox(width: width, child: demo),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'mirror alarm preserves pinned responsive dimensions and actual button',
    (tester) async {
      final track = find.byType(LiquidSlideToConfirm);
      final snooze = find.widgetWithText(LiquidActionTarget, 'Snooze');
      final clock = find.textContaining(RegExp(r'^\d{2}:\d{2}$'));
      await tester.pumpWidget(_host(const SlideToConfirmMirrorDemo(), 640));
      await tester.pumpAndSettle();
      expect(clock, findsOneWidget);
      expect(
        tester.getRect(clock).right,
        lessThan(tester.getRect(snooze).left),
      );
      expect(tester.getSize(snooze), const Size(288, 96));
      expect(tester.getSize(track), const Size(288, 96));
      expect(tester.getSize(find.byKey(_thumb)), const Size.square(88));
      expect(tester.getRect(track).top - tester.getRect(snooze).bottom, 12);
      final widget = tester.widget<LiquidSlideToConfirm>(track);
      expect(widget.mirror, isTrue);
      expect(widget.fill, isFalse);
      expect(widget.fillColor, const Color(0xFF171717));
      expect(widget.resetAfter, const Duration(milliseconds: 2600));
      expect(widget.confirmOnReachEnd, isTrue);
      expect(widget.confirmOnFastFlick, isTrue);
      expect(find.byType(LiquidScene), findsOneWidget);
      expect(tester.widget<LiquidActionTarget>(snooze).onPressed, isNotNull);
      final identity = tester.element(track);

      // A width breakpoint changes the arrangement, not the local slide state.
      await tester.pumpWidget(
        _host(const SlideToConfirmMirrorDemo(), 297, dark: true),
      );
      await tester.pumpAndSettle();
      expect(tester.element(track), same(identity));
      expect(
        tester.getRect(clock).bottom,
        lessThan(tester.getRect(snooze).top),
      );
      expect(
        tester.getRect(snooze).top - tester.getRect(clock).bottom,
        closeTo(32, 1),
      );
      expect(tester.getSize(track), const Size(288, 96));
      expect(
        tester.widget<LiquidSlideToConfirm>(track).fillColor,
        const Color(0xffffffff),
      );
      expect(find.text('Reset alarm'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('mirror records actual endpoint confirmation before release', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_host(const SlideToConfirmMirrorDemo(), 640));
      await tester.pumpAndSettle();
      Finder count(int value) =>
          find.bySemanticsLabel('Alarm stop confirmations: $value');
      expect(count(0), findsOneWidget);

      final start = tester.getCenter(find.byKey(_thumb));
      final short = await tester.startGesture(start);
      await short.moveBy(const Offset(25, 0));
      await short.cancel();
      await tester.pumpAndSettle();
      expect(count(0), findsOneWidget);

      final drag = await tester.startGesture(start);
      await drag.moveBy(const Offset(25, 0));
      await drag.moveTo(start + const Offset(192, 0));
      await tester.pump();
      await tester.pump();
      expect(count(1), findsOneWidget);
      expect(find.text('Stopped'), findsOneWidget);
      await drag.up();
      await tester.pump();
      expect(count(1), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2600));
      await tester.pumpAndSettle();
      expect(find.text('Slide to stop'), findsOneWidget);
      expect(count(1), findsOneWidget);
      expect(tester.getCenter(find.byKey(_thumb)), start);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('compact is one XL control with the pinned async lifecycle', (
    tester,
  ) async {
    final track = find.byType(LiquidSlideToConfirm);
    await tester.pumpWidget(_host(const SlideToConfirmCompactDemo(), 256));
    await tester.pumpAndSettle();
    expect(tester.getSize(track), const Size(256, 96));
    expect(tester.getSize(find.byKey(_thumb)), const Size.square(88));
    expect(find.byType(CatalogChoice), findsNothing);
    expect(find.text('Send'), findsOneWidget);
    final widget = tester.widget<LiquidSlideToConfirm>(track);
    expect(widget.fill, isTrue);
    expect(widget.mirror, isFalse);
    expect(widget.confirmOnReachEnd, isTrue);
    expect(widget.confirmOnFastFlick, isTrue);

    final start = tester.getCenter(find.byKey(_thumb));
    final drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(25, 0));
    await drag.moveTo(start + const Offset(160, 0));
    await tester.pump();
    expect(find.text('Sending'), findsOneWidget);
    await drag.up();
    await tester.pump(const Duration(milliseconds: 1399));
    expect(find.text('Sending'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Sent'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2599));
    expect(find.text('Sent'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.text('Send'), findsOneWidget);
    expect(tester.getCenter(find.byKey(_thumb)), start);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
