# Foundation rendering audit — 2026-12-30

Scope: foundation runtime performance review and safe lease/work reductions in
`pkg/droplets_ui/lib/src/foundation/droplet_surface.dart`,
`droplet_prefilter.dart`, `droplet_scene.dart`,
`droplet_cohesion_surface.dart` and `droplet_cohesion_painter.dart`.
No shader generator, shader source, ABI, pubspec, registry or public API
snapshot change was required. Existing source pin/reference `64e81488` and
peer/root worktree changes were left untouched.

## Evidence read (existing, 2026-12-29)

- `docs/measurements/gamma-prefilter-2026-12-29.md`: one gamma-keyed cached
  blur per static image + sigma/gamma; surface interior is one blurred read,
  rim spill is 3–4 reads; legacy gamma 1 path unchanged.
- `docs/measurements/popup-prefilter-2026-12-29.md`: opt-in cohesion popup
  cached blur; legacy cohesion kernel byte-identical; fixture errors
  mean 2.08/2.29, p95 5, max 10/11 of 255; shared refcount, idle, geometry
  reuse and fallback covered.
- `docs/measurements/browser-final-2026-12-29.md`: published Wasm/CanvasKit
  interaction CPU and passive CPU; rAF is pacing, process CPU is not widget
  attribution; no universal speedup supported.
- `docs/measurements/phone-components-2026-12-29.md`: physical Android
  profile before popup cache; idle states produced 0 frames; Select open/selection
  dominate raster p95 (24.68/20.16 ms); popup-cache post-change phone run
  unavailable (device disconnected).
- `docs/reviews/face-optics-fixes-2026-12-29.md` and
  `docs/reviews/face-optics-independent-2026-12-29.md`: independent review
  F1–F8 dispositions including prefiltered `faceAround` single blurred read,
  gamma prefilter wiring, alpha/gamma guards and spill factor.

## Changes made (2 safe fixes)

### 1. Default full-source scene no longer builds regional demands per paint

- `droplet_scene.dart`: `_SceneScope.registry` is exposed only when the scene
  is non-painted and regional capture is enabled (`_regionalEnabled`).
- `droplet_surface.dart` (`_RenderScenePaint._sourceRegionImpl`): only creates
  `SceneCaptureDemand` (and evaluates `localReach`, which includes range checks,
  `log`/`pow` and map reporting) when a registry exists or the frame is
  already regional.

Derived work removed: for default full-source scenes
(`DropletScene.regionalCapture == false`, the production default), every
painted scene surface previously allocated a `SceneCaptureDemand`, evaluated
`localReach`, and wrote to `_surfaceDemands` on every paint (including
scrolling/translation) even though the registry is never consulted for full
capture. The new path skips that entirely. No capture, shader, ABI or pixel
path changed. When regional capture is toggled on, `_SceneScope` updates,
surfaces attach/repaint, demands are reported and existing fail-closed
coverage/legacy rules are preserved.

Regression test: `test/foundation_rendering_regression_test.dart` verifies
translated full-source scene surfaces keep the retained capture with zero new
captures, and enabling `regionalCapture` with a legacy `DropletSceneFrame.maybeOf`
consumer still rebuilds, fails closed to full-stage capture and publishes.
Existing regional tests (bucket reuse, fail-closed cases, toggle, painted scene)
also pass.

### 2. Cohesion prefiltered blur lease: clone-safe reuse and high-contrast release

- `droplet_cohesion_surface.dart`:
  - A source image that is a clone of the retained source image is treated as
    the same source: no blur lease release/reallocation and no duplicate cached
    blur. The retained source image and source-key identity are kept for shared
    sibling acquisition.
  - Entering high-contrast builds releases the cached blur lease and removes
    the retained image from `SharedExplicitBlur` (last-user disposal); returning
    to normal contrast reacquires it.

Derived work removed: a clone-equivalent source update previously released the
shared blur and allocated a duplicate prefilter image on the next build (and
broke sibling sharing); high contrast previously kept the blur image alive even
though only the tint fallback paints. Pixel/law/budgets are unchanged.

Regression test (real production shaders, actual `ui.Image` allocation/lease
observation and RGBA pixels): clone source update allocates 0 new blur images,
reuses the exact blur handle, and renders pixel-identical RGBA; high contrast
paints tint only and disposes the blur image; toggling back reacquires one blur
and renders pixel-identical RGBA to the initial frame.

## Test results run in this pass

Commands from `pkg/droplets_ui` with Flutter 3.50.4
(`/Users/youssefdawoud/Documents/work/flutter/bin/flutter`):

