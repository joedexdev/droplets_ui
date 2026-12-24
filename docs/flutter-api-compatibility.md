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

Use `package:liquidglass_ui/liquidglass_ui.dart` plus the ordinary framework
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
| `LiquidSurface` | ShapeBorder, EdgeInsetsGeometry, child; passive composition | Optical material, renderer, quality, `motion`, `clipBehavior`, `pressLight`, and `reflection`; clip to shape; no required init; crisp `0.3px` foreground hairline when `shape.side != BorderSide.none`. | [Surface](../pkg/liquidglass_ui/test/liquidglass_ui_test.dart) |
| `LiquidCard` | Card: child, margin, ShapeBorder, Clip? clipBehavior | Radial optical card, no implicit padding, optical shadows, `clipBehavior` supported; skips double-rim when explicit hairline is set. | [Card detail](../pkg/liquidglass_ui/example/test/card_basic_bleed_test.dart) |
| `LiquidLens`, `.controlled`, `LiquidLensController` | AnimatedPositioned / animated geometry concept: child, Rect? target | Local spring-driven passive lens, optional `LiquidLensController` via `.controlled`, zero child rebuilds during spring ticks, no implicit input semantics; null hides; foreground normally crisp. | [Morph/lens](../pkg/liquidglass_ui/test/liquid_morph_test.dart) |
| `LiquidGroup`, `.disjoint` | BackdropGroup / InheritedTheme: child, optional material/motion/quality | Ordinary group preserves paint order; disjoint permits shared capture, not general SDF merge. | [Group](../pkg/liquidglass_ui/test/liquid_group_test.dart) |
| `LiquidMergedSurface`, `LiquidCohesionSurface` | Explicit CustomPaint-like geometry composition | Explicit geometry/source descriptors (up to 5 smooth-min shapes) with optional `cursorDirection`/`cursorMix` edge lighting; not automatic descendant registration. | [Group geometry](../pkg/liquidglass_ui/test/liquid_button_group_geometry_test.dart) |
| `LiquidPageOpticsHost`, `LiquidPageOpticsHostState` | Scoped page-level optical Gather/Sweep host (`maybeOf`/`of` with `root: false/true`) | Wraps a viewport or parent container to run GPU Gather ripples and Sweep waves without remounting `child`. | [Page optics](../pkg/liquidglass_ui/test/liquid_page_optics_test.dart) |
| `LiquidTheme`, `LiquidThemeData` | InheritedTheme, copyWith/lerp, LiquidButtonStyle | Liquid material/motion/quality, component button/switch defaults. Appearance separate from capture ownership. | [Theme/controls](../pkg/liquidglass_ui/test/liquid_controls_theme_test.dart), [public contract](../pkg/liquidglass_ui/test/api/public_consumer_contract_test.dart) |
| `LiquidMaterial`, `LiquidOptics`, `LiquidBendMode`, `LiquidLightSpot`, `LiquidPressLight` | Immutable Color and optical parameters | Liquid-only validated optical descriptors, presets/copyWith; not a Flutter Material widget or guarantee of live sampling. | [Surface](../pkg/liquidglass_ui/test/liquidglass_ui_test.dart), [geometry](../pkg/liquidglass_ui/test/liquid_geometry_motion_test.dart) |
| `LiquidMotion`, `LiquidSpringSpec`, `LiquidTempo`, `LiquidQuality` | Animation policy and typed springs | Liquid motion presets/quality enum, not replacement for AnimationController. | [Geometry/motion](../pkg/liquidglass_ui/test/liquid_geometry_motion_test.dart), [adaptive quality](../pkg/liquidglass_ui/test/liquid_adaptive_quality_test.dart) |

## Buttons, forms and selection

