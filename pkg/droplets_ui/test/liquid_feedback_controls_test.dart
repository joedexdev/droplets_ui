import 'package:droplets_ui/src/controls/droplet_badge_position.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/src/controls/droplet_glyph.dart';
import 'package:droplets_ui/src/controls/droplet_control_action.dart';
import 'package:droplets_ui/src/controls/droplet_badge.dart';
import 'package:droplets_ui/src/controls/droplet_progress_indicator.dart';
import 'package:droplets_ui/src/controls/droplet_snack_bar.dart';
import 'package:droplets_ui/src/controls/droplet_toast.dart';
import 'package:droplets_ui/src/foundation/droplet_material.dart';
import 'package:droplets_ui/src/foundation/droplet_surface.dart';
import 'package:flutter/widgets.dart';

const _solid = DropletMaterial.solid(Color(0xff607d8b));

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
      child: DropletNotificationHost(child: child!),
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
      DropletBadge.count(
        count: 123,
        maxCount: 99,
        material: _solid,
        isLabelVisible: visible,
        alignment: Alignment.center,
        offset: const Offset(0, -8),
        child: DropletControlAction(
          key: const Key('badge-target'),
          minHeight: 48,
          padding: const EdgeInsets.all(12),
          onPressed: () => taps++,
          child: const DropletSymbol(DropletGlyph.pending),
        ),
      ),
    );
    await tester.pumpWidget(control(true));
    expect(find.text('99+'), findsOneWidget);
    expect(find.byType(DropletBadgePosition), findsOneWidget);
    expect(find.byType(DropletSurface), findsOneWidget);
    // The visible label is above the button. It must not consume the tap.
    await tester.tapAt(tester.getCenter(find.text('99+')));
    expect(taps, 1);
    await tester.pumpWidget(control(false));
    expect(find.text('99+'), findsNothing);
    expect(find.byType(DropletSurface), findsNothing);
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
            const DropletBadge(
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
        final dot = tester.getRect(find.byType(DropletSurface));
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
                  child: DropletLinearProgressIndicator(
                    material: _solid,
                    value: 0.42,
                    color: Color(0xff4caf50),
                    minHeight: 8,
                    semanticsLabel: 'Download',
                    semanticsValue: '42',
                  ),
                ),
                DropletCircularProgressIndicator(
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
        final linear = find.byType(DropletProgressTrack).first;
        final circular = find.byType(DropletProgressTrack).last;
        expect(tester.widget<DropletProgressTrack>(linear).value, 0.42);
        expect(tester.widget<DropletProgressTrack>(circular).value, 0.75);
        expect(tester.getSize(linear), const Size(180, 8));
        expect(tester.getSize(circular), const Size(44, 44));
        expect(find.byType(DropletSurface), findsNWidgets(2));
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
                child: DropletLinearProgressIndicator(controller: controller),
              ),
              DropletCircularProgressIndicator(controller: controller),
            ],
          ),
          reduceMotion: reduce,
        );
        DropletProgressTrack linear() =>
            tester.widget(find.byType(DropletProgressTrack).first);
        DropletProgressTrack circular() =>
            tester.widget(find.byType(DropletProgressTrack).last);
        await tester.pumpWidget(control(false));
        expect(linear().controller, same(controller));
        expect(circular().controller, same(controller));
        expect(find.byType(DropletSurface), findsNothing);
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
    'snack bar resolves directional shapes with ambient text direction',
    (tester) async {
      late BuildContext page;
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) {
              page = context;
              return const SizedBox.expand();
            },
          ),
          direction: TextDirection.rtl,
        ),
      );
      try {
        final handle = showDropletSnackBar(
          page,
          const DropletSnackBar(
            content: Text('Directional snack'),
            material: _solid,
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadiusDirectional.only(
                topStart: Radius.circular(12),
                bottomEnd: Radius.circular(16),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final shape = tester.widget<PhysicalShape>(find.byType(PhysicalShape));
        final clipper = shape.clipper as ShapeBorderClipper;
        expect(clipper.textDirection, TextDirection.rtl);
        expect(find.text('Directional snack'), findsOneWidget);
        handle.close();
        await tester.pumpAndSettle();
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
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
      final first = showDropletSnackBar(
        page,
        DropletSnackBar(
          content: const Text('Changes saved'),
          material: _solid,
          action: DropletSnackBarAction(
            label: 'Undo changes',
            onPressed: () => actions++,
          ),
          onVisible: () => visible++,
          showCloseIcon: false,
        ),
      );
      final second = showDropletToast(
        page,
        const DropletToast(
          title: Text('Ready'),
          description: Text('The next notification can now be read.'),
          icon: DropletSymbol(DropletGlyph.check),
          material: _solid,
          duration: Duration(seconds: 30),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Changes saved'), findsOneWidget);
      expect(find.text('Ready'), findsNothing);
      expect(find.byType(DropletSnackBar), findsOneWidget);
      expect(find.byType(DropletSurface), findsOneWidget);
      expect(visible, 1);
      expect(
        find.descendant(
          of: find.byType(DropletSnackBar),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.liveRegion == true,
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Undo changes'));
      await tester.pumpAndSettle();
      expect(await first.closed, DropletSnackBarClosedReason.action);
      expect(actions, 1);
      expect(find.text('Changes saved'), findsNothing);
      expect(find.text('Ready'), findsOneWidget);
      expect(find.byType(DropletSurface), findsOneWidget);
      await tester.tap(
        find.byWidgetPredicate(
          (widget) =>
              widget is DropletSymbol && widget.glyph == DropletGlyph.close,
        ),
      );
      await tester.pumpAndSettle();
      expect(await second.closed, DropletSnackBarClosedReason.dismiss);
      expect(find.byType(DropletSnackBar), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
