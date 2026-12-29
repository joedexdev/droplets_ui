# Popup cohesion cached frost prefilter — 2026-12-29

## Scope

Bounded opt-in for the anchored popup path only. `DropletCohesionSurface` gains
`prefilterFrost` (default `false`); `DropletAnchoredUnfold` passes `true` for its
popup overlay. All other cohesion callers keep the legacy finite-tap
`cohesion_edge_frost.frag` kernel unchanged, so existing full/static controls
retain their previously measured pixels and budgets.

Eligible materials are non-solid, non-tinted edge frost with `blurSigma > 0.01`,
`reflection == 0`, no `pressLight`, `frostEdge == 1` (±0.001) and
`frostMix >= 0.9999`. Everything else falls back to the existing shader:
unsupported frost edge/mix, tinted/clear, reflection/press materials (already
rejected by cohesion), high contrast, program load failure and failed/invalid
blur leases. The legacy `cohesion_edge_frost.frag` is byte-identical.

## Shader and source equations

- New generated asset (root registers in `pubspec.yaml` and CLI registry):
  `packages/droplets_ui/shaders/cohesion_edge_frost_prefiltered.frag`.
- `tool/generate_cohesion_shader.dart` emits it beside the unchanged legacy
  variants. The float uniform ABI is unchanged/append-only; the only new binding
  is a trailing `uniform sampler2D uBlurred` at sampler index 1.
- Legacy `lensFrost(at + bend, scaledSigma, taps, devicePx)` performs 24/32
  finite Gaussian taps (radius 2.5σ) per fragment. For pure default frost
  (`scaledSigma == sigma`) the generated variant replaces only that call with
  `sampleBlurredAt(at + bend)`; SDF union, bevel, refraction/bend, saturation,
  light, tint, shadow, rim and AA equations are unchanged. `sampleBlurredAt`
  uses the same `uSource.xy + p/uOutputSize*uSource.zw` clamp mapping as
  `sampleAt`.
- Blur lease: `SharedExplicitBlur.acquire(widget.source.image, _image, sigmaX,
  sigmaY, gamma: 1)` with `sigmaX = blurSigma * region.width / output.width` and
  `sigmaY = blurSigma * region.height / output.height` (source texels per
  logical pixel, including DPR through the region/output mapping). `gamma: 1`
  preserves legacy cohesion calibration; the face gamma cache is untouched.
- Cache state is invalidated by source-image identity, retained input image,
  source region, output size, material identity (including blur sigma) and DPR.
  The local lease is released on source/material/initialization change, when
  the fallback path disables prefiltering, and in `dispose()`. The shared
  `SharedExplicitBlur` refcount keeps sibling popup surfaces on one blur image
  and disposes it on the last release. Geometry-only animation reuses the same
  blur image; no capture, crop or filter image is created during paint or
  geometry frames.

## Pixel fidelity fixture

Test: `pkg/droplets_ui/test/cohesion_prefilter_test.dart` (uses real production
shaders/bindings, comparing `prefilterFrost: false` vs `true`).

- Fixture: colour pattern (4-stop gradient, alternating translucent tiles,
  3 px black diagonal line, white disc) mapped to a 120×80 rounded cohesion
  field, `DropletMaterial.frosted` (`blurSigma = 10`), DPR 1. Two source
  scales cover both prefilter downsample divisors:
  - 2.0× (240×160 source, sigma 20 source texels, divisor 2): mean absolute
    channel error **2.08 / 255**, p95 **5**, p99 **6**, max **10**;
    > 8: **6 / 9,600** pixels; > 16: **0**.
  - 2.75× (330×220 source, the phone DPR ratio, sigma 27.5 source texels,
    divisor 4): mean **2.29 / 255**, p95 **5**, p99 **7**, max **11**;
    > 8: **24 / 9,600** pixels; > 16: **0**.
  - Centre alpha differs < 3 / 255 in both.
- Hard-edge blur-support bound: 240×120 black/white split mapped to a 160×80
  interior field (sigma 15 source texels → 10 logical px). 25%–75% transition
  crossings on the centre row:
  - legacy: 73.17 → 86.50 px, span **13.33 px**
  - prefiltered: 72.75 → 86.50 px, span **13.75 px**
  - crossing difference ≤ 0.42 px; span difference 0.42 px (3.1%), both inside
    the asserted 8–22 px support bounds. The analytic Gaussian 25–75% width is
    ~1.35σ = 13.5 logical px.
- These are fixture bounds for the separable downsampled Gaussian vs the finite
  24/32-tap legacy kernel, not a pixel-identity claim. Exact same-source
  geometry/optics remain shared.

## Lifecycle / idle checks in tests

The permanent widget test also verifies:
- two surfaces with identical source/material/region/output share one
  `blurredImage`; removing one keeps it alive, removing the last disposes it;
- idle after settle schedules no frame (`hasScheduledFrame == false`) and keeps
  the same retained blur handle;
- geometry-only changes reuse the same blur handle;
- region size, output size, material sigma and source-image changes allocate a
  new blur and dispose the old one; DPR invalidation re-enters the key but
  shares the existing source/sigma cache entry instead of duplicating;
- unsupported `frostEdge` and a below-minimum sigma lease fall back to the
  legacy shader with `blurredImage == null`.

## Verification

- `dart analyze` on changed Dart files: pass.
- `dart tool/generate_cohesion_shader.dart --check`: pass; legacy cohesion
  shaders report no diff.
- `flutter test test/cohesion_prefilter_test.dart`: 4 passed.
- `flutter test test/liquid_anchored_unfold_test.dart`: 3 passed.
- `flutter test test/liquid_cohesion_shader_optimization_test.dart`: 6 passed.

No phone/browser speedup is claimed here; raster timing must be re-measured by
the root on the physical device after pubspec/CLI asset registration.
