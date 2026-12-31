# Tabs, floating bar, and lens — fidelity & cost review · 2026-12-31

Owned-scope review covering `DropletFloatingTabBar`, `TabBarGlassSurface`, `TabsVerticalDemo`, `DropletTabsOpticalLens`, and `DropletAnimatedLens` against upstream `64e81488d06060c6e5d3a4625a25d8fcf31afc0b` and baseline PUBLIC `4ed7923832755cbf96a52f7f506a3d6dcdf2eb59` (prior matched browser baseline: `browser-final-2026-12-30.md`, runtime `d5d261a5`). No browser builds, Chrome launches, or performance claims are included here; all code changes await root's paired capture and exclusive benchmark rerun.

## 1. CPU-vs-GPU diagnosis (`browser-final-2026-12-30`)

In the matched `d5d261a5` browser benchmark (`680×520 @ DPR 1`, `gzip`, `COOP/COEP`, `contention.suspected = false`), Flutter's **GPU process CPU was already lower than React's** across all six Tabs/TabBar combos (`89.3–118.3 ms/s` Flutter vs `146.9–266.1 ms/s` React). The gap was entirely **renderer process CPU**:

| Demo / theme | Renderer | Flutter rend / GPU (ms/s) | React rend / GPU (ms/s) | Flutter total / React total (ms/s) |
| --- | --- | ---: | ---: | ---: |
| `tabs-vertical / light` | CanvasKit | `348.7 / 113.5` | `130.8 / 167.1` | `465.6 / 305.3` |
| `tabs-vertical / dark` | CanvasKit | `335.1 / 106.9` | `141.0 / 177.5` | `445.7 / 325.8` |
| `tab-bar-basic / light` | Skwasm | `342.0 / 116.8` | `156.0 / 212.5` | `460.7 / 378.0` |
| `tab-bar-basic / dark` | CanvasKit | `364.7 / 118.3` | `146.8 / 188.6` | `489.5 / 344.0` |
| `tab-bar-lens / light` | CanvasKit | `379.0 / 110.5` | `185.8 / 266.1` | `495.5 / 463.1` |
| `tab-bar-lens / dark` | CanvasKit | `300.2 / 100.0` | `164.1 / 240.3` | `405.2 / 412.8` |

## 2. Owned files modified (mirrored PUBLIC + PRIVATE)

1. `example/lib/catalog_variants/tabs_vertical_demo.dart`
   - Moved live hold/drag/apart/settle/snap state onto `_lensRevision` (`ValueNotifier<int>`) wrapping **only** `DropletTabsOpticalLens` with the static 4-item `Column` passed as `AnimatedBuilder.child`.
   - Memoized the 4 static option label `TextPainter` widths on `(lang, scaler, direction)`.
2. `example/lib/catalog_variants/tab_bar_support.dart`
   - Canonical `const` shadow lists (`_floatingShadowLight`, `_floatingShadowDark`, `_panelShadow`) + `listEquals` in `_TabShadowPainter.shouldRepaint` (previously list identity always forced repaint for floating shadows).
   - Isolated `TabBarGlassSurface`'s passive `DropletSurface` + `40.8 px` Gaussian shadow blur inside `RepaintBoundary` and wrapped `DropletFloatingTabBar`'s static tab row inside `RepaintBoundary` (`_tabsCaptureKey`).
   - Added upstream `COVERS = 0.25` selected-tab ink switch via `_covers` (`ValueNotifier<bool>`), flipping only the selected tab between `accent` and `baseInk` at threshold crossings.
   - Added cached, clipped, `1 + 0.16 * size` magnified selected-color front label layer (`_TabBarAccentFrontPainter`, `repaint: _lensFrame`, `IgnorePointer` + `ExcludeSemantics` + `RepaintBoundary`).
3. `lib/src/controls/droplet_lens.dart`
   - Cached `_externalPair` in `_sync()` to avoid running `_validateExternal()` twice per frame.
   - Moved `DropletPressLight` / `DropletLightSpot` / `material.copyWith(...)` into the `resting == null || moving` branch so resting frames do not allocate and discard optical material objects.
4. `lib/src/controls/droplet_tabs_optical_lens.dart`
   - Tracked `_precachedMaterial` so `_capture()` calls `DropletSurface.precache(material, explicitSource: true)` only once per material instead of on every capture.
5. `example/test/tab_bar_motion_cpu_test.dart`
   - Added 5 regression tests and updated 2 drag/settle expectations from `0` to `<= 1` for the single `COVERS = 0.25` ink flip.

### Measured widget rebuild reduction (`TabsVerticalDemo` drag, 20 moves + 20 settle frames / 39 ticks)

| Widget | Before | After |
| --- | ---: | ---: |
| `Focus` / `_FocusInheritedScope` | `210 / 210` | `0 / 0` |
| `GestureDetector` / `RawGestureDetector` | `105 / 105` | `0 / 0` |
| `DropletActionTarget` / `FocusableActionDetector` / `Shortcuts` / `Actions` / `_ActionsScope` | `84` each | `0` each |
| `TabBarGlyph` / `Flexible` / `Text` | `84` each | `0` each |
| `ValueListenableBuilder<Set<WidgetState>>` / `Container` | `84 / 84` | `2 / 2` |
| `TabBarGlassSurface` | `21` | `0` |
| `DropletTabsOpticalLens.debugCaptureCount` | `0` | `0` |

## 3. Source thresholds & invariants (`64e81488`)

