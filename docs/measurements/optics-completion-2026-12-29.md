# Optical face family completion · 2026-12-29

Scope (canonical public repo `liquidglass_ui_public`):
- `pkg/droplets_ui/lib/src/foundation/droplet_material.dart`
- `pkg/droplets_ui/lib/src/foundation/droplet_surface.dart`
- `tool/generate_shaders.dart` + the 8 generated `pkg/droplets_ui/shaders/surface_edge_frost*.frag` shaders
- `pkg/droplets_ui/test/droplet_material_fidelity_test.dart`
- `pkg/droplets_ui/test/droplet_material_hybrid_test.dart`
- `pkg/droplets_ui/test/droplet_face_optics_test.dart`

Unchanged by design:
- `shaders/optics.glsl`, `cohesion_edge_*.frag`, `merged_edge.frag`, and all `clear`, `radial`, `bezel`, and `tinted` shaders.
- `pkg/droplets_ui/pubspec.yaml` (no new shader registrations needed) and `droplet_shader_programs.dart` (existing 8 `surface_edge_frost*.frag` asset names retained).
- `droplet_lens` / sliding / tabs optics (lens agent), carousel standalone edge shader (carousel agent), popup stretch & select (root).

Reference: upstream pin `64e81488d06060c6e5d3a4625a25d8fcf31afc0b` (`glass-surface.tsx:84-163`, `engine.ts:1240-1288,1616-1686,1964-2050,2178-2378`).

---

## 1. Typed API: `DropletFaceProfile`

Added immutable `DropletFaceProfile` and optional `DropletOptics.face`:

| Field | Default | Upstream source (`64e81488`) |
| --- | --- | --- |
| `gamma` | required | `FROSTED.{light,dark}.gamma` (`1.4` / `0.8`) |
| `lift` | required | `FROSTED.{light,dark}.lift` (`128/255` / `30/255`) |
| `gain` | required | `FROSTED.{light,dark}.gain` / `HYBRID.dark.gain` (`0.55` / `0.83` / `0.62`) |
| `curve` | required | `FROSTED.{light,dark}.curve` / `HYBRID.dark.curve` (`0.06` / `0.405` / `0.34`) |
| `saturation` | required | `FROSTED.{light,dark}.saturation` (`1.2` / `1.3`) |
| `shine` | required | `tone.shine * (hybrid ? 1.5 : 1)` |
| `sheen` | required | `FROSTED.{light,dark}.sheen` (`0.099` / `0.0825`) |
| `hairline` | `0` | `FROSTED.{light,dark}.hairline` (`0.38` / `0.46`; `0` on `HYBRID.dark`) |
| `hairlineCap` | `0` | `FROSTED.{light,dark}.hairlineCap` (`0.3` / `0.0`) |
| `follow` | `0` | `HYBRID.follow` (`1.0` on `hybridLight`, `0.0` elsewhere) |
| `kitLight` | `-1` | `-1` uses `faceFinish` + rim spill; `>= 0` uses kit lighting (`0.6` on `hybridDark`) |
| `spill` | `1` | Rim surround color-spill scale (`engine.ts:1656-1683`) |
| `dye` | `null` | Optional post-tone dye (`uFaceTint`, `engine.ts:1651`) |

Preset constants:
- `DropletMaterial.frosted`: `tint: 0x80FFFFFF`, `blurSigma: 10`, `saturation: 1.2`, `light: 1.0`, `face: DropletFaceProfile.frostedLight`.
- `DropletMaterial.hybrid`: `tint: 0x80FFFFFF`, `blurSigma: 10`, `saturation: 1.2`, `light: 1.5`, `face: DropletFaceProfile.hybridLight`.
- `DropletMaterial.frostedDark`: `tint: 0x94464646`, `blurSigma: 10`, `saturation: 1.3`, `light: 1.0`, `face: DropletFaceProfile.frostedDark`.
- `DropletMaterial.hybridDark`: `tint: 0xA3282828`, `blurSigma: 10`, `saturation: 1.3`, `light: 0.6`, `face: DropletFaceProfile.hybridDark`.

`DropletMaterial.copyWith(tint: c)` forwards a changed `tint` to `face.dye` when `optics` is not replaced and `face.dye` is null, keeping dyed frosted controls (`DropletSnackBar`, `dropdown_menu_group_demo.dart`) working through upstream's `uFaceTint` formula.

Helpers: `toneMap(Color)`, `hairlineAlpha({pageLuma, normalY})`, `frostedFor(Brightness)`, `hybridFor(Brightness)`, `copyWith`, `lerp`.

---

## 2. Shader Pipeline & Append-Only ABI

`_attachEdgeFace(...)` in `tool/generate_shaders.dart` appends the upstream face pipeline **after** `_liveSurface`, `_prefilteredSurface`, and `_hoistExplicitUv` on only the 8 `surface_edge_frost*.frag` shaders:

1. `uFaceTone` (`vec4`: `lift, gain, curve, saturation`)
2. `uFaceLook` (`vec4`: `gamma, shine, sheen, follow`)
3. `uFaceMeta` (`vec4`: `enabled, kitLight, spill, 0`)
4. `uFaceTint` (`vec4`: `dye.r, dye.g, dye.b, dye.a`)

Offsets are strictly append-only (16 floats after all legacy uniforms):
- Explicit/prefiltered/reflection non-press: `42..57` (58 total)
- Explicit/prefiltered/reflection press: `53..68` (69 total)
- Live non-press: `60..75` (76 total)
- Live press: `71..86` (87 total)

Because `uFaceMeta.x == 0` when `DropletOptics.face == null`, custom user edge-frost materials without a face profile retain the exact legacy `shadeLensProfile` branch. Because `optics.glsl` and `shadeLensProfile` are byte-identical, `generate_cohesion_shader.dart --check` and `frost_optimization/check_arithmetic_generator.dart` both pass without modification.

Implemented stages inside `shadeFace`:
- `tabProfile` bezel bend (`bezel = min(20, shorter * 0.25)`, `pull = min(1, 120 / shorter)`), replacing the excessive legacy `44 * unit` / `50.4 * unit` bevel for face materials.
- Gamma-weighted Gaussian blur `faceFrost` (`pow(c, gamma)` averaged and inverted, NaN-safe via `facePow`) on full explicit and live shaders (24/32 taps matching quality tier, mip-box footprint on balanced/reference).
- Chroma-compressed saturation: `saturation * (1 - 0.38 * smoothstep(0.12, 0.72, chroma))`.
- Nonlinear lift/gain/curve tone mapping: `lift + luma * (gain - curve * luma)`.
- Outer edge bleed within 1 logical px of the rim (`0.6 * (1 - within)`).
- Optional post-tone `uFaceTint` dye (`mix(seen, clamp(dye.rgb * (0.75 + 0.5 * luma), 0, 1), dye.a)`).
- Post-tone `faceFinish` (top/directional dim bump, sheen, and `faceLine` rim highlight) plus 60 px rim color spill when `kitLight < 0`.
- Kit lighting (`topDim`, inner bevel shading, rim line, fresnel, caustic) at `kitLight = 0.6` when `kitLight >= 0` (`HYBRID.dark`).
- Press glow and white spots retained on `_press` variants.
- Exterior `faceHairline` (`0.85` logical px stroke outside `ClipPath` with vertical cap-to-flank gradient) painted by `_FaceHairlinePainter` in `droplet_surface.dart` when `hairline > 0` and not high-contrast / explicitly bordered.

Caching and allocation discipline:
- `DropletFaceProfile` participates in `DropletOptics.==` / `hashCode`, so `_ExplicitBindCache`, `_RenderScenePaint._boundStatic`, and `_RenderLiveBackdrop` continue to hit on unchanged frames with zero per-frame uniform or shader allocations.

---

## 3. Fallback, High-Contrast & Adaptive Foreground Decision (`0.2.0-dev.1`)

- **Shader path (`explicit`, `prefiltered`, `scene`, `live`)**:
  - `frosted` / `hybrid` (light): `#171717` ink keeps `>= 4.5:1` contrast over `#FFFFFF` backdrop.
  - `hybridDark`: matches upstream `HYBRID.dark` (`gain: 0.62, curve: 0.34, kitLight: 0.6`), keeping `#FFFFFF` text `>= 4.5:1` over `#FFFFFF`, `#FFE082`, red, sky, mid-grey, and black.
  - `frostedDark`: matches upstream `FROSTED.dark` (`gain: 0.83, curve: 0.405`), yielding `~3.44:1` white-text contrast over `#FFFFFF` (identical to upstream; callers requiring `>= 4.5:1` white text over arbitrary bright backdrops should choose `hybridDark` / `hybridFor(Brightness.dark)`).
- **Non-shader fallback (`BackdropFilter` sigma 10)**: retains `tint` (`0x80FFFFFF` light, `0x94464646` frostedDark, `0xA3282828` hybridDark; `hybridDark` fallback keeps `>= 4.5:1` over white and `#FFE082`).
- **High-contrast mode (`MediaQuery.highContrast == true`)**: disables shader, `BackdropFilter`, and `_FaceHairlinePainter`; promotes `tint` to opaque alpha `1.0` (`#FFFFFF` light, `#464646` frostedDark = `9.44:1` white contrast, `#282828` hybridDark = `14.8:1` white contrast), or theme-matched `#000000` / `#FFFFFF` for fully transparent tints.

---

## 4. Independent Review Fixes (`face-optics-independent-2026-12-29.md`)

