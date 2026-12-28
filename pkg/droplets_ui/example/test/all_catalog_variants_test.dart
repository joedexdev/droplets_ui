import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:droplets_ui_example/catalog_variants/button_clear_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_corners_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_link_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_props_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_pull_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_scrim_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_tinted_demo.dart';
import 'package:droplets_ui_example/catalog_variants/badge_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/badge_colors_demo.dart';
import 'package:droplets_ui_example/catalog_variants/badge_dock_demo.dart';
import 'package:droplets_ui_example/catalog_variants/badge_inline_demo.dart';
import 'package:droplets_ui_example/catalog_variants/badge_palette_demo.dart';
import 'package:droplets_ui_example/catalog_variants/badge_product_demo.dart';
import 'package:droplets_ui_example/catalog_variants/badge_tint_demo.dart';
import 'package:droplets_ui_example/catalog_variants/card_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/card_widgets_demo.dart';
import 'package:droplets_ui_example/catalog_variants/action_button_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/action_button_reset_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_custom_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_vertical_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tab_bar_lens_demo.dart';
import 'package:droplets_ui_example/catalog_variants/select_search_demo.dart';
import 'package:droplets_ui_example/catalog_variants/carousel_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/carousel_vertical_demo.dart';
import 'package:droplets_ui_example/catalog_variants/tabs_icons_demo.dart';
import 'package:droplets_ui_example/catalog_variants/slide_to_confirm_compact_demo.dart';
import 'package:droplets_ui_example/catalog_variants/slide_to_confirm_mirror_demo.dart';
import 'package:droplets_ui_example/catalog_variants/slider_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/slider_colors_demo.dart';
import 'package:droplets_ui_example/catalog_variants/switch_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/switch_colors_demo.dart';
import 'package:droplets_ui_example/catalog_variants/checkbox_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/checkbox_colors_demo.dart';
import 'package:droplets_ui_example/catalog_variants/select_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_group_basic_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_group_split_demo.dart';
import 'package:droplets_ui_example/catalog_variants/button_group_vertical_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dropdown_menu_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dropdown_menu_group_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dropdown_menu_stretch_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/popover_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/search_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/input_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/accordion_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/accordion_tiles_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/toast_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/toast_custom_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/toast_types_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/date_reel_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/sweep_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/sweep_options_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/menu_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/menu_options_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/menu_sides_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dialog_alert_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dialog_basic_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dialog_inline_demo.dart';
import 'package:droplets_ui_example/catalog_remaining_variants/dialog_stack_demo.dart';

