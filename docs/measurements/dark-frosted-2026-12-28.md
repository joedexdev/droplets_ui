# Dark frosted material calibration measurements · 2026-12-28

Scope: `pkg/droplets_ui/lib/src/foundation/droplet_material.dart` (`DropletMaterial.frostedDark`, doc-comment clarification on `DropletMaterial.hybridDark`) and `pkg/droplets_ui/test/droplet_material_fidelity_test.dart`.

Reference:
- Upstream pin `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`, read-only archive at `liquidglass_ui/build/fidelity-02/upstream`: `src/components/liquid-glass/glass-surface.tsx:84-115` (`FROSTED.dark`, `HYBRID.dark`, `faceOf`) and `src/components/liquid-glass/engine.ts:1265-1282,1633-1653` (`faceFinish`, `faceGlass`).
- Review finding: private `docs/reviews/helium-metrics-optics-2026-12-28.md` (H9: `frostedDark = hybridDark` is too dark relative to upstream `FROSTED.dark`).
- Shader inspected: `pkg/droplets_ui/shaders/surface_edge_frost.frag` (confirmed identical stage order in `surface_edge_frost_prefiltered.frag` and `surface_edge_frost_live.frag`).

No shaders, uniforms, or tone-pipeline stages were added. `DropletMaterial.hybridDark` is unchanged. No deprecated aliases were added.

---

## 1. Actual shader tint order (`surface_edge_frost.frag:189-201`)

For opaque inputs (`glass.a = 1.0`), the fragment shader runs in this exact order:

1. **Frost blur**: `lensFrost(...)` (no gamma-weighted `pow(c, 0.8)` averaging).
2. **Saturation**: `mix(vec3(dot(rgb, (0.2126, 0.7152, 0.0722))), rgb, saturation)` clamped to `[0, glass.a]`.
3. **Top dim (pre-tint, scaled by `light`)**:
   - `top = ((1 - smoothstep(-0.05, 0.75, ny)) * (1 - nx * 0.12) * 0.18 + 0.02) * light`
   - `dimRG = pow(clamp(1 - top, 0, 1), 1 / 2.2)`
   - `dimB  = pow(clamp(1 - 0.72 * top, 0, 1), 1 / 2.2)`
   - `glass.rgb *= vec3(dimRG, dimRG, dimB)`
   - At body centre (`nx = 0, ny = 0`) with `light = 1.0`: `top = 0.19798`, `dimRG = 0.90458`, `dimB = 0.93248`.
   - At top edge (`ny = -1`): `dimRG = 0.9036`, `dimB = 0.9319`. At bottom edge (`ny = +1`): `dimRG = 0.9909`, `dimB = 0.9934`.
4. **Alpha tint blend**: `glass.rgb = glass.rgb * (1 - tint.a) + tint.rgb * tint.a`. (`tint.rgb` is unaffected by `top` dim.)
5. **Edge bevel / rim lighting**: applied after tint within `edgeReach` only (`!inInterior`).

This clarifies an earlier discrepancy between `droplet_material.dart` comments and `helium-metrics-optics-2026-12-28.md`: for `hybridDark` (`0xA3282828`, `light = 1.0`), `25.6 / 71.8 / 117.6` are flat **pre-dim** `Color.alphaBlend` values, while `25.6 / 67.3 / 108.8` are the **post-top-dim body-centre** values rendered by `surface_edge_frost.frag`. Because upstream `FROSTED.dark` applies `faceFinish` only within 18 px of the edge (`if (d <= -18.0) return seen;`), the true gap between the old `frostedDark = hybridDark` alias and `FROSTED.dark` at body centre peaked at **-44.4 levels** (at backdrop 160), not -38.5.

---

## 2. Source-derived target equations & parameter change

Upstream `FROSTED.dark` (`glass-surface.tsx:87`, `engine.ts:1639-1644`, flat opaque backdrop where `gamma = 0.8` cancels):
- `lift = 30 / 255`, `gain = 0.83`, `curve = 0.405`, `saturation = 1.3`
- `luma = 0.2126*r + 0.7152*g + 0.0722*b`
- `chroma = max(r, g, b) - min(r, g, b)`
- `sat_eff = 1.3 * (1 - 0.38 * smoothstep(0.12, 0.72, chroma))` (ranges `0.806` vivid to `1.300` neutral)
- `seen = clamp(vec3(lift + luma * (gain - curve * luma)) + (rgb - luma) * sat_eff, 0, 1)`