- **Floating tab bar (`glass-tab-bar.tsx`, `glass-tab-bar-motion.ts`):**
  - `COVERS = 0.25` (`glass-tab-bar.tsx:99, 225, 504`): selected tab switches from `accent` (`#0055B3` light / `#7AC0FF` dark) to `baseInk` (`#171717` light / `#FFFFFF` dark) while `_lensClear.x >= 0.25`; resting pill opacity `1 - up`.
  - `TAB_BAR.magnify = 0.16` (`glass-tab-bar-motion.ts:44`): front accent label layer zooms by `1 + 0.16 * _lensLift.x.clamp(0.0, 1.15)` about `lensRect.center`, clipped to the lifted stadium `RRect`.
  - Motion springs unchanged: `settle 0.4/0.85`, `follow 0.2/0.85`, `size 0.25/1.0`, `rise 0.25/1.0`, `fade 0.4/1.0`, `hang 0.22 s`, `lift 16 px`, arrival gate `< 8.0 px`, `createFlex` constants unchanged.
- **Vertical tabs (`glass-lens.tsx`):**
  - `OPTION_UNITS = 80`, `OPTICS = 0.9`, `TRAVEL_W = 0.12`, `TRAVEL_H = 0.35`, `HOLD = 100 ms`, `GRACE = 80 ms`, highlight fade `140 ms easeOut`, arrival band `0.06` along active axis, `leaving` stops at `bud.x < 0.02`.

## 4. Cached foreground capture invariants (`DropletFloatingTabBar`)

- Captures the real live `tabs` row (`_tabsCaptureKey` `RenderRepaintBoundary`) once via `toImage(pixelRatio: ratio)` and bakes a monochrome accent-tinted `ui.Image` with `ui.ColorFilter.mode(accent, BlendMode.srcIn)` (preserves exact `Geist`, `ReferenceIcon`, and `_HugeGlyphPainter` pixels; zero duplicate widgets or semantics).
- Cache key (`_AccentLabelKey`): `(width, brightness, accent, direction, textScaler, ratio, itemsSignature)` — never invalidated by `_lensFrame`, drags, holds, selection changes, or `_covers` flips.
- Drawn directly in `_TabBarAccentFrontPainter` (`repaint: _lensFrame`, no `saveLayer` allocation, early return when `alpha <= 0.002` or reduced motion) with alpha `_lensClear.x.clamp(0.0, 1.0)`.
- Native input/focus/semantics stay strictly on the live base row (`IgnorePointer` + `ExcludeSemantics` on overlay). Reduced motion clears and skips capture. Temporary and replaced `ui.Image` handles are disposed on replacement and unmount.
- No public API, `materials`, `surface`, or shader changes.

## 5. Test evidence (PUBLIC & PRIVATE)

- **Core:** `flutter analyze --no-pub lib/src/controls/droplet_tabs_optical_lens.dart lib/src/controls/droplet_lens.dart` → `No issues found!`; `flutter test --no-pub test/lens_completion_test.dart test/droplet_follow_lens_test.dart test/liquid_tabs_optical_test.dart` → **`+25: All tests passed!`** (both repos).
- **Example:** `flutter analyze --no-pub lib/catalog_variants/tab_bar_support.dart test/tab_bar_motion_cpu_test.dart` → `No issues found!`; `flutter test --no-pub test/tab_bar_motion_cpu_test.dart test/tab_variants_fidelity_test.dart test/tab_gallery_test.dart` → **`+28: All tests passed!`** (both repos).
- **Key new regression proofs:**
  - `vertical tabs drag does not rebuild option rows, focus scopes or track glass` (`debugCaptureCount == 0`, zero option/focus/glass rebuilds).
  - `vertical tabs apart hold opens after 100 ms and cancel clears without rebuilding option rows`.
  - `floating bar shadows reuse canonical lists and isolate background blur`.
  - `floating bar switches selected foreground ink to base ink at COVERS 0.25` (exact `#0055B3` ↔ `#171717` flip matching `clear >= 0.25`).
  - `TabBarGlassSurface RepaintBoundary still updates when live DropletScene backdrop changes` (center RGBA pixel switches red `r > b + 20` → blue `b > r + 20`).
  - `floating bar caches accent front label layer, clips/magnifies inside lens, preserves semantics` (`debugAccentCaptureCount == 1` across drag/settle, `>15` blue accent pixels inside lens over `Library`, `0` over uncovered `Profile`, `4` tab semantics nodes, dark switch re-captures to `2`, reduced motion clears snapshot).
- **Parity:** `diff -u` on PUBLIC vs PRIVATE `tab_bar_support.dart` differs only on `package:droplets_ui/droplets_ui.dart` vs `package:liquid_ui/liquid_ui.dart`.

## 6. Explicit residuals

1. **Rim-curl distortion on `uFront`:** upstream `engine.ts:1309` samples `uFront` with non-linear edge curl (`p - f.xy * (material + content)`) inside the lens shader. Our overlay matches the stadium clip, opacity fade, and `1 + 0.16 * size` lens-centered magnification; adding exact rim-curl distortion requires a second `uFront` shader sampler in the surface/shader layer (owned by the Slide agent, untouched here).
2. **`DropletFloatingTabBar` per-tick `DropletAnimatedLens` rebuilds:** still rebuilds `DropletAnimatedLens<String>` once per `_lensFrame` tick because existing test `tab_bar_motion_cpu_test.dart` asserts `widget.externalRect == drawn` every frame.
3. **`DropletTabsOpticalLens` dynamic `BoxShadow` / `travelMaterial`:** left unquantized per spring tick to preserve exact upstream `glass-lens.tsx:460-479` optics.
4. **Browser CPU & visual delta unmeasured:** widget/pixel tests do not quantify CanvasKit/Skwasm browser CPU or full-page capture parity; root's exclusive post-edit rerun against immutable `4ed79238` will measure both.
