# Public API

The published runtime and source CLI are at **0.2.0-dev.3**. This guide describes the Droplet APIs on this branch. The older 0.1 releases use their matching historical documentation.

## Choosing a component

| Goal | Start with | Your app supplies |
| --- | --- | --- |
| Save a draft | `DropletActionButton` | `onPressed`, a label and optional `onCompleted` or `onError` |
| Confirm a purchase | `DropletSlideToConfirm` | `onConfirm` and the confirmation label |
| Draw a custom action | `DropletActionTarget.builder` | A builder that reacts to focus, hover and press state |
| Join actions and passive text | `DropletButtonGroup` | Action items and `DropletButtonGroupText` |
| Move an indicator between controls | `DropletAnimatedLens<T>.follow` | The current value and one `DropletLensTarget<T>` per item |
| Change a number, swap content or expand details | `DropletAnimatedCounter`, `DropletAnimatedSwap`, `DropletAnimatedReveal` | A value, keyed child or visibility flag |
| Build a swipeable gallery | `DropletCarousel.builder` | An item count and a lazy builder. Optionally attach a `DropletCarouselController`. |

Keep business state in the app. A shared `DropletActionController` exposes the current phase as a ValueListenable. Use it to disable related controls during a save. Dispose the controller if you created it. Use `contentBuilder` for a custom progress or result label.

For a complete starting point, install `settings-card`, `checkout-confirmation`, `media-toolbar` or `gallery-carousel` with the published CLI. Add `--example` for a runnable entry point. The [migration guide](migration-0.2.md) includes the setup and callback examples.

## Navigation and selection

Use `DropletTabs(length: ..., child: ...)` above a `DropletTabBar` and
`DropletTabView` to synchronize the strip and pages. Each tab takes a
widget such as `Text('Flights')`. To select pages programmatically use
`DropletTabs.of(context).animateTo(index)`. An explicit `DropletTabController`
belongs to its caller. Pass it to both widgets and dispose it after removal.
Only taps call `onTap`. Listen to the controller to observe swipes too.

Use `DropletButtonSegment` for controlled segmented selection and
`DropletDestination` for the navigation bar. For a two-thumb slider use
`DropletRangeValues`, `DropletRangeLabels` and an optional `thumbSelector`.
The callback receives current values, a proposed value and logical pointer
delta and returns `DropletThumb.start` or `DropletThumb.end`. The caller
still chooses whether to accept each proposal. Pass an explicit leading
widget or drawer action when embedding a DropletAppBar in an external shell.

For fields replace InputDecoration with `DropletInputDecoration`. Use
`leading` and `trailing` for glyph slots. Supporting rows render outside
the optical body. `DropletTextFormField` keeps its FormFieldState key and
uses the controller text at adoption as its reset baseline.


## Current Widgets control contracts

Button variants, action buttons and group items accept `DropletButtonStyle`.
Specify state-dependent sizes, padding, shape, side and foreground directly.
Use `minimumSize` for hit bounds. Material density, tap target, ink and
elevation options no longer participate. `DropletActionTarget` provides
activation without a glass body. `DropletExpansionAffinity` chooses leading
or trailing disclosure. Widgets hosts also have `DropletGroup`, badges,
progress indicators, accordions and slide confirmation.


Use `package:droplets_ui/droplets_ui.dart` for the complete Widgets-only public API.
It re-exports `widgets.dart`; either import provides the same ordinary controls. The generated
[API contract](public-api-snapshot.json) is the complete declaration inventory.
`advanced.dart` exposes lower-level rendering and geometry; `diagnostics.dart`
exposes instrumentation. Internal implementation files are not an application API.

## Flutter Widgets hosts

The [Widgets entrypoint](../pkg/droplets_ui/lib/widgets.dart) includes optics,
scenes, motion, transitions, cards, switch, checkbox, radio, sliding segments,
date reel, lens, editors, error pill, both search bars, buttons, ranges,
navigation, tabs, dialogs and sheets.
The package runtime depends only on Flutter and intl. Material/Cupertino
remain isolated to deliberate interoperability test dependencies, not
production widget implementations. The reviewed export snapshot and
independent Widgets consumer enforce that distinction.

