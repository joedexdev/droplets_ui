# Efficient frost CPU screening (24 texture reads)

Run from repository root, using existing Python/Pillow:

```powershell
python tool/frost_optimization/evaluate.py | Set-Content -Encoding utf8 tool/frost_optimization/results.json
```

The report is deterministic apart from Python/Pillow numerical differences. No
native engine runs, dependencies installed, generated shader changes or timing
claims. The source image and pinned upstream composite PNG hashes are checked
against the manifest; the retained native efficient PNG hash is recorded.
The existing measured native gate is 3.2731153571624665 MAE, P95 10 (72,852
interior RGB channels), with target MAE <=3 / P95 <=10. The retained balanced
and reference modes measure 2.0960/6 and 1.6214/5 respectively.

## Method

The candidate family is declared before evaluation: original 24-point spiral,
radial scale changes, antithetic pairs, staggered rings and three spiral
rotations. All have exactly 24 direct bilinear source reads. Compare to the
pinned 32-tap Gaussian kernel with approximate trilinear mip levels (Pillow BOX
downsampling). Select on mean normalized MAE across phase-0 1x training cases
(sigma 4,7,10), not validation or the anchor output. Validation uses disjoint
logical sampling centers, sigma 3,7,12, the retained phase-17 image and the
retained phase-0 DPR2 source. These are only three unique retained source
images, from one synthetic pattern family, not broad natural-image coverage.

The optical anchor uses the exact isolated frost fixture geometry and uniforms,
including edge displacement, magnification, saturation, tint and lighting.
At 1,515 independently sampled interior pixel centers it computes the actual native PNG
error, CPU baseline error, candidate CPU error and CPU-vs-native discrepancy.
The residual projection applies the CPU candidate-minus-baseline color delta
to the retained native pixels; this is a diagnostic, not a new native render.
The anchor uses the training source, but its composite and native output were
not used for selection; its spatial grid may overlap some training centers.

## Candidate and evidence

The training-only winner is **rotated-0.37**. For efficient edge frost only,
use the identical 24 taps, radial positions, Gaussian weights and normalization
with `a = f * 2.39996323 + 0.37` (radians). Do not change radialFrost (its
per-tap displacement requires separate validation), balanced/reference or the
historic experimental assets. Bezel calls the shared lensFrost too, so a
production integration must either restrict the change to edge specialization
or separately validate efficient frosted bezel. No extra texture reads.

| Raw proxy case | Current MAE | Candidate MAE |
|---|---:|---:|
| Train phase0 sigma4 | 2.697 | 2.573 |
| Train phase0 sigma7 | 5.007 | 3.082 |
| Train phase0 sigma10 | 4.880 | 4.249 |
| Validation phase17 sigma3 | 1.789 | 1.145 |
| Validation phase17 sigma7 | 5.391 | 4.090 |
| Validation phase17 sigma12 | 7.149 | 4.586 |
| Validation DPR2 sigma3 | 1.667 | 1.550 |
| Validation DPR2 sigma7 | 4.790 | 4.565 |
| Validation DPR2 sigma12 | 6.202 | 5.435 |

P95 improves in five of six validation cases; DPR2 sigma3 worsens from
5.707 to 6.311. Every validation case improves mean error, but the images
are synthetic and the mip target is approximate.

| Pinned optical anchor (sparse grid) | MAE | P95 |
|---|---:|---:|
| Actual retained native baseline | 3.3773 | 10 |
| CPU baseline | 3.3843 | 9.7998 |
| CPU candidate | 2.7348 | 8.0131 |
| Residual projection | 2.7370 | 8.0000 |
| CPU baseline vs native baseline | 0.2555 | 0.5049 |

These are not a full-frame acceptance result and do not prove native speed or
fidelity. Recommend prime perform the actual efficient-only production fixture
with unchanged gate (MAE <=3/P95 <=10/outside <=1), then DPR2 and independent
sigma/texture cases, and remeasure performance with the same benchmark scene.
Retain prior historical outputs. Revert the candidate if native results do not
support it.

