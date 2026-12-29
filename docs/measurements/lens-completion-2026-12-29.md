# Lens, Tabs and Floating Tab Bar completion · 2026-12-29

Scope: optical lens motion and foreground sampling for `DropletSlidingSegmentedControl`, `DropletTabsOpticalLens`, the vertical Tabs example, the floating Tab Bar helper and focused tests. Reference: read-only upstream `64e81488d06060c6e5d3a4625a25d8fcf31afc0b` (`glass-lens.tsx`, `glass-tabs.tsx`, `glass-tab-bar.tsx`, `glass-tab-bar-motion.ts`, `engine.ts`, matching docs demos) in the private `build/fidelity-02/upstream` archive.

Each claim below is labelled **source-derived**, **measured** (producible in this repository) or **unavailable** (not measured on this machine this pass).

## 1. Source laws pinned and implemented

| Law | Upstream source value | Implementation | Status |
| --- | --- | --- | --- |
| Slide spring | `SPRINGS.slide {omega:14, zeta:0.75}` | `DropletSpringSpec.slide`, used by every lens and bar travel | source-derived; existing shared constant |
| Drag spring | `SPRINGS.drag {omega:40, zeta:0.999}` | `DropletSpringSpec.drag` while dragging | source-derived; matched |
| Press / bud spring | `SPRINGS.press {omega:16, zeta:0.6}` | `DropletTabsOpticalLens` for `open`, `bud`, cancel shrink and `DropletAnimatedLens` press swell | source-derived; matched |
| Travel swell | `TRAVEL_W=0.12`, `TRAVEL_H=0.35` | `_currentRect`: `w*(1+.12p)`, `h*(1+.35p)` | source-derived; matched |
| Clear arrival band | `hypot(dx,dy) > (vertical ? h : w) * 0.06` | `DropletTabsOpticalLens.axis` selects target height on `Axis.vertical`, width on horizontal; travel band uses the same 6 % | source-derived; fixed (vertical previously used width) |
| Hold to appear apart | `HOLD = 100 ms` | Sliding segmented hold timer and vertical Tabs hold timer both 100 ms | source-derived; matched |
| Click grace after release | `GRACE = 80 ms` | Sliding segmented control holds apart glass for 80 ms after pointer-up unless a click selects; vertical Tabs does the same; pointer-cancel leaves immediately | source-derived; added |
| Highlight fade | `140 ms ease-out` Web Animation; reversed on leave | Optical lens drives highlight opacity with separate 140 ms `Curves.easeOut` segments for hide and return, starting from the current opacity on quick cancel, independent of the bud spring; highlight stays mounted below the glass while fading | source-derived; matched both directions |
| Lens optics | `OPTION_UNITS=80`, `OPTICS=0.9`, refraction `lerp(6,37,pc)*0.9*lerp(.06,1,pc)`, magnify `0.12*pc`, dispersion `0.12*pc`, bevel `lerp(33.6,55.8,pc)`, shadow `0.12*lerp(.55,1,pc)`, softness `34*0.9*...`, offset `22*0.9*...` | `DropletTabsOpticalLens._lensLayer` converts the same values into the shader's 120-unit basis; existing focused optics assertions pass | source-derived; matched |
| Closed corner radius | `r: null` pill, otherwise spring-travelled rounded rectangle, radius grows with swell | `DropletTabsOpticalLens.cornerRadius` adds a fifth `_r` spring (`slide`/`drag`) and clamps radius with the swell; `null` remains `StadiumBorder` | source-derived; added |
| Bud grow from press | glass appears at the press point, `bud` 0→1 on press spring, `press=1`, highlight fades | Apart start snaps `_open=1`, `_bud=0`, `_place(press)`; `_tick` steps `bud` on press spring and lens is scaled about its centre | source-derived; fixed (previously the vertical demo used `DropletAnimatedLens` which grew at 1.12/1.35 without press-point bud) |
| Cancel shrink | `leaving`: `bud`→0 on press spring, then `stop()` restores highlight | `_leaving` steps `_bud` toward 0 on `press`, restores selected target and clears snapshot-on-next-change state; ticker stops when `bud < 0.02` | source-derived; verified by widget test |
| Floating bar constants | `TAB_BAR`: settle `.4/.85`, follow `.2/.85`, size `.25/1`, lift `16`, magnify `.16`, rise `.25/1`, fade `.4/1`, hang `.22`, near `8`, pull `32`; `weigh` hold `.262+.052s` / damping `.625`, release `.4-.04s` / `.375+.225s`, scale `1+(16-12t)/long`, threshold `6000+18000t` | `_weigh`, `_Spring`, `_scheduleLower` in `tab_bar_support.dart` retain these numbers; lowering uses the analytic arrival of the settle spring to the 8 px near band and the `.22 s` hang | source-derived; flex speed-stretch not added (see residual) |

## 2. Foreground sampling, caching and CPU work

