import 'package:liquidglass_ui/src/controls/liquid_badge_position.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/src/controls/liquid_glyph.dart';
import 'package:liquidglass_ui/src/controls/liquid_control_action.dart';
import 'package:liquidglass_ui/src/controls/liquid_badge.dart';
import 'package:liquidglass_ui/src/controls/liquid_progress_indicator.dart';
import 'package:liquidglass_ui/src/controls/liquid_snack_bar.dart';
import 'package:liquidglass_ui/src/controls/liquid_toast.dart';
import 'package:liquidglass_ui/src/foundation/liquid_material.dart';
import 'package:liquidglass_ui/src/foundation/liquid_surface.dart';
import 'package:flutter/widgets.dart';

const _solid = LiquidMaterial.solid(Color(0xff607d8b));

Widget _host(
  Widget child, {
  bool reduceMotion = false,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
}) => WidgetsApp(
  color: const Color(0xffeeeeee),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      disableAnimations: reduceMotion,
      textScaler: TextScaler.linear(textScale),
    ),
    child: Directionality(
      textDirection: direction,
      child: LiquidNotificationHost(child: child!),
    ),
  ),
  home: Center(child: child),
);

void main() {
  testWidgets('count badge is passive, capped, and can disappear', (
    tester,
  ) async {
    var taps = 0;
    Widget control(bool visible) => _host(
      LiquidBadge.count(
        count: 123,
        maxCount: 99,
        material: _solid,
        isLabelVisible: visible,
        alignment: Alignment.center,
        offset: const Offset(0, -8),
        child: LiquidControlAction(
          key: const Key('badge-target'),
          minHeight: 48,
          padding: const EdgeInsets.all(12),
          onPressed: () => taps++,
          child: const LiquidSymbol(LiquidGlyph.pending),
        ),
      ),
    );
    await tester.pumpWidget(control(true));
    expect(find.text('99+'), findsOneWidget);
    expect(find.byType(LiquidBadgePosition), findsOneWidget);
    expect(find.byType(LiquidSurface), findsOneWidget);
    // The visible label is above the button. It must not consume the tap.
    await tester.tapAt(tester.getCenter(find.text('99+')));
    expect(taps, 1);
    await tester.pumpWidget(control(false));
    expect(find.text('99+'), findsNothing);
    expect(find.byType(LiquidSurface), findsNothing);
    await tester.tap(find.byKey(const Key('badge-target')));
    expect(taps, 2);
  });

  testWidgets(
    'optical dot follows native RTL anchor and has a semantic label',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _host(
            const LiquidBadge(
              material: _solid,
              smallSize: 10,
              // Native unlabeled Badge ignores offset, even when supplied.
              offset: Offset(90, 90),
              semanticsLabel: 'Unread notification',
              child: SizedBox(key: Key('anchor'), width: 48, height: 48),
            ),
            direction: TextDirection.rtl,
          ),
        );
        final bounds = tester.getRect(find.byKey(const Key('anchor')));
        final dot = tester.getRect(find.byType(LiquidSurface));
        expect(dot.size, const Size(10, 10));
        expect(dot.topLeft, bounds.topLeft);
        expect(find.bySemanticsLabel('Unread notification'), findsOneWidget);
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'native progress preserves determinate semantics and dimensions',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _host(
            const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 180,
                  child: LiquidLinearProgressIndicator(
                    material: _solid,
                    value: 0.42,
                    color: Color(0xff4caf50),
                    minHeight: 8,
                    semanticsLabel: 'Download',
                    semanticsValue: '42',
                  ),
                ),
                LiquidCircularProgressIndicator(
                  material: _solid,
                  value: 0.75,
                  constraints: BoxConstraints.tightFor(width: 44, height: 44),
                  padding: EdgeInsets.zero,
                  strokeWidth: 5,
                  semanticsLabel: 'Upload',
                ),
              ],
            ),
            direction: TextDirection.rtl,
          ),
        );
        final linear = find.byType(LiquidProgressTrack).first;
        final circular = find.byType(LiquidProgressTrack).last;
        expect(tester.widget<LiquidProgressTrack>(linear).value, 0.42);
        expect(tester.widget<LiquidProgressTrack>(circular).value, 0.75);
        expect(tester.getSize(linear), const Size(180, 8));
        expect(tester.getSize(circular), const Size(44, 44));
        expect(find.byType(LiquidSurface), findsNWidgets(2));
        final download = tester.getSemantics(find.bySemanticsLabel('Download'));
        expect(download.getSemanticsData().value, '42');
        final upload = tester.getSemantics(find.bySemanticsLabel('Upload'));
        expect(upload.getSemanticsData().value, '75');
      } finally {
        semantics.dispose();
      }
    },
  );

  testWidgets(
    'indeterminate progress freezes without changing caller controller',
    (tester) async {
      final controller = AnimationController(vsync: tester, value: 0.2);
      try {
        Widget control(bool reduce) => _host(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 160,
                child: LiquidLinearProgressIndicator(controller: controller),
              ),
              LiquidCircularProgressIndicator(controller: controller),
            ],
          ),
          reduceMotion: reduce,
        );
        LiquidProgressTrack linear() =>
            tester.widget(find.byType(LiquidProgressTrack).first);
        LiquidProgressTrack circular() =>
            tester.widget(find.byType(LiquidProgressTrack).last);
        await tester.pumpWidget(control(false));
        expect(linear().controller, same(controller));
        expect(circular().controller, same(controller));
        expect(find.byType(LiquidSurface), findsNothing);
        await tester.pumpWidget(control(true));
        expect(linear().value, isNull);
        expect(circular().value, isNull);
        expect(linear().controller, isNot(same(controller)));
        expect(circular().controller, isNot(same(controller)));
        final linearPhase = linear().controller!.value;
        final circlePhase = circular().controller!.value;
        controller.value = 0.8;
        await tester.pump(const Duration(milliseconds: 250));
        expect(linear().controller!.value, linearPhase);
        expect(circular().controller!.value, circlePhase);
        expect(controller.value, 0.8);
        await tester.pumpWidget(control(false));
        expect(linear().controller, same(controller));
        expect(circular().controller, same(controller));
        await tester.pumpWidget(const SizedBox.shrink());
        controller.value = 0.5;
        expect(controller.value, 0.5);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        controller.dispose();
      }
    },
  );

  testWidgets(
    'snack bar and toast use one Widgets queue and distinct close reasons',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late BuildContext page;
      var actions = 0;
      var visible = 0;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) {
              page = context;
              return const Text('Page');
            },
          ),
          direction: TextDirection.rtl,
          textScale: 2,
        ),
      );
      final first = showLiquidSnackBar(
        page,
        LiquidSnackBar(
          content: const Text('Changes saved'),
          material: _solid,
          action: LiquidSnackBarAction(
            label: 'Undo changes',
            onPressed: () => actions++,
          ),
          onVisible: () => visible++,
          showCloseIcon: false,
        ),
      );
      final second = showLiquidToast(
        page,
        const LiquidToast(
          title: Text('Ready'),
          description: Text('The next notification can now be read.'),
          icon: LiquidSymbol(LiquidGlyph.check),
          material: _solid,
          duration: Duration(seconds: 30),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Changes saved'), findsOneWidget);
      expect(find.text('Ready'), findsNothing);
      expect(find.byType(LiquidSnackBar), findsOneWidget);
      expect(find.byType(LiquidSurface), findsOneWidget);
      expect(visible, 1);
      expect(
        find.descendant(
          of: find.byType(LiquidSnackBar),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.liveRegion == true,
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Undo changes'));
      await tester.pumpAndSettle();
      expect(await first.closed, LiquidSnackBarClosedReason.action);
      expect(actions, 1);
      expect(find.text('Changes saved'), findsNothing);
      expect(find.text('Ready'), findsOneWidget);
      expect(find.byType(LiquidSurface), findsOneWidget);
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is LiquidSymbol && widget.glyph == LiquidGlyph.close,
        ),
      );
      await tester.pumpAndSettle();
      expect(await second.closed, LiquidSnackBarClosedReason.dismiss);
      expect(find.byType(LiquidSnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
