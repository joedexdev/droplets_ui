import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:flutter/widgets.dart';

const _solid = DropletMaterial.solid(Color(0xFFF8F8F8));

double _closeBadgeOpacity(WidgetTester tester) {
  final close = find.byWidgetPredicate(
    (widget) => widget is DropletSymbol && widget.glyph == DropletGlyph.close,
  );
  final opacity = tester.widget<AnimatedOpacity>(
    find.ancestor(of: close, matching: find.byType(AnimatedOpacity)).first,
  );
  return opacity.opacity;
}

DropletToast _notice(String title, {Duration? duration, bool? persist}) =>
    DropletToast(
      title: Text(title),
      material: _solid,
      duration: duration ?? const Duration(seconds: 20),
      persist: persist,
    );

Widget _host(
  DropletToastController controller, {
  int maxVisible = 3,
  bool tickerEnabled = true,
  TextDirection direction = TextDirection.ltr,
  Widget? child,
}) => WidgetsApp(
  color: const Color(0xffeeeeee),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: Center(
    child: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Directionality(
        textDirection: direction,
        child: TickerMode(
          enabled: tickerEnabled,
          child: SizedBox(
            width: 420,
            height: 300,
            child: DropletToastScope(
              controller: controller,
              gather: false,
              maxVisible: maxVisible,
              child: child ?? const ColoredBox(color: Color(0xffffffff)),
            ),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('pile opens, shows measured cards and clears pending items', (
    tester,
  ) async {
    final controller = DropletToastController();
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_host(controller, maxVisible: 2));
      final a = controller.show(_notice('First notice'));
      final b = controller.show(_notice('Second notice'));
      final c = controller.show(_notice('Waiting notice'));
      await tester.pumpAndSettle();
      final surfaces = find.byType(DropletSurface);
      expect(surfaces, findsNWidgets(2));
      expect(find.text('Waiting notice'), findsNothing);
      expect(find.text('Show less'), findsNothing);
      expect(find.bySemanticsLabel('First notice'), findsNothing);
      final rear = tester.getRect(surfaces.first);
      final front = tester.getRect(surfaces.last);
      expect(rear.width, closeTo(front.width * .95, .5));
      expect(rear.bottom - front.bottom, closeTo(10, .5));

      await tester.tap(find.text('Second notice'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);
      expect(find.bySemanticsLabel('First notice'), findsOneWidget);
      final listRear = tester.getRect(surfaces.first);
      final listFront = tester.getRect(surfaces.last);
      expect(listRear.width, closeTo(listFront.width, .5));
      expect(listRear.top - listFront.bottom, closeTo(10, .5));
      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsNothing);

      controller.clear();
      await tester.pumpAndSettle();
      expect(await a.closed, DropletSnackBarClosedReason.dismiss);
      expect(await b.closed, DropletSnackBarClosedReason.dismiss);
      expect(await c.closed, DropletSnackBarClosedReason.dismiss);
      expect(surfaces, findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
    }
  });

  testWidgets('waiting time does not count; hover pauses the visible timer', (
    tester,
  ) async {
    final controller = DropletToastController();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    try {
      await tester.pumpWidget(_host(controller, maxVisible: 1));
      final first = controller.show(_notice('Persistent', persist: true));
      final second = controller.show(
        _notice('Temporary', duration: const Duration(milliseconds: 250)),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Persistent'), findsOneWidget);
      expect(find.text('Temporary'), findsNothing);
      first.close();
      await tester.pumpAndSettle();
      expect(await first.closed, DropletSnackBarClosedReason.hide);
      expect(find.text('Temporary'), findsOneWidget);
      await mouse.addPointer(
        location: tester.getCenter(find.text('Temporary')),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Temporary'), findsOneWidget);
      await mouse.moveTo(const Offset(1, 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(await second.closed, DropletSnackBarClosedReason.timeout);
      expect(find.text('Temporary'), findsNothing);
      expect(tester.takeException(), isNull);
    } finally {
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('same handle replaces a persistent loading toast; action once', (
    tester,
  ) async {
    final controller = DropletToastController();
    var calls = 0;
    late BuildContext local;
    try {
      await tester.pumpWidget(
        _host(
          controller,
          child: Builder(
            builder: (context) {
              local = context;
              return const ColoredBox(color: Color(0xffffffff));
            },
          ),
        ),
      );
      final handle = _notice('Loading', persist: true).showScoped(local);
      await tester.pumpAndSettle();
      expect(find.text('Loading'), findsOneWidget);
      handle.replace(
        DropletToast(
          title: const Text('Loaded'),
          material: _solid,
          action: DropletSnackBarAction(
            label: 'Undo',
            onPressed: () => calls++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Loading'), findsNothing);
      expect(find.text('Loaded'), findsOneWidget);
      expect(find.byType(DropletSurface), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(await handle.closed, DropletSnackBarClosedReason.action);
      expect(calls, 1);
      handle.close();
      expect(calls, 1);
      expect(find.text('Loaded'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('swipe dismisses the local toast; unmount completes its queue', (
    tester,
  ) async {
    final controller = DropletToastController();
    await tester.pumpWidget(_host(controller, maxVisible: 1));
    final first = controller.show(_notice('Swipe me', persist: true));
    final second = controller.show(_notice('Next', persist: true));
    final third = controller.show(_notice('Pending', persist: true));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Swipe me'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(await first.closed, DropletSnackBarClosedReason.swipe);
    expect(find.text('Next'), findsOneWidget);
    expect(find.text('Pending'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(await second.closed, DropletSnackBarClosedReason.remove);
    expect(await third.closed, DropletSnackBarClosedReason.remove);
    expect(tester.takeException(), isNull);
  });

  testWidgets('show and close before first layout completes the handle', (
    tester,
  ) async {
    final controller = DropletToastController();
    await tester.pumpWidget(_host(controller));
    final handle = controller.show(_notice('Instant'));
    handle.close(DropletSnackBarClosedReason.remove);
    await tester.pumpAndSettle();
    expect(await handle.closed, DropletSnackBarClosedReason.remove);
    expect(find.text('Instant'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('expanded header gap collapses as soon as a toast leaves', (
    tester,
  ) async {
    final controller = DropletToastController();
    await tester.pumpWidget(_host(controller));
    controller.show(_notice('Rear notice'));
    final front = controller.show(_notice('Front notice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Front notice'));
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);
    final scopeTop = tester.getTopLeft(find.byType(DropletToastScope)).dy;

    front.close();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Show less'), findsNothing);
    final rear = find
        .ancestor(
          of: find.text('Rear notice'),
          matching: find.byType(AnimatedPositioned),
        )
        .first;
    expect(tester.getTopLeft(rear).dy, closeTo(scopeTop + 16, .5));
    await tester.pumpAndSettle();
    expect(find.text('Rear notice'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('hidden close badge ignores pointer until hovered', (
    tester,
  ) async {
    final controller = DropletToastController();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    var closed = false;
    try {
      await tester.pumpWidget(_host(controller, maxVisible: 1));
      final handle = controller.show(_notice('Corner notice'));
      handle.closed.then((_) => closed = true);
      await tester.pumpAndSettle();
      expect(_closeBadgeOpacity(tester), 0);
      final tile = tester.getRect(find.byType(DropletSurface));
      final corner = Offset(tile.left + 5, tile.top + 5);

      await tester.tapAt(corner);
      await tester.pumpAndSettle();
      expect(closed, isFalse);
      expect(find.text('Corner notice'), findsOneWidget);

      await mouse.addPointer(
        location: tester.getCenter(find.text('Corner notice')),
      );
      await tester.pump();
      expect(_closeBadgeOpacity(tester), 1);
      await tester.tapAt(corner);
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(find.text('Corner notice'), findsNothing);
    } finally {
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('keyboard focus reveals the close badge on a single toast', (
    tester,
  ) async {
    final controller = DropletToastController();
    try {
      await tester.pumpWidget(_host(controller, maxVisible: 1));
      controller.show(_notice('Focus notice'));
      await tester.pumpAndSettle();
      expect(_closeBadgeOpacity(tester), 0);

      final focus = tester.widget<Focus>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Focus && widget.focusNode?.debugLabel == 'Liquid toast',
        ),
      );
      focus.focusNode!.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(focus.focusNode!.hasFocus, isTrue);
      expect(_closeBadgeOpacity(tester), 1);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('expanded header pills expose buttons and activate by keyboard', (
    tester,
  ) async {
    final controller = DropletToastController();
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(_host(controller, maxVisible: 2));
      controller.show(_notice('Later notice'));
      controller.show(_notice('Earlier notice'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Earlier notice'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.text('Show less'))
            .getSemanticsData()
            .flagsCollection
            .isButton,
        isTrue,
      );
      expect(
        tester
            .getSemantics(find.text('Clear'))
            .getSemanticsData()
            .flagsCollection
            .isButton,
        isTrue,
      );

      Focus.of(tester.element(find.text('Show less'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsNothing);
      expect(find.text('Later notice'), findsOneWidget);
      expect(find.text('Earlier notice'), findsOneWidget);

      await tester.tap(find.text('Earlier notice'));
      await tester.pumpAndSettle();
      Focus.of(tester.element(find.text('Clear'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.text('Later notice'), findsNothing);
      expect(find.text('Earlier notice'), findsNothing);
      expect(find.text('Clear'), findsNothing);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
    }
  });
}