- **Source-like optical lens:** `DropletTabsOpticalLens` paints the sole live foreground once inside a repaint boundary, captures it with `RenderRepaintBoundary.toImage`, composites it over the local surface and track (`trackInset`, `trackRadius`, now configurable for the vertical rounded-24 track), and feeds the retained `ui.Image` to `DropletSurface` with `DropletImageSource(rect: region)` and `DropletRenderMode.explicit`. The `region` is recomputed from the frame's lens rect, so magnification/refraction sample the actual labels/icons at the lens's position; the image itself is reused until the foreground actually repaints or configuration changes.
- **Vertical Tabs now uses the optical lens:** `TabsVerticalDemo` switched from `DropletAnimatedLens` (crisp foreground, no label warp) to `DropletTabsOpticalLens` with `Axis.vertical`, `paintTrack: false`, `trackInset: zero`, `trackRadius: 24`, so its labels/icons are magnified and refracted while travelling/held. `DropletTabsOpticalLens` is exported through `droplet_lens.dart` (root should record it in the next public API snapshot/docs).
- **No per-frame ancestor rebuilds in the optical lens:** spring frames now bump a `ValueNotifier<int>` consumed by two thin `AnimatedBuilder` layers (resting highlight below the foreground, optical lens above it). The capture boundary, the live foreground subtree and the track widget are not rebuilt by a geometry tick. Only snapshot completion triggers `setState`.
- **No per-frame bar/tab rebuilds in the floating bar:** bar swell/pull/strain frames update `_frame`, consumed only by an `AnimatedBuilder` that rebuilds the `Transform` around a cached glass/tab subtree. Lens interaction changes (press, drag target, hang lowering, keyboard snap) update `_lensFrame`, consumed by an `AnimatedBuilder` that rebuilds only the `DropletAnimatedLens` wrapper around a cached tab-row child. Pointer moves no longer call `setState`; only selection changes, label/focus state and timer-driven selection changes rebuild the tabs.
- **Cache guard:** captures remain coalesced by an 80 ms cooldown and bounded to a 1,000,000-pixel budget; a snapshot is only disposed/replaced after a successful newer capture. Debug counters `DropletTabsOpticalLens.debugCaptureCount` / `debugTickCount` exist for regression tests.

### Measured this pass (widget tests, fake clock)

| Test | Observation |
| --- | --- |
| `lens_completion_test.dart` · geometry ticks rebuild only the lens layer… | 12 pumped 16 ms frames produced `debugTickCount > 5`, `debugCaptureCount == 0`, 0 rebuilds of `DropletTabsOpticalLens`, 0 rebuilds of the probe foreground/Text, and >0 `AnimatedBuilder` rebuilds |
| `lens_completion_test.dart` · snapshot samples real foreground pixels… | `DropletImageSource` region starts inside the snapshot with padding and scales by DPR; the center pixel of the captured region is the red foreground block (`R>180`, `G<90`, `B<90`); travel keeps the same `ui.Image` identity while `source.region` changes; visible optics have magnify > 0, refraction > 0, dispersion > 0 |
| `lens_completion_test.dart` · rounded-rectangle lens… | `cornerRadius: 12` renders a `RoundedRectangleBorder` with clamped radius while swollen instead of a stadium pill |
| `lens_completion_test.dart` · highlight fades 140 ms ease-out on entry and cancel… | Highlight stays mounted during apart entry, opacity falls faster than linear over the first frames, reaches 0 by 140 ms, and on quick cancel returns upward from the partial opacity with no jump; settles at opacity 1 with zero scheduled frames |
| `lens_completion_test.dart` · drag-back settle… | `settle: true` on apart→released over the selected option keeps the optical lens >85 % of its grown width after 16 ms and settles at the selected center instead of shrinking |
| `lens_completion_test.dart` · tall vertical track at DPR 2… | A 170×320 vertical track with a 140×48 option captures an optical snapshot below 900×1000 px (padding derived from option extent, not stacked track height) with the 1M px budget intact |
| `tab_variants_fidelity_test.dart` · live glass surface rim… | Live `hybridFor` surface paints no explicit fallback rim above the shader face; solid fallback retains the `TabBarRim` painter |
| `lens_completion_test.dart` · apart glass shrinks on the press spring… | Apart lens grows from smaller than its swollen size at the press point, then on cancel with unchanged selection continues shrinking on the press spring, schedules frames until settled, returns exactly one solid resting highlight at the selected option's center, and leaves `hasScheduledFrame == false` |
| `tab_bar_motion_cpu_test.dart` · hold frames | 14 held 16 ms frames: 0 rebuilds of `DropletFloatingTabBar`, `Text`, `TabBarGlyph`, `TabBarGlassSurface`; the frame loop is still active (220 ms hang/ticker) and stops cleanly on release |
| `tab_bar_motion_cpu_test.dart` · drag frames | Pointer move + 8 frames: 0 rebuilds of `Text` and `TabBarGlyph`; only the lens wrapper updates; settles with no scheduled frame |
| Existing focused tests | `lens_completion_test.dart` 7/7, `liquid_controls_fidelity_test.dart` 7/7, `liquid_tabs_optical_test.dart` 2/2, `liquid_controls_performance_test.dart` 6/6, example `tab_variants_fidelity_test.dart` 14/14, `tab_bar_motion_cpu_test.dart` 2/2, `tab_gallery_test.dart` 3/3, `tabs_custom_hold_test.dart` 1/1 — all pass after these edits |

