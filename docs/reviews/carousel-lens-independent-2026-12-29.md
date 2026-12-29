# Independent Review: Carousel, Edge Shader & Optical Lens (2026-12-29)

- **Reviewer role:** Independent second engineer (read-only code + `fidelity-04` vs `fidelity-03` capture review; no runtime edits, no commit/push, no device/adb runs).
- **Public repo:** `/Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public`
- **Upstream reference:** `../liquidglass_ui/build/fidelity-02/upstream` at `64e81488`
- **Captures inspected:** `../liquidglass_ui/build/fidelity-04/after/{light,dark}-survey` vs `fidelity-03/after/{light,dark}-survey` (`scores.json`, `readiness.json`, `review-light.png`, `glass-carousel-basic-{f,r}.png`, `glass-carousel-vertical-{f,r}.png`, `glass-tab-bar-basic-f.png`).

---

## Executive Summary

**Do not freeze/publish `DropletCarouselEdge` as-is.** The `fidelity-04` Carousel regression is real and reproducible in both themes, and its primary root cause is a **one-line mask bug** in `_edgeMask` (`droplet_carousel_edge.dart:468`) that leaves the entire trailing edge (`[1 - meet, 1 - bent]`) unmasked behind the bent shader, double-compositing the trailing slide (visible `"Watermelom"` / `"Not just a fruitt"` ghost text in light and dark, and a bright ~74 px double-alpha vertical stripe on the dark-mode blue card).

Once fixed, the edge bend shader itself matches the reference closely (left/top bends are nearly aligned, and `stageErrorOver40Fraction` on light basic already dropped from `0.00753` to `0.00344`). A secondary light-mode regression darkened every carousel control wrapped by `CarouselDemoExteriorShadow`, and several correctness/lifecycle/performance bugs remain in `DropletCarouselEdge`, `DropletCarousel`, and `DropletTabsOpticalLens`.

No benchmarks were run in this review; all metric figures below are read directly from `fidelity-03` and `fidelity-04` `scores.json`.

---

## High-Severity Findings (Fix Before Freeze/Publish)

### H1. Carousel trailing-edge `ShaderMask` leaves `[1 - meet, 1 - bent]` opaque (direct root cause of `fidelity-04` regression)
- **Location:** `pkg/droplets_ui/lib/src/controls/droplet_carousel_edge.dart:463-471`
- **Evidence:**
  ```dart
  const [
    Color(0x00000000), // 0.0
    Color(0x00000000), // bent
    Color(0xFFFFFFFF), // meet
    Color(0xFFFFFFFF), // 1 - meet
    Color(0xFFFFFFFF), // 1 - bent  <-- BUG: must be Color(0x00000000)
    Color(0x00000000), // 1.0
  ],
  [0.0, bent, meet, 1 - meet, 1 - bent, 1.0],
  ```
  Upstream `CAROUSEL_CSS` / `UPRIGHT_CSS` (`glass-carousel.tsx:229,255`) mask symmetrically:
  `linear-gradient(to right, transparent var(--b), black var(--m), black calc(100% - var(--m)), transparent calc(100% - var(--b)))`.
- **Impact (verified in `fidelity-04` captures & `scores.json`):**
  - `carousel_edge.frag:72-73` applies `c *= (1.0 - m) / max(1.0 - c.a * m, 1e-4)`, assuming the underlying slide has alpha `m` (`0` at `1 - bent` → `1` at `1 - meet`). Because stop 4 stays `0xFFFFFFFF`, the trailing unbent slide remains at full `0.5` neighbour opacity directly underneath the bent shader (`74 px` wide band `x ∈ [494, 568]` on basic, `41 px` tall band on vertical), double-compositing to `0.75` alpha.
  - Light `glass-carousel-basic-f.png`: doubled right caption (`"Watermelom"` / `"Not just a fruitt"`), doubled right watermelon rind/seeds; `peak = 21.871 @ [560, 200]` (`bboxMAE 1.643 → 2.222`, `subjectMAE 2.733 → 3.800`).
  - Dark `glass-carousel-basic-f.png`: sharp bright vertical band across the right blue card and doubled caption; `peak = 45.308 @ [560, 80]` (`bboxMAE 3.460 → 5.821`, `+68%`, `subjectMAE 5.367 → 8.885`).
  - Dark `glass-carousel-vertical-f.png`: bottom-edge seam band; `peak = 38.158 @ [240, 440]` (`bboxMAE 5.063 → 5.758`, `subjectMAE 9.934 → 11.170`).
  - Left/leading edges are unaffected and already improved (`light basic err40: 0.00753 → 0.00344`, `bboxRMSE: 8.943 → 7.759`).
