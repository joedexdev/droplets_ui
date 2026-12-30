# Independent Foundation Rendering Review — 2026-12-30

Reviewed repo: `/Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public` (uncommitted foundation diff only).

Files reviewed:
- `pkg/droplets_ui/lib/src/foundation/droplet_scene.dart` (lines 200–310, 650–730, 800–1485)
- `pkg/droplets_ui/lib/src/foundation/droplet_surface.dart` (lines 70–210, 310–360, 900–1425)
- `pkg/droplets_ui/lib/src/foundation/droplet_cohesion_surface.dart` (lines 290–580)
- `pkg/droplets_ui/lib/src/foundation/droplet_prefilter.dart` (lines 1–302)
- `pkg/droplets_ui/lib/src/foundation/droplet_scene_capture_plan.dart` (lines 1–250)
- `pkg/droplets_ui/lib/src/foundation/droplet_scene_regional_capture.dart` (lines 1–28)
- `pkg/droplets_ui/test/foundation_rendering_regression_test.dart` (lines 1–315)
- Supporting consumer boundary check: `droplet_auto_merge.dart`, `droplet_backdrop.dart`, `droplet_bottom_sheet.dart`, `droplet_dialog.dart`, `droplet_button.dart`, `droplet_popup_primitives.dart`.
- Prior audit read: `docs/reviews/rendering-audit-2026-12-30.md`.

No runtime edits, commits, pushes, or pub changes were made. Concurrent peer edits to control files were ignored and not attributed to this patch.

## Verdict

**Approved with 2 bounded Medium findings (0 High).**
No ABI, shader, stale-geometry, use-after-dispose, or fail-closed safety regression was found in the three foundation files.

## Verification run

From `/Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/pkg/droplets_ui` (Flutter `/Users/youssefdawoud/Documents/work/flutter/bin/flutter`):

- `flutter analyze lib/src/foundation/droplet_scene.dart lib/src/foundation/droplet_surface.dart lib/src/foundation/droplet_cohesion_surface.dart test/foundation_rendering_regression_test.dart` — **No issues found (1.4s)**.
- `flutter test test/foundation_rendering_regression_test.dart test/cohesion_prefilter_test.dart test/liquid_scene_regional_capture_test.dart test/liquid_shared_explicit_blur_test.dart` — **18/18 passed (6s)**.

## Findings (High / Medium only)

### M1 — Sibling blur sharing drops across high-contrast fallback + restore on a clone handle

- **Locations:**
  - `pkg/droplets_ui/lib/src/foundation/droplet_cohesion_surface.dart:335-337` (`_releaseBlur` clears `_blurSourceKey = null`)
  - `pkg/droplets_ui/lib/src/foundation/droplet_cohesion_surface.dart:355-358` (`sourceKey` falls back to `suppliedKey` when `_blurSourceKey == null`)
  - `pkg/droplets_ui/lib/src/foundation/droplet_cohesion_surface.dart:541-543` (`if (highContrast) { _releaseBlur(); ... }`)
- **Impact:** If sibling surfaces `A` and `B` share one `SharedExplicitBlur` entry under source handle `S`, and `A` updates to clone `C = S.clone()`, `A` preserves `_blurSourceKey = S` and continues sharing `B`'s lease. If `A` then enters `highContrast: true`, `_releaseBlur()` clears `_blurSourceKey` (refcount drops 2 → 1; `B` keeps `S` alive). When `A` exits high contrast while still receiving `C`, `_blurFor` calls `SharedExplicitBlur.acquire(C, _image, ...)` and allocates a **duplicate** blur image under `SharedExplicitBlur`'s `Expando<Map<PrefilterKey, SharedExplicitBlur>>` for the same underlying image. (Note: `Expando` keying by `ui.Image` object identity is pre-existing and matches `droplet_surface.dart:184`, so initial sibling mounts with distinct clone handles already had this behavior; correctness, pixels, and disposal are unaffected.)
- **Fix:** Either document this fallback/restore clone-alias boundary explicitly, or keep a separate `_retainedBlurSourceKey` across high-contrast `_releaseBlur()` (clearing it only on non-clone replacement in `didUpdateWidget` at lines 405–412 and in `dispose()`), weighing the trade-off of holding a Dart `ui.Image` wrapper reference while high contrast is active. A fuller fix would key `SharedExplicitBlur` by an underlying image identity rather than the Dart wrapper.