```dart
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/widgets.dart';

Widget email(TextEditingController controller, FocusNode focus) {
  return DropletEditableText(
    hint: const Text('Email'),
    editor: EditableText(
      controller: controller,
      focusNode: focus,
      style: const TextStyle(fontSize: 16, color: Color(0xff161619)),
      cursorColor: const Color(0xff007aff),
      backgroundCursorColor: const Color(0xff888888),
    ),
  );
}
```

Provide bounded width and a Widgets host with an overlay. The caller owns
the controller, focus node, selection controls, keyboard configuration and
context menu. Clearing returns focus and calls the editor's `onChanged`
once. The optional `DropletInputErrorPill.onDismissed` callback releases
reserved layout space after the exit animation.

For a Flutter selection menu, set `selectionControls` to
`DropletSelectionControls.instance` and `contextMenuBuilder` to
`DropletSelectionControls.menu` on the editor. Use a navigator or
`Overlay.wrap` in a standalone Widgets host. The menu uses the operations
offered by `EditableTextState`. The standard clipboard commands use
`WidgetsLocalizations`.

`DropletSearchBar` and `DropletSearchBar.layered` share an `EditableText`
and Flutter selection gestures. Both accept an external controller and
focus node. The plain bar resolves stateful padding, border, text, hint
and overlay properties directly. The layered bar adds provider cancellation,
inline results and keyboard completion. `DropletSearchAnchor.bar` shares a
`DropletSearchController` with a local Widgets suggestions route. Pass a
`suggestionsBuilder` returning rows or a future of rows. Call
`controller.closeView(selectedText)` for a selection and `closeView()`
for cancellation. Selection-only changes reuse the current results. Each
new query invalidates pending results. It cannot stop work already running
inside an external provider. For custom rows use `DropletActionTarget` or
another Widgets control. The route no longer provides a Material ancestor.

`DropletTheme.brightnessOf` reads `DropletBrightness` and otherwise follows
the platform brightness in `MediaQuery`. When an app forces a theme, install
`DropletBrightness(brightness: chosenBrightness, child: child)` above the
navigator. This scope leaves card materials unchanged. Shared button defaults
use `DropletButtonStyle` with `WidgetStateProperty` values.

`DropletDateOrder` selects `mdy`, `dmy`, `ymd` or `ydm`. The date reel
uses the short date pattern and localized names from initialized `intl`
data. It falls back to the language and then US English when unavailable.

## Materials and sources

| API | Contract |
| --- | --- |
| `DropletMaterial.clear` | Refracting edge glass with a translucent tint. |
| `DropletMaterial.frosted` | Frosted edge glass. |
| `DropletMaterial.tinted(color)` | Own-color edge glass with a translucent rim and top lighting. `isTinted` identifies this profile and survives `copyWith` and interpolation. |
| `DropletMaterial.solid(color)` | Opaque/passive rendering without optical capture. |
| `DropletMaterial(tint: ..., blurSigma: ..., optics: ...)` | Explicit generic optical material. A colored generic material remains distinct from own-color glass, even when its numeric tint and blur match. |
| `DropletOptics`, `DropletPressLight`, `DropletLightSpot` | Refraction, dispersion, frost, lighting and supported interaction profiles. Specialized shader selection checks profile compatibility. |
| `DropletSurface` | Passive shaped optical background. Its child retains ordinary Flutter layout, input and semantics. |
| `DropletCohesionSurface.extendShadow` | Constructor option for a tight field. Allows the shadow to paint beyond the output while preserving sampling, layout and hit bounds. Off by default. Ancestor clips still apply. |
| `DropletImageSource` | Caller-owned image and optional pixel region. Retained renderers acquire/release their own image handles. |
| `DropletScene`, `DropletSceneController` | Shared retained background for a local composition; call `invalidate` when its source changes. Leave space for the complete optical sampling envelope. Opt into `regionalCapture: true` for localized glass over frequently updating backgrounds (64-px bucket, 16-px aligned, fail-closed to full-source). |
| `DropletScene.painted` | Share one decorative painter with the background and lenses. The painter’s repaint listenable updates the image and `maxPixels` caps its resolution. |
| `DropletGroup.disjoint` | Share live input between non-overlapping lenses. Use an ordinary group when they can overlap. |
| `DropletPageOpticsHost` | Capture boundary for page Gather/Sweep effects. Choose the boundary deliberately when nesting hosts. |