| Public API | Native counterpart and preserved arguments/types | Deliberate difference / limitation | Executable coverage |
| --- | --- | --- | --- |
| `LiquidButton`, `LiquidFilledButton` (`.icon`, `.tonal`, `.tonalIcon`), `LiquidOutlinedButton`, `LiquidTextButton` | LiquidActionTarget, LiquidButtonStyle, WidgetStatesController, FocusNode | Widgets gesture and keyboard dispatch under a stable hit region. Elastic pull, light, reflection and bounded scene cohesion. | [Native controls](../pkg/liquidglass_ui/test/liquid_native_controls_test.dart), [public contract](../pkg/liquidglass_ui/test/api/public_consumer_contract_test.dart) |
| `LiquidIconButton` | LiquidButtonStyle, semanticLabel, tooltip, iconSize, isSelected and selectedIcon | State resolution follows the local style and Liquid theme. | [Icon API](../pkg/liquidglass_ui/test/api/advanced_and_icon_api_test.dart) |
| `LiquidSwitch` | Switch: bool value, nullable onChanged, focusNode, autofocus, active/inactive track colors | Controlled tap/drag/keyboard, optical expanding thumb and reference trackHeight; custom behavior, not a Switch subtype. | [Controls/theme](../pkg/liquidglass_ui/test/liquid_controls_theme_test.dart), [Track controls](../pkg/liquidglass_ui/test/liquid_reference_track_controls_test.dart) |
| `LiquidCheckbox` | Checkbox: nullable bool value, tristate, onChanged, focus, WidgetState styling | ToggleableStateMixin provides cycling and actions. A single optical cap owns paint. | [Checkbox cap](../pkg/liquidglass_ui/test/liquid_checkbox_cap_test.dart), [Native controls](../pkg/liquidglass_ui/test/liquid_native_controls_test.dart) |
| `LiquidRadio<T>` | RawRadio<T> under RadioGroup<T>, value/enabled/toggleable, focus/fillColor | No legacy per-radio groupValue/onChanged; native group owns selection. | [Extended controls](../pkg/liquidglass_ui/test/liquid_extended_controls_test.dart) |
| `LiquidSlider` | GestureDetector, focus, shortcuts and adjustable semantics | A controlled value drives the spring and retained optical track. | [Native controls](../pkg/liquidglass_ui/test/liquid_native_controls_test.dart), [Track](../pkg/liquidglass_ui/test/liquid_reference_track_controls_test.dart) |
| `LiquidRangeSlider` | LiquidRangeValues, LiquidRangeLabels, LiquidThumbSelector | Two focus nodes and semantic endpoints. Layout supplies shared track geometry to input and paint. | [Extended controls](../pkg/liquidglass_ui/test/liquid_extended_controls_test.dart), [Range optics](../pkg/liquidglass_ui/test/liquid_range_optics_test.dart) |
| `LiquidSegmentedButton<T>` | LiquidButtonSegment<T>, Set<T> selected, LiquidButtonStyle | Single, multiple and empty selection are controlled by the caller. | [Native controls](../pkg/liquidglass_ui/test/liquid_native_controls_test.dart) |
| `LiquidSlidingSegmentedControl<T>` | CupertinoSlidingSegmentedControl<T>: Map<T, Widget>, groupValue, nullable onValueChanged, disabledChildren | T extends Object; non-const checked constructor; native radio/roving focus and local traveling lens; needs bounded content, no arbitrary live text capture. | [Signature controls](../pkg/liquidglass_ui/test/liquid_signature_controls_test.dart), [clean Cupertino consumer](../experiments/clean_consumer/test/consumer_test.dart) |
| `LiquidTextField`, `LiquidInputErrorPill` | EditableText, LiquidInputDecoration, TextEditingController, FocusNode | IME, selection gestures, feedback pills and clear action. Supporting text stays outside the optical capsule. | [Native controls](../pkg/liquidglass_ui/test/liquid_native_controls_test.dart), [Input geometry](../pkg/liquidglass_ui/test/liquid_input_geometry_test.dart) |
| `LiquidTextFormField` | FormField<String>, validation, reset, save, fieldKey | Controller replacement during build does not dispatch a user edit. | [Extended controls](../pkg/liquidglass_ui/test/liquid_extended_controls_test.dart), [Input geometry](../pkg/liquidglass_ui/test/liquid_input_geometry_test.dart) |
| `LiquidSearchBar` / `.layered` | EditableText and TextSelectionGestureDetectorBuilder with controller, focus, hint and edit/submit callbacks | Ordinary input not a suggestion route; layered typed search items/providers/cancellation and local budding panel are distinct upstream behavior. | [Navigation controls](../pkg/liquidglass_ui/test/liquid_navigation_controls_test.dart), [Layered search](../pkg/liquidglass_ui/test/liquid_layered_search_test.dart) |
| `LiquidSearchAnchor` / `.bar` | LiquidSearchController, LiquidSuggestionsBuilder, RawDialogRoute | A local route owns presentation. Query revisions reject stale results. No view elevation. | [Out-of-order results and disposal](../pkg/liquidglass_ui/test/widgets_search_route_test.dart) |

