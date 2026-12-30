# Final Independent Review — Control Fixes · 2026-12-30

- **Scope:** Uncommitted public control fixes in `pkg/droplets_ui/lib/src/controls/droplet_lens.dart` and `pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart` (H1, H2, M3, M4, L5 of [control-fixes-independent-2026-12-30.md](control-fixes-independent-2026-12-30.md)), plus updated [component-fixes-2026-12-30.md](../measurements/component-fixes-2026-12-30.md).
- **Reference:** private `../liquidglass_ui/build/fidelity-02/upstream` at `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`, `src/components/liquid-glass/glass-tab-bar-motion.ts` and `engine.ts` (`stepSpring`).
- **Mode:** Read-only source review plus targeted fake-clock test re-runs. **No visual, browser, Wasm, or device verification was performed.** Root's visual/motion capture remains the visual gate.
- **Concurrent root work:** Root is independently investigating Select query performance; untouched here.

---

## Findings (High / Medium)

### 1. [Medium] `_lensFrame` misses the final snapping tick, leaving stale optical/traveling state and unpainted final geometry

**Locations:**
- `pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart:881-911`
- Test coverage: `pkg/droplets_ui/example/test/tab_bar_motion_cpu_test.dart:105-235`

**Problem:**
- On the tick where a spring reaches its snap threshold, `_Spring.step(...)` sets the target and returns `false` (`:364-373`). In `_tick`, `lensMoving = lensXMoving || lensWMoving || liftMoving || clearMoving` is therefore `false` on that final tick. `_lensFrame.value++` runs only when `lensMoving || _flexBending || wasFlexBending` (`:910`).
- When flex never became active (`_flexBending == false` and `wasFlexBending == false`), the final lens tick changes state but notifies nobody. Example: a simple tap on the already-selected tab raises/lowers only lift and clear; flex stays at 1 with `_flexBending == false`. The clear-fade spring snaps from below its `0.005` wrapper threshold (`:873-880`) to `0` on its last tick with `lensMoving == false`, `wasFlexBending == false`, so `_lensFrame` is not bumped.
- Consequences:
  - The last built `DropletAnimatedLens` still has `externalOpen` above the `0.002` moving threshold (`droplet_lens.dart:733-734`) and `pressed == false`. Because the inner lens builder is a cached child of the `_frame` `AnimatedBuilder`, outer `_frame` rebuilds do not rebuild it. With the ticker stopped, the lens stays in optical `moving` mode and keeps `_traveling.value == true` (`droplet_lens.dart:574-578`) with no scheduled frame, despite debug spring state reading `0`.
  - Similarly, if lensX/lensW/lift are the last moving springs (slow drag with no flex), their final snap is not painted. `_lensX`'s scale-based snap threshold at target ~300 px is `5e-4 * 300 ≈ 0.15 px`, so the painted rect can remain up to ~0.15 px off the authoritative resting slot until an unrelated rebuild.
- The new rendered-rect test passes because `_flexBending`/`wasFlexBending` usually covers the final tick in the fast-drag trace, and it asserts debug spring values plus rect geometry only — not the built widget's `externalOpen`, `moving`, or `isTravelingOf` after a simple tap.

**Concrete fix:**
- Mirror the bar notifier's final-tick guard: capture `wasLensMoving = lensXMoving || lensWMoving || liftMoving || clearMoving` before stepping/branching (or retain previous `_lensMoving`), and bump `_lensFrame` when `lensMoving || wasLensMoving || _flexBending || wasFlexBending`.
- Add test assertions after a simple tap (no drag/flex) that the built `DropletAnimatedLens.externalOpen == 0`, `isTravelingOf` is false, and the resting material/rect are exact with `hasScheduledFrame == false`.

---

### 2. [Medium] `TickerMode(enabled: false)` reduced-motion path leaves the lens pinned to stale `externalRect`

**Locations:**
- `pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart:726-760` (`didChangeDependencies` `_reduced` check)
- `pkg/droplets_ui/lib/src/controls/droplet_lens.dart:570-585` (external early return before `snap`/`_reduced` snap)

