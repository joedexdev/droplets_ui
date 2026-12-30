# Component Fixes & Measurements · 2026-12-30

- **Repository:** `liquidglass_ui_public` (base HEAD `5593e3b`; pre-existing edits in `tool/benchmark_gallery.mjs` and `tool/benchmark_gallery_test.mjs` left untouched).
- **Upstream reference:** private `build/fidelity-02/upstream` at `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`.
- **Flutter SDK:** `/Users/youssefdawoud/Documents/work/flutter/bin/flutter` (Flutter `3.50.4`).
- **Scope:** Owned controls, lens/carousel helpers, demo tab-bar helper, and focused tests. **No foundation material/surface/prefilter/shader files were edited.** No commit, push, adb, subagents, or publication.

---

## 1. Fixes Implemented

### Fix 1 — Floating Tab Bar authoritative `TAB_BAR` + `createFlex` springs (repaired after independent review H1/H2/M3/M4/L5)
- **Files:** [tab_bar_support.dart](../../pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart), [droplet_lens.dart](../../pkg/droplets_ui/lib/src/controls/droplet_lens.dart)
- **Reference:** `glass-tab-bar-motion.ts:72-140, 285-311` and `engine.ts:434-459` (`stepSpring`).
- **Root cause:** Prior `fidelity-completion-2026-12-29.md` recorded floating-bar motion energy ratios of `0.469` (`tab-bar-basic`) and `0.577` (`tab-bar-lens`), and `lens-completion-2026-12-29.md` §3 identified missing `createFlex` width/height/drift deformation as the primary remaining motion gap. The first attempt had an independent review block ([control-fixes-independent-2026-12-30.md](../reviews/control-fixes-independent-2026-12-30.md)) because it fed a shadow spring into `createFlex`, double-filtered drift through `DropletAnimatedLens.target`, did not render `_lensLift`/`_lensW`, clamped `pressScale >= 1.0`, lacked `stepSpring`'s internal snap, and widened `tab_variants_fidelity_test.dart`'s anchor tolerance.
- **Repaired design (single authoritative spring state, zero shadow springs, zero double-filtering):**
  - Narrowly extended `DropletAnimatedLens` with optional `externalRect` and `externalOpen` (no new public types, no foundation edits, existing `.controlled`/`.follow`/default behavior untouched). When supplied, `DropletAnimatedLens._sync()` stops its internal ticker and renders `externalRect` and `externalOpen` verbatim.
  - Ported upstream `stepSpring`'s internal scale-based snap (`5e-4 * max(1, |target|)`, `0.005 * max(1, |target|)`) into `_Spring.step`.
  - Ported `_tanh`, `_soft`, and `_TabBarFlex` matching upstream `createFlex()` equations (`>= 0.4 / 120` s sampling, `> 0.05` s reset, `0.3`/`1.0` EMA, soft limits, trailing edge drift, `response: 0.444 + 0.056 * t`, `damping: 0.56 + 0.34 * t`).
  - `_lensX` (`settle 0.4/0.85`, `follow 0.2/0.85`), `_lensW` (`size 0.25/1.0`), `_lensLift` (`rise 0.25/1.0`), `_lensClear` (`rise 0.25/1.0` / `fade 0.4/1.0`), and `_flex` are now the **sole** springs driving both `_flex.step(...)` and the painted `externalRect`:
    - `center.dx = _lensX.x + _flex.drift.x * _flex.width.x`
    - `width = (_lensW.x + _lift * _lensLift.x) * _flex.width.x`
    - `height = (restHeight + _lift * _lensLift.x) * _flex.height.x`
    - `externalOpen = _lensClear.x.clamp(0.0, 1.0)`
  - No `pressScale >= 1.0` clamp; flex remains visible through the closing/tail phase and resets cleanly to exact `(1, 1, 0)` when `!_flexBending && !_raised && !liftMoving && !clearMoving`.
  - Split `_frame` (bar transform `grow`/`pullX`/`pullY`/`strain`) from `_lensFrame` (lens/flex), so lens/flex ticks do not rebuild the bar transform layer.
  - **Final re-review blockers (1–4) also resolved** ([control-fixes-final-2026-12-30.md](../reviews/control-fixes-final-2026-12-30.md)):
    1. **Terminal snap tick:** Tracked `_lensMoving` and captured `wasLensMoving` + `wasRaised` in `_tick`; `_lensFrame` now bumps on `_lensMoving || wasLensMoving || _flexBending || wasFlexBending || _raised != wasRaised`. Verified by `simple tap on selected tab delivers terminal snap tick to lens layer` (`externalOpen == 0`, exact `restTarget`, `isTravelingOf == false`, `hasScheduledFrame == false`).
    2. **`TickerMode(enabled: false)` & reduced snap:** Added `!TickerMode.valuesOf(context).enabled` to `DropletFloatingTabBar`'s `_reduced` check (cancelling `_arriving`/`_lowering`/`_raised`, resetting bar springs, calling `_snapLens()`, stopping ticker). In `DropletAnimatedLens`, `_reduced || !_motion.enabled || widget.snap` now renders the canonical `target` rect with `amount == 0` instead of stale `externalRect`. Verified in both core and example `TickerMode(enabled: false)` tests.
    3. **Strict `externalRect`/`externalOpen` validation & pairing:** Added `_validateExternal()` (called from `_sync` and `build`) enforcing `(externalRect == null) == (externalOpen == null)`, finite nonempty `externalRect`, and finite `externalOpen` via `ArgumentError.value` (matching `target`/`pressScale`). Entering external mode stops the internal ticker and resets `_open.snap(0)` so leaving external mode later starts clean. Covered by 3 core contract tests in `lens_completion_test.dart`.
    4. **Authoritative `_arriving`/`_lowering` state machine:** Removed the analytic wall-clock `_lowerTimer`/`_scheduleLower` helper from `DropletFloatingTabBar`. `_beginReleaseLowering(goal)` sets `_arriving = (_lensX.x - goal).abs() >= 8.0; _lowering = !_arriving;`, and `_tick` transitions `_arriving -> _lowering` once `(_lensX.x - lensGoal).abs() < 8.0` and drops `_raised` once `_lowering && _raisedFor >= 0.22` (measured in tick `dt`). Verified in `tab_bar_motion_cpu_test.dart` (`>= 8.0` while arriving, `< 8.0` once lowering) and the 220 ms hang test (pumped in 16 ms frames).
