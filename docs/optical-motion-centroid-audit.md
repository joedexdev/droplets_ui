# Fractional-position optical silhouette audit

The native Windows evidence in `reference/results/performance-milestone/optical-motion/`
contains a failed binary-centroid gate. Preserve these PNGs and JSON verbatim;
put candidate native outputs in a new directory. The limit remains **0.25
logical pixels**, the mask still uses `alpha >= 128`, and the analytic reference
is still the intended rounded rectangle, not the measured image.

## Independent retained-pixel evidence

Run from the repository root (Pillow is already present in the Windows
workspace; no package installation is needed):

```powershell
python -B tool/audit_optical_motion_centroid.py reference/results/performance-milestone/optical-motion --samples 16
```

The script computes ideal point-sampled and area-integrated masks from the
original fixture's interpolated rectangle and radius, then measures signed
centroid offsets of the decoded PNG alpha. Only pixel cells within half a
pixel diagonal of the signed-distance boundary are supersampled; other cells
have analytically known coverage. For the two failing phases the 16x16
subcell computation gave:

| DPR / phase | Ideal point centroid error | Ideal integrated centroid error | Actual binary dx / dy (logical px) | Actual binary error | Actual alpha-weighted error |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 / .25 | 0 | 0 | +.002921 / -.289169 | .289184 | .151188 |
| 1 / .75 | 0 | 0 | -.039871 / -.285409 | .288180 | .150450 |

At phase .25 the ideal straight horizontal boundaries are y=62.5 and
y=161.5. At the center column the top cell (row 62) has alpha 128, while
the opposite bottom cell (row 161) has alpha **0**. At phase .75 the
corresponding cells are rows 59 and 164, again alpha 128 versus 0. The ideal
coverage is 0.5 for all four cells, so the bottom cells should have alpha
approximately 128. At DPR 2 these boundaries fall on integer device-pixel
edges and the corresponding centroid errors are .011310 and .009338 logical
pixels. All integer-boundary center-column probes match full/zero coverage.

Using `alpha >= 129` happens to yield a zero binary centroid error for both
failed DPR1 images; the stricter threshold discards the surviving top ties.
Using alpha-weighted centroid also happens to pass .25. Neither is a valid
fix: both conceal missing coverage. Actual coverage L1 error versus the
integrated ideal is 82.990 and 89.521 equivalent fully covered pixels at
these phases. The original binary gate is retained, and the test now also
requires each of 18 analytically calculated straight-edge alpha probes to
be within 32 alpha levels of the ideal. A missing half-pixel is a 127.5-level
error. This added assertion cannot pass by merely dropping both half-pixels.

## Source analysis and candidate fix

`LiquidSurface.build` wraps both explicit and scene shaders in the same
`ClipPath(ShapeBorderClipper(...))`, which defaults to antialiasing.
`_ExplicitPainter.paint` fills precisely `Offset.zero & size` via
`canvas.drawRect`; `_RenderScenePaint.paint` uses the same rectangle after
translating by its paint offset. Their uniform binding uses the original
logical size and source region. The explicit press shader's `sampleAt`
maps local coordinates to the normalized source region; its output blends
the source and glass, both alpha one for this opaque fixture. The shader's
signed-distance smoothstep blends optical shading, not coverage against
transparent black. Thus the missing bottom half-row is consistent with the
fill primitive's fractional-edge coverage intersecting the outer AA clip,
or with clip rasterization itself; the retained pixels alone cannot separate
those cases. Fresh remounts and reverse replay are pixel exact, and the
independent ramp displacement passes, so stale uniform/source mapping is
not supported as a cause of this specific alpha failure.

First try changing only the optical draw rectangle in those two paint paths
to `(Offset.zero & size).inflate(1 / dpr)` (using `_dpr` in scene paint).
Keep the local canvas origin, logical size, normalized source mapping,
shader ABI, clip shape, clip mode and child paint order identical. This
should cover the physical AA fringe at unit scale and leave the original
outer shape as the sole geometric coverage authority; the extension is
output draw coverage, not a change to captured source reach or the optical
field. A larger physical footprint is unnecessary for the untransformed
fixture. If fractional clip rasterization itself is the cause, this change
may fail; then independently compare identical opaque solid paint under
the same fractional `ClipPath` with exact-sized, inflated and clip-filling
draw primitives. Do not change the reference geometry to match raster bias.

Risks to verify: `CustomPaint` has a nominal local paint bound, and an
ancestor clip may be separately composited; display-list culling could still
truncate an expanded draw. Do not replace the bounded draw with unbounded
`drawPaint` without checking layer and cull semantics. A shrinking ancestor
transform can also require a larger local margin to cover one device pixel;
test fractional translation and positive downscale rather than assuming
`1/dpr` covers arbitrary transforms. Do not expand the outer clip or paint
above children; neighboring transparent surfaces and ordered composition
must retain their original coverage. If the renderer needs a larger local
margin, derive it from the actual transform or a proven conservative clip
bound, and validate exterior leakage and cost. Live backdrop and cohesion
have different draw semantics and should not receive this change by analogy.

## Native acceptance to execute under the prime's serialized lock

From `pkg/liquid_ui/example`, create a new output directory distinct from
the original failed evidence and run:

```powershell
flutter test integration_test/optical_motion_test.dart -d windows --reporter expanded --dart-define=LIQUID_RESULT_DIR=../../../reference/results/performance-milestone/optical-motion-coverage-candidate
```

Require all existing gates (IoU >= .99, exterior alpha zero, centroid <= .25,
fresh/reverse delta, adjacent optical changes, independent physical-pixel
displacement <= 1) and the new straight-edge alpha gate. Retain both failed
and candidate output directories. Rerun the independent Python audit on the
new directory, especially the two half-pixel rows. Then run the existing
scene and ordered composition integration tests in distinct output directories
and a scene equivalent of the fractional position fixture, including a
downscaled ancestor if the same draw change is applied there. Verify that
ordinary integer-aligned interiors and exterior regions retain their prior
pixels. Performance must be measured separately after correctness acceptance.

This is source analysis and CPU evidence, not a native candidate result. No
foundation or shader edits, native builds, or native tests were executed by
this audit.
