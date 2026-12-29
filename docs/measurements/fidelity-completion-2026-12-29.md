# Source fidelity completion pass · 2026-12-29

Runtime measured: public commit 9f21f9ead5ee2d1b66f5c4aec6b4345cc8924655. Reference: bilalgursen/liquid-glass 64e81488d06060c6e5d3a4625a25d8fcf31afc0b. Baseline: previous runtime be54534.

## Matched static captures

All 59 reference demo fixtures were rendered before and after in light mode at 680×520, DPR 1, en-US/UTC, bundled fonts, controlled clock, identical 2720 ms warmup (400 ms coarse static steps plus fixed fine warmup). Reference GL markers and actual Flutter CanvasKit canvas readiness were required. The new six also have matched dark captures. These are resting poses, not evidence of every interaction or physical-device pixel identity. Individual Flutter surface shader activation is not attested by its public JS API.

Eight light crops improve, 48 are unchanged at reported precision, and three have small increases. The table uses union subject bounding boxes plus 16 px padding. Subject-only masks and overlap are retained in raw JSON because a changing denominator can reverse that metric despite closer overall geometry.

| Fixture | Before bbox MAE | After | Change |
|---|---:|---:|---:|
| card-basic | 16.705 | 10.820 | -35.2% |
| card-widgets | 5.332 | 2.223 | -58.3% |
| carousel-basic | 1.643 | 0.945 | -42.5% |
| carousel-vertical | 2.003 | 1.963 | -2.0% |
| tab-bar-basic | 1.286 | 0.853 | -33.7% |
| tab-bar-lens | 2.959 | 1.734 | -41.4% |
| tabs-vertical | 2.757 | 2.142 | -22.3% |
| select-search | 0.732 | 0.732 | +0.0% |

The small light regressions are Slide to confirm compact 16.914→17.009, Date Reel basic 6.863→6.880 and Badge basic 5.627→5.628. They remain visible in the complete raw tables. These are not zero-error ports.

| New fixture, dark | Before bbox MAE | After |
|---|---:|---:|
| select-search | 2.227 | 2.227 |
| tabs-vertical | 3.970 | 2.696 |
| carousel-vertical | 5.063 | 4.364 |
| tab-bar-basic | 1.818 | 0.901 |
| tab-bar-lens | 4.094 | 1.953 |
| carousel-basic | 3.460 | 2.544 |

## Controlled interaction traces

All six recipes respond in both renderers, with no unresponsive phases. Traces cover drag, release, press/cancel or Select search phases to 1408 ms, with 128 ms normal sampling plus dense onset samples. Motion energy is an image-change ratio, not animation FPS or a quality score; 1 means equal aggregate change, not equal trajectories.

| Fixture | Before energy ratio | After | After timing discrepancy ms | After motion error |
|---|---:|---:|---:|---:|
| carousel-basic | 0.977 | 0.977 | 50.8 | 0.503 |
| carousel-vertical | 0.959 | 0.958 | 56.4 | 0.567 |
| select-search | 0.926 | 0.925 | 32.7 | 0.364 |
| tab-bar-basic | 0.380 | 0.469 | 37.8 | 0.838 |
| tab-bar-lens | 0.513 | 0.577 | 41.1 | 0.834 |
| tabs-vertical | 0.718 | 0.817 | 39.2 | 0.661 |

The floating bars still move less than the reference (energy ratios 0.469 and 0.577), and spring trajectories/release timing remain approximate. Vertical Tabs motion error drops from 0.814 to 0.661. Carousel has cached edge optics at rest and a truthful live-slide fallback beyond the cache bleed during travel; its distant/loop-boundary selection remains a jump. Source progressive fade blur is outside the two audited Carousel demos. Hairline page-luma remains estimated, and cached Gaussian/downsampling differs from the source finite mip-assisted taps.

## Review and measurement evidence

The initial Carousel regression was caught before release: a trailing mask stop caused double composition. The corrected mask, exterior shadow pixels, scroll fallback, cache invalidation and autoplay timer have permanent tests. Independent face review F1–F8 and Carousel/lens H1–H4/M1–M7 are recorded under docs/reviews and in the component completion notes. The face re-review found no high/medium blockers.

Phone frame timing and browser Wasm/CanvasKit CPU/rAF are separate measurements. See phone-components-2026-12-29.md and the final browser report. Raw numeric static and motion evidence is in reference/results/fidelity-completion-2026-12-29. Local capture artifacts remain under build/fidelity-04, including all before/after screenshots and readiness records.

## Published popup-cache follow-up

The 59-demo and six-motion tables measure 9f21f9ea. Published runtime 23b5486 then adds the popup-only cached cohesion frost optimization. A refreshed Select resting capture was taken using the published implementation, while the optimization's actual animated field is covered by the real-shader pixel fixture at source scales 2 and 2.75. Other cohesion consumers retain their legacy kernel. The physical phone disconnected before the optimized rerun; no native speedup is claimed. Wasm and CanvasKit final cost runs use the published implementation.