- `dart format` on touched Dart files: clean.
- `dart analyze lib/src/foundation/droplet_scene.dart lib/src/foundation/droplet_surface.dart lib/src/foundation/droplet_cohesion_surface.dart test/foundation_rendering_regression_test.dart`: no issues.
- `flutter test test/foundation_rendering_regression_test.dart`: 2 passed.
- `flutter test test/cohesion_prefilter_test.dart test/liquid_scene_regional_capture_test.dart test/liquid_scene_neighbor_batch_test.dart test/liquid_scene_prefilter_lru_test.dart test/liquid_scene_prefilter_budget_test.dart test/liquid_explicit_fast_bind_test.dart test/liquid_live_fallback_cache_test.dart test/liquid_anchored_unfold_test.dart`: 33 passed.
- `flutter test test/liquid_shared_explicit_blur_test.dart test/liquid_scene_capture_plan_test.dart test/api/liquid_scene_freshness_test.dart test/droplet_gamma_prefilter_test.dart test/liquid_diagnostics_test.dart test/liquid_controls_performance_test.dart`: 29 passed.
- Total focused tests run here: 62 passed (2 new regression tests + 60 existing focused tests across cohesion, scene capture/regional/freshness, shared blur, prefilter LRU/budget/gamma, explicit fast-bind, live fallback, anchored unfold, diagnostics, controls performance).

No full public/private test suite, browser benchmark, Wasm build or physical
phone measurement was run in this sub-agent pass. No numeric speedup is claimed;
the two changes are derived work/lease reductions plus deterministic count and
pixel tests. Final wall-clock verification belongs to root.

## Foundation & public widgets not covered by Helium (inventory)

Helium owns controls/demo animations and root owns tools/Gallery/verification.
The following foundation/public surfaces are outside that partition and were
inventoried here (deep code review focused on the assigned runtime files;
boundary notes from the other foundation files):

- Public foundation widgets/exports (`lib/widgets.dart`, `lib/advanced.dart`,
  `lib/diagnostics.dart`): `DropletCard`, `DropletSurface`, `DropletScene`,
  `DropletScene.painted`, `DropletSceneController`, `DropletImageSource`,
  `DropletBackdrop*`, `DropletGroup`, `DropletGroup.disjoint`,
  `DropletGroup.merge`, `DropletCohesionSurface`, `DropletMergedSurface`,
  `DropletMorph`, `DropletSweepSurface`/textures/transition,
  `DropletGatherSurface`/transition, page optics/host/controllers,
  `DropletAdaptiveQuality`/`DropletQualityController`, `DropletMaterial`/`DropletOptics`/`DropletFaceProfile`,
  `DropletTheme`, `DropletMotion`, `DropletDiagnostics`/`DropletRenderDiagnostics`.
- Public blocks not owned by controls work: `DropletSettingsCard`,
  `DropletMediaToolbar`, `DropletCheckoutConfirmation`,
  `DropletGalleryCarousel`.
- Internal foundation runtime helpers: `droplet_prefilter.dart` (shared gamma
  blur lease/cache), `droplet_shader_programs.dart` (program cache),
  `droplet_scene_capture_plan.dart` / `droplet_scene_regional_capture.dart`
  (allocation/regional planning), `droplet_auto_merge.dart` (automatic button
  cohesion renderer using `DropletCohesionPainter`),
  `droplet_group_merge.dart`, `droplet_backdrop_scope.dart`,
  `droplet_anchored_unfold_geometry.dart`, `droplet_source.dart`,
  `droplet_diagnostics.dart` / `droplet_public_diagnostics.dart`.

No public widget was added, removed, renamed or version-bumped.

## Remaining risks / deliberately not changed

- **No new timings:** browser/Wasm CPU, frame pacing and phone raster timing
  were not re-measured here. The existing 2026-12-29 numbers remain the only
  measured baselines; root must run the final clean benchmark after freeze.
- **Scene per-frame bind cost:** `_RenderScenePaint` and `_ExplicitPainter` still
  re-bind static uniforms and image samplers when a new source/frame arrives
  (one full bind per new scene image); only region translation/width changes
  take the 4-float fast path. Splitting static vs sampler binding was deferred
  to avoid ABI/uniform-stale risk without coordinated shader/runtime review.
- **Moving live backdrops:** `_RenderLiveBackdrop` resolves transforms every
  composition (`alwaysNeedsAddToScene`) and creates a new shader/filter when
  positional buckets change; this is intentional for retained ancestor motion
  and was not pooled/mutated due to submitted-filter lifetime hazards.
- **Scene capture invalidation contract:** passing a non-identical `background`
  widget still invalidates and recaptures; changing that would change public
  freshness semantics. `example/test/scene_background_reuse_test.dart` protects
  current demo background identity. Rebuild-heavy consumers should retain the
  background widget/controller or use `DropletScene.painted`.
- **Cohesion geometry paint bind:** `DropletCohesionPainter.paint` still writes
  the full shader ABI and two image samplers on each paint; geometry-only
  animation reuses the cached blur image but not a partial uniform bind cache.
- **Cohesion build-time blur:** cache misses still create the blur
  synchronously during build on source/region/sigma/prefilter changes; no
  post-frame deferral was added (would change paint timing/lifecycle).
