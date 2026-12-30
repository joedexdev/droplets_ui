# Component fidelity verification — 2026-12-30

Runtime: d5d261a53c41dc7c16d125e08ab7fe2375349912 (0.2.0-dev.2 candidate). Reference HEAD checked unchanged at 64e81488d06060c6e5d3a4625a25d8fcf31afc0b. The preceding package runtime is the comparison baseline.

## Complete reference-demo resting survey

All 59 matched demos were captured in each theme at 680×520, DPR1, en-US/UTC, bundled fonts and a controlled 2720ms warmup. Visible source GL readiness and a viewport-sized Flutter canvas were required. Per-widget Flutter shader activation is not directly attested by its public JS API. Coarse 400ms static steps make these resting-pose surveys, not continuous-animation acceptance.

### light

59 pairs. Cropped MAE: 4 improve by more than .001, 0 increase by more than .001; the remainder stay within .001 at reported precision.

| Changed crop | Before MAE /255 | After |
|---|---:|---:|
| glass-date-reel-basic | 6.880 | 6.863 |
| glass-slide-to-confirm-compact | 17.009 | 16.914 |
| glass-slide-to-confirm-mirror | 6.822 | 6.815 |
| glass-badge-tint | 1.683 | 1.680 |
### dark

59 pairs. Cropped MAE: 3 improve by more than .001, 1 increase by more than .001; the remainder stay within .001 at reported precision.

| Changed crop | Before MAE /255 | After |
|---|---:|---:|
| glass-date-reel-basic | 7.783 | 7.767 |
| glass-slide-to-confirm-mirror | 11.870 | 11.876 |
| glass-card-basic | 11.604 | 11.587 |
| glass-badge-tint | 1.628 | 1.626 |

The floating bars and other changed controls retain their resting pixels. One dark Slide-to-confirm mirror crop increases by .006 MAE and is retained above. Subject-mask denominators, overlap, RMSE and large-error thresholds are available in the raw tables; a single crop metric is not proof of perceptual equivalence.

## Source-driven motion

| Fixture | Before motion error | After | Before energy ratio | After | After timing mismatch ms |
|---|---:|---:|---:|---:|---:|
| glass-carousel-basic | 0.503 | 0.503 | 0.977 | 0.977 | 50.8 |
| glass-carousel-vertical | 0.567 | 0.570 | 0.958 | 0.959 | 56.8 |
| glass-select-search | 0.364 | 0.364 | 0.925 | 0.925 | 32.7 |
| glass-tab-bar-basic | 0.838 | 0.800 | 0.469 | 0.412 | 37.0 |
| glass-tab-bar-lens | 0.834 | 0.807 | 0.577 | 0.529 | 51.9 |
| glass-tabs-vertical | 0.661 | 0.661 | 0.817 | 0.817 | 39.2 |

All six interaction recipes respond in both renderers, with no unresponsive phase. Captures cover 1408ms with normal128ms and dense-onset samples. Motion error improves for both floating bars after one authoritative spring system replaces double-filtered shadow trajectories. Energy ratios move farther below1; a ratio is aggregate image change, not a quality/FPS score. Residual bar motion, label colour cut and timing differences remain. Carousel distant/loop jumps and arbitrary idle-slide mutation detection remain documented gaps. These results do not establish pixel identity or 100× performance.

## Separate acceptance domains

The export inventory and source audit cover every public barrel; nine new root core tests close the four direct-test gaps found in the initial scan. Functional Gallery acceptance uses the complete33-page/6-guide/92-placement manifest with real inputs, source bytes, CLI commands and compiled-shader structure checks. Browser failures or unwalked states are recorded separately; source audit, resting pixels, motion, CLI fixed-frame matching and platform performance are not interchangeable evidence.
