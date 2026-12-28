import 'package:flutter_test/flutter_test.dart';
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_example/catalog_variants/action_button_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/action_button_reset_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_group_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_group_split_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_group_vertical_demo.dart';
import 'package:droplets_ui_example/catalog_variants/checkbox_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/checkbox_colors_demo.dart';
import 'package:droplets_ui_example/catalog_variants/select_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/slide_to_confirm_compact_demo.dart';
import 'package:droplets_ui_example/catalog_variants/slide_to_confirm_mirror_demo.dart';
import 'package:droplets_ui_example/catalog_variants/slider_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/slider_colors_demo.dart';
import 'package:droplets_ui_example/catalog_variants/switch_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/switch_colors_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_custom_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_icons_demo.dart';
import 'package:material_ui/material_ui.dart';

// Match the standalone detail's narrow viewport and its two padding layers.
// These tests exercise real widgets, not optical reference convergence.
Widget _host(Widget demo) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: SingleChildScrollView(
          child: Padding(padding: const EdgeInsets.all(48), child: demo),
        ),
      ),
    ),
  ),
);

void _viewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('all 17 new variant previews mount in narrow detail width', (
    tester,
  ) async {
    _viewport(tester);
    for (final demo in const <Widget>[
      ActionButtonBasicDemo(),
      ActionButtonResetDemo(),
      TabsBasicDemo(),
      TabsCustomDemo(),
      TabsIconsDemo(),
      SlideToConfirmCompactDemo(),
      SlideToConfirmMirrorDemo(),
      SliderBasicDemo(),
      SliderColorsDemo(),
      SwitchBasicDemo(),
      SwitchColorsDemo(),
      CheckboxBasicDemo(),
      CheckboxColorsDemo(),
      SelectBasicDemo(),
      ButtonGroupBasicDemo(),
      ButtonGroupSplitDemo(),
      ButtonGroupVerticalDemo(),
    ]) {
      await tester.pumpWidget(_host(demo));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '${demo.runtimeType}');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('custom radio lens changes controlled sample price', (
    tester,
  ) async {
    _viewport(tester);
    await tester.pumpWidget(_host(const TabsCustomDemo()));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(r'$96'), findsOneWidget);
    final before = tester
        .widget<DropletAnimatedLens<dynamic>>(find.byType(DropletAnimatedLens))
        .target;
    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(r'$12'), findsOneWidget);
    expect(
      tester
          .widget<DropletAnimatedLens<dynamic>>(
            find.byType(DropletAnimatedLens),
          )
          .target,
      isNot(before),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('vertical group enforces zoom bounds and reset', (tester) async {
    _viewport(tester);
    await tester.pumpWidget(_host(const ButtonGroupVerticalDemo()));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
    }
    expect(find.text('Zoom 5 of 5'), findsOneWidget);
    final zoomIn = find.widgetWithIcon(DropletButtonGroupItem, Icons.add);
    expect(tester.widget<DropletButtonGroupItem>(zoomIn).onPressed, isNull);
    await tester.tap(find.byIcon(Icons.my_location));
    await tester.pumpAndSettle();
    expect(find.text('Zoom 3 of 5'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('colored switch and checkbox examples own independent values', (
    tester,
  ) async {
    _viewport(tester);
    await tester.pumpWidget(_host(const SwitchColorsDemo()));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('4 enabled'), findsOneWidget);
    await tester.tap(find.byType(DropletSwitch).first);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('3 enabled'), findsOneWidget);
    expect(
      tester.widget<DropletSwitch>(find.byType(DropletSwitch).last).value,
      isTrue,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_host(const CheckboxColorsDemo()));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('4 checked'), findsOneWidget);
    await tester.tap(find.byType(DropletCheckbox).first);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('3 checked'), findsOneWidget);
    expect(
      tester.widget<DropletCheckbox>(find.byType(DropletCheckbox).last).value,
      isTrue,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