- **Fix:** Change stop 4 (line 468) from `Color(0xFFFFFFFF)` to `Color(0x00000000)`. Add a widget/golden assertion verifying that the `ShaderMask` stops at both `bent` and `1 - bent` are transparent and symmetric, and re-run `fidelity-04` light + dark captures.

### H2. Light-mode carousel controls (`play`, `pill`, `up`, `down`) darken inside their shapes in `fidelity-04`
- **Location:** `pkg/droplets_ui/example/lib/catalog_variants/carousel_demo_support.dart:354-420` (`CarouselDemoExteriorShadow` / `_ExteriorShadowPainter`)
- **Evidence:**
  - Compare `fidelity-03` vs `fidelity-04` `light-survey`: every light-mode control wrapped by `CarouselDemoExteriorShadow` turned from bright stage-matching `#ECECEE`-ish to a visibly darker uniform grey across its interior (horizontal pill, horizontal play disc, vertical pill, up disc, down disc).
  - On light `glass-carousel-vertical`, `peakOrigin` moved directly onto the left dot pill (`[160, 320]`, `peak = 17.091`, `bboxMAE 2.003 → 2.189`).
  - `surface_edge_clear*.frag`, `DropletMaterial.clear`, `DropletButton`, and `carouselDemoGlass` did not change between `fidelity-03` and `fidelity-04`; `CarouselDemoExteriorShadow` is the sole control-rendering change.
  - Because this review did not run a runtime pixel probe or isolate `CarouselDemoExteriorShadow` in CanvasKit, **root should verify** whether `Path.combine(PathOperation.difference, ...)` + `clipPath(outside)` + `MaskFilter.blur(BlurStyle.normal, 3.4)` in `foregroundPainter` is leaking/inverting the `0x1A000000` shadow pass into the interior under CanvasKit (or altering compositing of the child `DropletSurface` backdrop). Note: darkening matches `0x1A000000` (~10.2% black over `#ECECEE` ≈ `#D4D4D6`).
- **Fix:**
  1. Replace `Path.combine(PathOperation.difference, ...)` + `clipPath` + `BlurStyle.normal` with a non-allocating `evenOdd` clip path (or `MaskFilter.blur(BlurStyle.outer, 3.4)` with no `clipPath` and no boolean path op per paint — note `Path.combine` also runs every frame when the dot pill resizes during the 400 ms morph).
  2. Re-capture `fidelity-04` light `glass-carousel-basic` and `glass-carousel-vertical` and probe pill interior `(380, 444)` to confirm the interior returns to its `fidelity-03` brightness (and verify whether `DropletCarouselPlayPause` / `CarouselDemoIndicators` need a lighter background or shadow only behind the surface outside the clip).