const _variants = <(String, Widget)>[
  ('lib/catalog_variants/button_clear_demo.dart', ButtonClearDemo()),
  ('lib/catalog_variants/button_corners_demo.dart', ButtonCornersDemo()),
  ('lib/catalog_variants/button_link_demo.dart', ButtonLinkDemo()),
  ('lib/catalog_variants/button_props_demo.dart', ButtonPropsDemo()),
  ('lib/catalog_variants/button_pull_demo.dart', ButtonPullDemo()),
  ('lib/catalog_variants/button_scrim_demo.dart', ButtonScrimDemo()),
  ('lib/catalog_variants/button_tinted_demo.dart', ButtonTintedDemo()),
  ('lib/catalog_variants/badge_basic_demo.dart', BadgeBasicDemo()),
  ('lib/catalog_variants/badge_colors_demo.dart', BadgeColorsDemo()),
  ('lib/catalog_variants/badge_dock_demo.dart', BadgeDockDemo()),
  ('lib/catalog_variants/badge_inline_demo.dart', BadgeInlineDemo()),
  ('lib/catalog_variants/badge_palette_demo.dart', BadgePaletteDemo()),
  ('lib/catalog_variants/badge_product_demo.dart', BadgeProductDemo()),
  ('lib/catalog_variants/badge_tint_demo.dart', BadgeTintDemo()),
  ('lib/catalog_variants/card_basic_demo.dart', CardBasicDemo()),
  ('lib/catalog_variants/card_widgets_demo.dart', CardWidgetsDemo()),
  (
    'lib/catalog_variants/action_button_basic_demo.dart',
    ActionButtonBasicDemo(),
  ),
  (
    'lib/catalog_variants/action_button_reset_demo.dart',
    ActionButtonResetDemo(),
  ),
  ('lib/catalog_variants/tabs_basic_demo.dart', TabsBasicDemo()),
  ('lib/catalog_variants/tabs_custom_demo.dart', TabsCustomDemo()),
  ('lib/catalog_variants/tabs_vertical_demo.dart', TabsVerticalDemo()),
  ('lib/catalog_variants/tab_bar_basic_demo.dart', TabBarBasicDemo()),
  ('lib/catalog_variants/tab_bar_lens_demo.dart', TabBarLensDemo()),
  ('lib/catalog_variants/select_search_demo.dart', SelectSearchDemo()),
  ('lib/catalog_variants/carousel_basic_demo.dart', CarouselBasicDemo()),
  ('lib/catalog_variants/carousel_vertical_demo.dart', CarouselVerticalDemo()),
  ('lib/catalog_variants/tabs_icons_demo.dart', TabsIconsDemo()),
  (
    'lib/catalog_variants/slide_to_confirm_compact_demo.dart',
    SlideToConfirmCompactDemo(),
  ),
  (
    'lib/catalog_variants/slide_to_confirm_mirror_demo.dart',
    SlideToConfirmMirrorDemo(),
  ),
  ('lib/catalog_variants/slider_basic_demo.dart', SliderBasicDemo()),
  ('lib/catalog_variants/slider_colors_demo.dart', SliderColorsDemo()),
  ('lib/catalog_variants/switch_basic_demo.dart', SwitchBasicDemo()),
  ('lib/catalog_variants/switch_colors_demo.dart', SwitchColorsDemo()),
  ('lib/catalog_variants/checkbox_basic_demo.dart', CheckboxBasicDemo()),
  ('lib/catalog_variants/checkbox_colors_demo.dart', CheckboxColorsDemo()),
  ('lib/catalog_variants/select_basic_demo.dart', SelectBasicDemo()),
  ('lib/catalog_variants/button_group_basic_demo.dart', ButtonGroupBasicDemo()),
  ('lib/catalog_variants/button_group_split_demo.dart', ButtonGroupSplitDemo()),
  (
    'lib/catalog_variants/button_group_vertical_demo.dart',
    ButtonGroupVerticalDemo(),
  ),
  (
    'lib/catalog_remaining_variants/dropdown_menu_basic_demo.dart',
    DropdownMenuBasicDemo(),
  ),
  (
    'lib/catalog_remaining_variants/dropdown_menu_group_demo.dart',
    DropdownMenuGroupDemo(),
  ),
  (
    'lib/catalog_remaining_variants/dropdown_menu_stretch_demo.dart',
    DropdownMenuStretchDemo(),
  ),
  (
    'lib/catalog_remaining_variants/popover_basic_demo.dart',
    PopoverBasicDemo(),
  ),
  ('lib/catalog_remaining_variants/search_basic_demo.dart', SearchBasicDemo()),
  ('lib/catalog_remaining_variants/input_basic_demo.dart', InputBasicDemo()),
  (
    'lib/catalog_remaining_variants/accordion_basic_demo.dart',
    AccordionBasicDemo(),
  ),
  (
    'lib/catalog_remaining_variants/accordion_tiles_demo.dart',
    AccordionTilesDemo(),
  ),
  ('lib/catalog_remaining_variants/toast_basic_demo.dart', ToastBasicDemo()),
  ('lib/catalog_remaining_variants/toast_custom_demo.dart', ToastCustomDemo()),
  ('lib/catalog_remaining_variants/toast_types_demo.dart', ToastTypesDemo()),
  (
    'lib/catalog_remaining_variants/date_reel_basic_demo.dart',
    DateReelBasicDemo(),
  ),
  ('lib/catalog_remaining_variants/sweep_basic_demo.dart', SweepBasicDemo()),
  (
    'lib/catalog_remaining_variants/sweep_options_demo.dart',
    SweepOptionsDemo(),
  ),
  ('lib/catalog_remaining_variants/menu_basic_demo.dart', MenuBasicDemo()),
  ('lib/catalog_remaining_variants/menu_options_demo.dart', MenuOptionsDemo()),
  ('lib/catalog_remaining_variants/menu_sides_demo.dart', MenuSidesDemo()),
  ('lib/catalog_remaining_variants/dialog_alert_demo.dart', DialogAlertDemo()),
  ('lib/catalog_remaining_variants/dialog_basic_demo.dart', DialogBasicDemo()),
  (
    'lib/catalog_remaining_variants/dialog_inline_demo.dart',
    DialogInlineDemo(),
  ),
  ('lib/catalog_remaining_variants/dialog_stack_demo.dart', DialogStackDemo()),
];

void main() {
  testWidgets('all 60 variant previews and source assets at narrow width', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    expect(_variants.length, 60);
    for (final (source, demo) in _variants) {
      final text = await tester.runAsync(() => rootBundle.loadString(source));
      expect(text, contains('class ${demo.runtimeType}'), reason: source);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(48),
                    child: demo,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: source);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });
}
