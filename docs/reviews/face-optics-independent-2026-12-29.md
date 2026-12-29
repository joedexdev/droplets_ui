# Independent review — face optics (`0.2.0-dev.1`)

Date: 2026-12-29
Reviewer: independent review sub-agent
Scope:
- `pkg/droplets_ui/lib/src/foundation/droplet_material.dart`
- `pkg/droplets_ui/lib/src/foundation/droplet_surface.dart`
- `tool/generate_shaders.dart`
- the 8 generated `pkg/droplets_ui/shaders/surface_edge_frost*.frag` shaders
- `pkg/droplets_ui/test/droplet_face_optics_test.dart` and updated material tests

Reference compared read-only: `liquidglass_ui/build/fidelity-02/upstream` at `64e81488d06060c6e5d3a4625a25d8fcf31afc0b` (`glass-surface.tsx`, `engine.ts`).
No runtime/tool files were modified by this review.

## Verification performed

- `dart tool/generate_shaders.dart --check` → pass (generated shaders are reproducible)
- `dart tool/generate_cohesion_shader.dart --check` → pass (cohesion shader is unchanged)
- `dart tool/generate_merged_shader.dart --check` → pass
- `dart tool/frost_optimization/check_arithmetic_generator.dart` → pass
- `flutter test test/droplet_face_optics_test.dart` → 7/7 pass
- `flutter test test/droplet_material_fidelity_test.dart test/droplet_material_hybrid_test.dart` → 17/17 pass
- I did not rerun the author's wider 44-test related set or the concurrent lens edit.

Checked and found correct:
- ABI slot arithmetic for all 8 variants, including `vec3 uPressAim` (3 floats): non-press face starts at 42; press face at 53; live face at 60/71; bindings in `droplet_surface.dart` match `_bindFace` positions for every reachable asset combination.
- `DropletFaceProfile` participates in `DropletOptics.==`/`hashCode`, so `_ExplicitPainter`, `_RenderScenePaint`, and `_RenderLiveBackdrop` invalidate on face/dye changes; `_bindFace(null)` sets `uFaceMeta.x = 0` and preserves the legacy branch.
- Tone-map/chroma-compression, outer-bleed factor, dye formula, `faceFinish`, `faceHairline` alpha, and the `taps >= 32` `faceFrost` sample geometry match the pinned upstream equations.
- High-contrast mode disables the optical shader, backdrop filter, and hairline painter as intended; fallback tint tokens are unchanged.

## Findings

### F1 — High (source fidelity): face-calibrated preset values leak into unchanged legacy/cohesion renderers

Locations:
- `pkg/droplets_ui/lib/src/foundation/droplet_material.dart:625-686` (preset `optics.saturation` / `optics.light` changed)
- `pkg/droplets_ui/lib/src/foundation/droplet_cohesion_painter.dart:114-115`
- `pkg/droplets_ui/lib/src/foundation/droplet_cohesion_surface.dart:233`
- `pkg/droplets_ui/shaders/cohesion_edge_frost.frag:222-232` / `cohesion_edge_tinted.frag`

`DropletMaterial.frosted`, `.hybrid`, `.frostedDark`, and `.hybridDark` now carry face profiles, and their legacy `optics.saturation` / `optics.light` were changed to face-side values (`1.8→1.2`, `2.3→1.3`, `2.6→1.3`, `hybridDark.light 1.0→0.6`). `DropletCohesionSurface` and its shaders were deliberately left unchanged and do **not** read `optics.face`; they still apply the old `saturation → tint blend → top/rim light` pipeline directly from `material.optics`. Consequently, every preset material rendered through cohesion/merged controls is re-calibrated *without* receiving the face tone curve or blur:

- Input fields and layered search use `fieldMaterial()` (`DropletMaterial.frostedFor`).
- Button groups, action buttons, anchored unfolds, and morphs use `DropletCohesionSurface` with `frostedFor`/theme presets.
- Quantitative effect after the existing white tint (`0x80FFFFFF`, alpha 0.5): effective chroma `(1 - 0.5) * 1.2 = 0.60` vs the previous calibrated `0.90`; `frostedDark` `(1 - 0.58) * 1.3 = 0.55` vs `0.97`; `hybridDark` `0.47` vs `0.94` and rim light `0.6` vs `1.0`.
- The same leakage happens for any user material with a face profile that takes a non-face path (e.g. `bendMode: .radial/.bezel` or a surface that falls back from edge-frost), because `assetFor` selects legacy shaders by mode and `_attachEdgeFace` only touches the 8 edge-frost assets.