Upstream `HYBRID.dark` (`glass-surface.tsx:114`) overrides `gain = 0.62`, `curve = 0.34`, and sets `kitLight: 0.6` specifically to hold white-text contrast at `>= 4.5:1` over white (`5.79:1` pre-kit-dim). Upstream `FROSTED.dark` itself does **not** meet `4.5:1` over white (`3.44:1`), `#FFE082` (`3.38:1`), yellow (`3.06:1`), cyan (`2.67:1`), or green (`2.59:1`).

| Preset | `tint` | `tint.a` | `blurSigma` | `saturation` | `light` | Effective chroma scale (post-dim centre) |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| `hybridDark` (unchanged) | `0xA3282828` | `0.639` | `10` | `2.6` | `1.0` | `0.85` (`0.94` pre-dim) |
| `frostedDark` (was alias) | `0x94464646` | `0.580` | `10` | `2.3` | `1.0` | `0.87` (`0.97` pre-dim) |
| `frosted` (light, unchanged) | `0x80FFFFFF` | `0.502` | `10` | `1.8` | `1.0` | `0.81` (`0.90` pre-dim) |

Alpha threshold check (`droplet_button.dart`, `droplet_popup_primitives.dart`, `droplet_button_group_body.dart` branch on `tint.a < 0.35` and `tint.a >= 0.70`):
- `0.35 < 0.502 (frosted) < 0.580 (frostedDark) < 0.639 (hybridDark) < 0.70`.

---

## 3. Neutral grey ramp (source-derived, body centre `nx = 0, ny = 0`, 0–255 sRGB)

Values shown as `R/G / B` (slight B shift comes from `dimB = (1 - 0.72 * top)^(1/2.2)` in `surface_edge_frost.frag`). Errors are `R/G` delta vs upstream `FROSTED.dark`.

| Backdrop | Upstream `FROSTED.dark` | Upstream `HYBRID.dark` (pre-kit-dim) | Old alias `hybridDark` (`0xA3282828`) | Δ vs `FR.dark` | New `frostedDark` (`0x94464646`) | Δ vs `FR.dark` | Unconstrained alt (`0x87515151`, `s=2.2`) | Δ vs `FR.dark` |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | `30.0` | `30.0` | `25.6 / 25.6` | `-4.4` | `40.6 / 40.6` | `+10.6` | `42.9 / 42.9` | `+12.9` |
| 18 (`#121315`) | `44.4` | `40.7` | `31.4 / 31.6` | `-13.0` | `47.5 / 47.7` | `+3.0` | `50.5 / 50.8` | `+6.1` |
| 32 | `54.9` | `48.5` | `36.0 / 36.3` | `-18.9` | `52.8 / 53.1` | `-2.2` | `56.5 / 56.9` | `+1.6` |
| 64 | `76.6` | `64.2` | `46.5 / 47.1` | `-30.2` | `64.9 / 65.7` | `-11.7` | `70.1 / 71.0` | `-6.5` |
| 96 | `95.0` | `77.2` | `56.9 / 57.9` | `-38.1` | `77.1 / 78.2` | `-18.0` | `83.7 / 85.0` | `-11.3` |
| 128 | `110.2` | `87.5` | `67.3 / 68.6` | `-42.9` | `89.2 / 90.7` | `-21.0` | `97.4 / 99.1` | `-12.8` |
| 160 | `122.1` | `95.1` | `77.8 / 79.4` | `-44.4` | `101.4 / 103.2` | `-20.8` | `111.0 / 113.1` | `-11.1` |
| 192 | `130.8` | `99.9` | `88.2 / 90.2` | `-42.6` | `113.5 / 115.8` | `-17.3` | `124.6 / 127.1` | `-6.2` |
| 224 | `136.2` | `102.0` | `98.7 / 100.9` | `-37.6` | `125.7 / 128.3` | `-10.6` | `138.2 / 141.2` | `+2.0` |
| 255 | `138.4` | `101.4` | `108.8 / 111.4` | `-29.6` | `137.4 / 140.4` | `-1.0` | `151.4 / 154.8` | `+13.1` |

Summary across the 10-point grey ramp (`R/G` / `RGB`) and the 15-colour saturated set below (all vs `FROSTED.dark`, centre `ny = 0`):

