import 'package:flutter/widgets.dart';
import 'package:droplets_ui/src/foundation/droplet_scene.dart'
    show DropletSceneFrame;
import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_demos/press_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_props_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_scrim_demo.dart';

Widget _host(Widget child) => WidgetsApp(
  color: const Color(0xff121315),
  pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(
    settings: settings,
    pageBuilder: (context, _, _) => builder(context),
  ),
  builder: (_, navigator) => DropletBrightness(
    brightness: Brightness.dark,
    child: DropletNotificationHost(child: navigator!),
  ),
  home: Center(child: child),
);

List<Widget> _sceneBackgrounds(WidgetTester tester) => tester
    .widgetList<DropletScene>(find.byType(DropletScene))
    .map((scene) => scene.background)
    .toList();

void main() {
  testWidgets('press demo retains its grid source across state changes', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const PressDemo()));
    await tester.pump();
    final context = tester.element(find.byType(DropletButton).first);
    final before = DropletSceneFrame.maybeOf(context)!.value!.image;
    await tester.tap(find.widgetWithText(DropletButton, 'Play'));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    final after = DropletSceneFrame.maybeOf(context)!.value!.image;
    expect(identical(before, after), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('button props retains stage and tint sources after activation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(const ButtonPropsDemo()));
    await tester.pump();
    final before = _sceneBackgrounds(tester);
    expect(before.length, greaterThanOrEqualTo(6));

    await tester.tap(find.byKey(const ValueKey('button-props-Clear')));
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics && widget.properties.label == 'Activations: 1',
      ),
      findsOneWidget,
    );
    final after = _sceneBackgrounds(tester);
    expect(after, hasLength(before.length));
    for (var i = 0; i < before.length; i++) {
      expect(identical(before[i], after[i]), isTrue, reason: 'scene $i');
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('scrim action keeps its painted scene source while updating', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const ButtonScrimDemo()));
    await tester.pump();
    final before = _sceneBackgrounds(tester);
    expect(before, hasLength(1));

    final trip = find.widgetWithText(DropletButton, 'Plan the trip');
    await tester.ensureVisible(trip);
    await tester.tap(trip);
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.label == 'Trip preview selected',
      ),
      findsOneWidget,
    );
    final after = _sceneBackgrounds(tester);
    expect(identical(before.single, after.single), isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
