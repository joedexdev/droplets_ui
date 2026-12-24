import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'catalog_demos/action_demo.dart';
import 'catalog_demos/dialog_demo.dart';
import 'catalog_demos/date_reel_demo.dart';
import 'catalog_demos/optical_page_demo.dart';
import 'catalog_remaining_variants/dropdown_menu_basic_demo.dart';
import 'catalog_remaining_variants/dropdown_menu_group_demo.dart';
import 'catalog_remaining_variants/dropdown_menu_stretch_demo.dart';
import 'catalog_remaining_variants/popover_basic_demo.dart';
import 'catalog_remaining_variants/search_basic_demo.dart';
import 'catalog_remaining_variants/input_basic_demo.dart';
import 'catalog_remaining_variants/accordion_basic_demo.dart';
import 'catalog_remaining_variants/accordion_tiles_demo.dart';
import 'catalog_remaining_variants/toast_basic_demo.dart';
import 'catalog_remaining_variants/toast_custom_demo.dart';
import 'catalog_remaining_variants/toast_types_demo.dart';
import 'catalog_remaining_variants/date_reel_basic_demo.dart';
import 'catalog_remaining_variants/sweep_basic_demo.dart';
import 'catalog_remaining_variants/sweep_options_demo.dart';
import 'catalog_remaining_variants/menu_basic_demo.dart';
import 'catalog_remaining_variants/menu_options_demo.dart';
import 'catalog_remaining_variants/menu_sides_demo.dart';
import 'catalog_remaining_variants/dialog_alert_demo.dart';
import 'catalog_remaining_variants/dialog_basic_demo.dart';
import 'catalog_remaining_variants/dialog_inline_demo.dart';
import 'catalog_remaining_variants/dialog_stack_demo.dart';
import 'catalog_demos/switch_demo.dart';
import 'catalog_demos/checkbox_demo.dart';
import 'catalog_demos/badge_demo.dart';
import 'catalog_demos/card_demo.dart';
import 'catalog_demos/slider_demo.dart';
import 'catalog_demos/select_demo.dart';
import 'catalog_demos/group_demo.dart';
import 'catalog_demos/dropdown_demo.dart';
import 'catalog_demos/popover_demo.dart';
import 'catalog_demos/search_demo.dart';
import 'catalog_demos/input_demo.dart';
import 'catalog_demos/accordion_demo.dart';
import 'catalog_demos/toast_demo.dart';
import 'catalog_demos/menu_demo.dart';
import 'catalog_demos/press_demo.dart';
import 'catalog_demos/range_demo.dart';
import 'catalog_demos/selection_demo.dart';
import 'catalog_demos/slide_demo.dart';
import 'catalog_variants/button_clear_demo.dart';
import 'catalog_variants/button_corners_demo.dart';
import 'catalog_variants/button_link_demo.dart';
import 'catalog_variants/button_props_demo.dart';
import 'catalog_variants/button_pull_demo.dart';
import 'catalog_variants/button_scrim_demo.dart';
import 'catalog_variants/button_tinted_demo.dart';
import 'catalog_variants/badge_basic_demo.dart';
import 'catalog_variants/badge_colors_demo.dart';
import 'catalog_variants/badge_dock_demo.dart';
import 'catalog_variants/badge_inline_demo.dart';
import 'catalog_variants/badge_palette_demo.dart';
import 'catalog_variants/badge_product_demo.dart';
import 'catalog_variants/badge_tint_demo.dart';
import 'catalog_variants/card_basic_demo.dart';
import 'catalog_variants/card_widgets_demo.dart';
import 'catalog_variants/slide_to_confirm_compact_demo.dart';
import 'catalog_variants/slide_to_confirm_mirror_demo.dart';
import 'catalog_variants/action_button_basic_demo.dart';
import 'catalog_variants/action_button_reset_demo.dart';
import 'catalog_variants/tabs_basic_demo.dart';
import 'catalog_variants/tabs_custom_demo.dart';
import 'catalog_variants/tabs_icons_demo.dart';
import 'catalog_variants/switch_basic_demo.dart';
import 'catalog_variants/switch_colors_demo.dart';
import 'catalog_variants/checkbox_basic_demo.dart';
import 'catalog_variants/checkbox_colors_demo.dart';
import 'catalog_variants/slider_basic_demo.dart';
import 'catalog_variants/slider_colors_demo.dart';
import 'catalog_variants/select_basic_demo.dart';
import 'catalog_variants/button_group_basic_demo.dart';
import 'catalog_variants/button_group_split_demo.dart';
import 'catalog_variants/button_group_vertical_demo.dart';

class _Entry {
  const _Entry(
    this.title,
    this.description,
    this.behavior,
    this.limit,
    this.file,
    this.demo, {
    this.sourcePath,
    this.variants = const [],
  });

  final String title, description, behavior, limit, file;
  final Widget demo;
  final String? sourcePath;
  final List<_Entry> variants;

  String get source => sourcePath ?? 'lib/catalog_demos/$file.dart';
  bool matches(String query) =>
      '$title $description $behavior $file'.toLowerCase().contains(
        query.toLowerCase().trim(),
      ) ||
      variants.any((variant) => variant.matches(query));
}

