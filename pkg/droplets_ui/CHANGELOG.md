## 0.2.0-dev.5

- Reduce repeated work in layered search, fixed-width dropdowns and closed menus. Replace changed search lists instead of mutating them during a request.
- Schedule notification expiration at the next deadline and avoid idle search animation work.
- Restore action outlines, glass reflections on disabled controls and dropdown panel alignment. Correct right-to-left slider input and ignore extra contacts.
- Release captured images when a page transition fails. Improve keyboard handling and motion feedback.

## 0.2.0-dev.4

- Match Slide-to-confirm hybrid resting optics and continuous face-to-lens transition.
- Match floating-tab selected ink and magnified foreground while reusing static control, shadow and text work.
- Improve Carousel motion and edge composition with source-derived behavior.

## 0.2.0-dev.3

- Correct enabled text-editor semantics and verify Input typing and Select Search filtering through real browser inputs.

## 0.2.0-dev.2

- Match floating-bar flex and settling to one authoritative spring system, with correct release grace, TickerMode and validated external lens geometry.
- Preserve blur sharing across cloned sources and high-contrast fallback; avoid regional-demand work for full-scene capture.
- Audit all 33 Gallery pages, 92 placements, 71 editable sources and shader recipes; preserve article docs on variant routes.
- Strengthen real Wasm/worker deployment attestation, benchmark contention and interaction coverage gates, and native profiling tools.
- Add optical resource, source ownership, Widgets selection-menu and page-host contract regression coverage.
## 0.2.0-dev.1

Development prerelease for Flutter 3.50.4 / Dart 3.14.4. Breaking rename from the 0.1 `Liquid*` API; no deprecated aliases are kept.

### Breaking changes

- Public controls, materials, helpers, diagnostics and animations use the `Droplet*` naming: `DropletButton`, `DropletCard`, `DropletSurface`, `DropletScene`, `DropletGroup`, `DropletTheme`, `DropletMaterial`, `showDropletDialog` and the rest of the 166-entry rename map (157 types, 4 show helpers and 5 optional GPU exports) in the 0.2 migration guide. The 0.1 `Liquid*` packages remain available for existing apps.
- `DropletCard` now defaults to a brightness-aware frosted face. Its explicit radial preset is `DropletCard.liquidMaterial(brightness)` (renamed from `LiquidCard.referenceMaterial`), and the constructor takes `material:` for overrides.
- Motion helpers carry explicit `Animated` names: `DropletAnimatedSwap`, `DropletAnimatedCounter`, `DropletAnimatedReveal`, `DropletAnimatedLens<T>`, `DropletAnimatedMorph`, `DropletAnimatedSweep` and `DropletAnimatedGather` (formerly `LiquidLens`, `LiquidMorph`, `LiquidSweepTransition` and `LiquidGatherTransition`).
- Source installation paths moved from `lib/ui/liquid/` to `lib/ui/droplet/` with the `droplet` executable; see the companion `droplets_ui_cli` package and `droplet migrate`.

### Added and changed

- Action APIs: `onPressed` / `onConfirm` return a `Future`; `DropletActionButton`, `DropletSlideToConfirm` and the blocks report `onStarted`, `onCompleted` and `onError(error, stackTrace)`, accept `contentBuilder` for custom phase content, and can share an external `DropletActionController` for coordinated disabled state. `resetKey` reloads when the underlying record changes.
- Button presets and styling: `DropletButton` `size` / `variant`, `DropletButton.styleFrom`, `DropletButtonGroup`, `DropletActionTarget` / `.builder`, and the `.tonal` / `.tonalIcon` button variants.
- Composable blocks: `DropletSettingsCard`, `DropletMediaToolbar`, `DropletCheckoutConfirmation` and `DropletGalleryCarousel`; the gallery carousel accepts a logical `DropletCarouselController` and optional autoplay.
- Shared optics: `DropletGroup.disjoint` shares live input across non-overlapping lenses. `DropletScene.painted` paints a decorative scene once; opt into `regionalCapture` for localized glass over a changing widget background. Bounded blur reuse, refresh-aware adaptive quality, and reduced unnecessary button and segmented-control animation work.
- Includes the icon-button label-size continuity from 0.1.0-dev.2.

## 0.1.0-dev.2

- Smooth the intrinsic label size when icon-button text changes (for example Play/Pause), eliminating the one-frame jump in the optical body and icon position. Existing press and hover springs, content reveal, reduced-motion behavior and public APIs remain intact.

## 0.1.0-dev.1

- Owner-approved rename to droplets_ui; Widgets-first controls and calibrated runtime-shader optics, unchanged public class APIs.
- Source installer package is separate; Gallery and optional GPU package remain outside the public runtime payload.
- Experimental development preview: physical-platform, sustained performance and distribution gates remain open.

## 0.0.1 (unreleased development)

- Portable glass surfaces, typed materials, quality policies, shape geometry,
  spring motion, explicit-image sources and supported live backdrop rendering.
- Native control catalog, controlled focus and semantics, reduced-motion and
  high-contrast paths, and bounded explicit and automatic cohesion.
- Scoped retained scenes and backdrop acquisition with declared generation,
  input coverage, mapping, ownership and freshness contracts.
- Documentation gallery, source-code examples, reference comparisons,
  native pixel fixtures and sustained benchmark tooling.
- Dependency and bundled asset custody, independently exercised consumer/API
  tooling, and platform-specific acceptance gates.

The earlier 0.0.1 development version was not published or RC1-accepted. See the repository
acceptance tracker for exact tested source identities, failures, platform limits,
and outstanding optical, motion, performance and distribution gates.