- **Strong rendered-rect test:** [tab_bar_motion_cpu_test.dart](../../pkg/droplets_ui/example/test/tab_bar_motion_cpu_test.dart) — `floating bar fast drag renders authoritative lift, flex lengthen+thin and drift, then settles cleanly` verifies:
  - Exact `< 1e-6` match between the rendered `Positioned` rect of `DropletSurface` inside `DropletAnimatedLens` and `(debugLensX + drift*fw, (lensW + 16*lift)*fw, (restH + 16*lift)*fh)` on every drag and release-tail frame.
  - Both lengthening (`maxFlexW > 1.005`, `drawn.width > unflexedW + 0.5`) and thinning (`minFlexH < 0.995`, `drawn.height < unflexedH - 0.5`), negative trailing drift (`minDriftRight < -0.1`, `drawn.center.dx < lensX - 0.1`), and partial interpolated lift (`0.05 < lift < 0.95`).
  - Zero rebuilds of `DropletFloatingTabBar`, `Text`, `TabBarGlyph`, and `TabBarGlassSurface` during both the drag sweep and the 30-frame release deceleration tail.
  - Exact rest return (`debugLift == 0`, `debugClear == 0`, `debugFlexWidth == 1`, `debugFlexHeight == 1`, `debugFlexDrift == 0`, exact `restWidth × restHeight`, `hasScheduledFrame == false`).

### Fix 2 — `DropletSlidingSegmentedControl` 80 ms grace window `pressed` state
- **File:** [droplet_sliding_segmented_control.dart](../../pkg/droplets_ui/lib/src/controls/droplet_sliding_segmented_control.dart)
- **Root cause:** In `_up()`, lines 264-265 mutated `_pointer = null; _downX = null;` without calling `setState(...)`, leaving `DropletTabsOpticalLens.pressed` equal to `true` throughout the entire 80 ms grace window. This contradicted its own comment (`"while pressed is now false"`) and diverged from `TabsVerticalDemo` (fixed under M3 in `lens-completion-2026-12-29.md`).
- **Change:** Wrapped `_pointer = null; _downX = null;` in `setState(() { ... })` when entering the 80 ms grace window.
- **New test:** [lens_completion_test.dart](../../pkg/droplets_ui/test/lens_completion_test.dart) — `segmented control drops pressed during the 80 ms apart grace window` holds an unselected option past 100 ms with a parent that defers commit, releases, verifies `apart == true && pressed == false` immediately during grace, verifies both clear after 100 ms, and confirms `hasScheduledFrame == false`.

