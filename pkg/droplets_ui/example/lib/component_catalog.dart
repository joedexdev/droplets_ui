import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

import 'catalog_appearance.dart';
import 'catalog_actions.dart';
import 'catalog_icons.dart';
import 'catalog_text.dart';
import 'catalog_page.dart';

import 'catalog_reference_content.dart';
import 'catalog_cli_commands.g.dart';
import 'catalog_code_text.dart';
import 'catalog_stage_activity.dart';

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
import 'catalog_demos/press_demo.dart';
import 'catalog_demos/range_demo.dart';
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
import 'catalog_variants/tabs_vertical_demo.dart';
import 'catalog_variants/tab_bar_basic_demo.dart';
import 'catalog_variants/tab_bar_lens_demo.dart';
import 'catalog_variants/select_search_demo.dart';
import 'catalog_variants/carousel_basic_demo.dart';
import 'catalog_variants/carousel_vertical_demo.dart';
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

import 'catalog_demos/surface_demo.dart';
import 'catalog_demos/animated_counter_demo.dart';
import 'catalog_demos/animated_swap_demo.dart';
import 'catalog_demos/animated_reveal_demo.dart';
import 'catalog_demos/animated_lens_demo.dart';
import 'catalog_demos/settings_card_demo.dart';
import 'catalog_demos/media_toolbar_demo.dart';
import 'catalog_demos/checkout_confirmation_demo.dart';
import 'catalog_demos/gallery_carousel_demo.dart';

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
  String get category => switch (file) {
    'press_demo' ||
    'badge_demo' ||
    'card_demo' ||
    'surface_demo' => 'Primitives',
    'selection_demo' ||
    'tab_bar_basic_demo' ||
    'carousel_basic_demo' ||
    'dropdown_demo' ||
    'popover_demo' ||
    'menu_demo' ||
    'dialog_demo' => 'Navigation',
    'animated_counter_demo' ||
    'animated_swap_demo' ||
    'animated_reveal_demo' ||
    'animated_lens_demo' ||
    'optical_page_demo' => 'Motion',
    'settings_card_demo' ||
    'media_toolbar_demo' ||
    'checkout_confirmation_demo' ||
    'gallery_carousel_demo' => 'Blocks',
    _ => 'Controls',
  };
  bool matches(String query) {
    final needle = query.toLowerCase().trim();
    if (needle.isEmpty) return true;
    // Prefixes at word boundaries allow partial component names without
    // matching unrelated substrings (e.g. range in orange).
    final pattern = RegExp('(^|[^a-z0-9])${RegExp.escape(needle)}');
    return pattern.hasMatch(
          '$title $description $behavior $file $category'.toLowerCase(),
        ) ||
        variants.any((variant) => variant.matches(query));
  }
}