**Problem:**
- The tab bar's `_reduced` includes the theme motion policy, `MediaQuery.disableAnimations`, and `accessibleNavigation`, but **not** `TickerMode.valuesOf(context).enabled`. `SingleTickerProviderStateMixin` mutes the bar's ticker under `TickerMode(enabled: false)`, so `_tick` never steps `_lensX`/`_lensW`/lift/clear.
- A tap/selection under `TickerMode(enabled: false)` therefore updates `_selectedIndex` and the lens `target`, while `_snapLens()` is only called in the keyboard/`_reduced` branch (`:1011-1016`) and `_reduced` is false. `externalRect` stays at the old `_lensX.x`. The scheduled `_lowerTimer` (wall-clock Timer, still fires while the ticker is muted) lowers the lens, but the geometry never moves.
- In `DropletAnimatedLens._sync`, the external branch returns at `:570-579` **before** the `target == null || widget.snap || _reduced || !_motion.enabled` snap path at `:581-584`. Its own `_reduced` is true under `TickerMode(enabled: false)`, so `_traveling` is forced false, yet the build still renders `externalRect` verbatim (`:695-708`) rather than snapping to `target`. Before this repair, the internal lens path snapped to the new target under `TickerMode(enabled: false)`, matching the repo-wide contract in other controls.
- Result: at rest after a selection under `TickerMode(enabled: false)`, the selected tab changes but the lens is stuck on the old tab until TickerMode is re-enabled.

**Concrete fix:**
- Include `!TickerMode.valuesOf(context).enabled` in the tab bar's reduced-motion condition (and dependency), reset all springs/states and `_snapLens()` on transition/selection as the existing reduced path does.
- In `DropletAnimatedLens`, decide and enforce reduced/snap semantics for the external contract as well (e.g., when `_reduced || widget.snap`, render/derive the canonical `target` geometry instead of raw `externalRect`, or explicitly reject/handle that combination).
- Add a `TickerMode(enabled: false)` test (not only `MediaQuery.disableAnimations: true`) verifying the lens snaps to the newly selected tab and reports no scheduled frame.

---

### 3. [Medium] New public `DropletAnimatedLens.externalRect/externalOpen` API lacks finite/pairing validation and has inconsistent defaults

**Locations:**
- `pkg/droplets_ui/lib/src/controls/droplet_lens.dart:133-157, 226-234`
- `pkg/droplets_ui/lib/src/controls/droplet_lens.dart:570-579, 695-772`
- `pkg/droplets_ui/lib/src/foundation/droplet_material.dart:19-21` (`DropletLightSpot` asserts)
- No core tests in `pkg/droplets_ui/test/lens_completion_test.dart` exercise `externalRect`/`externalOpen`.

**Problem:**
- `DropletAnimatedLens` is exported public API (`lib/widgets.dart:40`). `externalRect` is guarded by `isFinite && !isEmpty` in `_sync`/build (silently falling back to internal springs), but `externalOpen` is never checked for finiteness.
- With `externalOpen: double.nan`, `(widget.externalOpen ?? _open.x).clamp(0.0, 1.15)` returns `NaN`; `amount` is `NaN`, `glowStrength` is `NaN`, and `DropletLightSpot(amount: NaN)` fails its `assert(amount >= 0 && amount <= 16)` in debug (both comparisons false) and passes a NaN uniform toward the shader in release. This is reachable whenever a caller-driven spring/derived value produces NaN, while existing API inputs (`target`, `pressScale`) deliberately validate and throw.
- Pairing is also undefined: `externalOpen` may be supplied without `externalRect` (it then changes the pressScale/glow amount of the internal geometry), and when `externalRect` is supplied without `externalOpen`, `_sync` defaults it to `0` (`:573`) for `_traveling` while build defaults to stale `_open.x` (`:700`), so the two paths disagree if the lens transitioned from internal to external mid-press.
- `didUpdateWidget` correctly stops/restarts internal tickers when external rect appears/disappears and guards invalid rects, but there are no core tests covering external↔internal transitions, `snap`/reduced motion with external geometry, or non-finite inputs.

**Concrete fix:**
- Validate/assert `externalRect` and `externalOpen` are finite (and non-empty where applicable) at the same level as `target`/`pressScale`, require them to be paired (or define one consistent default for missing `externalOpen` in both `_sync` and build), and test invalid values plus `didUpdateWidget` transitions in core tests.

---

### 4. [Medium] Lift lowering still uses an analytic Timer from pointer-derived center, not the authoritative `_lensX.x` arrival condition

**Locations:**
- `pkg/droplets_ui/example/lib/catalog_variants/tab_bar_support.dart:982-1001, 1079, 1109`
- Upstream: `src/components/liquid-glass/glass-tab-bar-motion.ts:268-277, 288-295`

