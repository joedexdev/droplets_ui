# Production baseline · 2026-12-08

Windows native measurements after `f415d91`. Eight shader variants used 42
floats and one sampler. Package tests passed 32/32. An earlier Android release
APK built. The Chrome widget iframe stalled. Hardware validation remained open.

### Native optical evidence

Raw reports and actual comparison panels: `reference/results/production-milestone/`.
Interior RGB MAE and p95 are 8-bit channel errors, not perceptual ratings.

| Fixture | MAE | p95 |
| --- | ---: | ---: |
| Isolated edge 1x | 0.0480 | 0 |
| Isolated edge 2x | 0.0465 | 0 |
| Default edge 1x | 0.0985 | 1 |
| Default edge 2x | 0.2128 | 1 |
| Radial card | 0.0797 | 1 |
| Spectral bezel | 0.0542 | 1 |
| Environment reflection (same source) | 2.5588 | 10 |
| Frost efficient | 3.2731 | 10 |
| Frost balanced | 2.0960 | 6 |
| Frost reference | 1.6214 | 5 |

Efficient isolated frost MAE decreased from 5.7316 to 3.2731; it still
exceeds the reference MAE gate of 3. All explicit outside pixels remained
unchanged; upstream exterior shadows on affected fixtures are missing.
Live translation/resize remains at 8.14/8.34 MAE against explicit.

| Composition | Interior MAE | Interior p95 | Overlap-only MAE |
| --- | ---: | ---: | ---: |
| Shared-source overlap | 2.049 | 9 | 11.034 |
| Ordered prior-layer overlap | 0.549 | 3 | 0.194 |
| Live ordered overlap | 18.522 | 86 | 20.872 |
| Moving press A | 0.074 | 1 | n/a |
| Moving press B | 26.778 | 52 | n/a |

Ordered prior-layer sampling is an explicit fixture sequence, not automatic
scene layer capture. It achieves interior windowed luminance SSIM 0.9984 and
last-layer alpha silhouette IoU 0.9981. Press B has unsupported glow/light
uniforms; motion snapshots are not proof of temporal parity. The composition
regression itself passed while reporting these known fidelity failures.

The new scene lifecycle regression also passed: controller replacement and
size/ratio changes retained a 120x60 capture under a 7200-pixel budget.

### Bounded geometric cohesion

`LiquidMergedSurface` is a real smooth-union optical field for a rounded
rectangle and arbitrary circle, using an explicit source and clear edge
material. On the pinned droplet fixture, native interior RGB MAE was 0.0779
(p95 1), bridge-only MAE 0.1533, full-frame MAE 0.02455, alpha silhouette
IoU 1.0 (15066 pixels including 3266 beyond the body), and exterior shadow
alpha MAE 0.000216 (maximum 1). Zero-shadow exterior alpha remained zero.
This proves the bounded primitive, not automatic multi-widget group merging,
live union rendering, mixed materials or general exterior shadow support.


[Later frost and motion experiments](performance-milestone.md) supersede
the initial efficient frost result. See [current gates](prd-gates.md).

Full production report at `c4eb778` (historical archived revision c4eb7780c8e8fe2e3b375141e26f03395100218a; source path docs/production-milestone.md, not part of the public Git history).
