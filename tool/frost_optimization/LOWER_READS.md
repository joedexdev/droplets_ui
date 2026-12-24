# Lower-read frost screening

The accepted native efficient edge-frost kernel uses 24 direct texture reads
with a fixed 0.37-radian rotation. The prime reports native MAE 2.666543,
P95 8, exterior maximum 0. The earlier retained pre-rotation result was
3.273115/10. No new native rendering was performed for this study.

Run from the repository root with the existing Python and Pillow:

```powershell
python -B tool/frost_optimization/lower_reads.py
```

The default report is `tool/frost_optimization/lower_reads_results.json`.
It retains the declared training scores, one training-only winner per budget,
validation measurements, explicit normalized sample positions and weights,
and the full 72,852-channel pinned optical anchor.

## Decision

**Retain 24 reads.** None of the 12-, 16- or 20-read candidates passed the
predeclared screen.

| Reads | Training-selected pattern | CPU anchor MAE | CPU anchor P95 | Held-out mean MAE ratio vs 24 | Worst MAE ratio |
|---:|---|---:|---:|---:|---:|
| 24 | Accepted spiral, phase .37 | 2.685902 | 7.921 | 1.000 | 1.000 |
| 12 | Spiral, radius 2.5, phase .37 | 4.978224 | 14.429 | 1.840 | 2.545 |
| 16 | Rings (4,4,8), phase .37 | 3.987361 | 11.581 | 1.351 | 1.500 |
| 20 | Spiral, radius 2.5, phase .37 | 3.152797 | 9.297 | 1.286 | 1.615 |

The candidate family has 36 fixed patterns (12 per budget): spirals with
two radii/four phases, antithetic pairs with four phases, and equal-area
annular Gaussian-mass quadrature with four phases. Selection uses phase-0
DPR1 raw-kernel cases sigma 4/7/10 only. Validation uses the prior phase-17
and DPR2 images, disjoint sample centers, sigma 3/7/12. The screen requires
mean validation MAE ratio <=1.05, worst individual MAE/P95 ratios <=1.15,
full CPU anchor MAE <=3 and P95 <=10. No reselection after validation.

These are reused synthetic validation sources, not an untouched blind test;
the BOX mip proxy is approximate and the optical anchor is a CPU simulation.
The read count refers to the frost kernel, not all texture accesses per
fragment. Neither native speed nor fidelity is inferred. Lower-budget
sampling may be a future explicit low-fidelity tier, not a replacement for
the accepted efficient mode on this evidence. A separable/pre-filtered path
would need independent capture/cost/lifetime evidence; it is not equivalent
to reducing direct reads in the current one-pass model.

## Native metric audit

Retained `reference/results/convergence/composition-comparisons.json`:
moving A/B actual transparent-mask IoU 0.998017/0.998815 against upstream
alpha, centroid shift (+18,0) logical exactly. Interior optical MAE
0.073810/0.220766 and SSIM 0.999742/0.999610 are per-state evidence.
The source phase changes alongside geometry and light, and the test
remounts states. Thus these do **not** independently measure optical-flow
displacement, continuous animation, or frame timing.

Retained `reference/results/convergence/cohesion-comparisons.json`:
four-shape clear A/mid/B mask IoU 1 at both DPRs, with actual DPR1 deep
bridge coverage 1374/1246/208 pixels and DPR2 6779/6575/3130. This verifies
actual rendered geometry at three declarative states, not upstream
four-shape visual parity or temporal continuity.

New isolated native regression source:
`pkg/liquidglass_ui/example/integration_test/optical_motion_test.dart`.
It keeps one immutable source and one mounted press program through
seven explicit value steps at DPR1/2, measures actual transparent masks,
compares all five distinct phases with fresh-state renders, and compares
revisited phases with earlier pixel bytes. Separately an opaque coordinate
ramp encodes X in red and Y in green; actual rendered RGB measures optical
sample displacement against the straight-edge analytic equation, rather
than inferring it from a shape centroid. No frame-rate/physics or upstream
animation equivalence claim. Native results are pending.

From `pkg/liquidglass_ui/example`:

```powershell
flutter test integration_test/optical_motion_test.dart -d windows --dart-define=LIQUID_RESULT_DIR=<new-absolute-output-directory>
```