Fix: keep legacy shader inputs calibrated separately from face profiles (e.g. derive legacy-equivalent saturation/tint/light in the cohesion painter when `optics.face != null`, or add a face-aware cohesion variant), and cover input shells, button groups, and action buttons with a pixel-conformance test. Do not couple preset legacy optics to face-only calibration without updating all consumers.

### F2 — High (feature loss): `reflection` is silently discarded whenever `optics.face != null`

Locations:
- `tool/generate_shaders.dart:889-990` (`shadeFace` never reads `uDetail.w` / `uEnvironment`)
- generated `pkg/droplets_ui/shaders/surface_edge_frost_reflection.frag` (reflection code exists only in `shadeLensProfile`, lines ~246-300)
- `pkg/droplets_ui/lib/src/foundation/droplet_shader_programs.dart:44-59`
- callers that set reflection on preset materials: `pkg/droplets_ui/lib/src/controls/droplet_button.dart:1318-1334`, `droplet_popup_primitives.dart:391`, `droplet_slide_membrane.dart:716-739`, `droplet_badge_marquee.dart:71`

`assetFor` still selects `*_reflection.frag` when `reflection > 0`, and `canPrefilter` disables prefiltering, so the surface runs the expensive full explicit reflection program. But when a face profile is present, `main()` routes to `shadeFace`, which has no mirror/reflection stage at all (`uDetail.w`, `uEnvironment`, rim/under sampling are only implemented inside `shadeLensProfile`). Any `DropletMaterial.frosted/hybrid.copyWith(optics: ...copyWith(reflection: ...))`, including components that opt into `autoReflect`, therefore loses reflection entirely while paying the higher full-tap shader cost. Upstream explicitly supports mirrored face glass (`mirrorOf` uses `face.kitLight`/frost).

Fix: either port the reflection stage into `shadeFace` (using `detail.w`/`uEnvironment` and face-aware `mirrorOf`), or reject/disable `face` + `reflection` combinations explicitly and keep the old path for them; add a pixel test with a contrasting neighbor image.

### F3 — High (performance): spill adds 12–16 full-resolution texture reads per rim-band pixel on the default 1-read prefiltered path

Locations:
- `tool/generate_shaders.dart:884-886` (`faceAround` = `lensSampleRadius`, 4 taps)
- `tool/generate_shaders.dart:927-946` (spill: `far`, two `nearby` terms, and `delta` calls)
- generated `surface_edge_frost_prefiltered.frag` (and `_press_prefiltered`, reflection, live variants)

`shadeFace` executes the spill block for every pixel with `within < min(12, 0.6 * halfMin)` when `uFaceMeta.z > 0` (the default `spill = 1` for all built-in face profiles). It calls `faceAround` three times unconditionally — `far` plus two weighted `nearby` taps — and a fourth time for `delta` if `hue > 0.008`. Each call issues `lensSampleRadius`, i.e. **4 `sampleAt` reads** (16 reads total; 12 before the hue branch). On the prefiltered explicit/scene path, which previously did exactly **one** `sampleBlurredAt` read per interior pixel, typical controls (e.g. 40–56 px tall buttons/fields) have most of their area inside the 12 px rim band, so fragment sampling rises from ~1 to ~13–16 reads per pixel (~10–16×) for the default `frosted`/`hybrid` presets. The prefiltered variant even ignores its already-blurred `uBlurred` sampler here and reads unblurred `uInput`. In live/press variants the same block multiplies the 24/32-tap live blur cost at the rim.

There is also a fidelity consequence: upstream `around()` is one `textureLod` on a mipmapped/prefiltered surroundings picture (`engine.ts:1227-1231`), whereas `faceAround` is a 4-point box at ±`sigma*1.6` logical px (32 px apart) on the full-res input — aliasy and not the same blur.

Fix: give face spill a cheap surroundings source: on prefiltered paths sample `uBlurred` once per `around` call (or build an `uAround`-style low-res picture cached per frame/sigma); share the `far` tap in the `nearby` sum (it is already computed), compute `nearby` with 3 single reads, and only then sample `delta`; on live paths use 1–2 blurred/blurred-proxy taps or gate spill behind a profile flag where it is not worth it. Add a GPU/fragment-read budget benchmark for a 300×56 card/button at DPR 3.