## Navigation, overlays and feedback

| Public API | Native counterpart and preserved arguments/types | Deliberate difference / limitation | Executable coverage |
| --- | --- | --- | --- |
| `LiquidTabBar`, `.secondary` | LiquidTabs, LiquidTabController, LiquidTabView, PreferredSizeWidget | Text or custom tab children. Selection tracks PageView changes. | [RTL and external ownership](../pkg/liquidglass_ui/test/liquid_extended_controls_test.dart) |
| `LiquidNavigationBar` | LiquidDestination, selectedIndex, onDestinationSelected, LiquidDestinationLabels | SafeArea and reduced-motion aware destination indicators. | [Extended controls](../pkg/liquidglass_ui/test/liquid_extended_controls_test.dart) |
| `LiquidAppBar` | PreferredSizeWidget and NavigationToolbar | Navigator back action, flexible space, system overlay and bottom slots. Provide drawer actions explicitly. | [Extended controls](../pkg/liquidglass_ui/test/liquid_extended_controls_test.dart), [clean consumer](../experiments/clean_consumer/test/consumer_test.dart) |
| `LiquidDropdownMenu<T>` | DropdownMenu<T>: entries, controller, initialSelection, onSelected, filtering/search/focus/keyboard | Extra selectOnly/source; compatible native panels can stretch optically, custom/editable panels keep native behavior. | [Anchored unfold](../pkg/liquidglass_ui/test/liquid_anchored_unfold_test.dart), [Native popup](../pkg/liquidglass_ui/test/liquid_native_popup_unfold_test.dart) |
| `LiquidMenuAnchor` | MenuAnchor: menuChildren, MenuController, childFocusNode, builder, onOpen/Close, alignment/overlay policy | Optical panel; nested native submenus and constrained fallback retained. | [Navigation controls](../pkg/liquidglass_ui/test/liquid_navigation_controls_test.dart), [Anchored unfold](../pkg/liquidglass_ui/test/liquid_anchored_unfold_test.dart) |
| `LiquidPopupMenuButton<T>` | PopupMenuButton<T>: itemBuilder, initialValue, onSelected/onCanceled, native route options | Optical trigger/panel, explicit compatible source and groupBuilder transfer; incompatible custom routes use native presentation. | [Native popup](../pkg/liquidglass_ui/test/liquid_native_popup_unfold_test.dart), [Popup foreground](../pkg/liquidglass_ui/test/liquid_popup_foreground_motion_test.dart) |
| `LiquidPopover` | Nonmodal MenuAnchor-based arbitrary content: builder/content, controller, constraints | Not a modal focus trap; for forms requiring modal behavior use LiquidDialog; bounded content and real route placement. | [Anchored unfold](../pkg/liquidglass_ui/test/liquid_anchored_unfold_test.dart) |
| `LiquidExpansionTile` | Expansible, ExpansibleController and LiquidExpansionAffinity | Retains optional child state and uses a Widgets action header. | [Navigation controls](../pkg/liquidglass_ui/test/liquid_navigation_controls_test.dart) |
| `LiquidDialog`, `LiquidAlertDialog`, `LiquidDialogAction`, `showLiquidDialog<T>` | RawDialogRoute, typed result, captured themes, focus traversal | One optical shadow. Command-period can dismiss a non-barrier-dismissible alert. | [Widgets modal tests](../pkg/liquidglass_ui/test/widgets_modal_test.dart) |
| `LiquidBottomSheet`, `showLiquidModalBottomSheet<T>` | LiquidSheetRoute, drag, safe area, scroll control, typed result | The route owns drag and borrows an optional external controller. | [Overlay tests](../pkg/liquidglass_ui/test/liquid_overlays_test.dart) |
| `LiquidBadge`, `.count`, `.marquee` | Badge: child/label, placement, sizes, count, semanticsLabel | Optional optical badge; marquee is bounded local source, no arbitrary ancestor capture; reduced motion centered text. | [Feedback](../pkg/liquidglass_ui/test/liquid_feedback_controls_test.dart), [Marquee](../pkg/liquidglass_ui/test/liquid_badge_marquee_test.dart) |
| `LiquidLinearProgressIndicator`, `LiquidCircularProgressIndicator` | CustomPainter, AnimationController, numeric progress and loading semantics | Repaints from animation listeners and pauses the internal clock under reduced motion. | [Feedback](../pkg/liquidglass_ui/test/liquid_feedback_controls_test.dart) |
| `LiquidSnackBar`, `LiquidSnackBarAction`, `LiquidSnackBarHandle` | Widgets-only FIFO queue inside `LiquidNotificationHost`; `show(context)`, action, dismiss direction, duration, `closed` reason | No `ScaffoldMessenger` or `toSnackBar`; callers install a host and use Liquid action/behavior/reason types. | [Host and migration](widgets-notifications.md), [queue, routes and dismissal](../pkg/liquidglass_ui/test/widgets_notification_host_test.dart) |
| `LiquidToast`, `LiquidToastScope`, `LiquidToastController`, `LiquidToastHandle`, `LiquidToastRippleTarget` | `show` joins the ordinary Widgets host queue; `showScoped` joins the nearest independent toast stack | Inline or `OverlayPortal` stacks, configurable `rippleTarget` and bounded source-gather. | [Toast scope](../pkg/liquidglass_ui/test/liquid_toast_scope_test.dart), [portal lifetime and geometry](../pkg/liquidglass_ui/test/liquid_toast_overlay_lifetime_test.dart) |

