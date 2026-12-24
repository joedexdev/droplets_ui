// Serial native suite: compile one Windows runner rather than rebuilding it
// for each reference-control fixture. The original tests retain their gates.
// Run with LIQUID_CHECKBOX_CAP_NATIVE, LIQUID_REFERENCE_TRACK_NATIVE and
// LIQUID_SLIDE_MEMBRANE_NATIVE true.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'action_button_cohesion_test.dart' as action;
import 'action_button_page_optics_test.dart' as action_page;
import 'accordion_optics_test.dart' as accordion;
import 'badge_marquee_optics_test.dart' as badge;
import 'button_group_optics_test.dart' as button_group;
import 'button_shadow_native_test.dart' as button_shadow;
import 'card_radial_optics_test.dart' as card;
import 'content_swap_native_test.dart' as content_swap;
import 'date_reel_native_test.dart' as date_reel;
import 'dialog_radial_native_test.dart' as dialog;
import 'dropdown_group_transfer_test.dart' as dropdown_group;
import 'gather_transition_native_test.dart' as gather_transition;
import 'group_auto_merge_native_test.dart' as auto_merge;
import 'group_flexible_auto_merge_native_test.dart' as flexible_merge;
import 'group_search_auto_merge_native_test.dart' as search_merge;
import 'group_vertical_auto_merge_native_test.dart' as vertical_merge;
import 'checkbox_cap_native_test.dart' as checkbox;
import 'input_morphology_native_test.dart' as input;
import 'layered_search_optics_test.dart' as search;
import 'native_popup_unfold_test.dart' as popup;
import 'native_popup_stretch_rewind_test.dart' as stretch;
import 'native_popup_foreground_test.dart' as foreground;
import 'nested_menu_radial_optics_test.dart' as nested_menu;
import 'optical_page_demo_test.dart' as page;
import 'popover_unfold_optics_test.dart' as popover;
import 'reference_track_controls_test.dart' as track;
import 'range_optics_native_test.dart' as range;
import 'page_sweep_test.dart' as page_sweep;
import 'sweep_prefilter_native_test.dart' as prefilter;
import 'sweep_transition_native_test.dart' as sweep_transition;
import 'scene_fractional_optics_test.dart' as fractional;
import 'scene_test.dart' as scene;
import 'scene_incremental_binding_test.dart' as incremental;
import 'slide_membrane_native_test.dart' as slide;
import 'slide_xl_mirror_native_test.dart' as slide_mirror;
import 'sweep_decorations_native_test.dart' as sweep_decorations;
import 'sweep_variants_optics_test.dart' as sweep;
import 'tabs_foreground_optics_test.dart' as tabs;
import 'toast_gather_native_test.dart' as toast;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('Action', action.main);
  group('Action page Gather and Sweep', action_page.main);
  group('Public controlled Gather transition', gather_transition.main);
  group('Content swap', content_swap.main);
  group('Checkbox', checkbox.main);
  group('Track', track.main);
  group('Range optical', range.main);
  group('Tabs', tabs.main);
  group('Badge', badge.main);
  group('Button Group', button_group.main);
  group('Ordinary retained Button Group merge', auto_merge.main);
  group('Responsive retained Flex group merge', flexible_merge.main);
  group('Mixed retained SearchBar and Button merge', search_merge.main);
  group('Vertical retained Button Group merge', vertical_merge.main);
  group('Button exterior shadow', button_shadow.main);
  group('Card radial', card.main);
  group('Popover', popover.main);
  group('Scene', scene.main);
  group('Scene binding', incremental.main);
  group('Fractional scene', fractional.main);
  group('Slide membrane', slide.main);
  group('Slide XL mirror', slide_mirror.main);
  group('Input morphology', input.main);
  group('Layered Search', search.main);
  group('Native popup family', popup.main);
  group('Native popup recorded stretch', stretch.main);
  group('Native popup foreground', foreground.main);
  group('Nested Menu radial', nested_menu.main);
  group('Dropdown group transfer', dropdown_group.main);
  group('Optical page demo', page.main);
  group('Sweep variants', sweep.main);
  group('Sweep decorations', sweep_decorations.main);
  group('Page Sweep', page_sweep.main);
  group('Public controlled Sweep transition', sweep_transition.main);
  group('Sweep prefilter', prefilter.main);
  group('Toast gather', toast.main);
  group('Accordion optics', accordion.main);
  group('Dialog radial', dialog.main);
  group('Date Reel', date_reel.main);
}