Source choice matters. An explicit/retained image can provide surroundings
that a live backdrop filter cannot capture independently. Unsupported paths
may fall back. A visible translucent fill does not establish optical parity.
High contrast and reduced motion deliberately change presentation.

## Composition and identity

`DropletScene.buttonCohesion` defaults to true. Put two to five compatible
capsule buttons in a centered Row with `spacing: 2` to see a bridge.
At normal sizes a gap of 6 logical pixels separates them. See the
[constraints and example](liquid-group-merge.md#default-button-attraction).
Use `DropletRenderDiagnostics.joinedBodiesOf(context)` after paint inside
the row to check how many independent bodies the optical union replaced.

`DropletGroup` and `DropletGroup.merge` coordinate bounded local compositions.
[Group contracts](liquid-group-merge.md) distinguish explicit registrations,
compatible retained controls, dragging and optical `glassId` identity.
Native foreground identity and optical identity are separate.

`DropletAnimatedLens`, `DropletAnimatedLens.controlled` and `DropletLensController` provide a
traveling lens over caller-owned content. Read `DropletAnimatedLens.isTravelingOf(context)`
inside the child to switch foreground contrast during travel or a held press.
It tracks phase changes and returns false outside a lens or with motion
disabled. With an optional resting color the highlight fades back as the
swollen lens closes. See the [billing tabs](../pkg/droplets_ui/example/lib/catalog_variants/tabs_custom_demo.dart).

`DropletCohesionSurface` accepts an optional `rim` such as
`const BorderSide(color: Color(0xC9FFFFFF), width: 0.3)`. The line follows
the inside of the merged optical field in logical pixels. Its default is
`BorderSide.none`. Zero width disables it. Stroke alignment is fixed.
The flat fallback omits the line.

`DropletCard` supplies the reference
radial card profile unless its material is explicitly overridden or inherited.

## Modal routes

`showDropletDialog<T>` pushes a Widgets RawDialogRoute with captured themes,
closed-loop traversal by default and the reference scale and scrim timings.
Use `DropletDialogAction` for quiet, destructive and solid roles. An external
control that requires its own design system host must supply it. The old
elevation, surface tint and shadow parameters are gone. The pane paints
one shaped shadow. A solid or high-contrast pane skips it.

`showDropletModalBottomSheet<T>` uses a `DropletSheetRoute<T>`. Its default
height limit is 9/16 of the available height. Use `isScrollControlled` for
taller content. Account for the keyboard in the builder. A supplied
transition controller remains caller-owned. Supply translated barrier
and action labels through `DropletOverlayLabels` above a trigger, or set
`barrierLabel` on a particular route.

## Controls

| Family | Main public widgets |
| --- | --- |
| Buttons | `DropletButton`, `DropletFilledButton`, `DropletOutlinedButton`, `DropletTextButton`, `DropletIconButton` |
| Async action | `DropletActionButton`, `DropletActionSweep` |
| Toolbar | `DropletButtonGroup`, `DropletButtonGroupItem`, `DropletButtonGroupSeparator` |
| Confirmation | `DropletSlideToConfirm` |
| Selection | `DropletSwitch`, `DropletCheckbox`, `DropletRadio`, `DropletSlider`, `DropletRangeSlider`, `DropletSegmentedButton`, `DropletSlidingSegmentedControl` |
| Editing | `DropletEditableText`, `DropletTextField`, `DropletTextFormField`, `DropletInputErrorPill`, `DropletSearchBar`, `DropletSearchAnchor` |
| Navigation | `DropletTabs`, `DropletTabController`, `DropletTabView`, `DropletTabBar`, `DropletNavigationBar`, `DropletAppBar` |
| Date/time | `DropletDateReel`, `DropletDateReelMode`, `DropletDateReelField` |
| Popups | `DropletDropdownMenu`, `DropletPopupMenuButton`, `DropletMenuAnchor`, `DropletPopover` |
| Dialogs | `DropletDialog`, `DropletAlertDialog`, `DropletDialogAction`, `showDropletDialog` |
| Sheets/expansion | `DropletBottomSheet`, `showDropletModalBottomSheet`, `DropletExpansionTile`, `DropletAccordion`, `DropletAccordionItem` |
| Notifications | `DropletToast`, `DropletToastScope`, `DropletToastController`, `DropletToastHandle`, `showDropletToast`, `DropletSnackBar`, `DropletBadge` |
| Progress | `DropletLinearProgressIndicator`, `DropletCircularProgressIndicator` |

The catalog contains runnable examples and their exact Dart sources. Native
Flutter controls own focus, keyboard, selection, editing and accessibility;
optical geometry can move while the original input bounds stay fixed.

## Theme, motion and cost

`DropletThemeData` carries `material`, `motion`, `quality` and per-control
overrides. Construct it directly or use `copyWith`/`lerp`; install it with
`DropletTheme`. `DropletMotion` presets include `elastic`, `standard`, `quick`
and `none`. `DropletSpringSpec` controls spring frequency and damping.

Explicit `DropletQuality` choices bypass `DropletAdaptiveQuality`. Unscoped
`auto` resolves to high quality. Use a single `DropletQualityController`
per adaptive view. Set `shedEffectsFirst: true` on the controller to reduce
reflection, press lighting and multi-tap frost before dropping a tier.
The `effectReduction` getter exposes the active stage from 0 to 3.
Set `followDisplayRefreshRate: true` on the scope to retarget the frame
budget across displays, or call `controller.updateRefreshRate(hz)` for a
custom target. Dispose the controller with its owner. See the
[portable scene guide](scene-performance.md) for examples,
measurements and resource limits.

Share scenes where appropriate, precache the actual material/profile, and
avoid recapturing a static background for each member. The optional
`droplets_ui_gpu` package remains separate from the baseline package and web.
Platform and release acceptance are tracked in [STATUS](STATUS.md), rather
than inferred from a constructor or a successful fallback render.


## A composition that owns its lens physics

Use the ordinary animated lens or controlled tabs for built-in motion. A composition that already computes its own springs can pass paired external geometry to avoid filtering the same trajectory twice:

```dart
Widget drivenLens({
  required Rect restingRect,
  required Rect animatedRect,
  required double openAmount,
  required Widget child,
}) => DropletAnimatedLens<void>(
  target: restingRect,
  externalRect: animatedRect,
  externalOpen: openAmount,
  child: child,
);
```

Supply externalRect and externalOpen together. Rectangles must be finite and nonempty; the open amount must be finite. The supplied geometry is painted directly, and the internal lens ticker stops. When motion is disabled, TickerMode is off, or snap is requested, the canonical target supplies the resting geometry. Removing the external pair restores the internal animation state cleanly. The floating-bar editable recipe demonstrates this composition with a single source-derived spring system.

The latest source, pixel, lifecycle and platform audit reports live in docs/reviews and docs/measurements. The 100× performance target remains unproven; native frame time and browser rAF are separate measurements.


DropletEditableText supplies enabled text-editor semantics, including when an outer Semantics supplies its label. Keep readOnly on the caller-owned EditableText. For a disabled field, use DropletTextField(enabled: false). Raw EditableText compositions on Flutter Web must explicitly supply Semantics(enabled: true) to expose an enabled native textbox; Select Search demonstrates this case. Avoid a redundant enabled flag on the outer label around DropletEditableText, which can prevent the label and editor semantics from merging.
