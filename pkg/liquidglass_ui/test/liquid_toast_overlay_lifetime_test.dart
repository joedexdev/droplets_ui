import 'package:flutter_test/flutter_test.dart';
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:flutter/widgets.dart';

LiquidToast notice(String title) => LiquidToast(
  title: Text(title),
  material: const LiquidMaterial.solid(Color(0xffeeeeee)),
  persist: true,
);

Widget scope(
  String id,
  LiquidToastController controller, {
  required bool overlay,
  LiquidToastSide side = LiquidToastSide.top,
}) => Expanded(
  child: LiquidToastScope(
    key: ValueKey(id),
    controller: controller,
    useOverlay: overlay,
    gather: false,
    side: side,
    width: 180,
    child: const SizedBox.expand(),
  ),
);

Widget host(List<Widget> children) => WidgetsApp(
  color: const Color(0xffeeeeee),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  home: Row(children: children),
);

void main() {
  testWidgets('a live inline toast remains visible when moved to the overlay', (
    tester,
  ) async {
    final owner = LiquidToastController();
    await tester.pumpWidget(host([scope('owner', owner, overlay: false)]));
    final handle = owner.show(notice('Stay visible'));
    await tester.pumpAndSettle();
    expect(find.text('Stay visible'), findsOneWidget);

    await tester.pumpWidget(host([scope('owner', owner, overlay: true)]));
    await tester.pumpAndSettle();
    expect(find.text('Stay visible'), findsOneWidget);
    handle.close();
    await tester.pumpAndSettle();
    expect(await handle.closed, LiquidSnackBarClosedReason.hide);
  });

  testWidgets('a former overlay queue is not cleared after returning inline', (
    tester,
  ) async {
    final a = LiquidToastController(), b = LiquidToastController();
    Widget app(bool overlay) => host([
      scope('first', a, overlay: overlay),
      scope('second', b, overlay: true, side: LiquidToastSide.bottom),
    ]);
    await tester.pumpWidget(app(true));
    final first = a.show(notice('Inline survivor'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    b.show(notice('Second'));
    await tester.pumpAndSettle();
    expect(find.text('Inline survivor'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    first.close();
    await tester.pumpAndSettle();
    expect(await first.closed, LiquidSnackBarClosedReason.hide);
  });

  testWidgets('overlay arrivals clear other corners, not their own corner', (
    tester,
  ) async {
    final a = LiquidToastController(), b = LiquidToastController();
    final c = LiquidToastController();
    await tester.pumpWidget(
      host([
        scope('first', a, overlay: true),
        scope('second', b, overlay: true),
        scope('third', c, overlay: true, side: LiquidToastSide.bottom),
      ]),
    );
    final first = a.show(notice('First'));
    await tester.pumpAndSettle();
    final second = b.show(notice('Second'));
    await tester.pumpAndSettle();
    expect(find.text('First'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    c.show(notice('Different corner'));
    await tester.pumpAndSettle();
    expect(await first.closed, LiquidSnackBarClosedReason.dismiss);
    expect(await second.closed, LiquidSnackBarClosedReason.dismiss);
    expect(find.text('Different corner'), findsOneWidget);
  });
  testWidgets('independent overlay viewports do not clear each other', (
    tester,
  ) async {
    final a = LiquidToastController(), b = LiquidToastController();
    Widget viewport(
      String id,
      LiquidToastController controller,
      LiquidToastSide side,
    ) => Expanded(
      child: Navigator(
        onGenerateRoute: (_) => PageRouteBuilder<void>(
          pageBuilder: (_, _, _) =>
              Row(children: [scope(id, controller, overlay: true, side: side)]),
        ),
      ),
    );
    await tester.pumpWidget(
      host([
        viewport('left', a, LiquidToastSide.top),
        viewport('right', b, LiquidToastSide.bottom),
      ]),
    );
    final first = a.show(notice('Left viewport'));
    await tester.pumpAndSettle();
    b.show(notice('Right viewport'));
    await tester.pumpAndSettle();
    expect(find.text('Left viewport'), findsOneWidget);
    expect(find.text('Right viewport'), findsOneWidget);
    final leftOverlay = tester.getRect(find.byType(Navigator).at(1));
    final rightOverlay = tester.getRect(find.byType(Navigator).at(2));
    expect(
      leftOverlay.contains(tester.getCenter(find.text('Left viewport'))),
      isTrue,
    );
    expect(
      rightOverlay.contains(tester.getCenter(find.text('Right viewport'))),
      isTrue,
    );
    first.close();
    await tester.pumpAndSettle();
    expect(await first.closed, LiquidSnackBarClosedReason.hide);
  });
}