- **Scene full-source cost:** moving scene backgrounds still capture one full
  image per invalidation and lazily create one shared prefilter blur per
  sigma/gamma; regional capture remains opt-in/fail-closed and not enabled by
  default.
- **Static idle:** no Dart timer/ticker was introduced; idle behavior remains
  event-driven (existing phone evidence: 0 frames in all six idle states).
- **Unchanged concerns from prior reviews:** gamma prefilter remains a
  separable approximated blur vs finite mip-assisted reference taps; exterior
  face hairline uses brightness-derived page luma; live path has 2-tap
  diagonal `faceAround`; all recorded as pre-existing residuals.
- **Scope boundary:** other foundation files (backdrop API, gather/sweep/page
  optics, auto-merge/group) and blocks were inventoried and boundary-reviewed
  only; they were not deeply profiled in this pass.

## Follow-up 2026-12-30: Select query phone regression diagnosis + review M1/M2

Inputs read: `docs/measurements/phone-components-2026-12-30.md`,
`docs/reviews/rendering-independent-2026-12-30.md`,
`pkg/droplets_ui/lib/src/controls/droplet_anchored_unfold.dart`,
`droplet_popup_primitives.dart`, `select_search_demo.dart` and
`component_phone_benchmark.dart`.

### Concrete Select query diagnosis (derived + widget-test measured counts)

Widget reproduction: `SelectSearchDemo` at the measured phone viewport
(1080×2340 physical, DPR 2.75, 24/12 padding, `WidgetsApp` host) with
`ui.Image.onCreate` recording allocations per `enterText` query
(`a`, `an`, `turkiye`, `zzz`, ``):

- **Prefilter is not active for the real Select popup material.**
  `DropletPopover` defaults to
  `DropletPopupGlass.cardEdgeMaterial`: `blurSigma = 10.25`,
  `frostEdge = 1.15`, `frostMix = 0.89`. `DropletCohesionSurface._canPrefilter`
  requires `frostEdge ≈ 1` (±0.001) and `frostMix >= 0.9999`, so
  `_prefilterAsset == null` (observed `prefilter=true` on the widget but
  material ineligible). The popup runs the legacy
  `cohesion_edge_frost.frag` path in both baseline `9f21f9e` and published
  `23b5486`; zero prefilter blur images are allocated during query edits.
- **Panel resize source identity/clones.** Each filtered-query panel height
  change updates `DropletAnchoredUnfold._visual` with a new
  `retained = image.clone()` of the same 872×1376 scene frame image
  (observed 1 clone handle per resize in the fixed tree). Published
  `23b5486` additionally cloned this retained handle again inside
  `DropletCohesionSurface.didUpdateWidget` (2 clones per resize) and cleared
  its blur lease state; the clone-equivalence fix reduces this to one clone
  and preserves the lease state. Blur image allocations: 0 both before/after
  for this ineligible material.
- **No prefilter key jitter observed.** Across all five query/panel heights
  (`output` 344.73×544 / 489.72 / 369.72 / 544; `region` width 872, height
  1376→1238.7→935.17→1376), source-texel sigma stayed
  `(25.927743, 25.926471)` and `prefilterSigmaKey` stayed
  `(104, 104, 4, 10000)`; the region/output ratio tracks the constant
  source-per-logical scale. The hypothesis that `prefilterSigmaKey` jitters
  from region/output size versus DPR is not supported on this fixture.
- **Implication / claim boundary.** Because the Select popup uses the legacy
  shader in both measured builds, the `select-search/query` raster p50 jump
  (`2.15→9.02 ms`) cannot be attributed to prefilter blur allocations or a
  changed shader path in this demo. It is either cross-day/device-state
  variance or a harness/build difference outside this foundation path; a
  controlled same-day phone A/B after this fix is required. No cached-frost
  speedup is claimed for Select, and enabling prefilter for `cardEdgeMaterial`
  would change eligibility/shader sampling (not done without root/peer
  coordination).

### Review findings M1/M2 fixed

- **M1:** `_blurSourceKey` is now retained across `_releaseBlur()` (high
  contrast / fallback restore) and cleared only on a non-clone source
  replacement in `didUpdateWidget`; clone-restored surfaces continue sharing
  siblings' `SharedExplicitBlur` entry instead of allocating a duplicate.
- **M2:** `droplet_bottom_sheet.dart` calls `DropletSceneFrame.maybeOf(context)`
  unconditionally inside the `AnimatedBuilder` builder so a settled sheet is
  registered as a legacy scene consumer and enabling `regionalCapture`
  `false→true` fails closed to full-stage capture.
- New regression tests in `foundation_rendering_regression_test.dart`:
  sibling clone + high-contrast restore keeps one blur allocation/identity and
  clears key on independent replacement; bottom sheet settled at rest keeps
  full-stage capture when regional toggles on. `flutter test
  test/foundation_rendering_regression_test.dart`: 4 passed.