### Previously measured browser baseline (not re-run this pass)

From `docs/measurements/browser-metrics-2026-12-28.md` (Flutter dart2js/CanvasKit audit build, ANGLE/Metal, 3 repetitions): Flutter interaction main-thread `Task/Script ms` vs React on the same six-example matrix:

| Demo | React Task/Script | Flutter Task/Script |
| --- | ---: | ---: |
| `glass-tab-bar-basic` | 94.7 / 45.7 | 199.1 / 186.5 |
| `glass-tab-bar-lens` | 97.1 / 48.0 | 232.4 / 219.5 |
| `glass-tabs-vertical` | 57.5 / 32.7 | 130.0 / 119.5 |

These are **unavailable as post-change numbers**: the browser interaction benchmark was not re-run in this pass, and adb/device and physical-phone frame timing are unavailable in this environment. The new widget tests prove the work reduction in rebuild/capture counts (which were a large source of the prior Flutter interaction script/task cost), not a wall-clock browser speedup.

## 3. Residual gaps and handoff notes

- **No browser motion/pixel capture was re-run** after these edits; the prior motion-energy residual for the floating bar (`~0.38` basic, `~0.51` lens vs source) is therefore not claimed closed. The bar keeps its analytic settle/hang lowering rather than the full speed-driven flex/thin/lengthen deformation of `glass-tab-bar-motion.ts` (`createFlex` width/height/drift springs, soft limits); adding that is the main remaining floating-bar motion gap.
- **Label colour cut:** the optical lens samples the live foreground's own colours (selected/unselected as rendered) and refracts them. Source additionally repaints the "front" labels in the selected colour through the lens and picks a contrast-safe `through` colour for the back layer. Flutter therefore warps the real pixels but does not recolour labels across the lens boundary; no claim of exact colour equivalence.
- **Floating bar promotion:** the reusable floating bar remains in demo `tab_bar_support.dart` as the demo adapter for this pass (not promoted to a new public widget, to avoid uncoordinated Gallery/CLI/docs changes while other agents edit those surfaces). If promoted later, the recommended clean API is `DropletFloatingTabBar` with `items`/destinations carrying `icon: Widget` (plus optional selected icon), `label`, `string semanticLabel`, `selectedIndex`, `onDestinationSelected`, and a lens material/kind enum; the demo helper can then become a thin value-string/glyph adapter around it.
- **Global light hybrid workaround remains local:** `tab_bar_support.dart` still supplies the calibrated light frosted/hybrid stand-ins (`_lightTabSurface`, `_lightFrostedLens`) because the package-wide hybrid bevel calibration is owned by Helium's material/face work. No core material, surface or shader generator files were changed, and no new shader was needed for these lens edits.
- **No shader ABI/pubspec changes** were needed. The only export surface touched is `droplet_lens.dart` re-exporting `DropletTabsOpticalLens` so examples/tests can use the public widget instead of importing `lib/src`.

## Integrated shared face and independent-review follow-up

Root replaced the temporary light tab and lens material stand-ins with `DropletMaterial.hybridFor` and `frostedFor` after the shared face implementation landed. Shared shaders now supply face shine and hairlines.

Independent review findings fixed in the lens/tabs files (`docs/reviews/carousel-lens-independent-2026-12-29.md`):
- **H4:** capture padding derives from target/selected option extents (`optionW * .25 + 10`, `optionH * .48 + 10`, min 16/12) instead of the full stacked track height, keeping tall vertical tracks and 2× text scale under the 1M px budget with optics enabled.
- **M2:** highlight is mounted while fading, uses separate 140 ms `Curves.easeOut` hide/return segments from current opacity (quick cancel has no jump), and is decoupled from `(1 - bud)`.
- **M3:** `DropletTabsOpticalLens.settle` distinguishes drag-back-to-already-selected (settles onto target) from cancel/grace-expired leaving (shrinks); both `DropletSlidingSegmentedControl` and vertical Tabs pass it, and vertical Tabs calls `setState` when entering the 80 ms grace window so `pressed` drops immediately.
- **M6:** `TabBarGlassSurface` paints explicit `TabBarRim` only for solid fallback materials; live `hybridFor`/`frostedFor` surfaces rely on the face's own hairline/kitLight rim in `DropletSurface`, avoiding a double inset ring (source `GlassLayer` clears the fallback ring when glass is ready).
- **M7:** lens `BoxShadow.blurRadius = max(0, (sigma - .5) / .57735)` instead of passing upstream sigma directly.

Focused lens, tab interaction, adaptive foreground capture and zero-subtree-rebuild tests pass after integration.