## Signature-specific controls and transitions

| Public API | Native concept / contract | Deliberate difference / limitation | Executable coverage |
| --- | --- | --- | --- |
| `LiquidActionButton`, `LiquidActionSweep` | Async action with Future<void> Function()? and native button interaction | Full hover/press spring swell, elastic pull, smooth-min droplet-to-body neck morph, `300ms` tint morph, contracting pill, mounted duplicate guard, and optional `LiquidActionSweep` driving Gather -> Strike -> Turn -> Wave on `LiquidPageOpticsHost`. | [Async actions](../pkg/liquidglass_ui/test/liquid_async_actions_test.dart), [Action geometry](../pkg/liquidglass_ui/test/liquid_action_geometry_test.dart) |
| `LiquidButtonGroup`, `LiquidButtonGroupItem`, `LiquidButtonGroupSeparator` | Toolbar actions, native focus/keyboard | Explicit group items, direction and roving focus; shared leaf body where source compatible; nested groups distinct, not general LiquidGroup.merge. | [Group geometry](../pkg/liquidglass_ui/test/liquid_button_group_geometry_test.dart), [Signature controls](../pkg/liquidglass_ui/test/liquid_signature_controls_test.dart) |
| `LiquidSlideToConfirm` | Gesture-driven async confirmation, keyboard and semantics activation | Controlled pending/reset/errors, threshold and release by default; fast flick or endpoint confirmation opt-in, not reversible external work. | [Slide endpoint](../pkg/liquidglass_ui/test/liquid_slide_endpoint_test.dart), [Fast flick](../pkg/liquidglass_ui/test/liquid_slide_fast_flick_test.dart) |
| `LiquidAccordion<T>`, `LiquidAccordionItem<T>`, `LiquidAccordionVariant` | Expansion panel-like selection | Typed shared pill/tile accordion behavior, not ExpansionPanelList subtype. | [Accordion](../pkg/liquidglass_ui/test/liquid_accordion_test.dart) |
| `LiquidDateReel`, `LiquidDateReelMode`, `LiquidDateReelField`, `LiquidDateOrder` | Cupertino date picker: controlled DateTime, min/max, minuteInterval/localization | Projected drums, field limits/keyboard/accessibility, flat selection; controlled value rather than initial-only date. LiquidDateOrder defaults to the active intl date pattern. | [Date reel](../pkg/liquidglass_ui/test/liquid_date_reel_test.dart), [Intrinsic layout](../pkg/liquidglass_ui/test/liquid_date_reel_intrinsic_layout_test.dart) |
| `LiquidMorph` | Animation of explicit local geometry/slots | Local morphId and ordered scope; not group-scoped glassId or automatic cross-route identity. | [Morph](../pkg/liquidglass_ui/test/liquid_morph_test.dart) |
| `LiquidGatherTransition`, `LiquidGatherTransitionSource` | Animation<double> | Real controlled reversible explicit-source optical transition; caller owns capture and navigation, 1460ms reference timeline. | [Gather API](../pkg/liquidglass_ui/test/api/gather_transition_test.dart), [native pixels](../pkg/liquidglass_ui/example/integration_test/gather_transition_native_test.dart) |
| `LiquidSweepTransition` / `.optical` | Animation<double> / route transition wrapper | Ordinary constructor is non-distorting fallback; optical constructor uses prepared explicit viewport textures and real wave, caller owns freshness/route/lease. No automatic capture or async turn. | [Sweep transition](../pkg/liquidglass_ui/test/liquid_sweep_transition_test.dart), [optical API](sweep-transition-api.md), [native candidate](../pkg/liquidglass_ui/example/integration_test/sweep_transition_native_test.dart) |
| `LiquidGatherSurface`, `LiquidSweepSurface`, exported PageGather/PageWave fields, frames, controllers and sweep texture descriptors | Explicit texture painter/animation helpers | Real bounded explicit-source rendering, caller-managed source/field/ownership; not automatic live route capture; lower-level research/advanced APIs remain exposed. | [Page optics](../pkg/liquidglass_ui/test/liquid_page_optics_test.dart), [native Gather](../pkg/liquidglass_ui/example/integration_test/page_gather_test.dart), [Sweep prefilter](../pkg/liquidglass_ui/test/liquid_sweep_prefilter_test.dart) |