const _entries = [
  _Entry(
    'Button',
    'Clear, frosted and tinted actions.',
    'Press and release any button. The counter changes only on activation; native focus and hit targets remain in place.',
    'The foreground stays crisp. Unsupported backdrop renderers use a disclosed fallback, not simulated refraction.',
    'press_demo',
    PressDemo(),
    variants: [
      _Entry(
        'Button · Clear',
        'Clear glass over a painted grid.',
        'Toggle Play/Pause and inspect the real grid behind the button.',
        'Local playback state only. Exact rim lighting and pointer pull are not verified.',
        'button_clear_demo',
        ButtonClearDemo(),
        sourcePath: 'lib/catalog_variants/button_clear_demo.dart',
      ),
      _Entry(
        'Button · Corners',
        'Rounded corners over ruled lines.',
        'Create or open a sample project; compare the rounded surfaces.',
        'Actual ButtonStyle shapes; exact upstream corner optics remain unverified.',
        'button_corners_demo',
        ButtonCornersDemo(),
        sourcePath: 'lib/catalog_variants/button_corners_demo.dart',
      ),
      _Entry(
        'Button · Link',
        'A native local guide route.',
        'Open the guide and return with the native Navigator.',
        'Native button navigation, not DOM anchor or asChild semantics.',
        'button_link_demo',
        ButtonLinkDemo(),
        sourcePath: 'lib/catalog_variants/button_link_demo.dart',
      ),
      _Entry(
        'Button · Props',
        'Material, tint, size, icon and motion settings.',
        'Adjust the controls and activate Add to see its counter.',
        'Minimum heights retain native tap targets. Pointer pull and adjacent merging are absent.',
        'button_props_demo',
        ButtonPropsDemo(),
        sourcePath: 'lib/catalog_variants/button_props_demo.dart',
      ),
      _Entry(
        'Button · Pull comparison',
        'Compare elastic press motion against still controls.',
        'Hold and release the buttons over the ruler.',
        'Press and hover springs only; pointer-following pull is not implemented.',
        'button_pull_demo',
        ButtonPullDemo(),
        sourcePath: 'lib/catalog_variants/button_pull_demo.dart',
      ),
      _Entry(
        'Button · Scrim',
        'Clear actions over a painted scene.',
        'Choose either local preview action and observe its status.',
        'No travel booking or film playback. Exact source optics remain unverified.',
        'button_scrim_demo',
        ButtonScrimDemo(),
        sourcePath: 'lib/catalog_variants/button_scrim_demo.dart',
      ),
      _Entry(
        'Button · Tinted',
        'Colored actions and minimum heights.',
        'Select an action or size and observe its label.',
        'Dart tinted material is not the exact upstream tinted shader.',
        'button_tinted_demo',
        ButtonTintedDemo(),
        sourcePath: 'lib/catalog_variants/button_tinted_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Slide to confirm',
    'A deliberate release-based action.',
    'Drag the thumb to the end and release. The local demonstration completes after a short delay and resets.',
    'Keyboard and assistive activation are supported; the upstream trailing optical bridge and label warp are not yet implemented.',
    'slide_demo',
    SlideDemo(),
    variants: [
      _Entry(
        'Slide to confirm · Compact',
        'A narrow send control with endpoint opt-in.',
        'Drag the thumb to the end or switch off immediate confirmation and release to send.',
        'Local asynchronous send only; fixed track height, no velocity shortcut or optical membrane.',
        'slide_to_confirm_compact_demo',
        SlideToConfirmCompactDemo(),
        sourcePath: 'lib/catalog_variants/slide_to_confirm_compact_demo.dart',
      ),
      _Entry(
        'Slide to confirm · Mirror comparison',
        'A sample alarm with a transparent progress color.',
        'Snooze, slide to stop, or reset the sample alarm.',
        'No real alarm service, environment mirror or refracted label. End confirmation is opted in for this local action.',
        'slide_to_confirm_mirror_demo',
        SlideToConfirmMirrorDemo(),
        sourcePath: 'lib/catalog_variants/slide_to_confirm_mirror_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Action Button',
    'Pending, success and retry states.',
    'Upload runs a local simulated request. Enable the error option to exercise retry behavior.',
    'The body and droplet use separate surfaces; continuous live SDF merging is not yet available.',
    'action_demo',
    ActionDemo(),
    variants: [
      _Entry(
        'Action Button · Deploy',
        'Local asynchronous deployment with explicit reset.',
        'Activate Deploy to production; wait for success, then choose Start over.',
        'Simulated work only; distinct optical bodies, no page sweep or continuous neck.',
        'action_button_basic_demo',
        ActionButtonBasicDemo(),
        sourcePath: 'lib/catalog_variants/action_button_basic_demo.dart',
      ),
      _Entry(
        'Action Button · Reset and retry',
        'Timed reset, rejection and successful retry.',
        'Try Add to cart or Send. Toggle Simulate offline to allow the next send to succeed.',
        'Local Futures only; native error callback and reset, no upstream label warp or merging.',
        'action_button_reset_demo',
        ActionButtonResetDemo(),
        sourcePath: 'lib/catalog_variants/action_button_reset_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Tabs',
    'A traveling optical selection lens.',
    'Tap or drag between periods. Drag previews do not commit until release; arrow keys use native radio traversal.',
    'The labels are ordinary Flutter children, not refracted text.',
    'selection_demo',
    SelectionDemo(),
    variants: [
      _Entry(
        'Tabs · Distance',
        'Four controlled periods with a distance readout.',
        'Choose or drag to another period and observe its sample distance.',
        'Ordinary crisp numbers and labels, not refracted foreground or rolling digits.',
        'tabs_basic_demo',
        TabsBasicDemo(),
        sourcePath: 'lib/catalog_variants/tabs_basic_demo.dart',
      ),
      _Entry(
        'Tabs · Custom lens',
        'Native radio options under a shared traveling lens.',
        'Select Monthly or Yearly with pointer or keyboard.',
        'Public LiquidLens targets the local radio layout; no refracted text or arbitrary foreground capture.',
        'tabs_custom_demo',
        TabsCustomDemo(),
        sourcePath: 'lib/catalog_variants/tabs_custom_demo.dart',
      ),
      _Entry(
        'Tabs · Layout icons',
        'Icon and text segments change a block layout.',
        'Switch between List, Grid and Rows.',
        'Real controlled layout changes and traveling lens; foreground stays crisp.',
        'tabs_icons_demo',
        TabsIconsDemo(),
        sourcePath: 'lib/catalog_variants/tabs_icons_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Switch',
    'A native switch with elastic glass.',
    'Toggle or drag to change the notification preference.',
    'Full upstream knob optics are not yet accepted.',
    'switch_demo',
    SwitchDemo(),
    variants: [
      _Entry(
        'Switch · Notifications',
        'A controlled notification preference.',
        'Toggle or drag to switch between enabled and muted.',
        'Local setting; exact held-knob optical behavior is unverified.',
        'switch_basic_demo',
        SwitchBasicDemo(),
        sourcePath: 'lib/catalog_variants/switch_basic_demo.dart',
      ),
      _Entry(
        'Switch · Colors',
        'Four independent switch colors.',
        'Toggle the colored switches and observe the enabled count.',
        'Native semantics and real spring; full track refraction is unverified.',
        'switch_colors_demo',
        SwitchColorsDemo(),
        sourcePath: 'lib/catalog_variants/switch_colors_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Checkbox',
    'A controlled mixed-state checkmark.',
    'Cycle unchecked, checked and mixed states.',
    'The mark uses native Flutter painting.',
    'checkbox_demo',
    CheckboxDemo(),
    variants: [
      _Entry(
        'Checkbox · Shapes',
        'Square and circular native marks.',
        'Toggle Remember this device and Circle.',
        'Native checkbox shapes on a separate optical backing, not a refracted mark.',
        'checkbox_basic_demo',
        CheckboxBasicDemo(),
        sourcePath: 'lib/catalog_variants/checkbox_basic_demo.dart',
      ),
      _Entry(
        'Checkbox · Colors',
        'Four independent colored checkboxes.',
        'Select colors and observe the checked count.',
        'Ordinary native marks; no continuous optical checkmark cap.',
        'checkbox_colors_demo',
        CheckboxColorsDemo(),
        sourcePath: 'lib/catalog_variants/checkbox_colors_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Badge',
    'Glass labels in three finishes.',
    'Compare clear, frost and tinted label plates.',
    'Text remains crisp; upstream refracted marquee is pending.',
    'badge_demo',
    BadgeDemo(),
    variants: [
      _Entry(
        'Badge · Corner',
        'An update badge attached to a card.',
        'Mark the update as read or unread to change the badge visibility.',
        'Passive stationary label; no refracted marquee.',
        'badge_basic_demo',
        BadgeBasicDemo(),
        sourcePath: 'lib/catalog_variants/badge_basic_demo.dart',
      ),
      _Entry(
        'Badge · Colors',
        'Colored tiles with contrasting badge and dot labels.',
        'Compare the three tile and badge combinations.',
        'Dots and text are ordinary crisp foreground widgets.',
        'badge_colors_demo',
        BadgeColorsDemo(),
        sourcePath: 'lib/catalog_variants/badge_colors_demo.dart',
      ),
      _Entry(
        'Badge · Dock',
        'A passive badge on an interactive dock.',
        'Select Store to clear its badge; restore the badge with the button.',
        'Local selection only; badge does not intercept taps or animate a marquee.',
        'badge_dock_demo',
        BadgeDockDemo(),
        sourcePath: 'lib/catalog_variants/badge_dock_demo.dart',
      ),
      _Entry(
        'Badge · Inline',
        'An inline label beside a selectable plan.',
        'Select a sample plan and observe the selected state.',
        'Illustrative plans; passive stationary text.',
        'badge_inline_demo',
        BadgeInlineDemo(),
        sourcePath: 'lib/catalog_variants/badge_inline_demo.dart',
      ),
      _Entry(
        'Badge · Palette',
        'Six combinations of tint, text and dot colors.',
        'Compare the color swatches.',
        'Actual passive badges; no refracted moving text.',
        'badge_palette_demo',
        BadgePaletteDemo(),
        sourcePath: 'lib/catalog_variants/badge_palette_demo.dart',
      ),
      _Entry(
        'Badge · Product',
        'A sale label on a painted product cover.',
        'Inspect the badge where it overlaps the cover edge.',
        'Illustrative product; no purchase or external image.',
        'badge_product_demo',
        BadgeProductDemo(),
        sourcePath: 'lib/catalog_variants/badge_product_demo.dart',
      ),
      _Entry(
        'Badge · Tint',
        'Adjustable tint over color bands.',
        'Move the slider to change the real badge tint.',
        'Stationary text; no marquee speed control.',
        'badge_tint_demo',
        BadgeTintDemo(),
        sourcePath: 'lib/catalog_variants/badge_tint_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Card',
    'A glass panel for ordinary Flutter content.',
    'Inspect a sample weather card over the backdrop.',
    'The weather data is illustrative; full moving-background parity remains open.',
    'card_demo',
    CardDemo(),
    variants: [
      _Entry(
        'Card · Moving background',
        'Real cards over movable color rows.',
        'Move color rows to trigger a finite background transition.',
        'Sample weather and agenda; renderer-dependent optics, not continuous upstream marquee parity.',
        'card_basic_demo',
        CardBasicDemo(),
        sourcePath: 'lib/catalog_variants/card_basic_demo.dart',
      ),
      _Entry(
        'Card · Widgets',
        'Activity, battery and track widgets over wallpaper.',
        'Adjust the local track position; inspect the sample indicators.',
        'Illustrative values, not device readings or audio playback.',
        'card_widgets_demo',
        CardWidgetsDemo(),
        sourcePath: 'lib/catalog_variants/card_widgets_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Slider',
    'A controlled brightness adjustment.',
    'Drag or use the keyboard to change the value.',
    'Native thumb and track do not yet reproduce the upstream traveling lens.',
    'slider_demo',
    SliderDemo(),
    variants: [
      _Entry(
        'Slider · Brightness',
        'Single-thumb brightness with endpoint icons.',
        'Adjust the brightness using pointer or keyboard.',
        'Local value only; native thumb, not upstream thumb-local refraction.',
        'slider_basic_demo',
        SliderBasicDemo(),
        sourcePath: 'lib/catalog_variants/slider_basic_demo.dart',
      ),
      _Entry(
        'Slider · Colors',
        'Four independently adjustable track colors.',
        'Adjust each of the four independent values.',
        'Real native sliders on glass backing; no track warp or exact optical thumb.',
        'slider_colors_demo',
        SliderColorsDemo(),
        sourcePath: 'lib/catalog_variants/slider_colors_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Select',
    'A typed choice of delivery speed.',
    'Choose a delivery method using the native menu.',
    'The dropdown panel retains Material styling; continuous optical neck is pending.',
    'select_demo',
    SelectDemo(),
    variants: [
      _Entry(
        'Select · Delivery options',
        'Typed delivery options with one disabled choice.',
        'Open the native menu, choose a speed; Pickup is unavailable.',
        'Native Material menu panel; continuous optical unfolding is missing.',
        'select_basic_demo',
        SelectBasicDemo(),
        sourcePath: 'lib/catalog_variants/select_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Button group',
    'Several actions share one elastic body.',
    'Activate an action or traverse the group with arrow keys.',
    'Separate nested groups do not merge SDFs.',
    'group_demo',
    GroupDemo(),
    variants: [
      _Entry(
        'Button group · Message actions',
        'Shared actions, reveal labels and a native overflow menu.',
        'Activate archive, report, snooze, back or an overflow action.',
        'Separate bodies do not merge; overflow menu uses its native route.',
        'button_group_basic_demo',
        ButtonGroupBasicDemo(),
        sourcePath: 'lib/catalog_variants/button_group_basic_demo.dart',
      ),
      _Entry(
        'Button group · Split actions',
        'Split actions, separators and adjustable minimum heights.',
        'Toggle Follow and notifications, then Cut, Copy or Paste sample text.',
        'Local edit buffer only, not system clipboard; no inter-body merging.',
        'button_group_split_demo',
        ButtonGroupSplitDemo(),
        sourcePath: 'lib/catalog_variants/button_group_split_demo.dart',
      ),
      _Entry(
        'Button group · Vertical map',
        'A vertical zoom group over a locally painted map.',
        'Zoom in or out, observe disabled limits, and reset zoom.',
        'Illustrative map with no GPS; separate native optical body.',
        'button_group_vertical_demo',
        ButtonGroupVerticalDemo(),
        sourcePath: 'lib/catalog_variants/button_group_vertical_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Dropdown menu',
    'An anchored typed action list.',
    'Open Options and select an action.',
    'Only the trigger is optical; the native menu route is not a continuous morph.',
    'dropdown_demo',
    DropdownDemo(),
    variants: [
      _Entry(
        'Dropdown menu · Basic',
        'Over-trigger action menu.',
        'Open Options and select an action.',
        'Native popup placement; no unfolding morph.',
        'dropdown_menu_basic_demo',
        DropdownMenuBasicDemo(),
        sourcePath:
            'lib/catalog_remaining_variants/dropdown_menu_basic_demo.dart',
      ),
      _Entry(
        'Dropdown menu · Group',
        'Shared message actions and overflow.',
        'Use Back, Archive, Report, Snooze or More.',
        'Separate optical bodies and native popup; no merging.',
        'dropdown_menu_group_demo',
        DropdownMenuGroupDemo(),
        sourcePath:
            'lib/catalog_remaining_variants/dropdown_menu_group_demo.dart',
      ),
      _Entry(
        'Dropdown menu · Stretch',
        'Below-trigger action menu.',
        'Open Actions and choose an item.',
        'No stretched optical neck or stagger.',
        'dropdown_menu_stretch_demo',
        DropdownMenuStretchDemo(),
        sourcePath:
            'lib/catalog_remaining_variants/dropdown_menu_stretch_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Popover',
    'Contextual information and actions.',
    'Open Remind me and choose a time.',
    'The anchored panel is optical; identity-continuous unfolding remains pending.',
    'popover_demo',
    PopoverDemo(),
    variants: [
      _Entry(
        'Popover · Basic',
        'Contextual reminder options.',
        'Choose a reminder time; the trigger reflects selection.',
        'Local choice only; no reminder scheduled or continuous unfolding.',
        'popover_basic_demo',
        PopoverBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/popover_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Search',
    'Native editing and suggestion navigation.',
    'Search for a city and choose a suggestion.',
    'Suggestion route uses native composition rather than optical droplet merging.',
    'search_demo',
    SearchDemo(),
    variants: [
      _Entry(
        'Search · Basic',
        'Search and delayed file results.',
        'Type a query and choose a result or layer.',
        'Local sample data; no optical droplet merging.',
        'search_basic_demo',
        SearchBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/search_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Input',
    'Native text editing with a clear action.',
    'Enter an email, clear it, or submit the local demo.',
    'No network submission; the clear icon does not yet melt into the field.',
    'input_demo',
    InputDemo(),
    variants: [
      _Entry(
        'Input · Basic',
        'Clearable input and validation.',
        'Enter, clear or validate the sample text.',
        'Native input; no icon melting.',
        'input_basic_demo',
        InputBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/input_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Accordion',
    'Expandable content on glass.',
    'Expand either section and collapse it again.',
    'Native expansion animates layout; upstream optical transition is pending.',
    'accordion_demo',
    AccordionDemo(),
    variants: [
      _Entry(
        'Accordion · Basic',
        'Single expanded section.',
        'Open a section and switch to another.',
        'Native expansion, not optical unfolding.',
        'accordion_basic_demo',
        AccordionBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/accordion_basic_demo.dart',
      ),
      _Entry(
        'Accordion · Tiles',
        'Independently expandable FAQ tiles.',
        'Expand and collapse individual tiles.',
        'Native layout animation; optical morph pending.',
        'accordion_tiles_demo',
        AccordionTilesDemo(),
        sourcePath: 'lib/catalog_remaining_variants/accordion_tiles_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Toast',
    'Feedback through the native messenger.',
    'Trigger a local notification and dismiss it.',
    'Native queue; upstream gather and stacking transition are not yet accepted.',
    'toast_demo',
    ToastDemo(),
    variants: [
      _Entry(
        'Toast · Basic',
        'Local notification queue.',
        'Trigger a notification and dismiss it.',
        'Native messenger queue, not upstream optical stack.',
        'toast_basic_demo',
        ToastBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/toast_basic_demo.dart',
      ),
      _Entry(
        'Toast · Custom',
        'Custom feedback content.',
        'Activate the sample notification actions.',
        'Local feedback only; no optical gather.',
        'toast_custom_demo',
        ToastCustomDemo(),
        sourcePath: 'lib/catalog_remaining_variants/toast_custom_demo.dart',
      ),
      _Entry(
        'Toast · Types',
        'Feedback and asynchronous status.',
        'Try success, error and loading notifications.',
        'Native sequential queue; no optical stacking.',
        'toast_types_demo',
        ToastTypesDemo(),
        sourcePath: 'lib/catalog_remaining_variants/toast_types_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Range slider',
    'Two native thumbs on glass.',
    'Adjust either endpoint and observe the controlled range. Native thumb arbitration and semantics are retained.',
    'The shared optical plate is separate from the native thumb drawing.',
    'range_demo',
    RangeDemo(),
  ),
  _Entry(
    'Date Reel',
    'A native drum-style date and time selector.',
    'Scroll or step the date and time wheels. The selected date commits to caller-owned state.',
    'The selection band is flat like the upstream component. Exact cyclic motion, entrance animation and typing parity remain open.',
    'date_reel_demo',
    DateReelDemo(),
    variants: [
      _Entry(
        'Date Reel · Basic',
        'Controlled date and time presets.',
        'Scroll the wheels or choose a preset.',
        'Native finite wheels; exact cyclic physics pending.',
        'date_reel_basic_demo',
        DateReelBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/date_reel_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Sweep',
    'Real explicit-snapshot Gather and Sweep optics.',
    'Change the local page to see the preparatory lean and optical wave.',
    'Local caller-owned capture only; no automatic route transition or exact upstream blur and palette.',
    'optical_page_demo',
    OpticalPageDemo(compact: true),
    variants: [
      _Entry(
        'Sweep · Basic',
        'Caller-controlled sweep reveal.',
        'Play the local directional reveal.',
        'Non-distorting fallback example.',
        'sweep_basic_demo',
        SweepBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/sweep_basic_demo.dart',
      ),
      _Entry(
        'Sweep · Options',
        'Five directions and editable palettes.',
        'Choose a direction and adjust the colors.',
        'Non-distorting fallback; real optical surface in main preview.',
        'sweep_options_demo',
        SweepOptionsDemo(),
        sourcePath: 'lib/catalog_remaining_variants/sweep_options_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Menu',
    'Native overlay and keyboard navigation.',
    'Open the menu and choose a sort order; the button label reflects the selected value.',
    'Nested submenu panels can remain Material. The anchored panel uses its own backdrop.',
    'menu_demo',
    MenuDemo(),
    variants: [
      _Entry(
        'Menu · Basic',
        'File actions with nested submenu.',
        'Open More and choose an action or folder.',
        'Native nested menu; no continuous morph.',
        'menu_basic_demo',
        MenuBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/menu_basic_demo.dart',
      ),
      _Entry(
        'Menu · Options',
        'Persistent view preferences.',
        'Toggle options and choose a sort order.',
        'Native checkbox and radio actions; no optical morph.',
        'menu_options_demo',
        MenuOptionsDemo(),
        sourcePath: 'lib/catalog_remaining_variants/menu_options_demo.dart',
      ),
      _Entry(
        'Menu · Sides',
        'Menus in four directions.',
        'Open above, left, right or below.',
        'Placement may clamp to viewport; directional morph pending.',
        'menu_sides_demo',
        MenuSidesDemo(),
        sourcePath: 'lib/catalog_remaining_variants/menu_sides_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Dialog',
    'A typed result on a native route.',
    'Open the alert, save, cancel or dismiss. The result is returned through the ordinary Navigator.',
    'The modal route does not currently perform the upstream continuous optical morph.',
    'dialog_demo',
    DialogDemo(),
    variants: [
      _Entry(
        'Dialog · Alert',
        'Typed alert and suppression option.',
        'Confirm or cancel the alert.',
        'Native route; no continuous optical morph.',
        'dialog_alert_demo',
        DialogAlertDemo(),
        sourcePath: 'lib/catalog_remaining_variants/dialog_alert_demo.dart',
      ),
      _Entry(
        'Dialog · Basic',
        'Rename a local item.',
        'Edit the selected field and save or cancel.',
        'Native focus and route; no optical unfolding.',
        'dialog_basic_demo',
        DialogBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/dialog_basic_demo.dart',
      ),
      _Entry(
        'Dialog · Inline',
        'Bounded inline album panel.',
        'Open the panel and use its local actions.',
        'Local panel, not full modal focus trap or optical morph.',
        'dialog_inline_demo',
        DialogInlineDemo(),
        sourcePath: 'lib/catalog_remaining_variants/dialog_inline_demo.dart',
      ),
      _Entry(
        'Dialog · Stack',
        'Stacked typed edit and confirmation routes.',
        'Save, discard or cancel a local edit.',
        'Native route stack; no merged optical bodies.',
        'dialog_stack_demo',
        DialogStackDemo(),
        sourcePath: 'lib/catalog_remaining_variants/dialog_stack_demo.dart',
      ),
    ],
  ),
];

/// Live catalog: the tile and the detail page mount the same demo widget.
/// Only near-viewport rows are built; previews have no idle animation loops.
class ComponentCatalog extends StatefulWidget {
  const ComponentCatalog({super.key, this.onToggleTheme});

  final VoidCallback? onToggleTheme;

  @override
  State<ComponentCatalog> createState() => _ComponentCatalogState();
}

class _ComponentCatalogState extends State<ComponentCatalog> {
  final _search = TextEditingController();
  String _query = '';

  void _open(_Entry entry) => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute<void>(builder: (_) => _Detail(entry: entry)));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries.where((entry) => entry.matches(_query)).toList();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Component catalog'),
        actions: [
          if (widget.onToggleTheme != null)
            IconButton(
              tooltip: 'Cycle light, dark and system theme',
              icon: const Icon(Icons.brightness_6_outlined),
              onPressed: widget.onToggleTheme,
            ),
          IconButton(
            tooltip: 'Documentation index',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (sheetContext) => SafeArea(
                child: FractionallySizedBox(
                  heightFactor: .8,
                  child: _CatalogIndex(
                    onSelect: (entry) {
                      Navigator.pop(sheetContext);
                      _open(entry);
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final showIndex = constraints.maxWidth >= 1100;
          final width = constraints.maxWidth - (showIndex ? 232 : 0);
          final inset = width > 1160 ? (width - 1120) / 2 : 20.0;
          final two =
              width - inset * 2 >= 680 &&
              MediaQuery.textScalerOf(context).scale(16) <= 24;
          final lead = entries.isNotEmpty && entries.first == _entries.first;
          final rest = entries.skip(lead ? 1 : 0).toList();
          final columns = two ? 2 : 1;
          final catalog = CustomScrollView(
            key: const ValueKey('catalog-scroll'),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 20, inset, 24),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'LIQUID UI  /  DOCUMENTATION',
                        style: theme.textTheme.labelSmall?.copyWith(
                          letterSpacing: 1.6,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Glass that feels alive.',
                        style: theme.textTheme.headlineLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          letterSpacing: -1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Interactive Flutter components, real glass rendering, and the exact Dart source behind every preview.',
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        key: const ValueKey('catalog-search'),
                        controller: _search,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          labelText: 'Find a component',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                  icon: const Icon(Icons.close),
                                ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${entries.length} live ${entries.length == 1 ? 'demonstration' : 'demonstrations'}',
                        key: const ValueKey('catalog-count'),
                      ),
                    ],
                  ),
                ),
              ),
              if (lead)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 0, inset, 16),
                  sliver: SliverToBoxAdapter(
                    child: _Tile(entry: entries.first, lead: true),
                  ),
                ),
              if (entries.isEmpty)
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: inset),
                  sliver: const SliverToBoxAdapter(
                    child: Text(
                      'No matching components. Try a different search.',
                    ),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 0, inset, 32),
                sliver: SliverList.builder(
                  itemCount: (rest.length / columns).ceil(),
                  itemBuilder: (context, index) {
                    final first = index * columns;
                    return Padding(
                      key: ValueKey(rest[first].file),
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _Tile(
                              key: ValueKey(rest[first].file),
                              entry: rest[first],
                            ),
                          ),
                          if (two && first + 1 < rest.length) ...[
                            const SizedBox(width: 16),
                            Expanded(
                              child: _Tile(
                                key: ValueKey(rest[first + 1].file),
                                entry: rest[first + 1],
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
          return showIndex
              ? Row(
                  children: [
                    SizedBox(width: 231, child: _CatalogIndex(onSelect: _open)),
                    const VerticalDivider(width: 1),
                    Expanded(child: catalog),
                  ],
                )
              : catalog;
        },
      ),
    );
  }
}

class _CatalogIndex extends StatelessWidget {
  const _CatalogIndex({required this.onSelect});
  final ValueChanged<_Entry> onSelect;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 20, 12, 24),
    children: [
      Text(
        'Explore the library',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 16),
      Text(
        'GET STARTED',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(letterSpacing: 1.3),
      ),
      const SizedBox(height: 8),
      for (final guide in _guides)
        ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          title: Text(guide.title),
          trailing: const Icon(Icons.chevron_right, size: 16),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(builder: (_) => _GuidePage(guide: guide)),
          ),
        ),
      const SizedBox(height: 8),
      Text(
        'COMPONENTS',
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(letterSpacing: 1.3),
      ),
      const SizedBox(height: 8),
      for (final entry in _entries)
        ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          title: Text(entry.title),
          trailing: const Icon(Icons.chevron_right, size: 16),
          onTap: () => onSelect(entry),
        ),
    ],
  );
}

class _Guide {
  const _Guide(this.title, this.description, this.sections);
  final String title, description;
  final List<(String, String, String?)> sections;
}

const _guides = [
  _Guide(
    'Introduction',
    'A Flutter-first library of glass surfaces, motion and familiar native controls.',
    [
      (
        'Render with the right source',
        'LiquidSurface chooses a supported renderer. Supply a LiquidImageSource when you own an image; LiquidScene shares an explicitly captured background. Unsupported effects keep a readable fallback. A retained scene is not a live framebuffer.',
        null,
      ),
      (
        'Composition',
        'Use ordinary Flutter layout, navigation, forms and controllers. Glass is decorative unless a component explicitly documents another interaction contract.',
        null,
      ),
      (
        'Release status',
        'This is a development documentation build. RC1 and upstream optical/performance parity have not yet been established.',
        null,
      ),
    ],
  ),
  _Guide(
    'Installation',
    'Use the local package from a Flutter checkout while development continues.',
    [
      (
        'Requirements',
        'The project targets Flutter 3.50 and Dart 3.14 or newer. Check the repository package constraints and tested SDK revision.',
        null,
      ),
      (
        'Local dependency',
        'From an app located beside the liquidglass_ui repository, add a path dependency to pubspec.yaml. Adjust the path to your checkout; this does not assume a published package.',
        'dependencies:\n  liquid_ui:\n    path: ../liquidglass_ui/pkg/liquid_ui',
      ),
      (
        'Resolve and import',
        'Run flutter pub get, then import the library in a Dart file.',
        "import 'package:liquid_ui/liquid_ui.dart';",
      ),
    ],
  ),
  _Guide(
    'Building a screen',
    'Compose glass using ordinary Flutter widgets and caller-owned state.',
    [
      (
        'Start with a surface',
        'The foreground stays a normal Flutter child. Give the surface a bounded layout and content with sufficient contrast.',
        "LiquidCard(\n  material: .frosted,\n  child: const Padding(\n    padding: EdgeInsets.all(24),\n    child: Text('Your content'),\n  ),\n)",
      ),
      (
        'Add an action',
        'Use native callbacks and a null callback for disabled behavior.',
        "LiquidButton(\n  onPressed: () {},\n  child: const Text('Continue'),\n)",
      ),
      (
        'Share the backdrop carefully',
        'Use LiquidScene only when you can scope background pixels separately and notify content changes. Do not capture arbitrary protected or externally composed content.',
        null,
      ),
    ],
  ),
  _Guide(
    'For AI agents',
    'Use the public exports, tests and measured capability evidence rather than guessing APIs.',
    [
      (
        'Source of truth',
        'Read pkg/liquid_ui/lib/liquid_ui.dart and the matching implementation. The live catalog displays the exact source of each demo.',
        null,
      ),
      (
        'Acceptance',
        'Read PRD.md, docs/parity-matrix.md and docs/prd-gates.md before claiming parity. Keep unsupported renderers and optical limitations explicit.',
        null,
      ),
      (
        'Validation',
        'Run flutter analyze and flutter test from pkg/liquid_ui. Use the repository native optical and benchmark harnesses for real rendering claims.',
        null,
      ),
    ],
  ),
];

class _GuidePage extends StatelessWidget {
  const _GuidePage({required this.guide});
  final _Guide guide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(guide.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(guide.description, style: theme.textTheme.headlineSmall),
              for (final (title, description, code) in guide.sections) ...[
                const SizedBox(height: 28),
                Text(title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(description),
                if (code != null) ...[
                  const SizedBox(height: 12),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: SelectionArea(
                        child: Text(
                          code,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.entry, this.lead = false});
  final _Entry entry;
  final bool lead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Stage(demo: entry.demo, lead: lead, seed: entry.file),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(entry.title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(entry.description, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    key: ValueKey('catalog-open-${entry.file}'),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => _Detail(entry: entry),
                      ),
                    ),
                    icon: const Icon(Icons.arrow_forward),
                    label: Text('Explore ${entry.title}'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Static visual source. The actual widgets sample the real background; there
/// is no prerecorded screenshot or continuously animated backdrop.
class _Stage extends StatelessWidget {
  const _Stage({required this.demo, this.lead = false, required this.seed});
  final Widget demo;
  final bool lead;
  final String seed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final palette = [
      const Color(0xFF789F9A),
      const Color(0xFFAF93B7),
      const Color(0xFFD4A17A),
      const Color(0xFF86A0CF),
    ];
    final index =
        seed.codeUnits.fold<int>(0, (sum, code) => sum + code) % palette.length;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: lead ? 300 : 250),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _StagePainter(
                colors.surfaceContainerLow,
                palette[index],
                palette[(index + 1) % palette.length],
              ),
            ),
          ),
          Padding(padding: const EdgeInsets.all(24), child: demo),
        ],
      ),
    );
  }
}

class _StagePainter extends CustomPainter {
  const _StagePainter(this.background, this.primary, this.accent);
  final Color background, primary, accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(background, BlendMode.src);
    final paint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              primary.withValues(alpha: .44),
              primary.withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * .36, size.height * .46),
              radius: size.shortestSide * .62,
            ),
          );
    canvas.drawCircle(
      Offset(size.width * .36, size.height * .46),
      size.shortestSide * .62,
      paint,
    );
    paint.shader =
        RadialGradient(
          colors: [accent.withValues(alpha: .38), accent.withValues(alpha: 0)],
        ).createShader(
          Rect.fromCircle(
            center: Offset(size.width * .65, size.height * .57),
            radius: size.shortestSide * .58,
          ),
        );
    canvas.drawCircle(
      Offset(size.width * .65, size.height * .57),
      size.shortestSide * .58,
      paint,
    );
    paint
      ..shader = null
      ..color = primary.withValues(alpha: .14)
      ..strokeWidth = 1;
    for (var x = 20.0; x < size.width; x += 24) {
      for (var y = 20.0; y < size.height; y += 24) {
        canvas.drawCircle(Offset(x, y), .8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      background != old.background ||
      primary != old.primary ||
      accent != old.accent;
}

class _Detail extends StatefulWidget {
  const _Detail({required this.entry});
  final _Entry entry;

  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  AssetBundle? _bundle;
  late Future<String> _source;
  bool _showCode = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (!identical(bundle, _bundle)) {
      _bundle = bundle;
      _source = bundle.loadString(widget.entry.source);
    }
  }

  Future<void> _copy(String source) async {
    try {
      await Clipboard.setData(ClipboardData(text: source));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Demo source copied')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Clipboard unavailable')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(entry.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            key: const ValueKey('catalog-detail-scroll'),
            padding: const EdgeInsets.all(24),
            children: [
              Text(entry.description, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 16),
              Row(
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Preview')),
                      ButtonSegment(
                        value: true,
                        label: Text('Code', key: ValueKey('catalog-show-code')),
                      ),
                    ],
                    selected: {_showCode},
                    showSelectedIcon: false,
                    onSelectionChanged: (value) =>
                        setState(() => _showCode = value.single),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Visibility(
                visible: !_showCode,
                maintainState: true,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: _Stage(demo: entry.demo, lead: true, seed: entry.file),
                ),
              ),
              const SizedBox(height: 24),
              Text('Try it', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(entry.behavior),
              const SizedBox(height: 20),
              Text('Current limitations', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(entry.limit),
              if (entry.variants.isNotEmpty) ...[
                const SizedBox(height: 24),
                Text('Examples', style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                for (final variant in entry.variants)
                  ListTile(
                    key: ValueKey('catalog-variant-${variant.file}'),
                    title: Text(variant.title),
                    subtitle: Text(variant.description),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => _Detail(entry: variant),
                      ),
                    ),
                  ),
              ],
              Visibility(
                visible: _showCode,
                maintainState: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 24),
                    Text('Demo source', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    FutureBuilder<String>(
                      future: _source,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return const Text(
                            'The bundled demo source is unavailable.',
                          );
                        }
                        final source = snapshot.data;
                        if (source == null) {
                          return const LinearProgressIndicator();
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton.icon(
                                onPressed: () => _copy(source),
                                icon: const Icon(Icons.copy),
                                label: const Text('Copy source'),
                              ),
                            ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainer,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                // SelectionArea keeps the source readable as
                                // static text to assistive technology. On web,
                                // SelectableText exposed an empty disabled
                                // textbox until focused despite visible code.
                                child: Semantics(
                                  container: true,
                                  child: SelectionArea(
                                    child: Text(
                                      source,
                                      key: const ValueKey(
                                        'catalog-demo-source',
                                      ),
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