| Candidate | Grey RMSE (R/RGB) | Grey MAE (R) | Grey Max \|Δ\| | Saturated RMSE | Saturated MAE | Saturated Max \|Δ\| | White contrast `#FFF` (centre / bot) | White contrast `#FFE082` (centre) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Old alias `hybridDark` (`0xA3282828`, `s=2.6`, `l=1.0`) | `32.89 / 32.45` | `30.16` | `44.36` | `58.65` | `46.57` | `124.08` | `5.18 / 4.62` | `6.11` |
| **Selected `frostedDark` (`0x94464646`, `s=2.3`, `l=1.0`)** | **`13.68 / 13.30`** | **`11.61`** | **`21.01`** | **`41.53`** | **`32.47`** | **`95.0`** | **`3.47 / 3.09`** | **`4.14`** |
| Unconstrained minmax (`0x87515151`, `s=2.2`, `l=1.0`) | `9.37 / 9.33` | `8.36` | `13.06` | `35.13` | `26.48` | `80.7` | `2.90 / 2.56` | `3.48` |
| 4.5:1-constrained (`0xB1454545`, `s=2.6`, `l=1.0`) | `21.31 / 20.95` | `19.27` | `29.98` | `53.65` | `43.67` | `114.8` | `4.50 / 4.11` | `5.19` |

Why `0x94464646` (`saturation: 2.3`, `light: 1.0`) was chosen over the alternatives:
- Cuts 10-point grey RMSE by **58%** (`32.89 → 13.68`) and peak error by **53%** (`44.36 → 21.01`) without leaving the `0.35 < alpha < 0.70` band.
- Matches upstream `FROSTED.dark`'s own white-text contrast floor over `#FFFFFF` (`3.47:1` vs `3.44:1`), whereas the unconstrained minmax fit (`0x87515151`) drops to `2.90:1` (`2.56:1` at bottom edge) and lifts `#121315` further (`+6.1` vs `+3.0`).
- Matches `#121315` (dark docs stage) within `+3.0` levels (`47.5` vs `44.4`, down from `-13.0`).
- Keeps `light: 1.0` so unconfigured `DropletCard` retains the shader's directional rim/bevel lighting (no separate rim painter exists for `DropletBendMode.edge`).
- Keeps the high-contrast solid fallback (`#464646`) at `9.44:1` white-text contrast (`>= 4.5:1`).
- Explicitly does **not** chase `4.5:1` over pure white (`0xB1454545` would push alpha to `0.694` and keep grey RMSE at `21.31`, defeating the separation from `hybridDark`). Callers needing `4.5:1` white text over arbitrary bright backdrops should use `hybridDark` / `hybridFor(Brightness.dark)`.

---

## 4. Saturated backdrops (source-derived, body centre `ny = 0`)

| Colour | Upstream `FROSTED.dark` | `Cw` | Old alias `hybridDark` | Max \|Δ\| | `Cw` | New `frostedDark` | Max \|Δ\| | `Cw` |
| --- | --- | ---: | --- | ---: | ---: | --- | ---: | ---: |
| `red` `#FF0000` | `(232, 27, 27)` | `4.56` | `(109, 26, 26)` | `123.4` | `11.63` | `(137, 41, 41)` | `94.7` | `8.70` |
| `green` `#00FF00` | `(0, 187, 0)` | `2.59` | `(26, 109, 26)` | `78.3` | `6.49` | `(41, 137, 41)` | `49.7` | `4.44` |
| `blue` `#0000FF` | `(30, 30, 235)` | `8.59` | `(26, 26, 111)` | `124.1` | `14.81` | `(41, 41, 140)` | `95.0` | `11.76` |
| `yellow` `#FFFF00` | `(152, 152, 0)` | `3.06` | `(109, 109, 26)` | `43.5` | `5.47` | `(137, 137, 41)` | `40.6` | `3.68` |
| `cyan` `#00FFFF` | `(0, 176, 176)` | `2.67` | `(26, 109, 111)` | `67.5` | `6.08` | `(41, 137, 140)` | `40.6` | `4.14` |
| `magenta` `#FF00FF` | `(229, 23, 229)` | `3.76` | `(109, 26, 111)` | `120.1` | `10.38` | `(137, 41, 140)` | `91.5` | `7.60` |
| `orange` `#FF8000` | `(205, 103, 0)` | `3.79` | `(109, 58, 26)` | `96.7` | `9.28` | `(137, 80, 41)` | `68.0` | `6.45` |
| `sky` `#38BDF7` | `(36, 143, 190)` | `3.65` | `(26, 100, 111)` | `78.9` | `6.81` | `(41, 124, 140)` | `49.8` | `4.82` |
| `amber200` `#FFE082` | `(166, 136, 45)` | `3.38` | `(109, 99, 26)` | `57.6` | `6.11` | `(137, 126, 44)` | `29.0` | `4.14` |
| `pink` `#F571B5` | `(210, 87, 150)` | `3.79` | `(109, 46, 105)` | `101.2` | `9.36` | `(137, 68, 129)` | `72.6` | `6.53` |
| `indigo` `#6366F2` | `(92, 94, 219)` | `5.13` | `(52, 54, 111)` | `108.1` | `11.05` | `(72, 75, 140)` | `79.1` | `7.91` |
| `emerald` `#0FBA82` | `(11, 150, 104)` | `3.76` | `(26, 107, 61)` | `43.6` | `6.50` | `(41, 131, 84)` | `29.8` | `4.69` |
| `darkBlue` `#0D1F4D` | `(32, 54, 111)` | `11.53` | `(26, 36, 76)` | `34.8` | `15.02` | `(41, 52, 94)` | `16.9` | `11.97` |
| `midTeal` `#268C8C` | `(20, 129, 129)` | `4.65` | `(26, 83, 84)` | `46.8` | `8.75` | `(41, 105, 107)` | `24.9` | `6.35` |
| `rose` `#E01C47` | `(204, 46, 81)` | `5.15` | `(109, 26, 49)` | `95.4` | `11.44` | `(137, 41, 68)` | `66.8` | `8.52` |