### H3. `DropletCarouselEdge` drags and 2.3 s glides reveal blank transparent holes under the glass
- **Location:** `pkg/droplets_ui/lib/src/controls/droplet_carousel_edge.dart:302-308`, `pkg/droplets_ui/shaders/carousel_edge.frag:31-38`
- **Evidence:** `DropletCarouselEdge` captures only the visible viewport (`render.toImageSync`) and shifts it by `uShift` during drags/glides. In `carousel_edge.frag:34`, any sample outside `[0, 1]` returns `vec4(0.0)`.
  - At rest near the trailing edge, `push ≈ -35 px`, so `at.x + push` is already near `window.x - 35`. Any forward drag or programmatic `DropletCarouselGlide` (which runs **2300 ms**!) with `uShift > 35 px` samples past `uv.x > 1.0`, returning transparent `vec4(0.0)` while `_edgeMask` (once H1 is fixed) hides the live slide beneath it.
  - Result: the incoming slide disappears into blank holes under the bent edge for most of every drag and every 2.3 s glide until `ScrollEndNotification` fires.
  - **Also in RTL horizontal layout:** `_handleController` computes `_shift.value = controller.position.pixels - source.pixelsAlong` without flipping sign for `TextDirection.rtl`. In RTL `PageView`, increasing `pixels` moves slides *right* (`+x`), so the cached source shifts opposite to the finger.