### M2 — Conditional `DropletSceneFrame.maybeOf` caller misses pre-toggle legacy registration when settled across `regionalCapture: false → true`

- **Locations:**
  - `pkg/droplets_ui/lib/src/foundation/droplet_scene.dart:1463-1465` (`registry` exposed only when `widget._painter == null && _regionalEnabled`)
  - `pkg/droplets_ui/lib/src/controls/droplet_bottom_sheet.dart:302-305` (`DropletSceneFrame.maybeOf(context)` called only inside `if (y != _lastY)`)
- **Impact:** While `regionalCapture == false`, `_SceneScope.registry` is now `null`, so a consumer that invokes `DropletSceneFrame.maybeOf(context)` only conditionally during motion is neither added to `_demandRegistry._legacyElements` nor registered as a `_SceneScope` dependent. Previously, its earlier motion frame had already latched it into `_legacyElements`. If the sheet settles and `regionalCapture` is then toggled `false → true`, the sheet does not rebuild, so the initial post-toggle capture can be regional until `y` changes again. Pixel safety remains intact: when `y != _lastY` fires again, `maybeOf` registers the element, `onLegacyCaller` triggers `_invalidate(declared: false)` for full-stage recapture, and any out-of-crop position fails closed via `regionForDemand == null` + `requestCoverageRecapture()`.
- **Fix:** Call `DropletSceneFrame.maybeOf(context)` unconditionally in `droplet_bottom_sheet.dart`'s `AnimatedBuilder.builder` (matching `droplet_dialog.dart:572`), or route sheet geometry invalidation through a non-legacy helper; otherwise document that conditional `maybeOf` callers register lazily upon first invocation after regional capture is enabled.

## Checklist summary

- **Cache identity / clone alias (`droplet_cohesion_surface.dart`):** `_blurSourceKey` is typed as `ui.Image?`; `_image.isCloneOf(...)` guards both `didUpdateWidget` and `_blurFor`; `_blurLease` and `_blurSourceKey` are cleared together in `_releaseBlur()`. Blur creation always reads from the state's own live `_image` clone, never from `_blurSourceKey` (so caller disposal of `S` after passing `C` does not crash or leak native memory).
- **Fallback / restore disposal (`droplet_cohesion_surface.dart`):** Entering `highContrast` calls `_releaseBlur()` before returning `tinted()` (covering both cached and `FutureBuilder` branches), dropping the refcount and disposing the blur image when last user. Restoring normal contrast reacquires and matches initial RGBA pixels; unmounting disposes the restored image.
- **Regional disabled → enabled & legacy fail-closed (`droplet_scene.dart`):** Toggling `_regionalEnabled` increments `_configuration`, clears the frame, invalidates, and swaps `_SceneScope.registry` from `null` to `_demandRegistry`. `_SceneScope.updateShouldNotify` checks `registry != oldWidget.registry`, forcing dependent `maybeOf` and `subscribeSurface` consumers to rebuild and register/attach before regional capture proceeds. (See M2 for the single conditional `maybeOf` caller.)
- **No stale geometry regression (`droplet_surface.dart`):** When `_registry == null && !frame.isRegional`, skipping `SceneCaptureDemand` and `localReach` removes only dead work (`_registry?.report` was a no-op). Boundary checks, transform validation, and full-source `region` calculation are unchanged; `frame.isRegional` remains handled.
- **Regression test (`foundation_rendering_regression_test.dart`):** Clean and deterministic; covers actual `ui.Image` allocation/disposal and RGBA pixel identity for clone/high-contrast/restore, plus full-source move invariance and `false → true` regional toggle with a legacy consumer. (Could optionally add a sibling clone + high-contrast restore assertion if M1 is fixed.)