## Advanced boundary and outstanding API decisions

The existing main entry point still exports several advanced renderer
descriptors for compatibility. Do not remove them silently. The explicit
`advanced.dart` entry point is a narrow set of the same types:
`LiquidScene`, `LiquidSceneController`, `LiquidImageSource`,
`LiquidRenderMode`, `LiquidCapabilities`, `LiquidAdaptiveQuality`,
`LiquidQualityController`, material/optics/quality types and read-only
`LiquidDiagnostics`. See the [advanced contract](flutter-api-compatibility-advanced.md)
and [executable advanced tests](../pkg/liquidglass_ui/test/api/advanced_and_icon_api_test.dart),
[capture planning](../pkg/liquidglass_ui/test/liquid_scene_capture_plan_test.dart)
and [quality policy](../pkg/liquidglass_ui/test/liquid_adaptive_quality_test.dart).
`diagnostics.dart` is separate benchmark instrumentation, not required by
ordinary consumers.

The following PRD interfaces are implemented as additive public APIs:
`LiquidSurface.motion`, `LiquidSurface.clipBehavior`, `LiquidCard.clipBehavior`,
`LiquidFilledButton.tonal`, `LiquidFilledButton.tonalIcon`,
`LiquidTabBar.secondary`, and `LiquidLensController` / `LiquidLens.controlled`.
The following PRD interfaces remain partial or intentionally scoped:
`LiquidGroup.merge` supports real explicitly registered compatible geometry
([contract](liquid-group-merge.md)) plus compatible Flex/Wrap button and search
pairs; automatic arbitrary descendant merging remains scoped.
`LiquidBackdrop` and `LiquidBackdropSource` general freshness/mapping contract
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