- **Fix:** Either (a) keep the live unbent slide visible as fallback where `readSource` goes out of bounds (don't blindly mask it out when `|uShift| > 0`), (b) capture a padded/expanded source strip or atlas per slide like upstream `createBend` (`glass-carousel.tsx:459-491`), or (c) recapture/cross-fade on thresholded scroll deltas while honoring `Directionality.of(context) == TextDirection.rtl ? -delta : delta`. Document the hole behavior if deferred.

### H4. `DropletTabsOpticalLens` padding scales with full track height, blowing past the 1M px budget on vertical tabs
- **Location:** `pkg/droplets_ui/lib/src/controls/droplet_tabs_optical_lens.dart:385-396`
- **Evidence:**
  ```dart
  final padX = math.max(28.0, size.height * .65);
  final padY = (size.height * .3 + 6).ceilToDouble();
  ...
  if (w > 4096 || h > 4096 || retainedPixels + w * h + fw * fh > 1000000) {
  ```
  `size.height` is the **entire container** height. For `TabsVerticalDemo` (all 4 stacked options):
  - At 1.0× text scale (`~104 × 180`), `padX = 117 px` per side (2.25× wider than the track itself!) and `padY = 60 px` per end → composite `(104+234)*2 × (180+120)*2 = 676 × 600 = 405,600 px` at DPR 2 (mostly empty padding).
  - At ~2.0× text scale (`~140 × 300`, well under the 2.5× test in `tab_variants_fidelity_test.dart:368`), `padX = 195`, `padY = 96` → `retainedPixels + w*h + fw*fh` exceeds `1,000,000`, so the optical lens **silently disables itself** and falls back to the flat resting pill.
- **Fix:** Base `padX`/`padY` on the **option extent** (`widget.selectedTarget ?? widget.target` dimensions, e.g. `optionHeight` for vertical swell/overshoot and `optionWidth * 0.12` + overshoot for horizontal) rather than the full stacked container `size.height`.

---

## Medium-Severity Findings

### M1. `DropletCarouselEdge` cache invalidation misses cross-axis resize, DPR, brightness/theme, and immediate `old.image.dispose()`
- **Location:** `pkg/droplets_ui/lib/src/controls/droplet_carousel_edge.dart:321-354, 388-398`
- **Issues:**
  1. `build()` (line 394) only recaptures when `(source.slideLength - geometry.slideLength).abs() > 0.01`. A cross-axis resize (`across`), DPR change, or theme/brightness change leaves the old snapshot stretched or in the wrong theme indefinitely (there is no `didChangeDependencies` override).
  2. Line 353 calls `old?.image.dispose()` synchronously right after `setState(...)`, before the next frame rebuilds `_CarouselEdgePainter` (contrast with `DropletSurface._retireShaders`, which defers disposal post-frame). Defer disposal with `addPostFrameCallback` after the swap, and also check `render.attached && !render.debugNeedsPaint` before `toImageSync`.
  3. On `controller` swap (`didUpdateWidget`), `_handleController` reads `newController.position.pixels - oldSource.pixelsAlong` until the post-frame capture runs, producing a bogus one-frame shift jump. Clear/reset `_source` or guard with controller identity.
  4. `toImageSync` has no pixel-budget cap (unlike `DropletTabsOpticalLens`) and runs synchronously on the UI thread (blocking Web/CanvasKit on wide carousels).
- **Fix:** Track `(size, ratio, brightness, controllerIdentity)` in `_PaintedSource`, trigger invalidation in `didChangeDependencies`, defer `old?.image.dispose()` post-frame, and guard `toImageSync` with a pixel cap or async `toImage()`.

### M2. `DropletTabsOpticalLens` highlight fade is inverted, hidden on `apart` entry, and double-attenuated by `(1 - bud)`
- **Location:** `pkg/droplets_ui/lib/src/controls/droplet_tabs_optical_lens.dart:316-320, 509-515`
- **Evidence:**
  ```dart
  if (resting == null || (optical && !_leaving)) {
    return const SizedBox.shrink();
  }
  final opacity = _leaving
      ? (1 - Curves.easeOut.transform(_highlight.clamp(0.0, 1.0))) *
            (1 - bud).clamp(0.0, 1.0)
      : 1.0;
  ```
  - **Entry snap:** When `widget.apart` turns `true`, `optical` becomes `true` once `bud >= 0.02` (~1 frame), hiding the resting highlight instantly instead of fading it out over 140 ms.
  - **Reversed easing:** `_highlight` counts *down* `1 → 0` while leaving, so `1 - Curves.easeOut.transform(_highlight)` produces an **ease-in** return (slow start, fast end) instead of matching upstream's `fade.reverse()` (`Curves.easeOut` on `1 - _highlight`, or simply tracking fade progress with `Curves.easeOut`).
  - **Jump on quick cancel + double fade:** Multiplying by `(1 - bud)` couples opacity to the underdamped press spring (`zeta = 0.6`), and cancelling before 140 ms makes the resting highlight jump from `0` (hidden under `optical`) straight to `(1 - easeOut(h)) * (1 - bud)` on the first leaving frame.
  - **Doc drift:** `docs/measurements/lens-completion-2026-12-29.md:18` still states the fade is linear rather than `Curves.easeOut`.
- **Fix:** Keep the resting highlight mounted while `_highlight < 1` (even when `optical && widget.apart`), drive opacity solely from the 140 ms highlight curve (without multiplying by `(1 - bud)`), and apply `Curves.easeOut` properly on both directions.

### M3. Dragging an `apart` lens back onto the already-selected tab shrinks it away instead of settling
- **Location:**
  - `pkg/droplets_ui/example/lib/catalog_variants/tabs_vertical_demo.dart:601-635`
  - `pkg/droplets_ui/lib/src/controls/droplet_sliding_segmented_control.dart:248-266, 294-301`
  - `pkg/droplets_ui/lib/src/controls/droplet_tabs_optical_lens.dart:195-207`
- **Evidence:** If a user holds on an unselected option (`apart = true`), drags past 4 px, and releases back over the *currently selected* option, both widgets clear `apart = false` and `pressed = false` while `selectedTarget` is unchanged. `DropletTabsOpticalLens.didUpdateWidget` enters `_leaving = true` and shrinks the lens away instead of settling onto the selected pill. Upstream `glass-lens.tsx:621` explicitly sets `apart = false` while keeping the active lens so it settles back normally.
- **Also in `tabs_vertical_demo.dart:605-621`:** Releasing an unmoved `apart` press starts the 80 ms `_graceTimer` without calling `setState`, so `DropletTabsOpticalLens.pressed` remains `true` throughout the grace window instead of dropping to `false` like `DropletSlidingSegmentedControl` does.
- **Fix:** Pass a `settle` signal (or distinguish cancelled/unmoved-grace-expired from dragged-back-to-selected) so drag-back settles without `_leaving`, and call `setState` when entering the 80 ms grace window in `TabsVerticalDemo`.

### M4. Continuous 16 ms `Timer.periodic` runs whenever autoplay is armed
- **Location:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:434-446`
- **Evidence:** `_armAutoplay` starts a `Timer.periodic(Duration(milliseconds: 16), ...)` alongside the one-shot `Timer(remaining, _onAutoplayTick)`. That fires ~62.5 wakeups/second continuously on every idle autoplaying carousel just to track `_autoplayElapsed` in case a pause happens.
- **Fix:** Prefer a `Stopwatch` or `DateTime` / `clock.now()` delta on pause (using `package:clock` if test fake-clock compatibility is needed, since widget tests already bind `FakeAsync` to `clock.now()`).

### M5. Contradictory `loop: false` autoplay contract & effective dwell inflation under 2.3 s glide
- **Location:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:404, 462-463, 510-515`
- **Evidence:**
  1. Line 462 comments `// Rotation always wraps, whatever loop says about the buttons.`, and `carousel-completion-2026-12-29.md` repeats this, yet `_canAutoplay` (line 404) returns `false` and `_handlePageChanged` (line 510) sets `_playing = false` at the last page when `loop == false`.
  2. During a 2300 ms `DropletCarouselGlide`, `_navigating = true` suppresses autoplay for the full 2.3 s, and `_handlePageChanged` restarts the full interval at the 50% crossing (~336 ms), so actual dwell time between autoplay transitions becomes **`2.3 s + interval` (~5.3 s on the 3 s demo)** rather than `interval`, while the demo's `_progress` bar starts filling at ~336 ms (desynchronized from `_autoplayTimer`).
- **Fix:** Align the comment/docs with actual `loop: false` behavior (or decide explicitly whether autoplay ignores `loop`), and consider starting the next interval timer relative to `_handlePageChanged` or documenting that `autoplayInterval` measures rest dwell after glide completion.

### M6. `TabBarGlassSurface` paints an extra inset ring on top of `DropletMaterial.hybridFor`
- **Location:** `pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart:397-430`, `pkg/droplets_ui/lib/src/foundation/droplet_surface.dart:492-507`
- **Evidence:**
  - `DropletMaterial.hybrid` (light) already paints `_FaceHairlinePainter` (exterior 0.85 px stroke from `DropletFaceProfile.hybridLight`, `hairline: 0.38`) because `TabBarGlassSurface` uses `StadiumBorder()` / `RoundedRectangleBorder` with `side == BorderSide.none`.
  - `DropletMaterial.hybridDark` intentionally sets `hairline: 0.0` (using `kitLight: 0.6`).
  - Upstream `glass-layer.tsx:336` clears the fallback `ring-1 ring-inset` (`box-shadow: none!important`) when WebGL glass is ready.
  - Because `tabBarRim(brightness)` paints an unconditional inset hairline (`0x1A000000` light / `0x26FFFFFF` dark) above the live `DropletSurface`, light mode gets a double hairline (exterior + inset) and dark mode gets an extra inset white ring on top of `kitLight`.
  - Note: `fidelity-04` tab bar bbox MAE still improved substantially (`light basic 1.286 → 0.968`, `light lens 2.959 → 2.052`, `dark basic 1.818 → 1.002`, `dark lens 4.094 → 2.388`, `dark vertical 3.970 → 2.706`), so this is polish/fidelity refinement rather than a blocker.
- **Fix:** Keep `tabBarRim` only as a non-optical fallback (or tune/document if intentionally desired to match the current improved `fidelity-04` numbers after checking the rim pixels directly).

### M7. `DropletTabsOpticalLens` shadow `blurRadius` treats upstream sigma as Flutter blur radius
- **Location:** `pkg/droplets_ui/lib/src/controls/droplet_tabs_optical_lens.dart:596-601`
- **Evidence:** `blurRadius: shadowSoftness` passes upstream's softness/sigma directly into `BoxShadow.blurRadius` (unlike `tab_bar_support.dart:406-409`, which correctly converts `sigma = blurRadius * 0.57735 + 0.5`). The lifted lens shadow renders tighter than upstream.
- **Fix:** Convert `blurRadius: math.max(0.0, (shadowSoftness - 0.5) / 0.57735)`.

---

## Verification of Author Claims

| Claim | Verdict |
| --- | --- |
| Carousel: 1 cached `RepaintBoundary` image per settled state, two edge shader draws, no `BackdropFilter` | **Confirmed** (`droplet_carousel_edge.dart:332, 518-530`). Caveats: `ShaderMask` pushes 1 full-viewport `saveLayer` per frame while slides move; cache misses cross-axis/DPR/theme changes (M1); `toImageSync` blocks Web/CanvasKit without a pixel cap (M1); trailing mask stop bug causes double-compositing (H1); shift reveals blank holes on drag/glide (H3). |
| Carousel: analytic `omega = 5` glide curve | **Confirmed** (`droplet_carousel.dart:26-44`), though 2.3 s `_navigating` duration interacts awkwardly with autoplay dwell / demo progress bar (M5). |
| Carousel: exact pause/resume preserving unspent interval | **Mostly confirmed**, with continuous 16 ms `Timer.periodic` overhead (M4) and contradictory `loop: false` comment (M5). |
| Lens: 0 foreground rebuilds across geometry ticks | **Confirmed** via `ValueNotifier<int> _frame` + dual `AnimatedBuilder`s (`droplet_tabs_optical_lens.dart:93, 636, 650`). Note: padding scales with whole container height (H4), and fade curve/timing has bugs (M2). |
| Lens: bud grow / grace / cancel | **Mostly confirmed**, except drag-back-to-selected triggers `_leaving` instead of settling, and vertical demo omits `setState` on entering 80 ms grace (M3). |
| Known residuals (unchanged, still open) | Idle child mutation stale snapshot, distant loop jump (`|target - index| > 1`), mid-drag scale/dim approx, lens label colour cut, floating bar speed-driven `createFlex` stretch. |

---

## Summary of `fidelity-04` vs `fidelity-03` Pixel Metrics (from `scores.json`)

| Demo | Light `bboxMAE` (`f3 → f4`) | Light `peak@origin` (`f4`) | Dark `bboxMAE` (`f3 → f4`) | Dark `peak@origin` (`f4`) |
| --- | ---: | --- | ---: | --- |
| `glass-carousel-basic` | `1.643 → 2.222` (**regressed**) | `21.871 @ [560, 200]` (H1) | `3.460 → 5.821` (**+68%**) | `45.308 @ [560, 80]` (H1) |
| `glass-carousel-vertical` | `2.003 → 2.189` (**regressed**) | `17.091 @ [160, 320]` (H2) | `5.063 → 5.758` (**regressed**) | `38.158 @ [240, 440]` (H1) |
| `glass-tab-bar-basic` | `1.286 → 0.968` (improved) | `5.808 @ [280, 240]` | `1.818 → 1.002` (improved) | `8.841 @ [280, 240]` |
| `glass-tab-bar-lens` | `2.959 → 2.052` (improved) | `5.701 @ [280, 200]` | `4.094 → 2.388` (improved) | `7.727 @ [280, 200]` |
| `glass-tabs-vertical` | `2.757 → 2.208` (improved) | `10.469 @ [360, 240]` | `3.970 → 2.706` (improved) | `11.808 @ [360, 240]` |
| `glass-select-search` | `0.732 → 0.732` (unchanged) | `12.083 @ [240, 80]` | `2.227 → 2.227` (unchanged) | `35.731 @ [240, 80]` |

*(No runtime tests or captures were executed in this review pass; all scores above are copied verbatim from `../liquidglass_ui/build/fidelity-{03,04}/after/{light,dark}-survey/scores.json`.)*