### Fix 3 — `DropletCarouselEdge` deferred `_shift` reset on cache invalidation during build/dependencies
- **File:** [droplet_carousel_edge.dart](../../pkg/droplets_ui/lib/src/controls/droplet_carousel_edge.dart)
- **Root cause:** `_invalidateCache()` synchronously assigned `_shift.value = 0`. It was invoked inside `LayoutBuilder.builder` (`build()`, line 528) and `didChangeDependencies()` (line 346). When a carousel resized or changed dependencies while scrolled (`_shift.value != 0`), notifying `_shift` could synchronously mark the mounted `ValueListenableBuilder<double>` dirty during build/layout.
- **Change:** Added `bool deferShiftReset = false` to `_invalidateCache`. When `true` (used by `didChangeDependencies` and `build`), `_source` is cleared immediately (so `active == false` on the current frame with no stale shader draw) and `_shift.value = 0` is deferred to a post-frame callback guarded by `mounted && _source == null && _shift.value != 0`.
- **New test:** [droplet_carousel_edge_test.dart](../../pkg/droplets_ui/test/droplet_carousel_edge_test.dart) — `resize while scrolled invalidates cache without build mutation` scrolls so `_shift.value != 0`, resizes mid-drag, asserts zero exceptions, releases, and verifies recapture and return of `ShaderMask`.

---

## 2. Verification Results (Widget Tests & Static Analysis)

> **Important:** All numbers below are **fake-clock widget test and static-analysis results** (`flutter test` / `flutter analyze`). No browser motion-energy capture, Wasm CPU benchmark, or Android/device timing was run in this pass. No wall-clock speedup claim is made.

| Command / Suite | Result | Notes |
| --- | --- | --- |
| `dart format` (7 touched files) | Pass | Cleanly formatted. |
| `flutter analyze` (core: `droplet_sliding_segmented_control.dart`, `droplet_carousel_edge.dart`, `lens_completion_test.dart`, `droplet_carousel_edge_test.dart`) | Pass | `No issues found!` |
| `flutter analyze` (core: `droplet_lens.dart`, `droplet_sliding_segmented_control.dart`, `droplet_carousel_edge.dart`, `lens_completion_test.dart`, `droplet_carousel_edge_test.dart`) | Pass | `No issues found!` |
| `flutter analyze` (example: `tab_bar_support.dart`, `tab_bar_motion_cpu_test.dart`, `tab_variants_fidelity_test.dart`) | Pass | `No issues found!` |
| Core: `lens_completion_test.dart`, `droplet_carousel_edge_test.dart`, `droplet_follow_lens_test.dart`, `liquid_tabs_optical_test.dart` | Pass (`36/36`) | Includes 3 new `externalRect`/`externalOpen` contract, `external<->internal`, and `TickerMode`/`snap` tests, plus grace and mid-scroll resize tests. |
| Example: `tab_bar_motion_cpu_test.dart`, `tab_variants_fidelity_test.dart`, `tab_gallery_test.dart`, `tabs_custom_hold_test.dart`, `carousel_fidelity_test.dart`, `carousel_gallery_test.dart`, `carousel_shadow_test.dart` | Pass (`32/32`) | Includes terminal snap tick, `TickerMode(enabled: false)` snap, strict `0.01` anchor, `_arriving`/`_lowering` `< 8 px` gate, 220 ms hang (16 ms frames), rendered-rect lengthen/thin/drift/rest, and zero rebuilds. |

---

## 3. Actual Remaining Residuals

- **No post-change browser/Wasm/device capture:** The prior `fidelity-completion-2026-12-29.md` floating-bar motion energy ratios (`0.469` basic, `0.577` lens) and timing discrepancies (`37.8` ms, `41.1` ms) have **not** been re-measured after adding `createFlex`. Root or a browser-capture pass should re-measure before claiming any ratio improvement.
- **`DropletAnimatedLens` external geometry contract:** `externalRect`/`externalOpen` are strictly paired, finite (and `externalRect` nonempty), and defer to canonical `target` rect under reduced motion (`TickerMode` off / `disableAnimations` / `accessibleNavigation` / `motion.enabled == false`) or `snap: true`. Standalone `DropletAnimatedLens` keeps its existing `pressScale >= 1.0` invariant.
- **Label colour cut:** `DropletTabsOpticalLens` continues to refract the live foreground's own pixels rather than repainting separate front/back colour layers across the lens boundary.
- **Floating bar promotion:** `DropletFloatingTabBar` remains in `example/lib/catalog_variants/tab_bar_support.dart` (not promoted to public `lib/widgets.dart`, to avoid uncoordinated API/Gallery/CLI changes).
- **Carousel residuals (unchanged):** Distant/loop-boundary jumps (`|target - index| > 1`), idle in-slide content mutation staleness, mid-drag scale/dim approximation, unported progressive `fade` blur ends, and `32×36` dot touch targets in `DropletCarouselIndicators`.
- **Other controls flagged in source audit (not touched this pass):** `droplet_input_feedback.dart:160` (`BackdropFilter(sigma: 3)`), `Timer.periodic` in `droplet_slide_to_confirm.dart:259` / `droplet_snack_bar.dart:178` / `droplet_toast_scope.dart:488`, and test gaps for `DropletMergedSurface`, `PageSweepTextures`, `DropletPageOpticsHost`, and `DropletSelectionControls`.
