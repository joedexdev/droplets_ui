# Independent Review — Control Fixes · 2026-12-30

- **Scope:** Uncommitted public control fixes in `liquidglass_ui_public` (`pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart`, `pkg/droplets_ui/lib/src/controls/droplet_sliding_segmented_control.dart`, `pkg/droplets_ui/lib/src/controls/droplet_carousel_edge.dart`, and their tests).
- **Reference:** private `../liquidglass_ui/build/fidelity-02/upstream` at `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`, specifically `src/components/liquid-glass/glass-tab-bar-motion.ts` and `engine.ts` (`stepSpring`).
- **Mode:** Source review plus targeted test execution. **No visual, browser, Wasm, or device verification was performed;** no visual-equivalence claim is made. Root's planned light/dark + motion pass remains the visual gate.
- **Concurrent-tree note:** During this review, unrelated root edits appeared in the working tree (`droplet_cohesion_surface.dart`, `droplet_scene.dart`, `droplet_surface.dart`, `example/tool/*`, `tool/audit_catalog_inventory.py`). They are outside Helium's control-fix diff and are not reviewed here.

---

## Findings (High / Medium)

### 1. [High] `createFlex` is fed a shadow trajectory and its drift is injected before `DropletAnimatedLens`'s spring, not after the drawn lens spring

**Locations:**
- `pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart:609-612, 817-849, 1158-1178`
- Upstream: `glass-tab-bar-motion.ts:285-308` (`x` spring, `flex.step(...)` input, and `lens.x = x.x + flex.drift.x * flex.width.x`)

**Problem:**
- Upstream feeds `createFlex` the **actual drawn lens spring position** `x.x`, and adds drift **after** that spring (`drawn lens centre = x.x + drift.x * width.x`).
- The public implementation invents a second, parallel spring `_lensX` in `tab_bar_support.dart:818-825` with upstream's `settle`/`follow` parameters and feeds `_lensX.x` to `_flex.step` (`:844-849`). But the actually painted lens is `DropletAnimatedLens`, whose internal `_x` spring uses `DropletSpringSpec.slide` (`omega 14, zeta 0.75`) when not dragging and `DropletSpringSpec.drag` (`omega 40, zeta 0.999`) while dragging (`droplet_lens.dart:593-595`, `droplet_motion.dart:22-26`) — **not** upstream's `0.4/0.85` settle or `0.2/0.85` follow.
  - During drag, the painted lens is critically damped and faster (`omega 40`) than the `_lensX` shadow spring (`omega 31.4, zeta 0.85`) that generates the speed/acceleration signal for flex. So `createFlex` bends according to a motion the user does not see, and `_lensX` lags/leads differently from the rendered lens on release.
- Drift is then added to `DropletAnimatedLens.target.center.dx` (`:1168-1178`). Because `target` is itself low-pass filtered by the lens's internal spring, drift is effectively **double-filtered** (and can re-trigger `didUpdateWidget`/`_sync` on every flex tick). Upstream applies drift un-filtered after the spring. Result: different peak drift, phase, and settle timing versus `createFlex` for the same pointer trace.

**Concrete fix:**
- Drive the lens position and flex from one spring state: either expose/accept the lens's current spring centre (or a target controller without re-springing) for flex sampling and apply drift as a post-spring paint offset, or use upstream `settle`/`follow` specs for the lens itself and pass a post-spring offset. At minimum, flex speed sampling and the rendered `lens.x` must use the same spring position, and drift must not be routed through `target` spring filtering again.

---

### 2. [High] `_lensLift` (upstream `TAB_BAR.rise`) and `_lensW` (`TAB_BAR.size`) springs are stepped but never rendered; lift expansion uses a binary flag × `_open` press spring, and the `pressScale >= 1` clamp alters flex behaviour outside the held state

**Locations:**
- `pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart:610-611, 826-841, 1158-1178`
- `pkg/droplets_ui/lib/src/controls/droplet_lens.dart:670-681`
- Upstream: `glass-tab-bar-motion.ts:286-310` (`lift` spring on `rise`, `lens.w = (w.x + 16 * lift.x) * flex.width.x`, `lens.sy = flex.height.x`)