### F4 — High/Medium (fidelity, default path): prefiltered production path omits gamma-weighted `faceFrost`; tests avoid it

Locations:
- `tool/generate_shaders.dart:775-779, 798` (`isPrefiltered` omits `faceFrost`; uses linear `sampleBlurredAt`)
- `pkg/droplets_ui/lib/src/foundation/droplet_shader_programs.dart:17-28` (`canPrefilter` true for all four presets)
- `pkg/droplets_ui/test/droplet_face_optics_test.dart:236-276` (forces `frostEdge: 1.002` to bypass prefilter)

All four presets have `reflection == 0`, `frostEdge == 1`, `blurSigma == 10`, so `canPrefilter == true` and explicit/scene surfaces — the default `DropletCard`, scene-backed controls, and most app surfaces — run `surface_edge_frost_prefiltered.frag`. In that shader the new `faceFrost` function is not emitted at all and `uBlurred` comes from linear `ui.ImageFilter.blur`; `gamma` (`1.4` light / `0.8` dark) never enters the blur. Upstream precomputes the frost with `pow(c, gamma)` averaging. The existing gamma test deliberately selects the non-prefiltered shader via `frostEdge: 1.002`, so the default path is untested and fails the fidelity claim in `DropletFaceProfile` docs/README. A 50/50 black/white split gives 0.5 linear vs `0.5^(1/1.4) = 0.61` (≈28/255 levels error) for light and `0.5^(1/0.8)=0.42` (≈20 levels) for dark; the author's own test threshold (`>12` levels) demonstrates the magnitude if that shader were used.

Fix: decide explicitly before publishing. Either implement a gamma-correct prefilter (e.g. a small gamma-encode/blur/decode render pass cached per frame/sigma, or select full `faceFrost` when exactness is required and budget permits), or downgrade the public docs/tests to state that default explicit/scene presets use a linear Gaussian approximation and add a non-prefiltered pixel test for the default material rather than a hidden `frostEdge` override. Also note tight `DropletImageSource` crops clamp `p + n*outer` / 60 px spill rays at the image edge; upstream reads the surrounding page.

### F5 — Medium (API/correctness): `copyWith(tint:)` dye forwarding is one-shot, stale, and diverges from fallback/high-contrast tint

Location: `pkg/droplets_ui/lib/src/foundation/droplet_material.dart:725-732` (and callers in `droplet_snack_bar.dart:339,391`, `droplet_badge.dart:212`, `droplet_action_button.dart:883-886`, `droplet_dialog.dart:328`, `gallery.dart:274,332`, `catalog_remaining_variants/dropdown_menu_group_demo.dart:129`)

The new branch only sets `face.dye = tint` when `tint != this.tint && face != null && face.dye == null`. Consequences:

- `final a = DropletMaterial.frosted.copyWith(tint: A); final b = a.copyWith(tint: B);` → `b.tint == B` but `b.optics.face.dye == A` forever; shader keeps tinting with A while fallback/high-contrast paint with B.
- There is no way to clear the auto-created dye via `copyWith` (`copyWith(tint: originalTint)` leaves dye A).
- `copyWith(tint: X, optics: customOptics)` skips the dye update entirely because `optics != null` short-circuits `nextOptics`.
- Any single tint change on a face material is reinterpreted as upstream `uFaceTint` dye — a separate upstream option — even for callers using `tint` as a fallback/state color (e.g. snack-bar background, badge background, action-button animated tint, theme transitions).

Fix: stop overloading `tint` as a hidden one-shot dye source. Add an explicit `dye`/`clearDye` parameter (on `DropletMaterial.copyWith`/`DropletOptics.copyWith` or a dedicated helper), or make dye derivation deterministic from `tint` on every copy while preserving an explicit-dye distinction. Add tests for two sequential tint changes, clearing, and fallback/high-contrast consistency.

### F6 — Medium (fidelity): exterior hairline gradient does not follow surface normals along straight vertical sides

Location: `pkg/droplets_ui/lib/src/foundation/droplet_surface.dart:1622-1664`