---

## 5. Measured Flutter pixel tests & verification

Run from `pkg/droplets_ui`:
- `flutter test --no-pub test/droplet_material_fidelity_test.dart test/droplet_material_hybrid_test.dart test/droplet_card_defaults_test.dart` → **15/15 passed**.
- `flutter analyze --no-pub lib/src/foundation/droplet_material.dart test/droplet_material_fidelity_test.dart` → **No issues found**.

In `droplet_material_fidelity_test.dart`, the new `rendered dark frosted preset matches its calibrated gray and saturated profile` test renders `DropletSurface` through the actual prefiltered `surface_edge_frost_prefiltered.frag` program at `devicePixelRatio: 1` (`160×56` stadium) and asserts the body-centre pixel:
- Black `#000000`: `R` within `±2` of `41`
- Dark stage `#121315`: `R` within `±2` of `48`
- Mid grey `#808080`: `R` within `±3` of `89` (and `> 18` levels brighter than `hybridDark`)
- White `#FFFFFF`: `R` within `±4` of `137`, white contrast `>= 3.4:1`
- Pale yellow `#FFE082`: white contrast `>= 4.0:1`
- Red `#FF0000`: RGB within `(±4, ±3, ±3)` of `(137, 41, 41)`
- Sky `#38BDF7`: RGB within `(±3, ±4, ±4)` of `(41, 124, 140)`
- Dark blue `#0D1F4D`: RGB within `(±3, ±3, ±4)` of `(41, 52, 94)`

Preset, shader-routing, alpha-threshold, fallback (`BackdropFilter` sigma 10), and high-contrast opaque (`#464646`, white contrast `>= 4.5:1`) checks also pass.

---

## 6. Honest residuals & what cannot be matched without shader work

1. **Curved midtones vs black point**: a flat alpha blend is linear in backdrop luma (`slope = (1 - a) * dimRG = 0.380`), whereas upstream's `lift + luma * (gain - curve * luma)` has slope `0.83` near black and `0.02` near white. With `0x94464646`, black is `+10.6` too high and mid grey is `-21.0` too low.
2. **Saturated channel ceilings**: upstream shifts luma and preserves `(rgb - luma) * sat_eff`, so pure red reaches `232` and pure blue reaches `235`. In this shader, the alpha tint caps every channel at `255 * dim * (1 - a) + t * a` (`≈ 137` R/G, `140` B), leaving up to `95` levels of residual on pure primaries (`94.7` red, `95.0` blue, `91.5` magenta) and crushing dark-channel zeros up to `+40.6`. Lowering `a` cannot fix this within `a > 0.35` (even `a = 0.36` caps R/G near `175` while blowing white past `178`).
3. **Top-down dim & blue tint**: keeping `light = 1.0` introduces a vertical brightness gradient across the backdrop term (white lands at `137.4` at centre vs `146.6` at bottom edge, dropping bottom-edge white contrast from `3.47:1` to `3.09:1`) and shifts blue slightly higher than R/G (`+3.0` on white).
4. **Missing upstream stages**: gamma-weighted blur (`pow(c, 0.8)`), chroma-dependent desaturation (`1 - 0.38 * smoothstep(0.12, 0.72, chroma)`), outer edge bleed, rim color spill, and dark `faceHairline` remain absent.
5. **Unavailable in this sub-agent pass**: no browser/WebGL screenshot comparison of default dark `DropletCard` was captured here (root owns mirroring to private and visual capture).
6. **Follow-up if exact parity is desired**: closing the remaining `13.7` grey / `41.5` saturated RMSE requires a shader change (applying a `lift/gain/curve` luma tone stage plus chroma-dependent desaturation before `faceFinish` instead of a flat pre-dim alpha blend). That was intentionally excluded here per task scope.