**Problem:**
- `_lensLift.step(...)` (`:834-841`) implements upstream's `rise` spring (`0.25/1.0`), but `_lensLift.x` is read **nowhere** in `build()` or `_flex.step`. The same is true for `_lensW` (`:826-833`). They only keep the ticker alive. The measurement doc (§1 Fix 1) claims shadow springs for `settle/follow/size/rise` feed the lens; in source, only `_lensX` feeds flex and none of `lift.x`/`w.x` feed the rendered lens geometry.
- Rendered lift expansion uses `baseScaleX = 1 + 16/_pillWidth` and `baseScaleY = (rest+16)/rest` unconditionally (`:1159-1160`) combined with `DropletAnimatedLens`'s `pressed` → `_open` spring (`DropletMotion.press`, omega 16, zeta 0.6, `droplet_lens.dart:600-605`) and `amount = _open.x.clamp(0,1.15)` (`:673-681`). Upstream multiplies lift by the critically damped `lift.x` spring (`rise 0.25/1.0`) and applies flex to the full lens rect independent of press/open amount.
- Consequences:
  - Raise/lower follows the bouncy press spring and the bar's binary `_raised` flag instead of upstream's `lift.x`; on release `_raised` drops while flex is still settling, so `_open` closes to 0 and `pressScale - 1` is multiplied by `amount → 0`. **Flex width/height vanish during the closing phase** even though `_flexBending` is still true and `_lensFrame` keeps rebuilding.
  - `max(1.0, baseScale * _flex.height.x)` (`:1164-1167`) clips genuine thinning of the pressScale multiplier; for width, `baseScaleX ≈ 1.16 × low ≈ 0.823 → 0.955` is clamped to `1.0`, removing upstream's sub-rest width gather whenever it occurs.
  - When not raised (`amount = 0`), flex is completely invisible regardless of `_flex.width/height`, so the `drift`-only fallback and tail of `createFlex` do not match upstream.

**Concrete fix:**
- Feed `_lensLift.x` (not `_raised ? 1 : 0`) into lens width/height, matching `(w.x + 16 * lift.x) * flex.width.x` and `(h + 16 * lift.x) * flex.height.x`.
- Apply flex as a rect-size multiplier independent of the press/open amount (e.g., pass the computed target rect width/height or a dedicated non-clamped post-spring scale), rather than overloading `pressScale` (which is defined as `>= 1` and only active through `_open`). If `DropletAnimatedLens` must keep its invariant, render flex outside `pressScale` or add an internal opt-in for sub-1 clamping; use `_lensW.x` or document its removal.

---

### 3. [Medium] Flex springs use Dart `_Spring` without upstream `stepSpring`'s internal scale-based snap, so rest tails and ticker lifetime diverge from `createFlex`

**Locations:**
- `pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart:330-368, 444-471`
- Upstream: `engine.ts:434-459` (`stepSpring`), `glass-tab-bar-motion.ts:72-78, 130-132`

**Problem:**
- Upstream `step()` first calls `stepSpring`, which **unconditionally snaps** to target when `|x-target| < 5e-4 * max(1, |target|)` and `|v| < 0.005 * max(1, |target|)`, then the wrapper returns `false` if `moving` is false and snaps again.
- Dart `_Spring.step` has no such internal snap; it only snaps against the caller's thresholds. For flex, the caller passes wrapper-scaled thresholds:
  - width/height: `0.01/safeW` and `0.2/safeW` (e.g. `~1e-4` and `~2e-3` for `safeW ≈ 100`) versus upstream's early snap at `~5e-4` and `~0.005`; Dart keeps oscillating and returns `true` far longer (roughly an extra `ln(5)/(0.85·ω)` ≈ 0.1 s+ per spring).
  - drift: Dart thresholds `0.01 / 0.2` versus upstream early snap `5e-4·|target| / 0.005·|target|`, so drift can snap at different times in the opposite direction.
- As a result `_flex.step`'s boolean return (and therefore `_flexBending`, `needsFrames`, ticker stop, and lens rebuild ticks) does not match upstream's `bending`, and the numeric flex tail differs despite matching the visible formula.

**Concrete fix:**
- Port upstream `stepSpring`'s internal settle rule into `_Spring.step` (or add a flex-specific step that snaps using `5e-4 * max(1, |target|)` / `0.005 * max(1, |target|)` before the wrapper threshold check), so width/height/drift settle at the same frames as upstream.

---

### 4. [Medium] New flex tests are weaker than the claims they support (`sawFlexDrift` is effectively vacuous; fidelity anchor tolerance widened 400×)

**Locations:**
- `pkg/droplets_ui/example/test/tab_bar_motion_cpu_test.dart:108-145`
- `pkg/droplets_ui/example/test/tab_variants_fidelity_test.dart:325-335`

**Problem:**
- `sawFlexDrift` (`tab_bar_motion_cpu_test.dart:129-134`) only checks `|lens.target.center.dx - restCenterX| > 20` during a drag that already moves the pointer by 6 × 45 = 270 px. The raw `_activeLensCenter()` target moves >20 px with **zero drift**, so this assertion passes even if `_flex.drift` is identically 0 or has the wrong sign.
- The test checks `pressScale` (a widget input), not the rendered lens rect, and never checks drift value/sign, lift rise, or that `sawFlexScale` represents actual lengthening/thinning (it merely differs from `baseScale` by >0.005).
- It claims zero rebuilds of `Text`/`TabBarGlyph` only; no count for `TabBarGlassSurface` (claimed in the measurement doc) or `AnimatedBuilder` closures. `maxScaleX > baseScale.width || minScaleY < baseScale.height` uses `||`, so lengthening alone satisfies it even without thinning.
- `tab_variants_fidelity_test.dart:325-328` relaxes the prior exact anchor assertion (`closeTo(..., 0.01)`) to `closeTo(..., 4.0)` for `target.center.dx`. That tolerance hides drift/spring divergence and could mask future regressions; the settled post-`pumpAndSettle` assertion only verifies drift returns to 0 at rest (which any decaying flex would).

