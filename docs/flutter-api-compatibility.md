# Flutter API compatibility

## December 20 control checks (historical)

The [stable hotfix log](https://github.com/flutter/flutter/blob/master/CHANGELOG.md)
lists 3.50.3 with Dart 3.14.3. Local framework 493b58a7f9, engine
9512202666, matched that pair. That batch used 3.50.0 as the CI contract. The December 23 upgrade below supersedes it; the earlier Android and Windows evidence remains tied to its original SDK. Public Widgets exports
include Expansible, RawMenuAnchor, RawTooltip, RadioGroup, RawRadio,
OverlayPortal, ContextMenuController and TextSelectionGestureDetectorBuilder.
Use TickerMode.valuesOf for new animations. The modal paths use
RawDialogRoute, PopupRoute, DisplayFeatureSubScreen and InheritedTheme
capture. Text selection overlay access on EditableTextState is test-only.
The dialog checks the public editing value for active composition instead.

The [Impeller platform guide](https://docs.flutter.dev/perf/impeller)
and [web renderer guide](https://docs.flutter.dev/platform-integration/web/renderers)
describe distinct backends. Keep Flutter GPU experimental and isolated.
A Metal profile cannot validate WebAssembly fallback or Android GPU cost.


## Baseline and import contract

The current project and CI baseline is **Flutter 3.50.4 / Dart 3.14.4**.
Framework `fd84ba6db81a704a5cc59ea539c3ecc244c930b3`, engine
`9cd60c2018612c4602571f959abc20236181c996`. The earlier Linux x64
3.50.2 and Windows/Android 3.50.0 results have not been relabelled.
The interoperable consumer uses extracted Material 1.14.0 and Cupertino
1.1.8. The [Widgets entrypoint](widgets-first.md)
imports neither library. For a developer-oriented overview of all exported symbols and quick
examples, see [public-api.md](public-api.md) and the generated machine contract
in [public-api-snapshot.json](public-api-snapshot.json).

- [Pinned Flutter source](https://github.com/flutter/flutter/tree/fd84ba6db81a704a5cc59ea539c3ecc244c930b3/packages/flutter/lib)
- [Material 1.14.0 API](https://pub.dev/documentation/material_ui/1.14.0/material_ui/)
- [Cupertino 1.1.8 API](https://pub.dev/documentation/cupertino_ui/1.1.8/cupertino_ui/)
- [Flutter framework API](https://api.flutter.dev/)

Use `package:droplets_ui/droplets_ui.dart` plus the ordinary framework
imports for the widgets being composed. In this pinned SDK the former
`package:flutter/material.dart` and `package:flutter/cupertino.dart`
libraries are explicitly deprecated, directing consumers to the extracted
packages. PRD §4.4's legacy import spelling therefore needs an approved
documentation reconciliation; the PRD has not been altered. Do not assume
legacy and extracted Material controller/style types are interchangeable.

This is a compatibility inventory, not a promise of drop-in substitution
for every optional native constructor argument. The counterparts below
identify the relevant native API in the pinned sources above. Properties
listed are representative supported contracts, not an exhaustive signature
snapshot; omitted native arguments are not promised. Liquid widgets use the
shared optical engine and may substitute or suppress conflicting paint, not
the underlying native state/controller/route contract where delegated.

The [independent consumer](../experiments/clean_consumer/README.md) is a
separate package with independent dependency resolution; its
[executable tests](../experiments/clean_consumer/test/consumer_test.dart)
use the main entry point only, const/dot-shorthand and qualified forms,
generic callbacks, native Form/TabBarView/RadioGroup and Cupertino routing.
Its execution/lock creation are pending serial validation. Test links below
identify existing executable fixtures; they do not by themselves assert a
fresh PASS, platform support or fidelity. Consult the exact candidate
acceptance evidence in [PRD gates](prd-gates.md) and [capabilities](capabilities.md).

## Surfaces, grouping and configuration

| Public API | Native concept and retained contract | Deliberate difference / limitation | Executable coverage |
| --- | --- | --- | --- |
| `DropletSurface` | ShapeBorder, EdgeInsetsGeometry, child; passive composition | Optical material, renderer, quality, `motion`, `clipBehavior`, `pressLight`, and `reflection`; clip to shape; no required init; crisp `0.3px` foreground hairline when `shape.side != BorderSide.none`. | [Surface](../pkg/droplets_ui/test/droplets_ui_test.dart) |
| `DropletCard` | Card: child, margin, ShapeBorder, Clip? clipBehavior | Radial optical card, no implicit padding, optical shadows, `clipBehavior` supported; skips double-rim when explicit hairline is set. | [Card detail](../pkg/droplets_ui/example/test/card_basic_bleed_test.dart) |
| `DropletAnimatedLens`, `.controlled`, `DropletLensController` | AnimatedPositioned / animated geometry concept: child, Rect? target | Local spring-driven passive lens, optional `DropletLensController` via `.controlled`, zero child rebuilds during spring ticks, no implicit input semantics; null hides; foreground normally crisp. | [Morph/lens](../pkg/droplets_ui/test/liquid_morph_test.dart) |
| `DropletGroup`, `.disjoint` | BackdropGroup / InheritedTheme: child, optional material/motion/quality | Ordinary group preserves paint order; disjoint permits shared capture, not general SDF merge. | [Group](../pkg/droplets_ui/test/liquid_group_test.dart) |
| `DropletMergedSurface`, `DropletCohesionSurface` | Explicit CustomPaint-like geometry composition | Explicit geometry/source descriptors (up to 5 smooth-min shapes) with optional `cursorDirection`/`cursorMix` edge lighting; not automatic descendant registration. | [Group geometry](../pkg/droplets_ui/test/liquid_button_group_geometry_test.dart) |
| `DropletPageOpticsHost`, `DropletPageOpticsHostState` | Scoped page-level optical Gather/Sweep host (`maybeOf`/`of` with `root: false/true`) | Wraps a viewport or parent container to run GPU Gather ripples and Sweep waves without remounting `child`. | [Page optics](../pkg/droplets_ui/test/liquid_page_optics_test.dart) |
| `DropletTheme`, `DropletThemeData` | InheritedTheme, copyWith/lerp, DropletButtonStyle | Liquid material/motion/quality, component button/switch defaults. Appearance separate from capture ownership. | [Theme/controls](../pkg/droplets_ui/test/liquid_controls_theme_test.dart), [public contract](../pkg/droplets_ui/test/api/public_consumer_contract_test.dart) |
| `DropletMaterial`, `DropletOptics`, `DropletBendMode`, `DropletLightSpot`, `DropletPressLight` | Immutable Color and optical parameters | Liquid-only validated optical descriptors, presets/copyWith; not a Flutter Material widget or guarantee of live sampling. | [Surface](../pkg/droplets_ui/test/droplets_ui_test.dart), [geometry](../pkg/droplets_ui/test/liquid_geometry_motion_test.dart) |
| `DropletMotion`, `DropletSpringSpec`, `DropletTempo`, `DropletQuality` | Animation policy and typed springs | Liquid motion presets/quality enum, not replacement for AnimationController. | [Geometry/motion](../pkg/droplets_ui/test/liquid_geometry_motion_test.dart), [adaptive quality](../pkg/droplets_ui/test/liquid_adaptive_quality_test.dart) |

## Buttons, forms and selection

| Public API | Native counterpart and preserved arguments/types | Deliberate difference / limitation | Executable coverage |
| --- | --- | --- | --- |
| `DropletButton`, `DropletFilledButton` (`.icon`, `.tonal`, `.tonalIcon`), `DropletOutlinedButton`, `DropletTextButton` | DropletActionTarget, DropletButtonStyle, WidgetStatesController, FocusNode | Widgets gesture and keyboard dispatch under a stable hit region. Elastic pull, light, reflection and bounded scene cohesion. | [Native controls](../pkg/droplets_ui/test/liquid_native_controls_test.dart), [public contract](../pkg/droplets_ui/test/api/public_consumer_contract_test.dart) |
| `DropletIconButton` | DropletButtonStyle, semanticLabel, tooltip, iconSize, isSelected and selectedIcon | State resolution follows the local style and Liquid theme. | [Icon API](../pkg/droplets_ui/test/api/advanced_and_icon_api_test.dart) |
| `DropletSwitch` | Switch: bool value, nullable onChanged, focusNode, autofocus, active/inactive track colors | Controlled tap/drag/keyboard, optical expanding thumb and reference trackHeight; custom behavior, not a Switch subtype. | [Controls/theme](../pkg/droplets_ui/test/liquid_controls_theme_test.dart), [Track controls](../pkg/droplets_ui/test/liquid_reference_track_controls_test.dart) |
| `DropletCheckbox` | Checkbox: nullable bool value, tristate, onChanged, focus, WidgetState styling | ToggleableStateMixin provides cycling and actions. A single optical cap owns paint. | [Checkbox cap](../pkg/droplets_ui/test/liquid_checkbox_cap_test.dart), [Native controls](../pkg/droplets_ui/test/liquid_native_controls_test.dart) |
| `DropletRadio<T>` | RawRadio<T> under RadioGroup<T>, value/enabled/toggleable, focus/fillColor | No legacy per-radio groupValue/onChanged; native group owns selection. | [Extended controls](../pkg/droplets_ui/test/liquid_extended_controls_test.dart) |
| `DropletSlider` | GestureDetector, focus, shortcuts and adjustable semantics | A controlled value drives the spring and retained optical track. | [Native controls](../pkg/droplets_ui/test/liquid_native_controls_test.dart), [Track](../pkg/droplets_ui/test/liquid_reference_track_controls_test.dart) |
| `DropletRangeSlider` | DropletRangeValues, DropletRangeLabels, DropletThumbSelector | Two focus nodes and semantic endpoints. Layout supplies shared track geometry to input and paint. | [Extended controls](../pkg/droplets_ui/test/liquid_extended_controls_test.dart), [Range optics](../pkg/droplets_ui/test/liquid_range_optics_test.dart) |
| `DropletSegmentedButton<T>` | DropletButtonSegment<T>, Set<T> selected, DropletButtonStyle | Single, multiple and empty selection are controlled by the caller. | [Native controls](../pkg/droplets_ui/test/liquid_native_controls_test.dart) |
| `DropletSlidingSegmentedControl<T>` | CupertinoSlidingSegmentedControl<T>: Map<T, Widget>, groupValue, nullable onValueChanged, disabledChildren | T extends Object; non-const checked constructor; native radio/roving focus and local traveling lens; needs bounded content, no arbitrary live text capture. | [Signature controls](../pkg/droplets_ui/test/liquid_signature_controls_test.dart), [clean Cupertino consumer](../experiments/clean_consumer/test/consumer_test.dart) |
| `DropletTextField`, `DropletInputErrorPill` | EditableText, DropletInputDecoration, TextEditingController, FocusNode | IME, selection gestures, feedback pills and clear action. Supporting text stays outside the optical capsule. | [Native controls](../pkg/droplets_ui/test/liquid_native_controls_test.dart), [Input geometry](../pkg/droplets_ui/test/liquid_input_geometry_test.dart) |
| `DropletTextFormField` | FormField<String>, validation, reset, save, fieldKey | Controller replacement during build does not dispatch a user edit. | [Extended controls](../pkg/droplets_ui/test/liquid_extended_controls_test.dart), [Input geometry](../pkg/droplets_ui/test/liquid_input_geometry_test.dart) |
| `DropletSearchBar` / `.layered` | EditableText and TextSelectionGestureDetectorBuilder with controller, focus, hint and edit/submit callbacks | Ordinary input not a suggestion route; layered typed search items/providers/cancellation and local budding panel are distinct upstream behavior. | [Navigation controls](../pkg/droplets_ui/test/liquid_navigation_controls_test.dart), [Layered search](../pkg/droplets_ui/test/liquid_layered_search_test.dart) |
| `DropletSearchAnchor` / `.bar` | DropletSearchController, DropletSuggestionsBuilder, RawDialogRoute | A local route owns presentation. Query revisions reject stale results. No view elevation. | [Out-of-order results and disposal](../pkg/droplets_ui/test/widgets_search_route_test.dart) |

## Navigation, overlays and feedback

| Public API | Native counterpart and preserved arguments/types | Deliberate difference / limitation | Executable coverage |
| --- | --- | --- | --- |
| `DropletTabBar`, `.secondary` | DropletTabs, DropletTabController, DropletTabView, PreferredSizeWidget | Text or custom tab children. Selection tracks PageView changes. | [RTL and external ownership](../pkg/droplets_ui/test/liquid_extended_controls_test.dart) |
| `DropletNavigationBar` | DropletDestination, selectedIndex, onDestinationSelected, DropletDestinationLabels | SafeArea and reduced-motion aware destination indicators. | [Extended controls](../pkg/droplets_ui/test/liquid_extended_controls_test.dart) |
| `DropletAppBar` | PreferredSizeWidget and NavigationToolbar | Navigator back action, flexible space, system overlay and bottom slots. Provide drawer actions explicitly. | [Extended controls](../pkg/droplets_ui/test/liquid_extended_controls_test.dart), [clean consumer](../experiments/clean_consumer/test/consumer_test.dart) |
| `DropletDropdownMenu<T>` | DropdownMenu<T>: entries, controller, initialSelection, onSelected, filtering/search/focus/keyboard | Extra selectOnly/source; compatible native panels can stretch optically, custom/editable panels keep native behavior. | [Anchored unfold](../pkg/droplets_ui/test/liquid_anchored_unfold_test.dart), [Native popup](../pkg/droplets_ui/test/liquid_native_popup_unfold_test.dart) |
| `DropletMenuAnchor` | MenuAnchor: menuChildren, MenuController, childFocusNode, builder, onOpen/Close, alignment/overlay policy | Optical panel; nested native submenus and constrained fallback retained. | [Navigation controls](../pkg/droplets_ui/test/liquid_navigation_controls_test.dart), [Anchored unfold](../pkg/droplets_ui/test/liquid_anchored_unfold_test.dart) |
| `DropletPopupMenuButton<T>` | PopupMenuButton<T>: itemBuilder, initialValue, onSelected/onCanceled, native route options | Optical trigger/panel, explicit compatible source and groupBuilder transfer; incompatible custom routes use native presentation. | [Native popup](../pkg/droplets_ui/test/liquid_native_popup_unfold_test.dart), [Popup foreground](../pkg/droplets_ui/test/liquid_popup_foreground_motion_test.dart) |
| `DropletPopover` | Nonmodal MenuAnchor-based arbitrary content: builder/content, controller, constraints | Not a modal focus trap; for forms requiring modal behavior use DropletDialog; bounded content and real route placement. | [Anchored unfold](../pkg/droplets_ui/test/liquid_anchored_unfold_test.dart) |
| `DropletExpansionTile` | Expansible, ExpansibleController and DropletExpansionAffinity | Retains optional child state and uses a Widgets action header. | [Navigation controls](../pkg/droplets_ui/test/liquid_navigation_controls_test.dart) |
| `DropletDialog`, `DropletAlertDialog`, `DropletDialogAction`, `showDropletDialog<T>` | RawDialogRoute, typed result, captured themes, focus traversal | One optical shadow. Command-period can dismiss a non-barrier-dismissible alert. | [Widgets modal tests](../pkg/droplets_ui/test/widgets_modal_test.dart) |
| `DropletBottomSheet`, `showDropletModalBottomSheet<T>` | DropletSheetRoute, drag, safe area, scroll control, typed result | The route owns drag and borrows an optional external controller. | [Overlay tests](../pkg/droplets_ui/test/liquid_overlays_test.dart) |
| `DropletBadge`, `.count`, `.marquee` | Badge: child/label, placement, sizes, count, semanticsLabel | Optional optical badge; marquee is bounded local source, no arbitrary ancestor capture; reduced motion centered text. | [Feedback](../pkg/droplets_ui/test/liquid_feedback_controls_test.dart), [Marquee](../pkg/droplets_ui/test/liquid_badge_marquee_test.dart) |
| `DropletLinearProgressIndicator`, `DropletCircularProgressIndicator` | CustomPainter, AnimationController, numeric progress and loading semantics | Repaints from animation listeners and pauses the internal clock under reduced motion. | [Feedback](../pkg/droplets_ui/test/liquid_feedback_controls_test.dart) |
| `DropletSnackBar`, `DropletSnackBarAction`, `DropletSnackBarHandle` | Widgets-only FIFO queue inside `DropletNotificationHost`; `show(context)`, action, dismiss direction, duration, `closed` reason | No `ScaffoldMessenger` or `toSnackBar`; callers install a host and use Liquid action/behavior/reason types. | [Host and migration](widgets-notifications.md), [queue, routes and dismissal](../pkg/droplets_ui/test/widgets_notification_host_test.dart) |
| `DropletToast`, `DropletToastScope`, `DropletToastController`, `DropletToastHandle`, `DropletToastRippleTarget` | `show` joins the ordinary Widgets host queue; `showScoped` joins the nearest independent toast stack | Inline or `OverlayPortal` stacks, configurable `rippleTarget` and bounded source-gather. | [Toast scope](../pkg/droplets_ui/test/liquid_toast_scope_test.dart), [portal lifetime and geometry](../pkg/droplets_ui/test/liquid_toast_overlay_lifetime_test.dart) |

## Signature-specific controls and transitions

| Public API | Native concept / contract | Deliberate difference / limitation | Executable coverage |
| --- | --- | --- | --- |
| `DropletActionButton`, `DropletActionSweep` | Async action with Future<void> Function()? and native button interaction | Full hover/press spring swell, elastic pull, smooth-min droplet-to-body neck morph, `300ms` tint morph, contracting pill, mounted duplicate guard, and optional `DropletActionSweep` driving Gather -> Strike -> Turn -> Wave on `DropletPageOpticsHost`. | [Async actions](../pkg/droplets_ui/test/liquid_async_actions_test.dart), [Action geometry](../pkg/droplets_ui/test/liquid_action_geometry_test.dart) |
| `DropletButtonGroup`, `DropletButtonGroupItem`, `DropletButtonGroupSeparator` | Toolbar actions, native focus/keyboard | Explicit group items, direction and roving focus; shared leaf body where source compatible; nested groups distinct, not general DropletGroup.merge. | [Group geometry](../pkg/droplets_ui/test/liquid_button_group_geometry_test.dart), [Signature controls](../pkg/droplets_ui/test/liquid_signature_controls_test.dart) |
| `DropletSlideToConfirm` | Gesture-driven async confirmation, keyboard and semantics activation | Controlled pending/reset/errors, threshold and release by default; fast flick or endpoint confirmation opt-in, not reversible external work. | [Slide endpoint](../pkg/droplets_ui/test/liquid_slide_endpoint_test.dart), [Fast flick](../pkg/droplets_ui/test/liquid_slide_fast_flick_test.dart) |
| `DropletAccordion<T>`, `DropletAccordionItem<T>`, `DropletAccordionVariant` | Expansion panel-like selection | Typed shared pill/tile accordion behavior, not ExpansionPanelList subtype. | [Accordion](../pkg/droplets_ui/test/liquid_accordion_test.dart) |
| `DropletDateReel`, `DropletDateReelMode`, `DropletDateReelField`, `DropletDateOrder` | Cupertino date picker: controlled DateTime, min/max, minuteInterval/localization | Projected drums, field limits/keyboard/accessibility, flat selection; controlled value rather than initial-only date. DropletDateOrder defaults to the active intl date pattern. | [Date reel](../pkg/droplets_ui/test/liquid_date_reel_test.dart), [Intrinsic layout](../pkg/droplets_ui/test/liquid_date_reel_intrinsic_layout_test.dart) |
| `DropletAnimatedMorph` | Animation of explicit local geometry/slots | Local morphId and ordered scope; not group-scoped glassId or automatic cross-route identity. | [Morph](../pkg/droplets_ui/test/liquid_morph_test.dart) |
| `DropletAnimatedGather`, `DropletGatherTransitionSource` | Animation<double> | Real controlled reversible explicit-source optical transition; caller owns capture and navigation, 1460ms reference timeline. | [Gather API](../pkg/droplets_ui/test/api/gather_transition_test.dart), [native pixels](../pkg/droplets_ui/example/integration_test/gather_transition_native_test.dart) |
| `DropletAnimatedSweep` / `.optical` | Animation<double> / route transition wrapper | Ordinary constructor is non-distorting fallback; optical constructor uses prepared explicit viewport textures and real wave, caller owns freshness/route/lease. No automatic capture or async turn. | [Sweep transition](../pkg/droplets_ui/test/liquid_sweep_transition_test.dart), [optical API](sweep-transition-api.md), [native candidate](../pkg/droplets_ui/example/integration_test/sweep_transition_native_test.dart) |
| `DropletGatherSurface`, `DropletSweepSurface`, exported PageGather/PageWave fields, frames, controllers and sweep texture descriptors | Explicit texture painter/animation helpers | Real bounded explicit-source rendering, caller-managed source/field/ownership; not automatic live route capture; lower-level research/advanced APIs remain exposed. | [Page optics](../pkg/droplets_ui/test/liquid_page_optics_test.dart), [native Gather](../pkg/droplets_ui/example/integration_test/page_gather_test.dart), [Sweep prefilter](../pkg/droplets_ui/test/liquid_sweep_prefilter_test.dart) |

## Advanced boundary and outstanding API decisions

The existing main entry point still exports several advanced renderer
descriptors for compatibility. Do not remove them silently. The explicit
`advanced.dart` entry point is a narrow set of the same types:
`DropletScene`, `DropletSceneController`, `DropletImageSource`,
`DropletRenderMode`, `DropletCapabilities`, `DropletAdaptiveQuality`,
`DropletQualityController`, material/optics/quality types and read-only
`DropletDiagnostics`. See the [advanced contract](flutter-api-compatibility-advanced.md)
and [executable advanced tests](../pkg/droplets_ui/test/api/advanced_and_icon_api_test.dart),
[capture planning](../pkg/droplets_ui/test/liquid_scene_capture_plan_test.dart)
and [quality policy](../pkg/droplets_ui/test/liquid_adaptive_quality_test.dart).
`diagnostics.dart` is separate benchmark instrumentation, not required by
ordinary consumers.

The following PRD interfaces are implemented as additive public APIs:
`DropletSurface.motion`, `DropletSurface.clipBehavior`, `DropletCard.clipBehavior`,
`DropletFilledButton.tonal`, `DropletFilledButton.tonalIcon`,
`DropletTabBar.secondary`, and `DropletLensController` / `DropletAnimatedLens.controlled`.
The following PRD interfaces remain partial or intentionally scoped:
`DropletGroup.merge` supports real explicitly registered compatible geometry
([contract](liquid-group-merge.md)) plus compatible Flex/Wrap button and search
pairs; automatic arbitrary descendant merging remains scoped.
`DropletBackdrop` and `DropletBackdropSource` general freshness/mapping contract
and complete route optical orchestration remain scoped.
The public diagnostics snapshot is aggregate, not complete per-control
backend/freshness reporting. Missing APIs must be implemented or receive
approved, documented scope decisions, not be called supported.

API-08 still requires an exhaustive, versioned signature/export snapshot,
all normative example/constructor and negative analyzer fixtures, release
governance and CI execution. The clean consumer is a representative
independent fixture, not that entire acceptance matrix. Accessibility,
device/platform and shader performance remain separate gates. For current
limitations and exact runtime evidence, use the candidate reports rather
than inferring acceptance from this inventory.