All findings F1–F8 addressed:
- **F1 (legacy/cohesion leak)**: Restored preset legacy `optics.saturation` / `optics.light` (`frosted: 1.8 / 1.0`, `hybrid: 1.8 / 1.5`, `frostedDark: 2.3 / 1.0`, `hybridDark: 2.6 / 1.0`) while keeping exact upstream values inside `DropletFaceProfile`. Cohesion, radial, bezel, and fallback renderers are unaffected.
- **F2 (discarded reflection)**: Ported the mirror/reflection stage (`uDetail.w`, `uEnvironment.z`) into `shadeFace` only on `_reflection` variants (`surface_edge_frost_reflection.frag`, `surface_edge_frost_press_reflection.frag`), zero cost on non-reflection variants. Verified by pixel test over a contrasting red surround.
- **F3 (prefiltered spill reads)**: Replaced `faceAround`'s 4-tap full-res `uInput` box with a single `sampleBlurredAt(p)` read (decoded by `faceDecodeBlur`) on prefiltered variants (max 3–4 single `uBlurred` reads in the 12 px rim band, down from 12–16 full-res reads; 1 read in the interior; 0 extra reads when `spill == 0`). Non-prefiltered variants use a 2-tap diagonal average (half the previous reads).
- **F4 (default-path gamma prefilter)**: Wired `gamma = material.optics.face?.gamma ?? 1.0` into `prefilterSigmaKey`, `SharedExplicitBlur.acquire`, `frame.prefilteredForSigma`, and `_ExplicitPainter`/`_RenderScenePaint` cache keys. `surface_edge_frost_prefiltered.frag` decodes `uBlurred` via `faceDecodeBlur` (`pow(straight, 1/gamma)`) before `faceToneMap`, preserving alpha; when `resolved == null` (fallback to raw `image`), `decodeGamma` is forced to `1.0` to avoid bogus inverse gamma. Verified directly on the default prefiltered path (`0.8 < 1.0 < 1.4` on a 50/50 black/white split).
- **F5 (stale `copyWith(tint:)` dye)**: Added explicit `dye` and `clearDye` parameters to `DropletMaterial.copyWith`. Sequential `copyWith(tint:)` updates keep `face.dye` synchronized when tracking `tint`, clear it when `tint` returns to the preset's fallback tint, and never clobber an explicit `dye`. Also suppressed `hairline` when `DropletFaceProfile.lerp` selects the kit-light side.
- **F6 (exterior hairline normals)**: Replaced the vertical linear gradient in `_FaceHairlinePainter` with exact normal-based rendering on `RoundedRectangleBorder`/`StadiumBorder` (straight top/bottom edges at `capAlpha`, straight left/right vertical sides at full `flankAlpha` along their entire height, and 6-segment corner arcs with `normalY = sin(theta)`). Gated on `program != null` so failed shader loads do not paint a hairline over a tint fallback.
- **F7 (`spill` scalar)**: Multiplied the spill contribution inside `shadeFace` by `uFaceMeta.z` so `spill` scales linearly across `0..1` instead of acting as a boolean gate. Verified comparing `spill: 0.0 < 0.5 < 1.0`.
- **F8 (`hybridDark` kit-light verification)**: Confirmed against `engine.ts:4385-4402` that all kit constants (`uRim=0.55`, `uCaustic=0.08`, `uInner=0.1`, `uTopRefl=0.3`, `uTopBase=0.02`, `uRimWidth=1`, `uFresnel=0.02`, `MIRROR.bounce=0.6`, `MIRROR.tint=0` on frosted/hybrid) match upstream. Fixed the two real omissions: back-side rim darkening `mix(vec3(1.0), vec3(0.6), back * 0.85)` and `uPressAim` lean inside the `kitLight` branch on `_press` variants. Verified right-vs-left rim brightening with a pixel test.

### Remaining Disclaimers
1. **Exterior `faceHairline` backdrop luma**: still uses a `Brightness`-derived page-luma estimate (`0.93` light, `0.08` dark clamped to `0.35`) rather than sampling outer backdrop pixels per fragment; arbitrary non-rounded shapes fall back to a vertical gradient.
2. **Non-prefiltered `faceAround`**: uses a 2-tap diagonal average on `uInput`; a cached low-res surround texture is not added here.

---

## 5. Verification (post-review pass)

- `dart tool/generate_shaders.dart --check` → exit 0
- `dart tool/generate_cohesion_shader.dart --check` → exit 0
- `dart tool/generate_merged_shader.dart --check` → exit 0
- `dart tool/frost_optimization/check_arithmetic_generator.dart` → passed
- `flutter analyze` on touched files → no issues found
- `flutter test` (`droplet_material_fidelity_test.dart`, `droplet_material_hybrid_test.dart`, `droplet_face_optics_test.dart`, `droplet_card_defaults_test.dart`, `liquid_explicit_fast_bind_test.dart`, `liquid_high_contrast_test.dart`, `liquid_live_fallback_cache_test.dart`, `liquid_scene_prefilter_budget_test.dart`, `liquid_scene_prefilter_lru_test.dart`, `liquid_shared_explicit_blur_test.dart`) → **55/55 passed**.