const _catalogEntries = [
  _Entry(
    'Button',
    'Swells under the pointer and bends the grid behind it.',
    'Press, hold and pull the clear Play button. Tap to toggle local playback.',
    'Explicit grid capture, bounded pointer pull, interior press lighting and staggered short-label transitions. The Pull example shows adjacent buttons merging. Shadow and reflection still differ from the original.',
    'press_demo',
    PressDemo(),
    variants: [
      _Entry(
        'Button · Clear',
        'Clear glass over a painted grid.',
        'Toggle Play/Pause and inspect the real grid behind the button.',
        'Local playback state only; actual explicit optical source. Exterior shadow and exact motion/lighting traces remain unverified.',
        'button_clear_demo',
        ButtonClearDemo(),
        sourcePath: 'lib/catalog_variants/button_clear_demo.dart',
      ),
      _Entry(
        'Button · Corners',
        'Rounded corners over ruled lines.',
        'Create or open a sample project; compare the rounded surfaces.',
        'Actual DropletButtonStyle shapes; exact upstream corner optics remain unverified.',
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
        'Compare the five property rows; use material to configure the specimen, then activate Add to observe its counter.',
        'Native hit targets remain separate; adjacent merging and shared-body transitions are not demonstrated here.',
        'button_props_demo',
        ButtonPropsDemo(),
        sourcePath: 'lib/catalog_variants/button_props_demo.dart',
      ),
      _Entry(
        'Button · Pull',
        'Bounded gel-like pull over a captured ruler.',
        'Hold and drag the buttons, then release and watch the spring return.',
        'Drag toward a neighbor to join the glass. The hit targets stay fixed. Page-drift stretch remains open.',
        'button_pull_demo',
        ButtonPullDemo(),
        sourcePath: 'lib/catalog_variants/button_pull_demo.dart',
      ),
      _Entry(
        'Button · Scrim',
        'Clear actions over a painted scene.',
        'Choose either local preview action and observe its status.',
        'Local actions only. The dark glass matches the reference more closely at rest; its pressed rim still refracts differently.',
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
    'An elastic alarm confirmation.',
    'Slide to stop the sample alarm; it resets automatically. Observe the orange neighboring control in the lens.',
    'Instruction refraction and membrane have scoped native evidence. XL geometry and bounded scene reflection are implemented; matched environment reflection and motion remain open.',
    'slide_demo',
    SlideToConfirmMirrorDemo(),
    sourcePath: 'lib/catalog_variants/slide_to_confirm_mirror_demo.dart',
    variants: [
      _Entry(
        'Slide to confirm · Compact',
        'A narrow send control with endpoint opt-in.',
        'Drag the thumb to the end or release after the confirmation threshold to send.',
        'Local asynchronous send; endpoint and release safety, flick and optical membrane are implemented.',
        'slide_to_confirm_compact_demo',
        SlideToConfirmCompactDemo(),
        sourcePath: 'lib/catalog_variants/slide_to_confirm_compact_demo.dart',
      ),
      _Entry(
        'Slide to confirm · Mirror comparison',
        'A sample alarm with a transparent progress color.',
        'Slide to stop and observe the automatic reset and sampled orange reflection.',
        'Local alarm demonstration, not an alarm service. Reflection samples a bounded scene; exact surrounding texture parity remains open.',
        'slide_to_confirm_mirror_demo',
        SlideToConfirmMirrorDemo(),
        sourcePath: 'lib/catalog_variants/slide_to_confirm_mirror_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Action Button',
    'Pending, success and retry states.',
    'Deploy to production in a local simulated request, then start over.',
    'Native shared-body neck and source sampling pass; normal-speed matched motion and per-letter effects remain open.',
    'action_demo',
    ActionButtonBasicDemo(),
    sourcePath: 'lib/catalog_variants/action_button_basic_demo.dart',
    variants: [
      _Entry(
        'Action Button · Deploy',
        'Local asynchronous deployment with explicit reset.',
        'Activate Deploy to production; wait for success, then choose Start over.',
        'Simulated work, continuous optical neck and a same-page Gather/Sweep with a retained source. Full-page routing and matched timing remain open.',
        'action_button_basic_demo',
        ActionButtonBasicDemo(),
        sourcePath: 'lib/catalog_variants/action_button_basic_demo.dart',
      ),
      _Entry(
        'Action Button · Reset and retry',
        'Timed success reset and repeatable rejection.',
        'Add to cart succeeds and resets. Send fails and can be retried.',
        'Local Futures, native error callback and reset; optical merging uses a shared source. Per-letter label warp remains open.',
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
    'Native local foreground sampling passes; exact reference phase and selected-text recoloring remain open.',
    'selection_demo',
    TabsBasicDemo(),
    sourcePath: 'lib/catalog_variants/tabs_basic_demo.dart',
    variants: [
      _Entry(
        'Tabs · Distance',
        'Four controlled periods with a distance readout.',
        'Choose or drag to another period and observe its sample distance.',
        'The traveling lens samples local foreground on supported renderers; the distance digits roll with interruption and reduced-motion support.',
        'tabs_basic_demo',
        TabsBasicDemo(),
        sourcePath: 'lib/catalog_variants/tabs_basic_demo.dart',
      ),
      _Entry(
        'Tabs · Custom lens',
        'Native radio options under a shared traveling lens.',
        'Select Monthly or Yearly with pointer or keyboard.',
        'Public DropletAnimatedLens targets the local radio layout; no refracted text or arbitrary foreground capture.',
        'tabs_custom_demo',
        TabsCustomDemo(),
        sourcePath: 'lib/catalog_variants/tabs_custom_demo.dart',
      ),
      _Entry(
        'Tabs · Layout icons',
        'Icon and text segments change a block layout.',
        'Switch between List, Grid and Rows.',
        'Real controlled layout changes and a lens with local foreground sampling; native optical acceptance is pending.',
        'tabs_icons_demo',
        TabsIconsDemo(),
        sourcePath: 'lib/catalog_variants/tabs_icons_demo.dart',
      ),
      _Entry(
        'Tabs · Vertical',
        'Switch views from a compact side rail.',
        'Select a row to move the lens vertically.',
        'Keep the labels short when the rail shares space with content.',
        'tabs_vertical_demo',
        TabsVerticalDemo(),
        sourcePath: 'lib/catalog_variants/tabs_vertical_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Switch',
    'A native switch with elastic glass.',
    'Toggle or drag to change the notification preference.',
    'Full upstream knob optics are not yet accepted.',
    'switch_demo',
    SwitchBasicDemo(),
    sourcePath: 'lib/catalog_variants/switch_basic_demo.dart',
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
        'Toggle each color independently.',
        'Native semantics and real spring; full track refraction is unverified.',
        'switch_colors_demo',
        SwitchColorsDemo(),
        sourcePath: 'lib/catalog_variants/switch_colors_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Checkbox',
    'A drawn mark beneath a glass cap.',
    'Toggle the square and circular checkboxes.',
    'Native source/warp checks pass for square, circle and mixed marks; reference timing remains open.',
    'checkbox_demo',
    CheckboxBasicDemo(),
    sourcePath: 'lib/catalog_variants/checkbox_basic_demo.dart',
    variants: [
      _Entry(
        'Checkbox · Shapes',
        'Square and circular refractive caps.',
        'Toggle Remember this device and Circle.',
        'Local optical mark source; unsupported shapes or renderers may fall back.',
        'checkbox_basic_demo',
        CheckboxBasicDemo(),
        sourcePath: 'lib/catalog_variants/checkbox_basic_demo.dart',
      ),
      _Entry(
        'Checkbox · Colors',
        'Four independent colored checkboxes.',
        'Select each color independently.',
        'Controlled color and mark animation; native cap mechanism verified, exact reference frames unverified.',
        'checkbox_colors_demo',
        CheckboxColorsDemo(),
        sourcePath: 'lib/catalog_variants/checkbox_colors_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Badge',
    'Moving text beneath a small glass lens.',
    'Hover over the badge, then tap the card to change its read state.',
    'Native glyph warp, atlas reuse and pause checks pass; exact rim and low-tint optics remain open.',
    'badge_demo',
    BadgeBasicDemo(),
    sourcePath: 'lib/catalog_variants/badge_basic_demo.dart',
    variants: [
      _Entry(
        'Badge · Corner',
        'An update badge attached to a card.',
        'Tap the card to mark the update as read or unread.',
        'Passive moving label; no independent action.',
        'badge_basic_demo',
        BadgeBasicDemo(),
        sourcePath: 'lib/catalog_variants/badge_basic_demo.dart',
      ),
      _Entry(
        'Badge · Colors',
        'Colored tiles with contrasting badge and dot labels.',
        'Compare the three tile and badge combinations.',
        'Text and dots are sampled together from a local marquee atlas.',
        'badge_colors_demo',
        BadgeColorsDemo(),
        sourcePath: 'lib/catalog_variants/badge_colors_demo.dart',
      ),
      _Entry(
        'Badge · Dock',
        'A passive badge on an interactive dock.',
        'Select Store to clear its badge; restore the badge with the button.',
        'Local selection only; the moving badge does not intercept taps.',
        'badge_dock_demo',
        BadgeDockDemo(),
        sourcePath: 'lib/catalog_variants/badge_dock_demo.dart',
      ),
      _Entry(
        'Badge · Inline',
        'An inline label beside a selectable plan.',
        'Select a sample plan and observe the selected state.',
        'Illustrative plans; passive moving labels.',
        'badge_inline_demo',
        BadgeInlineDemo(),
        sourcePath: 'lib/catalog_variants/badge_inline_demo.dart',
      ),
      _Entry(
        'Badge · Palette',
        'Six combinations of tint, text and dot colors.',
        'Compare the color swatches.',
        'Local moving text with independently configured tint and dot colors.',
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
        'Local painted color source and moving label; exact low-tint optics remain unverified.',
        'badge_tint_demo',
        BadgeTintDemo(),
        sourcePath: 'lib/catalog_variants/badge_tint_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Card',
    'Stationary radial glass over moving color.',
    'Watch the two rows bend through the weather and agenda cards.',
    'Shared moving scene capture, reference radial material and exterior shadows; native comparison remains open. Sample weather only.',
    'card_demo',
    CardBasicDemo(),
    sourcePath: 'lib/catalog_variants/card_basic_demo.dart',
    variants: [
      _Entry(
        'Card · Moving background',
        'Real radial cards over two continuous color rows.',
        'Watch the live rows; reduced motion and offscreen stages pause the animation.',
        'Shared bounded capture with 40s and 48s marquee periods; sustained capture cadence and exact rim pixels remain unverified.',
        'card_basic_demo',
        CardBasicDemo(),
        sourcePath: 'lib/catalog_variants/card_basic_demo.dart',
      ),
      _Entry(
        'Card · Widgets',
        'Activity, battery and track widgets over wallpaper.',
        'Inspect the activity ring, battery levels and playback indicator.',
        'One retained wallpaper source for radial cards. Illustrative values, no device readings or audio playback.',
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
    'Actual native track refraction passes; matched thumb trajectories and frost remain open.',
    'slider_demo',
    SliderBasicDemo(),
    sourcePath: 'lib/catalog_variants/slider_basic_demo.dart',
    variants: [
      _Entry(
        'Slider · Brightness',
        'Single-thumb brightness with endpoint icons.',
        'Adjust the brightness using pointer or keyboard.',
        'Local value only; explicit optical thumb with renderer-dependent fallback.',
        'slider_basic_demo',
        SliderBasicDemo(),
        sourcePath: 'lib/catalog_variants/slider_basic_demo.dart',
      ),
      _Entry(
        'Slider · Colors',
        'Four independently adjustable track colors.',
        'Adjust each of the four independent values.',
        'Local track sources and optical thumbs; exact upstream frost and motion remain unverified.',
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
    'Source-backed unfolding preserves typed native selection and records bounded stretch geometry for return. Full native rewind verification and exact reference placement remain open.',
    'select_demo',
    SelectBasicDemo(),
    sourcePath: 'lib/catalog_variants/select_basic_demo.dart',
    variants: [
      _Entry(
        'Select · Delivery options',
        'Typed delivery options with one disabled choice.',
        'Open the native menu, choose a speed; Pickup is unavailable.',
        'Bounded optical unfolding, with native placement and typed selection.',
        'select_basic_demo',
        SelectBasicDemo(),
        sourcePath: 'lib/catalog_variants/select_basic_demo.dart',
      ),
      _Entry(
        'Select · Search cities',
        'Filter a grouped list of cities.',
        'Type a city or country, then tap a result or submit the first match.',
        'The list filters locally. An empty search shows all cities.',
        'select_search_demo',
        SelectSearchDemo(),
        sourcePath: 'lib/catalog_variants/select_search_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Button group',
    'Several actions share one elastic body.',
    'Activate an action or traverse the group with arrow keys.',
    'Separate nested groups do not merge SDFs.',
    'group_demo',
    ButtonGroupBasicDemo(),
    sourcePath: 'lib/catalog_variants/button_group_basic_demo.dart',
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
    'Bounded native routes use shared optical unfolding, recorded stretch return and padded leaf-group transfer. Full native rewind verification and matched placement remain open.',
    'dropdown_demo',
    DropdownMenuBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/dropdown_menu_basic_demo.dart',
    variants: [
      _Entry(
        'Dropdown menu · Basic',
        'Over-trigger action menu.',
        'Open Options and select an action.',
        'Native placement and bounded optical unfolding.',
        'dropdown_menu_basic_demo',
        DropdownMenuBasicDemo(),
        sourcePath:
            'lib/catalog_remaining_variants/dropdown_menu_basic_demo.dart',
      ),
      _Entry(
        'Dropdown menu · Group',
        'Shared message actions and overflow.',
        'Use Back, Archive, Report, Snooze or More.',
        'Whole leaf-group silhouette transfers into the bounded optical popup; neighboring groups remain mounted. Exact pressed shadow and lettering remain open.',
        'dropdown_menu_group_demo',
        DropdownMenuGroupDemo(),
        sourcePath:
            'lib/catalog_remaining_variants/dropdown_menu_group_demo.dart',
      ),
      _Entry(
        'Dropdown menu · Stretch',
        'Below-trigger action menu.',
        'Open Actions and choose an item.',
        'Shared optical unfold; exact reference stagger remains unverified.',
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
    'Bounded scene-backed optical unfolding when capture covers the panel; native placement and fallback remain.',
    'popover_demo',
    PopoverBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/popover_basic_demo.dart',
    variants: [
      _Entry(
        'Popover · Basic',
        'Contextual reminder options.',
        'Choose a reminder time; the trigger reflects selection.',
        'Local choice only; no reminder scheduled. Native optical unfolding acceptance is pending.',
        'popover_basic_demo',
        PopoverBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/popover_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Search',
    'Native editing and suggestion navigation.',
    'Search apps, files, people and actions, then select a result.',
    'Layered search uses retained native editing and a shared optical body with up to four sampled droplets; matched motion and rendering validation remains open.',
    'search_demo',
    SearchBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/search_basic_demo.dart',
    variants: [
      _Entry(
        'Search · Basic',
        'Search and delayed file results.',
        'Type a query and choose a result or layer.',
        'Local sample data and delayed file results; source-backed droplet merging.',
        'search_basic_demo',
        SearchBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/search_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Input',
    'Native text editing with a clear action.',
    'Enter an email, clear it, or try the local Subscribe action.',
    'Local validation only; actual clear-button neck and timed error morphology, with exact reference comparison pending.',
    'input_demo',
    InputBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/input_basic_demo.dart',
    variants: [
      _Entry(
        'Input · Basic',
        'Clearable input and validation.',
        'Enter, clear or validate the sample text.',
        'Native editor with clear/drop cohesion and animated error feedback.',
        'input_basic_demo',
        InputBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/input_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Accordion',
    'A glass pill unfolds into a card.',
    'Open a pillar, navigate between sections, or close the card.',
    'Radial glass and coordinated geometry are exercised on macOS. The reference brightens and reveals its content differently while the tile opens.',
    'accordion_demo',
    AccordionBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/accordion_basic_demo.dart',
    variants: [
      _Entry(
        'Accordion · Basic',
        'Single expanded section.',
        'Open a section and switch to another.',
        'Measured two-face geometry with scene refraction; exact upstream trajectories remain unverified.',
        'accordion_basic_demo',
        AccordionBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/accordion_basic_demo.dart',
      ),
      _Entry(
        'Accordion · Tiles',
        'Spring-separated FAQ tiles.',
        'Expand and collapse individual tiles.',
        'The responsive tile widths were compared in light and dark at two sizes. The opening tile still differs in brightness and blur.',
        'accordion_tiles_demo',
        AccordionTilesDemo(),
        sourcePath: 'lib/catalog_remaining_variants/accordion_tiles_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Toast',
    'Notifications gather into a glass stack.',
    'Notify repeatedly, expand the stack, or swipe a notification away.',
    'The entrance and settled stack have been compared in both themes. The card border and text metrics still differ from the reference.',
    'toast_demo',
    ToastBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/toast_basic_demo.dart',
    variants: [
      _Entry(
        'Toast · Basic',
        'Expandable notification stack.',
        'Trigger a notification and dismiss it.',
        'Scoped stack and gather; exact reference appearance remains unverified.',
        'toast_basic_demo',
        ToastBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/toast_basic_demo.dart',
      ),
      _Entry(
        'Toast · Custom',
        'Custom feedback content.',
        'Activate the sample notification actions.',
        'Bottom-aligned scoped stack with custom content and bounded capture.',
        'toast_custom_demo',
        ToastCustomDemo(),
        sourcePath: 'lib/catalog_remaining_variants/toast_custom_demo.dart',
      ),
      _Entry(
        'Toast · Types',
        'Feedback and asynchronous status.',
        'Try success, error and loading notifications.',
        'Loading toast replaced in place; native optical validation pending.',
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
    'The two optical lenses share one sampled interval texture while native range selection retains gesture arbitration, keyboard and accessibility.',
    'range_demo',
    RangeDemo(),
  ),
  _Entry(
    'Date Reel',
    'A native drum-style date and time selector.',
    'Scroll or step the date and time wheels. The selected date commits to caller-owned state.',
    'The selection band is flat like the upstream component. Exact cyclic motion, entrance animation and typing parity remain open.',
    'date_reel_demo',
    DateReelBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/date_reel_basic_demo.dart',
    variants: [
      _Entry(
        'Date Reel · Basic',
        'Controlled date and time presets.',
        'Scroll the wheels or choose a preset.',
        'Custom cylindrical drum with controlled values, cyclic motion and bounded calendar selection; native trajectory parity pending.',
        'date_reel_basic_demo',
        DateReelBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/date_reel_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Sweep',
    'Real explicit-snapshot Gather and Sweep optics.',
    'Pay the sample order, watch the optical wave, then return.',
    'Local caller-owned capture with spatial palette and GPU mip/Gaussian preparation. Driver-specific mip generation, matched upstream phases and automatic route capture remain open.',
    'optical_page_demo',
    SweepBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/sweep_basic_demo.dart',
    variants: [
      _Entry(
        'Sweep · Basic',
        'Simulated payment with real local Gather and Sweep.',
        r'Pay $48, watch the center-ring wave, then return to the order.',
        'Actual explicit local snapshots with spatial palette, rim and particles. Reference blur and full-page routing remain open.',
        'sweep_basic_demo',
        SweepBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/sweep_basic_demo.dart',
      ),
      _Entry(
        'Sweep · Options',
        'Five directions and editable palettes.',
        'Choose a direction and adjust the colors.',
        'Four editable colors drive simultaneous spatial bands, with independent rim and particles. Exact reference blur remains open.',
        'sweep_options_demo',
        SweepOptionsDemo(),
        sourcePath: 'lib/catalog_remaining_variants/sweep_options_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Menu',
    'Native overlay and keyboard navigation.',
    'Open More and choose an action or folder.',
    'Anchored panels use bounded scene-backed optical unfolding; independent radial submenus sample their real retained source. Matched nested trajectory and placement remain open.',
    'menu_demo',
    MenuBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/menu_basic_demo.dart',
    variants: [
      _Entry(
        'Menu · Basic',
        'File actions with nested submenu.',
        'Open More and choose an action or folder.',
        'Native nested interaction with independent bounded radial glass. Exact submenu return timing and cross-parent disposal continuity remain open.',
        'menu_basic_demo',
        MenuBasicDemo(),
        sourcePath: 'lib/catalog_remaining_variants/menu_basic_demo.dart',
      ),
      _Entry(
        'Menu · Sides',
        'Menus in four directions.',
        'Open above, left, right or below.',
        'Native placement and source-backed directional unfold; exact reference trajectory remains open.',
        'menu_sides_demo',
        MenuSidesDemo(),
        sourcePath: 'lib/catalog_remaining_variants/menu_sides_demo.dart',
      ),
      _Entry(
        'Menu · Options',
        'Persistent view preferences.',
        'Toggle options and choose a sort order.',
        'Native checkbox and radio actions with bounded optical unfold.',
        'menu_options_demo',
        MenuOptionsDemo(),
        sourcePath: 'lib/catalog_remaining_variants/menu_options_demo.dart',
      ),
      // The pinned Menu page includes the same source as Button Group, in
      // its own page context. Reuse the source, not the mounted widget state.
      _Entry(
        'Menu · Button group',
        'A nested menu on a shared optical button group.',
        'Open More and choose an action from the group.',
        'Shared source with Button Group; this placement has independent route and preview state. Matched page geometry remains open.',
        'button_group_basic_demo',
        ButtonGroupBasicDemo(),
        sourcePath: 'lib/catalog_variants/button_group_basic_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Dialog',
    'A typed result on a native route.',
    'Rename the local board or cancel; the typed result returns through the Navigator.',
    'Radial scene-backed card and sampled entrance/exit motion; native optical validation pending.',
    'dialog_demo',
    DialogBasicDemo(),
    sourcePath: 'lib/catalog_remaining_variants/dialog_basic_demo.dart',
    variants: [
      _Entry(
        'Dialog · Alert',
        'Typed alert and suppression option.',
        'Confirm or cancel the alert.',
        'Native alert route and radial glass, with matched native verification pending.',
        'dialog_alert_demo',
        DialogAlertDemo(),
        sourcePath: 'lib/catalog_remaining_variants/dialog_alert_demo.dart',
      ),
      _Entry(
        'Dialog · Basic',
        'Rename a local item.',
        'Edit the selected field and save or cancel.',
        'Native focus and typed route with radial glass and reference-style entrance.',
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
        'Typed native route stack, radial glass, and independent modal entrance/exit.',
        'dialog_stack_demo',
        DialogStackDemo(),
        sourcePath: 'lib/catalog_remaining_variants/dialog_stack_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Surface',
    'Compare clear, frosted and hybrid glass.',
    'Tap the same surface to cycle materials over a fixed backdrop.',
    'Colors and blur vary with the backdrop.',
    'surface_demo',
    SurfaceDemo(),
  ),
  _Entry(
    'Animated Counter',
    'Roll a formatted number through each digit.',
    'Change direction mid-roll or compare slow and reduced motion.',
    'Use a localized formatter to display currency.',
    'animated_counter_demo',
    AnimatedCounterDemo(),
  ),
  _Entry(
    'Animated Swap',
    'Transition between keyed children.',
    'Press Play and Pause in quick succession.',
    'Keep the interactive target outside the swap.',
    'animated_swap_demo',
    AnimatedSwapDemo(),
  ),
  _Entry(
    'Animated Reveal',
    'Reveal additional content inside a control.',
    'Press the plus to reveal the rest of the label.',
    'Retaining state keeps the hidden subtree allocated.',
    'animated_reveal_demo',
    AnimatedRevealDemo(),
  ),
  _Entry(
    'Animated Lens',
    'Follow a selected value across unequal targets.',
    'Select a label or change the available width.',
    'Supply unique IDs and let the underlying controls handle input.',
    'animated_lens_demo',
    AnimatedLensDemo(),
  ),
  _Entry(
    'Settings Card',
    'Edit a level, select a preset and save the draft.',
    'Try Slow and Fail once, then retry and edit again.',
    'The preview simulates storage. Connect onSave to your own service.',
    'settings_card_demo',
    SettingsCardDemo(),
  ),
  _Entry(
    'Media Toolbar',
    'Group playback controls with an animated clock.',
    'Play, seek and change speed from the popup.',
    'The example clock runs without audio.',
    'media_toolbar_demo',
    MediaToolbarDemo(),
  ),
  _Entry(
    'Checkout Confirmation',
    'Confirm a formatted total with a deliberate slide.',
    'Change quantity, simulate a decline, then slide again.',
    'The demo never charges a payment method. Validate the final amount on your server.',
    'checkout_confirmation_demo',
    CheckoutConfirmationDemo(),
  ),
  _Entry(
    'Gallery Carousel',
    'Browse lazy slides with animated captions.',
    'Swipe, use the step buttons or start playback.',
    'Autoplay starts off. Keep captions useful without motion.',
    'gallery_carousel_demo',
    GalleryCarouselDemo(),
  ),
  _Entry(
    'Carousel',
    'Browse a row or column of slides with peeking neighbours.',
    'Drag, flick or use the step controls; start playback when offered.',
    'Endpoint optics and some source glide springs remain approximated; the block demo starts with autoplay off.',
    'carousel_basic_demo',
    CarouselBasicDemo(),
    sourcePath: 'lib/catalog_variants/carousel_basic_demo.dart',
    variants: [
      _Entry(
        'Carousel · Vertical',
        'Browse slides along the vertical axis.',
        'Swipe up or down inside the preview.',
        'A vertical carousel shares its drag axis with the page.',
        'carousel_vertical_demo',
        CarouselVerticalDemo(),
        sourcePath: 'lib/catalog_variants/carousel_vertical_demo.dart',
      ),
    ],
  ),
  _Entry(
    'Floating Tab Bar',
    'Navigate main app sections with a floating glass bar and moving lens.',
    'Tap, drag or use the arrow keys to move the selection.',
    'The floating bar ships as an editable helper composition in the Gallery; its recipe installs the source plus the public controls it composes.',
    'tab_bar_basic_demo',
    TabBarBasicDemo(),
    sourcePath: 'lib/catalog_variants/tab_bar_basic_demo.dart',
    variants: [
      _Entry(
        'Floating Tab Bar · Lens',
        'Compare frosted and liquid selection lenses.',
        'Press, hold or drag across either bar.',
        'Both bars are controlled and keep their lifts independent.',
        'tab_bar_lens_demo',
        TabBarLensDemo(),
        sourcePath: 'lib/catalog_variants/tab_bar_lens_demo.dart',
      ),
    ],
  ),
];

// Documentation order follows the five library layers so each index heading
// matches a contiguous run of pages and filtered counts stay predictable.
const _categories = [
  'Primitives',
  'Controls',
  'Navigation',
  'Motion',
  'Blocks',
];

const _categoryDescriptions = <String, String>{
  'Primitives': 'Glass foundations and basic actions: buttons, badges, cards and materials.',
  'Controls': 'Inputs, choices, selection, feedback and disclosure controls.',
  'Navigation':
      'Tabs, carousels and anchored overlays for moving through content.',
  'Motion': 'Content motion and page transitions that respect reduced motion.',
  'Blocks': 'Complete editable workflows composed from the controls above.',
};

final _entries =
    [
          'press_demo',
          'surface_demo',
          'badge_demo',
          'card_demo',
          'action_demo',
          'slide_demo',
          'group_demo',
          'slider_demo',
          'range_demo',
          'switch_demo',
          'checkbox_demo',
          'select_demo',
          'search_demo',
          'input_demo',
          'accordion_demo',
          'toast_demo',
          'date_reel_demo',
          'selection_demo',
          'tab_bar_basic_demo',
          'carousel_basic_demo',
          'dropdown_demo',
          'popover_demo',
          'menu_demo',
          'dialog_demo',
          'animated_counter_demo',
          'animated_swap_demo',
          'animated_reveal_demo',
          'animated_lens_demo',
          'optical_page_demo',
          'settings_card_demo',
          'media_toolbar_demo',
          'checkout_confirmation_demo',
          'gallery_carousel_demo',
        ]
        .map((id) => _catalogEntries.singleWhere((entry) => entry.file == id))
        .toList(growable: false);

// The same live entry object drives the preview, source tab and coverage audit.
// Nested Menu → Button group intentionally installs the shared Button group.
// No install command is assembled from the translated/display title.
/// A view of the real documentation routes, including repeated placements.
/// Used by the source/GUI audit; this is not part of the Liquid package API.
Iterable<
  ({
    String family,
    String id,
    String title,
    String source,
    String cliId,
    String command,
    Widget demo,
  })
>
get catalogPreviewInventory sync* {
  for (final page in _entries) {
    for (final entry in [page, ...page.variants]) {
      yield (
        family: page.file,
        id: entry.file,
        title: entry.title,
        source: entry.source,
        cliId: catalogCliItemsBySource[entry.source]!.first,
        command: _cliCommand(entry),
        demo: entry.demo,
      );
    }
  }
}

/// Resolves a documented route to the same detail widget the index opens.
PageRoute<void> catalogArticleRouteFor(String family, String id) {
  final page = _entries.singleWhere((page) => page.file == family);
  final entry = page.file == id
      ? page
      : page.variants.singleWhere((variant) => variant.file == id);
  return _articleRoute(_Detail(entry: entry));
}

// Additional controls for a composed demo are themselves editable. The
// source installer handles shared internals, shaders and package dependencies.
String _cliCommand(_Entry entry) =>
    'droplet add ${catalogCliItemsBySource[entry.source]!.join(' ')}';

// Reference signatures, not acceptance claims. Each detail page documents
// the actual implementation and remaining differences.
const _referenceSignatures = <String, String>{
  'press_demo': 'Swells under the pointer, bends the page behind it.',
  'action_demo': 'The arrow is a droplet: press it and it melts in for good.',
  'selection_demo':
      'The selection travels as a lens that magnifies what it passes.',
  'badge_demo': 'Text flows through the glass; the rim bends each letter.',
  'slide_demo': 'Drag the glass thumb to the end to confirm.',
  'card_demo': 'Holds your content; its rim bends what slides behind.',
  'slider_demo': 'The thumb opens into a wide lens that bends the track and stretches as it moves.',
  'switch_demo':
      'The knob swells into clear glass as it crosses, then settles white.',
  'checkbox_demo': 'Always glass: the mark draws itself beneath a clear cap that swells when pressed.',
  'select_demo': 'The list and its button are one liquid: a neck stretches between them, thins and snaps.',
  'group_demo': 'Several buttons, one body of glass.',
  'dropdown_demo': 'Actions pour out of the control that opens them, a whole button group included.',
  'popover_demo': 'The button unfolds into a small surface, right where it is.',
  'menu_demo': 'The button\'s glass grows into a full menu, on whichever side the menu lies.',
  'search_demo': 'One field, several layers: they bud off as droplets when you wait, and answer together when you type.',
  'input_demo': 'A field whose clear button is a droplet of it: out while there is text, melted in when there is none.',
  'dialog_demo': 'A pane of glass rises over the whole page, which dims and waits behind it.',
  'accordion_demo':
      'A glass pill expands into a card while the others make room.',
  'toast_demo':
      'The page leans in towards one place, and a toast comes up out of it.',
  'date_reel_demo':
      'Flick a wheel of dates: it glides on and lands on an entry.',
  'optical_page_demo': 'A wave of colour crosses the screen, and the next page is there behind it.',
  'carousel_basic_demo':
      'Drag a row of slides: the next one grows into the middle.',
  'tab_bar_basic_demo': 'Drag the selection past either end and the bar stretches after you, then springs back.',
};

/// Live catalog: the tile and the detail page mount the same demo widget.
/// Only near-viewport rows are built; previews have no idle animation loops.
class ComponentCatalog extends StatefulWidget {
  const ComponentCatalog({
    super.key,
    this.onToggleTheme,
    this.diagnosticsBuilder,
  });

  final VoidCallback? onToggleTheme;
  final WidgetBuilder? diagnosticsBuilder;

  @override
  State<ComponentCatalog> createState() => _ComponentCatalogState();
}

/// The introduction is a working example. The same library is reachable
/// by ordinary scrolling, keyboard navigation and the component index.
class _CatalogIntroduction extends StatelessWidget {
  const _CatalogIntroduction({required this.onExplore});
  final Future<void> Function() onExplore;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final colors = CatalogAppearance.of(context);
      final compact = bounds.maxWidth < 540;
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final size = (bounds.maxWidth * (compact ? .121 : .086)).clamp(
        34.0,
        86.0,
      );
      final pad = compact ? 34.0 : 54.0;
      return RepaintBoundary(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: pad),
          child: Column(
            children: [
              Text(
                'Droplets UI  /  Flutter 0.2 preview',
                style: TextStyle(
                  fontFamily: 'Geist Mono',
                  fontSize: 12,
                  height: 1.4,
                  color: colors.secondaryInk,
                ),
              ),
              const SizedBox(height: 18),
              Semantics(
                header: true,
                child: Text(
                  'Glass that feels alive.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: size,
                    fontWeight: FontWeight.w500,
                    color: colors.foreground,
                    letterSpacing: -size * .045,
                    height: 1.04,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Drag, press and explore real Flutter widgets.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Geist',
                  fontSize: compact ? 16 : 19,
                  height: 1.4,
                  letterSpacing: -.25,
                  color: colors.secondaryInk,
                ),
              ),
              const SizedBox(height: 32),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 384),
                child: DropletSlideToConfirm(
                  key: const ValueKey('catalog-explore'),
                  height: compact ? 76 : 92,
                  hint: false,
                  shimmer: false,
                  fill: false,
                  resetAfter: const Duration(milliseconds: 550),
                  onConfirm: onExplore,
                  semanticLabel: 'Slide to explore',
                  child: Text(
                    scale > 1.3 || bounds.maxWidth < 325
                        ? 'Explore'
                        : 'Slide to explore',
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    style: TextStyle(
                      fontFamily: 'Geist',
                      fontSize: compact ? 16 : 19,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _DropletMark extends CustomPainter {
  const _DropletMark(this.color);
  final Color color;

  // Tension Pearl, in the same 96-unit coordinates as web/icons/pearl.svg.
  static final _path = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(80, 37.5)
    ..lineTo(80, 58)
    ..arcToPoint(
      const Offset(48, 26),
      radius: const Radius.circular(32),
      largeArc: true,
    )
    ..cubicTo(62, 26, 63, 37.5, 80, 37.5)
    ..close()
    ..moveTo(60.5, 46)
    ..cubicTo(64.8, 50.3, 62, 63.2, 56, 69.2)
    ..arcToPoint(const Offset(35.5, 48.7), radius: const Radius.circular(14.5))
    ..cubicTo(41.5, 42.7, 56.8, 42.3, 60.5, 46)
    ..close()
    ..moveTo(62, 12.6)
    ..lineTo(80, 6)
    ..lineTo(80, 22)
    ..cubicTo(80, 35, 56.7, 31.4, 62, 12.6)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 96, size.height / 96);
    canvas.drawPath(_path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DropletMark oldDelegate) => oldDelegate.color != color;
}

class _ComponentCatalogState extends State<ComponentCatalog> {
  final _search = TextEditingController();
  final _browser = GlobalKey();

  Future<void> _explore() async {
    final target = _browser.currentContext;
    if (target == null) return;
    await Scrollable.ensureVisible(
      target,
      alignment: .035,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
    );
  }

  String _query = '';
  String? _section;

  void _open(_Entry entry) =>
      Navigator.of(context).push<void>(_articleRoute(_Detail(entry: entry)));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries
        .where(
          (entry) =>
              entry.matches(_query) &&
              (_section == null || entry.category == _section),
        )
        .toList();
    final theme = CatalogAppearance.of(context);
    return CatalogPage(
      header: CatalogChromeHeader(
        toolbarHeight: 64,
        title: _HeaderTitle(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: const Size.square(32),
                painter: _DropletMark(theme.foreground),
              ),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'Component catalog',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Geist',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.45,
                  ),
                ),
              ),
            ],
          ),
          section: 'Components',
          onComponents: null,
        ),
        actions: [
          if (widget.diagnosticsBuilder != null)
            CatalogChromeIconButton(
              tooltip: 'Open diagnostics',
              icon: const Icon(CatalogIcons.science_outlined),
              onPressed: () => Navigator.of(context).push<void>(
                catalogPageRoute<void>(
                  builder: (context) => DropletPageOpticsHost(
                    child: widget.diagnosticsBuilder!(context),
                  ),
                ),
              ),
            ),
          if (widget.onToggleTheme != null)
            CatalogChromeIconButton(
              tooltip:
                  'Cycle light, dark and system theme — current ${CatalogAppearance.of(context).brightness.name}',
              icon: const Icon(CatalogIcons.brightness_6_outlined),
              onPressed: widget.onToggleTheme,
            ),
          CatalogChromeIconButton(
            tooltip: 'Documentation index',
            icon: const Icon(CatalogIcons.menu_book_outlined),
            onPressed: () => showDropletModalBottomSheet<void>(
              context: context,
              material: DropletMaterial.solid(theme.surface),
              routeSettings: const RouteSettings(name: _articleRouteName),
              isScrollControlled: true,
              builder: (sheetContext) => SafeArea(
                child: FractionallySizedBox(
                  heightFactor: .8,
                  child: _CatalogIndex(
                    onSelect: (entry) {
                      Navigator.pop(sheetContext);
                      _open(entry);
                    },
                    onSelectGuide: (title) {
                      Navigator.pop(sheetContext);
                      _openGuide(context, title);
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
          final inset = width > 1160
              ? (width - 1120) / 2
              : width > 800
              ? 36.0
              : 18.0;
          final two =
              width - inset * 2 >= 680 &&
              MediaQuery.textScalerOf(context).scale(16) <= 24;
          final lead = entries.isNotEmpty && entries.first == _entries.first;
          final columns = two ? 2 : 1;
          // Grouped rows keep the five library layers visible even while
          // filtering or searching, without mounting off-screen demos.
          final rows = <Object>[];
          for (var i = 0; i < entries.length;) {
            final category = entries[i].category;
            final group = <_Entry>[];
            while (i < entries.length && entries[i].category == category) {
              group.add(entries[i]);
              i++;
            }
            rows.add(category);
            if (lead && group.isNotEmpty && group.first == _entries.first) {
              rows.add(group.removeAt(0));
            }
            for (var j = 0; j < group.length; j += columns) {
              rows.add(
                group.sublist(
                  j,
                  j + columns < group.length ? j + columns : group.length,
                ),
              );
            }
          }
          final leadEntry = lead ? rows[1] as _Entry : null;
          String? leadHeader;
          if (leadEntry != null) {
            leadHeader = rows.removeAt(0) as String;
            rows.removeAt(0);
          }
          Widget buildRow(Object row) {
            if (row is String) {
              return _CategoryHeading(
                key: ValueKey('catalog-section-$row'),
                category: row,
              );
            }
            final pair = row as List<_Entry>;
            return Padding(
              key: ValueKey(pair.first.file),
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _Tile(
                      key: ValueKey(pair.first.file),
                      entry: pair.first,
                      wide: two && pair.length == 1,
                    ),
                  ),
                  if (two && pair.length > 1) ...[
                    const SizedBox(width: 16),
                    Expanded(
                      child: _Tile(key: ValueKey(pair[1].file), entry: pair[1]),
                    ),
                  ],
                ],
              ),
            );
          }

          final catalog = CustomScrollView(
            key: const ValueKey('catalog-scroll'),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                sliver: SliverToBoxAdapter(
                  child: _CatalogIntroduction(onExplore: _explore),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 0, inset, 16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    key: _browser,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropletTextField(
                        key: const ValueKey('catalog-search'),
                        controller: _search,
                        onChanged: (value) => setState(() => _query = value),
                        // The catalog's clear affordance must stay actionable after a
                        // result page is popped, even when the editor is unfocused.
                        clearable: false,
                        decoration: DropletInputDecoration(
                          hintText: 'Find a component',
                          leading: const Icon(CatalogIcons.search),
                          trailing: _query.isEmpty
                              ? null
                              : CatalogChromeIconButton(
                                  tooltip: 'Clear search',
                                  icon: const Icon(CatalogIcons.close),
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                        ),
                        material: DropletMaterial.solid(theme.surface),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                          side: BorderSide(color: theme.boundary),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        runSpacing: 8,
                        children: [
                          Text(
                            '${entries.length} live ${entries.length == 1 ? 'demonstration' : 'demonstrations'}',
                            key: const ValueKey('catalog-count'),
                            style: TextStyle(
                              fontFamily: 'Geist Mono',
                              fontSize: 12,
                              color: theme.secondaryInk,
                            ),
                          ),
                          Wrap(
                            spacing: 2,
                            runSpacing: 6,
                            children: [
                              for (final group in ['All', ..._categories])
                                DropletActionTarget(
                                  key: ValueKey('catalog-filter-$group'),
                                  selected: (_section ?? 'All') == group,
                                  onPressed: () => setState(
                                    () => _section = group == 'All'
                                        ? null
                                        : group,
                                  ),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(25),
                                      color: (_section ?? 'All') == group
                                          ? theme.foreground
                                          : const Color(0x00000000),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      child: Text(
                                        group,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color: (_section ?? 'All') == group
                                              ? theme.background
                                              : theme.secondaryInk,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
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
              if (leadEntry != null)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(inset, 0, inset, 16),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _CategoryHeading(
                          key: ValueKey('catalog-section-$leadHeader'),
                          category: leadHeader!,
                        ),
                        _Tile(
                          key: ValueKey(leadEntry.file),
                          entry: leadEntry,
                          lead: true,
                        ),
                      ],
                    ),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(inset, 0, inset, 32),
                sliver: entries.length <= 4
                    ? SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [for (final row in rows) buildRow(row)],
                        ),
                      )
                    : SliverList.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, index) => buildRow(rows[index]),
                      ),
              ),
            ],
          );
          return showIndex
              ? Row(
                  children: [
                    SizedBox(width: 231, child: _CatalogIndex(onSelect: _open)),
                    const CatalogRule(vertical: true, extent: 1),
                    Expanded(child: catalog),
                  ],
                )
              : catalog;
        },
      ),
    );
  }
}

class _CatalogIndex extends StatefulWidget {
  const _CatalogIndex({
    required this.onSelect,
    this.onSelectGuide,
    this.current,
    this.compact = false,
  });
  final ValueChanged<_Entry> onSelect;
  final ValueChanged<String>? onSelectGuide;
  final String? current;
  final bool compact;

  @override
  State<_CatalogIndex> createState() => _CatalogIndexState();
}

class _CatalogIndexState extends State<_CatalogIndex> {
  final _controller = ScrollController();
  bool get compact => widget.compact;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _row(BuildContext context, String title, VoidCallback onPressed) {
    final colors = CatalogAppearance.of(context);
    final selected = title == widget.current;
    return Semantics(
      selected: selected,
      child: CatalogChromeButton(
        onPressed: selected ? null : onPressed,
        style:
            catalogActionStyle(
              foregroundColor: selected
                  ? colors.foreground
                  : colors.secondaryInk,
              disabledForegroundColor: colors.foreground,
              disabledBackgroundColor: colors.mutedSurface,
              backgroundColor: selected
                  ? colors.mutedSurface
                  : CatalogAppearance.transparent,
              minimumSize: const Size(double.infinity, 32),

              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              alignment: AlignmentDirectional.centerStart,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
              ),
              textStyle: TextStyle(
                fontSize: 13,
                height: 1.5,
                letterSpacing: 0,
                fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
              ),
            ).copyWith(
              // A pointer left over from navigation must not look like a second
              // selected page. Preserve a distinct keyboard focus/press overlay.
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.focused) ||
                    states.contains(WidgetState.pressed)) {
                  return colors.foreground.withValues(alpha: .10);
                }
                return CatalogAppearance.transparent;
              }),
            ),
        child: Text(title),
      ),
    );
  }

  void _openGuide(BuildContext context, String title) {
    final onSelectGuide = widget.onSelectGuide;
    if (onSelectGuide != null) {
      onSelectGuide(title);
    } else {
      Navigator.of(context).push<void>(catalogGuideRouteFor(title));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      controller: _controller,
      primary: false,
      padding: EdgeInsets.fromLTRB(
        16,
        compact ? 32 : 20,
        compact ? 10 : 16,
        80,
      ),
      children: [
        if (!compact) ...[
          Text('Explore the library', style: CatalogType.titleMedium),
          const SizedBox(height: 16),
        ],
        Padding(
          padding: EdgeInsets.only(left: compact ? 12 : 0),
          child: Text(
            compact ? 'Get started' : 'GET STARTED',
            style: CatalogType.labelSmall.copyWith(
              letterSpacing: compact ? 0 : 1.3,
              fontSize: compact ? 12 : null,
              fontWeight: FontWeight.w500,
              color: CatalogAppearance.of(context).secondaryInk,
            ),
          ),
        ),
        SizedBox(height: compact ? 10 : 8),
        for (final title in catalogReferenceGuides.keys)
          if (compact)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: _row(context, title, () => _openGuide(context, title)),
            )
          else
            CatalogIndexLink(
              title: Text(title),
              trailing: const Icon(CatalogIcons.chevron_right, size: 16),
              onTap: () => _openGuide(context, title),
            ),
        SizedBox(height: compact ? 28 : 8),
        Padding(
          padding: EdgeInsets.only(left: compact ? 12 : 0),
          child: Text(
            compact ? 'Components' : 'COMPONENTS',
            style: CatalogType.labelSmall.copyWith(
              letterSpacing: compact ? 0 : 1.3,
              fontSize: compact ? 12 : null,
              fontWeight: FontWeight.w500,
              color: CatalogAppearance.of(context).secondaryInk,
            ),
          ),
        ),
        for (final category in _categories) ...[
          Padding(
            padding: EdgeInsets.only(
              top: 20,
              bottom: 10,
              left: compact ? 12 : 0,
            ),
            child: Text(
              category,
              style: CatalogType.labelSmall.copyWith(
                color: CatalogAppearance.of(context).secondaryInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final entry in _entries)
            if (entry.category == category)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: _row(context, entry.title, () => widget.onSelect(entry)),
              ),
        ],
      ],
    );
    if (!compact) return list;
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: RawScrollbar(
        controller: _controller,
        thumbVisibility: true,
        thickness: 6,
        radius: const Radius.circular(3),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: list,
        ),
      ),
    );
  }
}

/// A shared article frame with the pinned 248px index, 760px reading measure
/// and responsive outer rails. Keep the actual article and index scrollables
/// independent; there is no screenshot-backed chrome or synthetic route.
class _DocumentationFrame extends StatelessWidget {
  const _DocumentationFrame({required this.article, required this.index});
  final Widget article, index;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final desktop = constraints.maxWidth >= 1024;
      final medium = constraints.maxWidth >= 640;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: Padding(
            // Reserve the pinned desktop page's scrollbar gutter instead of
            // shifting the reading column by half a gutter on Flutter web.
            padding: EdgeInsets.only(
              left: medium ? 24 : 16,
              right: desktop
                  ? 39
                  : medium
                  ? 24
                  : 16,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.symmetric(
                  vertical: BorderSide(
                    color: CatalogAppearance.of(context).boundary,
                  ),
                ),
              ),
              child: Padding(
                padding: EdgeInsets.only(
                  left: desktop
                      ? 1
                      : medium
                      ? 24
                      : 17,
                  right: medium ? 25 : 17,
                ),
                child: Row(
                  children: [
                    if (desktop) ...[
                      SizedBox(width: 248, child: index),
                      const SizedBox(width: 40),
                    ],
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: article,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

// Theme actions are provided above the Navigator by the standalone docs app.
// Embedding the catalog in another app does not create a nonfunctional action.
class CatalogThemeAction extends InheritedWidget {
  const CatalogThemeAction({
    super.key,
    required this.toggle,
    required super.child,
  });
  final VoidCallback toggle;
  static VoidCallback? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CatalogThemeAction>()?.toggle;
  @override
  bool updateShouldNotify(CatalogThemeAction oldWidget) =>
      toggle != oldWidget.toggle;
}

// Name only routes created by this catalog, including the modal index. The
// Components action returns to the original catalog even when embedded in
// another app, rather than assuming that its Navigator's first route is ours.
const _articleRouteName = '/droplets-ui/local-documentation';

/// A bookmarked docs fragment has never contained an article identifier.
/// Open the introduction and emit the current brand even for older bookmarks.
Route<void>? catalogInboundDocsRoute(RouteSettings settings) =>
    switch (settings.name) {
      _articleRouteName ||
      '/liquid-ui/local-documentation' => catalogGuideRouteFor('Introduction'),
      _ => null,
    };

PageRoute<void> _articleRoute(Widget page) => catalogPageRoute<void>(
  settings: const RouteSettings(name: _articleRouteName),
  builder: (context) => PopScope(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _clearArticleNotices(context);
    },
    child: DropletNotificationHost(
      child: DropletPageOpticsHost(
        child: DropletToastScope(
          key: const ValueKey('catalog-copy-toasts'),
          side: DropletToastSide.bottom,
          align: DropletToastAlign.center,
          useOverlay: true,
          child: page,
        ),
      ),
    ),
  ),
);

// Only dismiss notices owned by the exiting documentation route. Do not
// clear another navigator's or enclosing application's queue.
final _articleNotices = <ModalRoute<dynamic>, Set<DropletToastHandle>>{};
void _articleNotice(BuildContext context, String text, {String? detail}) {
  final route = ModalRoute.of(context);
  final handle = DropletToast(
    title: Text(text),
    description: detail == null
        ? null
        : Text(
            detail,
            style: const TextStyle(fontFamily: 'Geist Mono', fontSize: 12),
            softWrap: true,
          ),
  ).showScoped(context);
  if (route == null) return;
  final current = _articleNotices.putIfAbsent(
    route,
    () => <DropletToastHandle>{},
  );
  current.add(handle);
  handle.closed.then((_) {
    current.remove(handle);
    if (current.isEmpty && identical(_articleNotices[route], current)) {
      _articleNotices.remove(route);
    }
  });
}

void _clearArticleNotices(BuildContext context) {
  final route = ModalRoute.of(context);
  final current = _articleNotices.remove(route);
  if (current != null) {
    for (final h in current.toList()) {
      h.close();
    }
  }
}

/// Uses the very same guide route for index, docs menu and coverage checks.
PageRoute<void> catalogGuideRouteFor(String title) {
  if (!catalogReferenceGuides.containsKey(title)) {
    throw ArgumentError.value(title);
  }
  return _articleRoute(_GuidePage(title: title));
}

void _openGuide(BuildContext context, String title) =>
    Navigator.of(context).push<void>(catalogGuideRouteFor(title));

void _returnToCatalog(BuildContext context) {
  _clearArticleNotices(context);
  Navigator.of(context)
      .popUntil((route) => route.settings.name != _articleRouteName);
}

class _HeaderTitle extends StatelessWidget {
  const _HeaderTitle({
    required this.title,
    required this.section,
    required this.onComponents,
  });
  final Widget title;
  final String section;
  final VoidCallback? onComponents;

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    final textStyle = const TextStyle(fontSize: 13, height: 1.5);
    Widget item(String label, VoidCallback? action) => Semantics(
      selected: section == label,
      child: CatalogChromeButton(
        onPressed: action,
        style: catalogActionStyle(
          foregroundColor: section == label
              ? colors.foreground
              : colors.secondaryInk,
          disabledForegroundColor: colors.foreground,
          minimumSize: const Size(0, 34),

          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          textStyle: textStyle.copyWith(
            fontWeight: section == label ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
        child: Text(label),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // The real mobile index exposes every guide and component without
        // crowding the back button, wordmark, theme and index actions.
        if (constraints.maxWidth < 660 ||
            MediaQuery.textScalerOf(context).scale(13) > 17) {
          return title;
        }
        return Stack(
          alignment: Alignment.center,
          children: [
            Align(alignment: AlignmentDirectional.centerStart, child: title),
            DecoratedBox(
              key: const ValueKey('catalog-primary-navigation'),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border.all(color: colors.boundary),
                borderRadius: BorderRadius.circular(28),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x08000000),
                    offset: Offset(0, 2),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      selected: section == 'Docs',
                      child: DropletPopupMenuButton<String>(
                        tooltip: 'Docs',
                        material: DropletMaterial.solid(colors.surface),
                        color: colors.surface,
                        triggerShape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(7),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9),
                        ),
                        onSelected: (guide) => _openGuide(context, guide),
                        itemBuilder: (_) => [
                          for (final guide in catalogReferenceGuides.keys)
                            DropletPopupMenuItem(
                              value: guide,
                              child: Text(guide),
                            ),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Docs',
                                style: textStyle.copyWith(
                                  color: section == 'Docs'
                                      ? colors.foreground
                                      : colors.secondaryInk,
                                  fontWeight: section == 'Docs'
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                CatalogIcons.keyboard_arrow_down,
                                size: 13,
                                color: colors.secondaryInk,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    item('Components', onComponents),
                    item('For AI', () => _openGuide(context, 'For AI agents')),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

CatalogChromeHeader _documentationHeader(
  BuildContext context,
  ValueChanged<_Entry> onSelect, {
  String section = 'Components',
}) {
  final theme = CatalogAppearance.of(context);
  final toggle = CatalogThemeAction.of(context);
  return CatalogChromeHeader(
    toolbarHeight: 64,
    leading: (ModalRoute.of(context)?.canPop ?? false)
        ? Center(
            child: CatalogChromeIconButton(
              tooltip: 'Back',
              icon: const Icon(CatalogIcons.arrow_back),
              onPressed: () => Navigator.maybePop(context),
            ),
          )
        : null,
    title: _HeaderTitle(
      section: section,
      onComponents: () => _returnToCatalog(context),
      title: Text.rich(
        TextSpan(
          text: 'Droplets',
          children: const [
            TextSpan(
              text: ' UI',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        style: const TextStyle(
          fontFamily: 'Geist',
          fontSize: 20,
          letterSpacing: -.8,
          fontWeight: FontWeight.w400,
        ),
      ),
    ),
    actions: [
      if (toggle != null)
        CatalogChromeIconButton(
          tooltip:
              'Cycle light, dark and system theme — current ${theme.brightness.name}',
          onPressed: toggle,
          icon: Icon(
            theme.brightness == Brightness.dark
                ? CatalogIcons.dark_mode_outlined
                : CatalogIcons.light_mode_outlined,
          ),
        ),
      CatalogChromeIconButton(
        tooltip: 'Documentation index',
        icon: const Icon(CatalogIcons.menu_book_outlined),
        onPressed: () => showDropletModalBottomSheet<void>(
          context: context,
          material: DropletMaterial.solid(theme.surface),
          routeSettings: const RouteSettings(name: _articleRouteName),
          isScrollControlled: true,
          builder: (sheetContext) => SafeArea(
            child: FractionallySizedBox(
              heightFactor: .8,
              child: _CatalogIndex(
                onSelect: (entry) {
                  Navigator.pop(sheetContext);
                  onSelect(entry);
                },
                onSelectGuide: (title) {
                  Navigator.pop(sheetContext);
                  _openGuide(context, title);
                },
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 12),
    ],
  );
}

// The guide titles and sections have one source of truth in the audited data.
class _GuidePage extends StatelessWidget {
  const _GuidePage({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final guide = catalogReferenceGuides[title]!;
    void open(_Entry entry) =>
        Navigator.of(context).push<void>(_articleRoute(_Detail(entry: entry)));
    return CatalogPage(
      header: _documentationHeader(
        context,
        open,
        section: title == 'For AI agents' ? 'For AI' : 'Docs',
      ),
      body: _DocumentationFrame(
        index: _CatalogIndex(onSelect: open, current: title, compact: true),
        article: ListView(
          key: const ValueKey('catalog-guide-scroll'),
          padding: EdgeInsets.fromLTRB(
            0,
            MediaQuery.sizeOf(context).width < 768 ? 40 : 56,
            0,
            40,
          ),
          children: [
            Text('Get started', style: CatalogType.labelMedium),
            const SizedBox(height: 12),
            _ArticleTitle(title),
            const SizedBox(height: 12),
            _ArticleLead(guide.description),
            const SizedBox(height: 20),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: CatalogChromeButton.icon(
                style: catalogActionStyle(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                onPressed: () => _copyArticleText(
                  context,
                  _guideMarkdown(title, guide),
                  'Documentation copied',
                ),
                icon: const Icon(CatalogIcons.copy, size: 14),
                label: const Text('Copy page'),
              ),
            ),
            for (final section in guide.sections)
              _ArticleSection(section: section),
          ],
        ),
      ),
    );
  }
}

String _guideMarkdown(String title, CatalogReferenceGuide guide) {
  final buffer = StringBuffer()
    ..writeln('# $title')
    ..writeln('\n${guide.description}\n');
  for (final section in guide.sections) {
    buffer
      ..writeln('## ${section.title}')
      ..writeln('\n${section.body}\n');
    if (section.code case final code?) {
      buffer.writeln('\x60\x60\x60\n$code\n\x60\x60\x60\n');
    }
  }
  return buffer.toString();
}

Future<void> _copyArticleText(
  BuildContext context,
  String content,
  String success, {
  String? detail,
}) async {
  try {
    await Clipboard.setData(ClipboardData(text: content));
    if (context.mounted) {
      _articleNotice(context, success, detail: detail);
    }
  } catch (_) {
    if (context.mounted) {
      _articleNotice(context, 'Could not copy documentation');
    }
  }
}

/// The actual visible title is an independent accessibility heading, not a
/// label attached to navigation or a synthetic measurement marker.
class _ArticleTitle extends StatelessWidget {
  const _ArticleTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Semantics(
      container: true,
      header: true,
      child: Text(
        title,
        style: CatalogType.headlineLarge.copyWith(
          fontFamily: 'Cal Sans',
          fontSize: 40,
          // The bundled variable Cal Sans defaults to 400, visibly lighter
          // than the pinned site's older single-weight display cut.
          fontWeight: FontWeight.w600,
          fontVariations: const [FontVariation('wght', 650)],
          height: 1.05,
          letterSpacing: -.4,
        ),
      ),
    ),
  );
}

class _ArticleLead extends StatelessWidget {
  const _ArticleLead(this.description);
  final String description;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      // Reference max-w-[60ch]; a bounded reading measure, not a forced
      // line break. Mobile and enlarged text wrap naturally.
      constraints: const BoxConstraints(maxWidth: 640),
      child: Text(
        description,
        style: CatalogType.titleMedium.copyWith(
          fontSize: 17,
          letterSpacing: 0,
          fontWeight: FontWeight.w400,
          color: CatalogAppearance.of(context).secondaryInk,
          height: 1.6,
        ),
      ),
    ),
  );
}

class _ArticleHeading extends StatelessWidget {
  const _ArticleHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: CatalogType.titleLarge.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -.35,
      ),
    ),
  );
}

class _ArticleBody extends StatelessWidget {
  const _ArticleBody(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = CatalogAppearance.of(context);
    return Text(
      text,
      style: CatalogType.bodyLarge.copyWith(
        color: theme.secondaryInk,
        height: 1.55,
      ),
    );
  }
}

class _ArticleSection extends StatelessWidget {
  const _ArticleSection({required this.section});
  final CatalogReferenceSection section;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ArticleHeading(section.title),
        const SizedBox(height: 10),
        _ArticleBody(section.body),
        if (section.code case final code?) ...[
          const SizedBox(height: 12),
          _ArticleCode(
            code: code,
            title: section.codeTitle,
            language: section.language,
            copyLabel: 'Copy ${section.title.toLowerCase()}',
          ),
        ],
      ],
    ),
  );
}

// Code examples and instructions are real, selectable text. This is distinct
// from _DemoPreview: its Code tab still displays the bundled live source.
class _ArticleCode extends StatelessWidget {
  const _ArticleCode({
    required this.code,
    required this.title,
    required this.copyLabel,
    this.language = CatalogCodeLanguage.dart,
  });
  final String code, title, copyLabel;
  final CatalogCodeLanguage language;

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.boundary),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: CatalogType.labelMedium.copyWith(
                      fontFamily: 'Geist Mono',
                      color: colors.secondaryInk,
                    ),
                  ),
                ),
                CatalogChromeIconButton(
                  tooltip: copyLabel,
                  onPressed: () => _copyArticleText(
                    context,
                    code,
                    'Copied to clipboard',
                    detail: language == CatalogCodeLanguage.shell ? code : null,
                  ),
                  icon: const Icon(CatalogIcons.copy, size: 16),
                ),
              ],
            ),
          ),
          CatalogRule(extent: 1, color: colors.boundary),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SelectableRegion(
              selectionControls: DropletSelectionControls.instance,
              contextMenuBuilder: (_, region) =>
                  CatalogSelectionMenu(region: region),
              child: CatalogCodeText(code, language: language),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArticleList extends StatelessWidget {
  const _ArticleList(this.items, {this.marker = CatalogIcons.circle});
  final List<String> items;
  final IconData marker;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final item in items)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6, right: 10),
                child: ExcludeSemantics(
                  child: Icon(
                    marker,
                    size: marker == CatalogIcons.circle ? 6 : 14,
                    color: CatalogAppearance.of(context).secondaryInk,
                  ),
                ),
              ),
              Expanded(child: _ArticleBody(item)),
            ],
          ),
        ),
    ],
  );
}

class _ArticleWhen extends StatelessWidget {
  const _ArticleWhen(this.article);
  final CatalogReferenceContent article;

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    Widget column(String title, List<String> items, IconData marker) => Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: CatalogType.titleSmall),
          ),
          const SizedBox(height: 12),
          _ArticleList(items, marker: marker),
        ],
      ),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.boundary),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final use = column('Use it for', article.useFor, CatalogIcons.check);
          final avoid = column('Not for', article.notFor, CatalogIcons.remove);
          return constraints.maxWidth >= 560
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: use),
                      CatalogRule(
                        vertical: true,
                        extent: 1,
                        color: colors.boundary,
                      ),
                      Expanded(child: avoid),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    use,
                    CatalogRule(extent: 1, color: colors.boundary),
                    avoid,
                  ],
                );
        },
      ),
    );
  }
}

class _ArticleProperties extends StatelessWidget {
  const _ArticleProperties(this.properties);
  final List<CatalogReferenceProperty> properties;

  @override
  Widget build(BuildContext context) {
    final theme = CatalogAppearance.of(context);
    final colors = theme;
    final mono = CatalogType.bodyMedium.copyWith(
      fontFamily: 'Geist Mono',
      height: 1.4,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 560;
        Widget name(CatalogReferenceProperty property) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              property.name,
              style: mono.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            _ArticleBody(property.description),
          ],
        );
        Widget type(CatalogReferenceProperty property) =>
            Text(property.type, style: mono.copyWith(color: colors.foreground));
        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: colors.boundary),
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(
                color: colors.panel,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: wide
                      ? Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Text(
                                'Property',
                                style: CatalogType.labelLarge,
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                'Type',
                                style: CatalogType.labelLarge,
                              ),
                            ),
                          ],
                        )
                      : Text('Property / Type', style: CatalogType.labelLarge),
                ),
              ),
              for (final property in properties) ...[
                CatalogRule(extent: 1, color: colors.boundary),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: name(property)),
                            const SizedBox(width: 16),
                            Expanded(flex: 2, child: type(property)),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            name(property),
                            const SizedBox(height: 6),
                            type(property),
                          ],
                        ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _CategoryHeading extends StatelessWidget {
  const _CategoryHeading({super.key, required this.category});
  final String category;

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              category,
              style: CatalogType.titleMedium.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: -.25,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _categoryDescriptions[category] ?? '',
            style: CatalogType.bodyMedium.copyWith(
              color: colors.secondaryInk,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.entry,
    this.lead = false,
    this.wide = false,
  });
  final _Entry entry;
  final bool lead, wide;

  @override
  Widget build(BuildContext context) {
    final theme = CatalogAppearance.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.surface,
        border: Border.all(color: theme.boundary),
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Stage(demo: entry.demo, lead: lead, wide: wide),
          CatalogChromeButton(
            key: ValueKey('catalog-open-${entry.file}'),
            onPressed: () =>
                Navigator.of(context)
                    .push<void>(_articleRoute(_Detail(entry: entry))),
            style: catalogActionStyle(
              foregroundColor: theme.foreground,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 19),
              shape: const RoundedRectangleBorder(),
              alignment: AlignmentDirectional.centerStart,
            ),
            child: Semantics(
              container: true,
              button: true,
              onTap: () =>
                  Navigator.of(context)
                      .push<void>(_articleRoute(_Detail(entry: entry))),
              label: 'Explore ${entry.title}',
              hint: entry.description,
              excludeSemantics: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.title,
                          style: CatalogType.titleMedium.copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -.38,
                          ),
                        ),
                        const SizedBox(height: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 320),
                          child: Text(
                            _referenceSignatures[entry.file] ??
                                entry.description,
                            style: CatalogType.bodyMedium.copyWith(
                              color: theme.secondaryInk,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 24),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.foreground.withValues(alpha: .06),
                    ),
                    child: const Icon(CatalogIcons.arrow_forward, size: 16),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Color _stageColor(BuildContext context) =>
    CatalogAppearance.of(context).brightness == Brightness.dark
    ? const Color(0xFF121315)
    : const Color(0xFFECECEE);

/// Neutral reference stage. Optical sources belong to each live demo, not
/// a decorative catalog-wide gradient or a prerecorded screenshot.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.demo,
    this.lead = false,
    this.wide = false,
    this.detail = false,
  });
  final Widget demo;
  final bool lead, wide, detail;

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 640;
    // The pinned CardBasic is marked data-bleed: its moving source spans
    // the stage, while the vertical insets remain the same as other demos.
    final bleed = demo is CardBasicDemo;
    final height = detail
        ? 340.0
        : lead
        ? (desktop ? 370.0 : 308.0)
        : wide
        ? (desktop ? 370.0 : 320.0)
        : (desktop ? 336.0 : 280.0);
    return LayoutBuilder(
      builder: (context, constraints) => ColoredBox(
        color: _stageColor(context),
        child: Stack(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: height),
              child: Padding(
                padding: detail
                    ? EdgeInsets.symmetric(
                        horizontal: bleed ? 0 : (desktop ? 48 : 24),
                        vertical: desktop ? 48 : 24,
                      )
                    : EdgeInsets.fromLTRB(
                        bleed ? 0 : (desktop ? 24 : 20),
                        desktop ? 28 : 16,
                        bleed ? 0 : (desktop ? 24 : 20),
                        desktop ? 28 : 16,
                      ),
                child: Center(child: CatalogStageActivity(child: demo)),
              ),
            ),
            if (lead && constraints.maxWidth >= 1080)
              const Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(child: _PressInspector()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The reference's wide first-tile inspector is annotation only, never a
/// competing hit target or an optical source.
class _PressInspector extends StatelessWidget {
  const _PressInspector();

  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    Widget note(String text, {required bool right}) {
      final marker = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (right)
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.foreground.withValues(alpha: .35),
              ),
              child: const SizedBox.square(dimension: 5),
            ),
          CustomPaint(
            size: const Size(40, 1),
            painter: _InspectorRule(colors.outline),
          ),
          if (!right)
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.foreground.withValues(alpha: .35),
              ),
              child: const SizedBox.square(dimension: 5),
            ),
        ],
      );
      final label = Text(
        text,
        style: TextStyle(
          color: colors.secondaryInk,
          fontFamily: 'Geist Mono',
          fontSize: 11,
        ),
      );
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: right
            ? [marker, const SizedBox(width: 10), label]
            : [label, const SizedBox(width: 10), marker],
      );
    }

    return Center(
      child: SizedBox(
        width: 1024,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                note('Clear material', right: false),
                const SizedBox(height: 26),
                note('64 px body', right: false),
              ],
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                note('Elastic spring', right: true),
                const SizedBox(height: 26),
                note('Real refraction', right: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InspectorRule extends CustomPainter {
  const _InspectorRule(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 0.0; x < size.width; x += 4) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 2, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_InspectorRule oldDelegate) => oldDelegate.color != color;
}

class _Detail extends StatefulWidget {
  const _Detail({required this.entry});
  final _Entry entry;

  @override
  State<_Detail> createState() => _DetailState();
}

class _DemoPreview extends StatefulWidget {
  const _DemoPreview({super.key, required this.entry, this.primary = false});
  final _Entry entry;
  final bool primary;

  @override
  State<_DemoPreview> createState() => _DemoPreviewState();
}

class _DemoPreviewState extends State<_DemoPreview> {
  AssetBundle? _bundle;
  Future<String>? _source;
  late String _selectedPath;
  final _related = <String>[];
  bool _showCode = false;

  @override
  void initState() {
    super.initState();
    _selectedPath = widget.entry.source;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bundle = DefaultAssetBundle.of(context);
    if (!identical(bundle, _bundle)) {
      _bundle = bundle;
      _source = _showCode ? bundle.loadString(_selectedPath) : null;
    }
  }

  void _show(bool code) {
    setState(() {
      _showCode = code;
      if (code) _source ??= _bundle!.loadString(_selectedPath);
    });
  }

  /// Relative imports from the bundled demo directories are browsable too.
  /// Keep the first view byte-for-byte identical to the selected demo file.
  List<String> _relatedPaths(String source) {
    final paths = <String>[];
    final imports = RegExp(r"""import\s+['"]([^'"]+)['"]""");
    for (final match in imports.allMatches(source)) {
      final relative = match.group(1)!;
      // Bare and relative helper imports are accepted if they resolve to a
      // bundled source directory; package and dart: imports never are.
      if (relative.contains(':')) continue;
      final parts = _selectedPath.split('/')..removeLast();
      var valid = true;
      for (final part in relative.split('/')) {
        if (part == '.' || part.isEmpty) continue;
        if (part == '..') {
          if (parts.isEmpty) {
            valid = false;
            break;
          }
          parts.removeLast();
        } else {
          parts.add(part);
        }
      }
      final path = parts.join('/');
      if (valid &&
          path.endsWith('.dart') &&
          (catalogSupportSources.contains(path) ||
              path.startsWith('lib/catalog_demos/') ||
              path.startsWith('lib/catalog_variants/') ||
              path.startsWith('lib/catalog_remaining_variants/')) &&
          path != widget.entry.source &&
          !paths.contains(path)) {
        paths.add(path);
      }
    }
    return paths;
  }

  void _selectSource(String path, List<String> discovered) {
    setState(() {
      for (final related in discovered) {
        if (!_related.contains(related)) _related.add(related);
      }
      _selectedPath = path;
      _source = _bundle!.loadString(path);
    });
  }

  Future<void> _copy(String source) async {
    try {
      await Clipboard.setData(ClipboardData(text: source));
      if (!mounted) return;
      _articleNotice(context, 'Demo source copied');
    } catch (_) {
      if (!mounted) return;
      _articleNotice(context, 'Clipboard unavailable');
    }
  }

  Widget _codePanel(CatalogAppearance theme) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Demo source', style: CatalogType.titleMedium),
        const SizedBox(height: 8),
        FutureBuilder<String>(
          future: _source,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Text('The bundled demo source is unavailable.');
            }
            // A replaced future can retain the old file until its next frame.
            final source = snapshot.connectionState == ConnectionState.done
                ? snapshot.data
                : null;
            if (source == null) return const DropletLinearProgressIndicator();
            final paths = <String>{
              widget.entry.source,
              ..._related,
              ..._relatedPaths(source),
            }.toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (paths.length > 1)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final path in paths)
                        Semantics(
                          selected: path == _selectedPath,
                          child: CatalogChromeButton(
                            onPressed: () => _selectSource(path, paths),
                            style: catalogActionStyle(
                              minimumSize: const Size(0, 40),
                              backgroundColor: path == _selectedPath
                                  ? theme.mutedSurface
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                            child: Text(path.split('/').last),
                          ),
                        ),
                    ],
                  ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: CatalogChromeButton.icon(
                    onPressed: () => _copy(source),
                    icon: const Icon(CatalogIcons.copy, size: 16),
                    label: const Text('Copy source'),
                  ),
                ),
                // Preserve the exact bundled text and its accessible name.
                // The code view must not replace it with a synthetic preview.
                Semantics(
                  container: true,
                  child: SelectableRegion(
                    selectionControls: DropletSelectionControls.instance,
                    contextMenuBuilder: (_, region) =>
                        CatalogSelectionMenu(region: region),
                    child: CatalogCodeText(
                      source,
                      textKey: ValueKey(
                        widget.primary
                            ? 'catalog-demo-source'
                            : 'catalog-demo-source-${widget.entry.file}',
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
  );

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final theme = CatalogAppearance.of(context);
    final colors = theme;
    Widget tab(bool code, String label) => Semantics(
      selected: _showCode == code,
      child: CatalogChromeButton(
        style: catalogActionStyle(
          minimumSize: const Size(0, 40),
          backgroundColor: _showCode == code ? colors.mutedSurface : null,
          foregroundColor: _showCode == code
              ? colors.foreground
              : colors.secondaryInk,
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        onPressed: () => _show(code),
        child: Text(
          label,
          key: code
              ? ValueKey(
                  widget.primary
                      ? 'catalog-show-code'
                      : 'catalog-show-code-${entry.file}',
                )
              : null,
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: colors.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.boundary),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: colors.surface,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Row(
                children: [
                  tab(false, 'Preview'),
                  const SizedBox(width: 4),
                  tab(true, 'Code'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _selectedPath.split('/').last,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontFamily: 'Geist Mono',
                        fontSize: 11,
                        color: colors.secondaryInk,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
          CatalogRule(extent: 1, thickness: 1, color: colors.boundary),
          Visibility(
            visible: !_showCode,
            maintainState: true,
            // The semantic region has precisely the rendered stage's bounds
            // (not the surrounding card or toolbar). Native child controls
            // remain separate nodes, and Code hides this region entirely.
            child: CatalogStageSemantics(
              child: Semantics(
                key: ValueKey('catalog-live-stage-${entry.file}'),
                container: true,
                explicitChildNodes: true,
                label: 'Live preview: ${entry.source}',
                hint:
                    MediaQuery.disableAnimationsOf(context) ||
                        MediaQuery.accessibleNavigationOf(context)
                    ? 'Reduced motion is active in this preview.'
                    : 'Standard motion is active in this preview.',
                child: _Stage(demo: entry.demo, detail: true),
              ),
            ),
          ),
          if (_showCode) _codePanel(theme),
        ],
      ),
    );
  }
}

/// The exact private registry command is text owned by the docs, with an
/// independent copy control. It wraps at compact widths without truncation.
class _ArticleCliCommand extends StatelessWidget {
  const _ArticleCliCommand({required this.entry});
  final _Entry entry;
  @override
  Widget build(BuildContext context) {
    final colors = CatalogAppearance.of(context);
    final command = _cliCommand(entry);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border.all(color: colors.boundary),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 2, 2, 2),
        child: Row(
          children: [
            Expanded(
              child: SelectableRegion(
                selectionControls: DropletSelectionControls.instance,
                contextMenuBuilder: (_, region) =>
                    CatalogSelectionMenu(region: region),
                child: Text(
                  command,
                  key: ValueKey('catalog-cli-text-${entry.file}'),
                  style: TextStyle(
                    fontFamily: 'Geist Mono',
                    fontSize: 13,
                    color: colors.foreground,
                    height: 1.45,
                  ),
                  softWrap: true,
                ),
              ),
            ),
            CatalogChromeIconButton(
              key: ValueKey('catalog-copy-cli-${entry.file}'),
              tooltip: 'Copy CLI command',
              icon: const Icon(CatalogIcons.copy, size: 16),
              onPressed: () => _copyArticleText(
                context,
                command,
                'CLI command copied',
                detail: command,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Variant routes share their parent page's reference article so every page
// still exposes preview, exact source, install, usage, API and limitations.
CatalogReferenceContent? _articleForEntry(_Entry entry) {
  final direct = catalogReferenceContent[entry.file];
  if (direct != null) return direct;
  for (final page in _catalogEntries) {
    if (page.variants.any((variant) => variant.file == entry.file)) {
      return catalogReferenceContent[page.file];
    }
  }
  return null;
}

class _DetailState extends State<_Detail> {
  final _previewKey = GlobalKey<_DemoPreviewState>();

  void _open(_Entry entry) =>
      Navigator.of(context).push<void>(_articleRoute(_Detail(entry: entry)));

  Future<String> _pageMarkdown() async {
    final entry = widget.entry;
    final article = _articleForEntry(entry);
    final bundle = DefaultAssetBundle.of(context);
    final source = await bundle.loadString(entry.source);
    final page = StringBuffer()
      ..writeln('# ${entry.title}')
      ..writeln('\n${article?.description ?? entry.description}\n')
      ..writeln('## Try it\n\n${entry.behavior}\n');
    page.writeln(
      '## Add editable source\n\n```sh\n${_cliCommand(entry)}\n```\n',
    );
    page.writeln(
      'The CLI prints imports for your app. It installs the editable controls and registers their shaders; the Gallery-only demo layout and artwork are in the Code tab.\n',
    );
    if (article != null) {
      void list(String title, List<String> items) {
        page.writeln('## $title\n');
        for (final item in items) {
          page.writeln('- $item');
        }
        page.writeln();
      }

      list('Use it for', article.useFor);
      list('Not for', article.notFor);
      page
        ..writeln('## Installation\n\n$catalogReferencePackageNote\n')
        ..writeln('```yaml\n$catalogReferenceDependency\n```\n')
        ..writeln('```sh\nflutter pub get\n```\n')
        ..writeln('```dart\n$catalogReferenceInstall\n```\n');
      if (article.usage case final usage?) {
        page.writeln('## Usage\n\n```dart\n$usage\n```\n');
      }
      for (final section in article.notes) {
        page.writeln('## ${section.title}\n\n${section.body}\n');
        if (section.code case final code?) {
          page.writeln('```dart\n$code\n```\n');
        }
      }
      page.writeln('## API reference\n\n${article.apiName}\n');
      for (final property in article.properties) {
        page.writeln(
          '- ${property.name} (${property.type}): ${property.description}',
        );
      }
      page.writeln();
      list('Accessibility', article.accessibility);
    }
    page
      ..writeln('## Dart example\n\n```dart\n$source\n```\n')
      ..writeln('## Current limitations\n\n${entry.limit}\n');
    if (article != null) {
      for (final limitation in article.limitations) {
        page.writeln('- $limitation');
      }
    }
    if (entry.variants.isNotEmpty) page.writeln('\n## Examples\n');
    for (final variant in entry.variants) {
      page.writeln(
        '- ${variant.title}: ${variant.source} — `${_cliCommand(variant)}`',
      );
    }
    return page.toString();
  }

  Future<void> _copyPage() async {
    try {
      final page = await _pageMarkdown();
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: page));
      if (mounted) {
        _articleNotice(context, 'Documentation copied');
      }
    } catch (_) {
      if (mounted) {
        _articleNotice(context, 'Could not copy documentation');
      }
    }
  }

  Future<void> _showMarkdown() async {
    try {
      final page = await _pageMarkdown();
      if (!mounted) return;
      await showDropletDialog<void>(
        context: context,
        builder: (dialogContext) => DropletAlertDialog(
          material: DropletMaterial.solid(
            CatalogAppearance.of(dialogContext).surface,
          ),
          title: Text('${widget.entry.title} · Markdown'),
          content: SizedBox(
            width: 680,
            child: SingleChildScrollView(
              child: SelectableRegion(
                selectionControls: DropletSelectionControls.instance,
                contextMenuBuilder: (context, region) =>
                    CatalogSelectionMenu(region: region),
                child: Text(
                  page,
                  style: const TextStyle(
                    fontFamily: 'Geist Mono',
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ),
          actions: [
            CatalogChromeButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        _articleNotice(context, 'Documentation source unavailable');
      }
    }
  }

  void _showSource() {
    final preview = _previewKey.currentState;
    if (preview == null) return;
    preview._show(true);
    Scrollable.ensureVisible(preview.context, alignment: .05);
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final articleContent = _articleForEntry(entry);
    final theme = CatalogAppearance.of(context);
    final index = _entries.indexOf(entry);
    final previous = index > 0 ? _entries[index - 1] : null;
    final next = index >= 0 && index < _entries.length - 1
        ? _entries[index + 1]
        : null;
    Widget metaAction(IconData icon, String label, VoidCallback action) =>
        CatalogChromeButton.icon(
          onPressed: action,
          style: catalogActionStyle(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          icon: Icon(icon, size: 14),
          label: Text(label),
        );
    Widget pageArrow(String tooltip, IconData icon, VoidCallback action) =>
        CatalogChromeIconButton(
          tooltip: tooltip,
          onPressed: action,
          style: catalogActionStyle(
            minimumSize: const Size(44, 44),
            padding: EdgeInsets.zero,
          ),
          icon: Icon(icon, size: 16),
        );
    return CatalogPage(
      header: _documentationHeader(context, _open),
      body: _DocumentationFrame(
        index: _CatalogIndex(
          onSelect: _open,
          current: entry.title,
          compact: true,
        ),
        article: ListView(
          key: const ValueKey('catalog-detail-scroll'),
          padding: EdgeInsets.fromLTRB(
            0,
            MediaQuery.sizeOf(context).width < 768 ? 40 : 56,
            0,
            40,
          ),
          children: [
            // Keep the metadata actions and their actual preview mounted
            // together, including at large text scales where the preview
            // starts below the initial viewport.
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${entry.category} / Library',
                        style: TextStyle(
                          fontFamily: 'Geist Mono',
                          fontSize: 12,
                          color: theme.secondaryInk,
                        ),
                      ),
                    ),
                    if (previous != null)
                      pageArrow(
                        'Previous: ${previous.title}',
                        CatalogIcons.arrow_back,
                        () => _open(previous),
                      )
                    else if (index == 0)
                      pageArrow(
                        'Previous: For AI agents',
                        CatalogIcons.arrow_back,
                        () => _openGuide(context, 'For AI agents'),
                      ),
                    if (next != null) ...[
                      const SizedBox(width: 6),
                      pageArrow(
                        'Next: ${next.title}',
                        CatalogIcons.arrow_forward,
                        () => _open(next),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                _ArticleTitle(entry.title),
                const SizedBox(height: 12),
                _ArticleLead(articleContent?.description ?? entry.description),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    metaAction(
                      CatalogIcons.copy_outlined,
                      'Copy page',
                      _copyPage,
                    ),
                    metaAction(
                      CatalogIcons.description_outlined,
                      'Markdown',
                      _showMarkdown,
                    ),
                    metaAction(CatalogIcons.code, 'Source', _showSource),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Install editable source',
                  style: CatalogType.labelMedium.copyWith(
                    color: theme.secondaryInk,
                  ),
                ),
                const SizedBox(height: 6),
                _ArticleCliCommand(entry: entry),
                const SizedBox(height: 32),
                // Do not borrow the upstream release number or imply a
                // published Flutter release. The limitations below are live.
                Container(
                  constraints: const BoxConstraints(minHeight: 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: theme.surface,
                    border: Border.all(color: theme.boundary),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Implementation status',
                        style: CatalogType.labelLarge,
                      ),
                      Text(
                        'Development preview',
                        style: CatalogType.labelMedium.copyWith(
                          color: theme.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _DemoPreview(key: _previewKey, entry: entry, primary: true),
              ],
            ),
            if (articleContent != null) ...[
              const SizedBox(height: 20),
              _ArticleWhen(articleContent),
            ],
            const SizedBox(height: 24),
            const _ArticleHeading('Try it'),
            const SizedBox(height: 8),
            _ArticleBody(entry.behavior),
            if (articleContent != null) ...[
              const SizedBox(height: 28),
              const _ArticleHeading('Installation'),
              const SizedBox(height: 10),
              const _ArticleBody(catalogReferencePackageNote),
              const SizedBox(height: 12),
              const _ArticleCode(
                code: catalogReferenceDependency,
                language: CatalogCodeLanguage.yaml,
                title: 'pubspec.yaml',
                copyLabel: 'Copy installation',
              ),
              const SizedBox(height: 12),
              const _ArticleCode(
                code: 'flutter pub get',
                language: CatalogCodeLanguage.shell,
                title: 'Terminal',
                copyLabel: 'Copy pub get command',
              ),
              const SizedBox(height: 12),
              const _ArticleCode(
                code: catalogReferenceInstall,
                title: 'Dart imports',
                copyLabel: 'Copy imports',
              ),
              if (articleContent.usage case final usage?) ...[
                const SizedBox(height: 28),
                const _ArticleHeading('Usage'),
                const SizedBox(height: 10),
                const _ArticleBody(
                  'This short API example assumes the state and callbacks shown. For the exact widget, layout, and artwork displayed above, choose Source on the preview.',
                ),
                const SizedBox(height: 12),
                _ArticleCode(
                  code: usage,
                  title: articleContent.apiName,
                  copyLabel: 'Copy usage',
                ),
              ],
              for (final section in articleContent.notes)
                _ArticleSection(section: section),
            ],
            const SizedBox(height: 28),
            const _ArticleHeading('Current limitations'),
            const SizedBox(height: 8),
            _ArticleBody(entry.limit),
            if (articleContent != null &&
                articleContent.limitations.isNotEmpty) ...[
              const SizedBox(height: 10),
              _ArticleList(articleContent.limitations),
            ],
            if (entry.variants.isNotEmpty) ...[
              const SizedBox(height: 24),
              const _ArticleHeading('Examples'),
              const SizedBox(height: 8),
              for (final variant in entry.variants)
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CatalogIndexLink(
                        key: ValueKey('catalog-variant-${variant.file}'),
                        title: Text(variant.title),
                        subtitle: Text(variant.description),
                        trailing: const Icon(
                          CatalogIcons.open_in_new,
                          size: 16,
                        ),
                        onTap: () => _open(variant),
                      ),
                      // The hero is already live above; don't mount a
                      // duplicate shader/capture for the very same demo.
                      if (variant.source != entry.source &&
                          !(entry.file == 'press_demo' &&
                              variant.file == 'button_clear_demo'))
                        _DemoPreview(
                          key: ValueKey('inline-${variant.file}'),
                          entry: variant,
                        ),
                    ],
                  ),
                ),
            ],
            if (articleContent != null) ...[
              const SizedBox(height: 28),
              const _ArticleHeading('API reference'),
              const SizedBox(height: 10),
              _ArticleBody(articleContent.apiName),
              const SizedBox(height: 12),
              _ArticleProperties(articleContent.properties),
              const SizedBox(height: 28),
              const _ArticleHeading('Accessibility'),
              const SizedBox(height: 10),
              _ArticleList(articleContent.accessibility),
            ],
          ],
        ),
      ),
    );
  }
}