**Concrete fix:**
- Assert actual drift: e.g., during a fast rightward sweep assert `target.center.dx < _activeLensCenter()` (or expose/compare `drift` magnitude > epsilon and sign follows upstream `speed < -0.001 ? -1 : 1`), and compute the expected target as `activeCenter + drift` from a deterministic reference frame trace. Assert both lengthening (`maxScaleX > baseScale.width`) and thinning (`minScaleY < baseScale.height`), count `TabBarGlassSurface` rebuilds, and keep the mid-drag anchor tolerance tight (e.g. compare against the upstream-derived drift value rather than ±4 px).

---

### 5. [Low-Medium] `_tick` rebuilds the bar transform layer on every lens/flex tick, and the "rise/size" springs keep the ticker alive without visual output

**Locations:**
- `pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart:854-874`

**Problem:**
- `_frame.value++` runs on every tick while `needsFrames` is true, including when only `_lensX`, `_lensW`, `_lensLift`, or `_flex` are moving and the bar's `grow/pull/strain` transforms are at rest. The comment says only the bar transform layer and lens layer listen, but the bar transform layer rebuilds unnecessarily for the full lens settle/flex tail.
- `_lensW`/`_lensLift` currently contribute `lensMoving`/`liftMoving` to `needsFrames` despite not affecting rendering (see Finding 2), extending ticker wakeups and rebuilds.

**Concrete fix:**
- Track bar-spring motion separately (`growMoving || xMoving || yMoving || strainMoving || _held || _raised`) and bump `_frame` only then; bump `_lensFrame` from lens/flex motion. Use `_lensW`/`_lensLift` in rendering or drop them from `needsFrames`.

---

## Verified Sound (No High/Medium Finding)

### `DropletSlidingSegmentedControl` 80 ms grace `pressed` fix
- `droplet_sliding_segmented_control.dart:242-277, 436-455`: on pointer-up entering grace, `_pointer = null` now runs inside `setState`; `DropletTabsOpticalLens.pressed` is `preview != null && _pointer != null` (`:442`), so `pressed` drops immediately while `apart` stays true via retained `_pressedValue/_previewValue/_appearX`. `_grace` still cancels on new `_down` (`:175`), clears on pointer cancel/commit via `_clearGesture` (`:231-232, 252-256`), and `didUpdateWidget` cancels grace and clears gesture when `groupValue` commits (`:95-102`). Keyboard path (`_key` + `RadioGroup.onChanged`) does not route through `_up`. No new state-mutation-during-build or timer-leak issue found.
- Source residual only: a test for re-pointerdown/keyboard during the 80 ms grace is not present, though the source paths look guarded.

### `DropletCarouselEdge` deferred `_shift` reset
- `droplet_carousel_edge.dart:332-348, 353-358, 534-544`: with `deferShiftReset: true` from `didChangeDependencies` and `LayoutBuilder`, `_source` is cleared synchronously so `active` is false for that frame (no stale shader draw), and `_shift.value = 0` is posted via `addPostFrameCallback` guarded by `mounted && _source == null && _shift.value != 0`. `_scheduleCapture()`'s own post-frame callback is registered after the reset callback in both call sites, and `_capture()` sets `_source` and `_shift.value = 0` together inside `setState` (`:478-491`), so there is no window where a fresh `_source` carries the old `_shift`. `_handleController` ignores scroll while `_source == null` (`:411-413`). No race found. Test covers resize mid-scroll.

---

## Test / Environment Observations

- **Example:** `flutter test test/tab_bar_motion_cpu_test.dart --plain-name "floating bar fast drag"` → **passed** (1 test).
- **Core re-run blocked by concurrent root edit:** `flutter test test/lens_completion_test.dart --plain-name "segmented control drops pressed"` and `test/droplet_carousel_edge_test.dart --plain-name "resize while scrolled"` both failed at **compile/load time**, not assertion time, on an uncommitted concurrent foundation edit outside Helium's control-fix set:
  - `lib/src/foundation/droplet_cohesion_surface.dart:371:7: Error: The argument type 'Object' can't be assigned to the parameter type 'Image'.` (`sourceKey` passed to `SharedExplicitBlur.acquire`).
  - I did not run the full 65 core + 30 example suites. The measurement doc's reported counts are for the earlier tree state before these concurrent foundation edits appeared.
- **Action for root:** reconcile `droplet_cohesion_surface.dart` (`_blurSourceKey` typing) before the final full test/dark/light/motion pass; then re-run `lens_completion_test.dart` and `droplet_carousel_edge_test.dart` to confirm the new core regression tests pass on the integrated tree.
- No commit, push, adb, subagents, worktrees, or visual claims were made in this review.
