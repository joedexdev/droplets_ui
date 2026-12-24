# Renderer convergence checkpoint

Base commit: `6f17749`; these results belong to the subsequent working-tree
renderer changes, not the historical production benchmark bundles.

## Verified Windows native results

The diagnostic image-filter probe found full render-target input textures
rather than lens-sized crops (320×224 at DPR1 and 640×448 at DPR2).
Identity sampling of target-relative fragment coordinates was exact. The
specialized live shaders now map from target pixels to lens-local logical
coordinates and back into the actual source texture. The old explicit
nonpress ABI remains unchanged. Mapping is recomputed during composition
to account for retained translation, rather than only during paint.

| Gate | Result | Evidence under `reference/results/convergence/` |
| --- | --- | --- |
| Native mapping probe | Identity MAE 0 at both DPRs, two sizes | `live-mapping.json`, `mapping-*.png` |
| Ordered live overlap vs pinned upstream | Interior MAE 0.54867, p95 3, SSIM 0.998385, exterior 0 | `composition-comparisons.json` |
| Pressed edge lighting vs pinned upstream | Interior MAE 0.22077, p95 1, SSIM 0.999610, exterior 0 | `composition-comparisons.json` |
| Moving live vs explicit | Six phases at DPR1/2; max MAE 0.000275, p95 0, exterior max 0; 30,269–136,816 changed pixels | `live-scroll-comparisons.json`, `live-scroll-*.png` |
| Generalized cohesion pinned droplet | Interior MAE 0.077944, p95 1, full-frame MAE 0.024558 | `cohesion-comparisons.json` |
| Four-shape animated clear/frost union | Minimum IoU 0.9999814, all analytic deep bridge pixels covered; zero clear/frost exterior alpha without shadow | `cohesion-comparisons.json`, `cohesion-*.png` |
| Retained scene recapture freshness | Build count 2→2, changed full-frame RGBA MAE 9.303704, equivalent fresh explicit RGBA MAE 0 | `scene-notify-*.png` |
| Retained scene geometry and lifecycle | DPR1/2 RGBA MAE 0; exactly two captures each, resize budget 120×60 pixels; three tests pass | `scene-shared-*.png`, `scene-explicit-*.png` |
| Live target collision and transform regression | 14 native cases, DPR1/2; supported target center tint MAE ≤0.740, every exterior maximum 0; ambiguous, rotated and unknown-ratio cases exact identity | `target-no-filter/live-target-edge-cases.json`, `target-no-filter/target-*.png` |
| Motion Studio | Desktop 1200×900 at DPR1 and mobile 393×852 at DPR2; both interaction tests passed | `gallery-corrected/motion-studio-*.png` |

Package analysis and all 40 package tests passed before the new gallery
contribution. Example analysis including Motion studio passed. Both
native live-convergence and cohesion test invocations exited zero. The
current scene suite also exited zero after fixing a non-const constructor
in the new regression. Capture publication demonstrably avoids inherited
consumer rebuilds in the tested stable foreground; no raster speedup has
yet been established.

The gallery's first native run found a Material ink-layer assertion on both
viewports; the colored panel now uses Material with its actual rounded shape.
The corrected run passed both interaction sequences, including the traveling
lens, selection, grouped toolbar, retained capture, separation and quality
selection. The original failed-run screenshots remain in `gallery/`.
The new asynchronous action/slide controls have nine dedicated passing
widget tests after correcting a test-only asynchronous frame flush. The
subsequent combined package run passed all 49 tests with clean analysis.

The four-shape union fixture is an analytic production geometry gate, not
a four-shape upstream optical comparison. The pinned droplet comparison
is the separate upstream optical gate. The new bounded cohesive surface
uses one explicit image, one edge material, one continuous ordered
smooth-min field (up to four shapes), and independent passive foreground
layout. It does not provide arbitrary live group merging, reflection,
press or mixed-material optics. Existing two-shape evidence is retained.

The mapping resolver currently recognizes the root view and the nearest two
repaint-boundary extents. Positive axis-aligned scale/translation is its
supported transform domain. Invalid mapping candidates retain their known
extent so that an invalid target cannot alias a differently mapped candidate.
The first target-edge test exposed extra engine resampling under rotation
even with identity shader output (center MAE 4.555 at DPR1, 1.487 at DPR2);
that failed attempt remains at `live-target-edge-cases.json`. Unsupported
root transforms now bypass submission of the backdrop filter entirely.
The corrected test passes without any threshold relaxation. Rotation,
shear, perspective and ambiguous or unrecognized target bounds are not
optically certified. Identity degradation cannot
pass a fidelity gate. The six-phase regression verifies changed pixels
and exterior preservation, not all possible nested layer trees.

## Reproduction

From `pkg/liquid_ui/example` on the pinned Windows SDK (use actual absolute
paths for the reference/output directories):

```powershell
flutter test integration_test/live_mapping_test.dart -d windows --dart-define=LIQUID_RESULT_DIR=<output>
flutter test integration_test/composition_test.dart -d windows --dart-define=LIQUID_REFERENCE_DIR=<reference/captures> --dart-define=LIQUID_RESULT_DIR=<output>
flutter test integration_test/live_convergence_test.dart -d windows --dart-define=LIQUID_RESULT_DIR=<output>
flutter test integration_test/live_target_edge_cases_test.dart -d windows --dart-define=LIQUID_RESULT_DIR=<output>
flutter test integration_test/cohesion_test.dart -d windows --dart-define=LIQUID_REFERENCE_DIR=<reference/captures> --dart-define=LIQUID_RESULT_DIR=<output>
flutter test integration_test/scene_test.dart -d windows --dart-define=LIQUID_RESULT_DIR=<output>
flutter test integration_test/motion_studio_test.dart -d windows --dart-define=LIQUID_RESULT_DIR=<output> --dart-define=LIQUID_GALLERY_CASE=all
```

Run separately; these are debug optical/geometry gates, not performance
benchmarks. The historical scrolling Profile cohort was not equivalent
(MAE 9.9322); a fresh matched production Profile comparison is required
before interpreting performance rankings. The retained scene notification
optimization is also not yet a measured raster-tail improvement.