Upstream `faceHairline` multiplies `hairline` by `edge = mix(hairlineCap, 1, 1 - |n.y|)`, so a straight vertical side of a rounded rectangle/stadium has `n.y ≈ 0` along its **entire height** and keeps full flank alpha. `_FaceHairlinePainter` approximates the alpha with a vertical linear gradient from `capAlpha` at the top, `flankAlpha` at mid-height, and `capAlpha` at the bottom. On the straight left/right sides it therefore fades toward the cap value near top and bottom; for `frostedDark` (`hairlineCap == 0`) the hairline goes to **zero** near both ends of the vertical sides instead of staying at full flank opacity. This is visible on tall cards/menus/dialogs. Combined with the documented theme-brightness luma estimate (`0.93`/`0.08`), error can be ~2× on dark/light content (e.g. over a dark image in light theme, actual flank alpha clamps to 0.9 vs implemented 0.41; over bright content in dark theme, 0.49 vs 0.9).

Fix: derive hairline alpha from the actual outline normal/tangent (split straight sides vs corner arcs or draw through a tiny SDF shader/path gradient based on normal), and either sample backdrop luma near the rim from the image/scene or document the approximation as a known deviation with screenshot tests covering vertical sides, not only mid-side/top-center.

### F7 — Medium (API/correctness): `DropletFaceProfile.spill` is a boolean gate, not a factor

Locations:
- `pkg/droplets_ui/lib/src/foundation/droplet_material.dart:196` (`spill` documented as factor, assert 0..1)
- `tool/generate_shaders.dart:928-946` / generated shaders (`if (uFaceMeta.z > 0.0 && within < reach)`; `uFaceMeta.z` is never multiplied into the spill contribution)

Every value `0 < spill <= 1` produces identical full-strength spill; only `0` disables it. Passing `spill: 0.25` or interpolating `spill` in `DropletFaceProfile.lerp` has no visual effect until it crosses zero. Fix: multiply the spill `lit += ...` term (and/or `delta`) by `uFaceMeta.z`, regenerate all 8 shaders, and add a pixel test comparing `spill: 0.5` vs `1.0` and `0`.

### F8 — Medium (source fidelity, unverified claim): `hybridDark` kit-light branch reuses legacy constants rather than upstream kit lighting

Locations:
- `tool/generate_shaders.dart:955-990` (`uFaceMeta.y >= 0` branch)
- `pkg/droplets_ui/lib/src/foundation/droplet_material.dart:243-258` (`hybridDark`)
- upstream `engine.ts:2222-2380`

For `kitLight >= 0` the shader skips `faceFinish`/spill (matching upstream's `uFaceAim < 0`) but substitutes hardcoded legacy-style constants: top dim `0.3*0.6+0.02`, `inner = 0.1*kl`, rim/fresnel/caustic weights `0.55`, `0.02`, `0.08`, fixed `rimW`, fixed white bounce, and no pointer/light-direction lean. Upstream's kit path uses `uInner`, `uRimWidth`, `uRim`, `uFresnel`, `uCaustic`, `uBounce`, `uLightMix`/`uLightDir`, normal-based light cosines, and (when present) mirror/glow stages before caustic. The new face test only asserts the body-centre tone for `hybridDark` (`DropletFaceProfile.toneMap` / `_upstreamKitTopDimCenter`), so rim/edge agreement is unverified and strong `HYBRID.dark` claim rests on centre pixels. Fix: either port the upstream kit uniforms/equations used for `HYBRID.dark` (at least the emissive/rim/light terms) or scope the documentation claim to body tone and add rim regression tests (top/bottom/left/right half-res samples).

## Minor/non-blocking observations

- `_FaceHairlinePainter` draws only when `shape` is not an `OutlinedBorder` with a visible side; default `DropletDialog` shapes pass a 0.3 px side, so dialogs skip the new face hairline path entirely. Verify this is intentional or align dialog framing with the upstream frame model.
- `_FaceHairlinePainter` is gated on `optical`, which remains true if shader load fails (fallback `DecoratedBox` path), so a failed shader load could still paint the exterior face hairline around a plain tint fallback.
- `DropletFaceProfile.lerp` switches `kitLight` stepwise at `t = 0.5` while `hairline` lerps through non-zero values, so a `hybridDark ↔ hybridLight` theme animation briefly draws a hairline on the kit-light face and jumps lighting mode mid-transition.
- Add a performance/read-count regression test for the default prefiltered presets (F3) and a test that exercises the default `frosted`/`hybrid` explicit/scene path rather than `frostEdge: 1.002` (F4).
