# Browser fidelity/cost measurements — 2026-12-31

Runtime baseline `4ed7923832755cbf96a52f7f506a3d6dcdf2eb59`; candidate `a349de3ccecdde391539bca720d0effaf9199938`; exact React reference `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`.

All four serialized strict runs pass contention and actual-backend checks: 288 warm samples on Chrome 159, Apple M5 hardware ANGLE/Metal, 680×520 DPR1, three repetitions per component/theme/platform. Interaction windows are 1500 ms; passive windows 1500 ms; settle 500 ms. Seed20261228, gzip, matched interactions, process CPU on. These six-recipe audit builds differ from the full Gallery build.

| Run | UTC window | Samples | max 1-min load | Contention |
|---|---|---:|---:|---|
| before-wasm | 2026-12-31T09:15:49.335Z – 2026-12-31T09:20:47.574Z | 72 | 4.24 | none suspected |
| after-wasm | 2026-12-31T09:20:47.867Z – 2026-12-31T09:25:46.003Z | 72 | 1.96 | none suspected |
| before-js | 2026-12-31T09:25:46.345Z – 2026-12-31T09:30:49.512Z | 72 | 3.23 | none suspected |
| after-js | 2026-12-31T09:30:49.815Z – 2026-12-31T09:35:53.611Z | 72 | 2.39 | none suspected |

## Interaction total process CPU

Medians of three samples per theme, milliseconds of summed CPU across matched browser processes (renderer/workers/GPU process/browser). This is not GPU execution time, energy, or per-widget attribution. Smaller is less CPU work. Positive change means more CPU than baseline.

| Backend | Demo | Theme | Before | Candidate | Change | React candidate-run |
|---|---|---|---:|---:|---:|---:|
| wasm | glass-carousel-basic | light | 445.9 | 529.3 | +18.7% | 652.2 |
| wasm | glass-carousel-basic | dark | 519.3 | 506.3 | -2.5% | 626.1 |
| wasm | glass-carousel-vertical | light | 440.0 | 488.3 | +11.0% | 739.8 |
| wasm | glass-carousel-vertical | dark | 473.8 | 501.3 | +5.8% | 730.5 |
| wasm | glass-select-search | light | 682.2 | 682.2 | -0.0% | 845.9 |
| wasm | glass-select-search | dark | 695.9 | 687.3 | -1.2% | 881.6 |
| wasm | glass-tabs-vertical | light | 472.9 | 518.8 | +9.7% | 472.6 |
| wasm | glass-tabs-vertical | dark | 458.3 | 479.1 | +4.5% | 470.9 |
| wasm | glass-tab-bar-basic | light | 714.2 | 680.6 | -4.7% | 679.5 |
| wasm | glass-tab-bar-basic | dark | 721.0 | 680.7 | -5.6% | 653.9 |
| wasm | glass-tab-bar-lens | light | 765.4 | 754.1 | -1.5% | 752.5 |
| wasm | glass-tab-bar-lens | dark | 700.2 | 716.9 | +2.4% | 759.2 |
| js | glass-carousel-basic | light | 601.2 | 629.6 | +4.7% | 645.8 |
| js | glass-carousel-basic | dark | 599.9 | 615.7 | +2.6% | 633.1 |
| js | glass-carousel-vertical | light | 580.3 | 563.0 | -3.0% | 709.9 |
| js | glass-carousel-vertical | dark | 568.0 | 576.4 | +1.5% | 735.6 |
| js | glass-select-search | light | 782.5 | 787.3 | +0.6% | 871.6 |
| js | glass-select-search | dark | 773.0 | 794.7 | +2.8% | 907.4 |
| js | glass-tabs-vertical | light | 749.8 | 736.6 | -1.8% | 460.9 |
| js | glass-tabs-vertical | dark | 342.2 | 722.1 | +111.0% | 455.0 |
| js | glass-tab-bar-basic | light | 734.6 | 743.0 | +1.1% | 632.5 |
| js | glass-tab-bar-basic | dark | 726.2 | 722.0 | -0.6% | 671.7 |
| js | glass-tab-bar-lens | light | 801.0 | 761.6 | -4.9% | 737.3 |
| js | glass-tab-bar-lens | dark | 735.8 | 756.5 | +2.8% | 732.8 |

Every final Flutter interaction sample has rAF p95 about 16.67 ms and zero intervals above 50 ms. This is callback pacing, not presentation timing or touch latency. Browser CPU is mixed: several candidate cases cost more than baseline, and vertical Tabs/floating bars can remain costlier than React. No universal 50×/100× gain is supported.

## Limits and release interpretation

- Warm startup readiness definitions differ between frameworks; do not equate them with first presented pixels.
- n=3 per theme is too small for reliable across-run tail estimates or statistical significance. Full JSON preserves min/max and medians; counterpart React samples expose some run variability.
- Original vertical Tabs baseline varies substantially (e.g. JS total process CPU 302–765 ms across theme/repetition windows); focused serialized repeats are reported below.
- Renderer CPU, GPU-process CPU and passive work are recorded separately in the JSON. Skwasm off-main-thread work must not be inferred from main-thread ScriptDuration alone.
- No final-candidate physical-phone performance result is available. Historical phone measurements retain their original source identity.
- Helium independent metrics review could not run because its provider quota was exhausted; root computed and cross-checked these aggregates.

Full sanitized aggregates: [performance-comparison.json](../../reference/results/fidelity-2026-12-31/performance-comparison.json). Raw runs and artifact hashes are retained in the experiment archive.

## Focused Vertical Tabs repeats

Four additional serialized strict runs (48 samples) repeat only vertical Tabs, retaining both themes, three repetitions and both frameworks. All contention checks pass. Flutter interaction total CPU medians (ms):

| Run | Light | Dark |
|---|---:|---:|
| before-wasm | 492.1 | 504.4 |
| after-wasm | 523.9 | 476.8 |
| before-js | 736.4 | 705.2 |
| after-js | 732.6 | 610.8 |

The original 34% pooled CanvasKit increase is not reproduced as a consistent large regression: the repeated baseline itself moves to the same higher range as the candidate. The Wasm repeat changes in opposite directions between themes. This supports reporting broad variation and mixed CPU cost, not a new significant speedup. Vertical Tabs and floating bars still require further cost work relative to React. Release acceptance here is functional correctness, documented optical improvements and smooth sampled rAF pacing; it is not achievement of the 100× aspiration.