**Problem:**
- Upstream sets `arriving = |x.x - goal| >= 8` at release (actual spring state vs new goal) and each `step(dt)` clears `arriving`/sets `lowering` only when `|x.x - goal| < 8`; `raised` clears only after `raisedFor >= 0.22` measured in ticker `dt`. Lift expansion is gated on that actual arrival state.
- The public implementation still computes `visualCenter = _activeLensCenter()` (the pointer/target center, not `_lensX.x`), schedules a wall-clock `Timer` with an analytic estimate `log(distance / 8) / (zeta * omega)` from that center (`:989-999`), and sets `_raised = false` when the timer fires. With the new authoritative `_lensX` this is the one spring-derived behavior still not sampled from the actual spring state.
- On a fast drag the follow spring lags the target substantially (for the test's 45 px / 16 ms sweep, steady-state lag for `response 0.2, damping 0.85` is ≈150 px). For the test's 6-frame drag (`raisedFor ≈ 0.096 s`), `visualCenter ≈ 313`, selected slot center `309`, so `distance ≈ 4` gives `arrival = 0` and the timer fires after `0.22 - 0.096 = 0.124 s`. The actual `_lensX.x` is still tens of px (roughly ~30 px) from the goal then, so lift begins lowering well before upstream's `< 8 px` condition. The wall-clock Timer is also disconnected from ticker `dt` and from reduced/TickerMode lifecycle.
- This makes `_raised` (and therefore lift/clear/flex inputs) diverge from `glass-tab-bar-motion.ts:288-305` even though the individual springs now match.

**Concrete fix:**
- Replace `_scheduleLower`/Timer with upstream's per-`_tick` state machine: keep `_arriving`/`_lowering`, compare `(_lensX.x - lensGoal).abs() < 8` using the actual new slot-center goal, increment `_raisedFor` from tick `dt`, and drop `_raised` only when lowering and `_raisedFor >= 0.22`. Remove the analytic timer and the `visualCenter`-distance calculation.

---

## Verified Sound (No High Finding)

- **H1 / H2 / M3 repaired in source:** `_TabBarFlex`, `_tanh`/`_soft`, `_Spring.step`'s scale-based snap (`5e-4 * max(1, |target|)`, `0.005 * max(1, |target|)`), and the lens `settle`/`follow`/`size`/`rise`/`fade` spring parameters match `glass-tab-bar-motion.ts:72-146, 285-311` and `engine.ts:434-459` equations line-for-line. `_flex.step` receives the same authoritative `_lensX.x`-based center input as upstream (`barWidth/2 + pullX*sx + (lensX - barWidth/2)*sx`), drift is applied after the spring in `externalRect` (`center = lensX + drift*width`), and `DropletAnimatedLens.target` remains undrifted. Lift is rendered via `(lensW + 16*lift)*fw` and `(restHeight + 16*lift)*fh`, and the external path bypasses `pressScale`/`_open` clamping.
- **M4 tests strengthened:** `tab_bar_motion_cpu_test.dart` now checks actual rendered `Positioned` rect equality on every sampled frame, both `maxFlexW > 1.005` and `minFlexH < 0.995` plus rendered lengthen/thin thresholds, negative drift sign and rendered center behind `lensX`, partial interpolated lift, zero rebuilds of `DropletFloatingTabBar`/`Text`/`TabBarGlyph`/`TabBarGlassSurface`, and exact settled debug state. `tab_variants_fidelity_test.dart` retains the strict `closeTo(..., 0.01)` target anchor and verifies held lift reaches `110 × 70`. The test does not compare to an independent upstream reference trace, but spans the requested properties.
- **External didUpdate/ticker stop:** With a valid external rect, `_sync` stops the internal ticker; removing or invalidating it resumes the internal path; `control`/`follow` constructors force external params null; sample core tests pass. Gaps are the finite/pairing validation and reduced/snap handling in Findings 2–3.
- **MediaQuery reduced motion:** `MediaQuery.disableAnimations` path in the tab bar resets springs, snaps the lens, refuses pointer drag, and reports no scheduled frame; verified by the existing reduced-motion test. Only `TickerMode` handling is missing (Finding 2).
- **L5 split notifiers:** Bar `_frame` and lens `_lensFrame` are separate, and `_frame` includes `wasBarMoving` for the final bar tick. Lens-side final-tick coverage is missing (Finding 1).

## Test Runs (this review)

- `flutter test test/tab_bar_motion_cpu_test.dart test/tab_variants_fidelity_test.dart` → **17 passed**.
- `flutter test test/lens_completion_test.dart` → **8 passed**.
- I did not re-run the full example/core suites (measurement doc reports 21 + 19 on the integrated tree); no visual, browser, adb, commit, push, or source edits were made. Only this review document was written.
