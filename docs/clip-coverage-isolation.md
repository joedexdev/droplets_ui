# Native opaque clip coverage isolation

`pkg/liquid_ui/example/integration_test/clip_coverage_isolation_test.dart`
is a standalone diagnostic for the fractional coverage failure documented
in [the optical motion centroid audit](optical-motion-centroid-audit.md).
It uses the same stage dimensions, original phase geometry, `ClipPath`
with `ShapeBorderClipper` and antialiasing, and nominal `CustomPaint` size
as the optical fixture. Paint is opaque solid color, so source image
sampling, optical uniforms, and shader blending are absent.

Five modes share the same widget layout and paint coordinates:

| Mode | Draw primitive | Clip |
| --- | --- | --- |
| `exact` | `drawRect(Offset.zero & size)` | AA rounded shape |
| `inflated` | Rect inflated by `1 / dpr` | Same AA shape |
| `transformAware` | Rect inflated by `1 / (dpr * scale)` | Same AA shape |
| `clipFill` | `drawPaint` | Same AA shape |
| `unclippedExact` | Exact rect | `Clip.none` |

The last mode has a separate rectangular oracle. Its straight horizontal
edge probes can be compared to the clipped modes, but full silhouette
differences are not comparable because its corners are intentionally square.
`clipFill` is a diagnostic, not a proposed unbounded production draw.

Each mode is captured at DPR 1 and 2 for original phase 0 (integer control),
.25 and .75 (original failing states), and phases .25 and .75 with a
uniform 0.25x ancestor transform anchored at the shape's top-left. The
transform keeps local layout and radius unchanged. At DPR1 the downscaled
vertical extents are [62.5, 87.25] and [59.5, 85.75]; at DPR2 the bottom
edges therefore still land on fractional device-pixel boundaries. The
local margin of `1/dpr` spans only one quarter of a physical pixel under
this transform, whereas the transform-aware margin spans one full pixel.

## Run after the frozen batch

Use a fresh result directory from `pkg/liquid_ui/example`:

```powershell
flutter test integration_test/clip_coverage_isolation_test.dart -d windows --reporter expanded --dart-define=LIQUID_RESULT_DIR=../../../reference/results/performance-milestone/clip-coverage-isolation
```

The test retains 50 PNGs and `clip-coverage-isolation.json`. The report
includes actual layout and transformed bounds, full-mask IoU, exterior alpha
and count (more than two physical pixels from the analytic silhouette),
deep interior opacity, binary and alpha-weighted centroid errors, integrated
reference coverage and L1 coverage error. The integration is exact for
straight horizontal edges and the rectangular control, with 8x8 subcell
integration at curved boundary cells. The `horizontalAlphaRows` entry gives
actual and exact expected values for three adjacent rows per edge and three
columns per row. Pairwise alpha differences are reported for the clipped
modes and straight-edge comparisons against the unclipped control.

All modes and captures are collected before checking sanity invariants
(exterior alpha zero, deep interior opaque, integer control alpha error
at most 32). Fractional `straightEdgePass` and `centroidPass` retain the
32-alpha and .25-logical-pixel thresholds, respectively, but are reported
as outcomes rather than asserted across all modes: this diagnostic must
permit a deliberately reproduced failing mode to be compared with its
controls. Passing this standalone test does not imply the optical motion
gate passed. The latter still needs its own native acceptance.

Interpret the results using the actual alpha values, not just centroid:

- If `exact` loses the bottom fringe and either inflated mode or
  `clipFill` restores the expected alpha, the draw/clip interaction is
  supported as a cause in the opaque control. Check exterior and all
  other gates before transferring that correction to optical painting.
- If all clipped variants lose the same fringe but the unclipped exact
  draw has appropriate straight-edge alpha, the rounded clip path or
  its rasterization/culling is implicated. If the unclipped draw is
  also biased, primitive rasterization is a plausible contributor.
- If the solid-color exact mode passes while the optical fixture fails,
  the solid paint control has not reproduced the bug. Investigate the
  shader-backed draw pipeline, display list/layer context and culling;
  do not treat solid paint as proof of a shader fix.
- If local inflation fails under downscale but transform-aware inflation
  restores coverage, the margin must account for the actual transform.
  This fixture tests only positive uniform scale, not arbitrary matrices.
- An exterior leak or missing opaque interior is a failed sanity check,
  even if the centroid or edge probes look correct. An unbounded
  `drawPaint` is particularly unsuitable as a production substitute
  without proving the clip and compositing contract.

All captures use Flutter's native `RepaintBoundary.toImage`, not a CPU
rendering approximation. The independent analytic oracle is CPU-only.
The fixture does not exercise optical shader mapping, transformed scene
capture, backdrop layers, ordered transparency or runtime performance;
these remain separate production acceptance requirements.

## Native Windows result, 2026-12-08

The 50 captures and sanity checks passed. Evidence: `reference/results/performance-milestone/clip-coverage-isolation/`.
At DPR1 and phases .25/.75, the exact clipped rect has straight-edge alpha
error 65.5; both inflated and clip-fill variants reduce it to 0.5. At
0.25 ancestor scale, transform-aware inflation reduces the error to 0.5
in all four DPR/phase cases, whereas nominal inflation reaches 32.75 in
one case. Exterior alpha remains zero in every mode against its own oracle.
The transformed clip-fill and transform-aware binary centroid errors are
at most 0.208 logical pixels. The integer controls retain zero edge error.
These isolate the interaction of draw and clip coverage, not the entire
shader-backed trajectory defect. Production optical verification is separate.
