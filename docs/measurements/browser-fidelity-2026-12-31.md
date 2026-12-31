# Browser fidelity/cost measurements — 2026-12-31

The comparison uses Flutter baseline `4ed7923832755cbf96a52f7f506a3d6dcdf2eb59`, candidate `a349de3ccecdde391539bca720d0effaf9199938` and React reference `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`.

The four main runs used Chrome 159 on an Apple M5 with ANGLE/Metal at 680×520 CSS pixels and DPR 1. They ran one at a time with three warm repetitions per component, theme and framework, for 288 samples. Each sample had 500 ms to settle and two 1,500 ms windows, one passive and one with matched pointer input. The runner used seed 20261228, gzip and process CPU measurement. The six-demo benchmark builds differ from the full Gallery build.

| Run | UTC window | Samples | max 1-min load | Contention |
|---|---|---:|---:|---|
| before-wasm | 2026-12-31T09:15:49.335Z – 2026-12-31T09:20:47.574Z | 72 | 4.24 | none suspected |
| after-wasm | 2026-12-31T09:20:47.867Z – 2026-12-31T09:25:46.003Z | 72 | 1.96 | none suspected |
| before-js | 2026-12-31T09:25:46.345Z – 2026-12-31T09:30:49.512Z | 72 | 3.23 | none suspected |
| after-js | 2026-12-31T09:30:49.815Z – 2026-12-31T09:35:53.611Z | 72 | 2.39 | none suspected |

## Interaction total process CPU

Each CPU value is the median of three samples, measured in milliseconds and summed across matched browser processes within each sample. Positive change means Flutter used more CPU than its baseline. The React column comes from the same run as the candidate. Wasm used Skwasm and JS used CanvasKit.

| Backend | Demo | Theme | Before | Candidate | Change | React candidate-run |
|---|---|---|---:|---:|---:|---:|
| wasm | glass-carousel-basic | light | 445.9 | 529.3 | +18.7% | 652.2 |
| wasm | glass-carousel-basic | dark | 519.3 | 506.3 | -2.5% | 626.1 |
| wasm | glass-carousel-vertical | light | 440.0 | 488.3 | +11.0% | 739.8 |
| wasm | glass-carousel-vertical | dark | 473.8 | 501.3 | +5.8% | 730.5 |
| wasm | glass-select-search | light | 682.2 | 682.2 | 0.0% | 845.9 |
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

## Independent Helium audit

Helium checked the four main runs against [the published aggregates](../../reference/results/fidelity-2026-12-31/performance-comparison.json). All 192 groups matched the raw medians across 24 backend, component and theme combinations, two phases, two frameworks and two revisions. The 48 samples from the focused repeats below are separate.

All 288 main samples completed without page errors, failed requests or browser processes starting or exiting inside a measurement window. Cross-origin isolation, SharedArrayBuffer and worker support were present throughout. Network requests confirmed the expected Flutter backend and Wasm MIME type for all 144 Flutter samples.

### Where the CPU time went

In all 24 candidate comparisons with React, Flutter used less CPU in the GPU process and more in the renderer. The total includes other browser processes. The medians of the individual processes need not add up to the median total. These measurements describe browser CPU work and cannot establish GPU execution time, energy use or the cost of an individual widget.

| Candidate interaction metric | Skwasm | CanvasKit |
|---|---:|---:|
| Cases with lower total CPU than React | 7 of 12 | 6 of 12 |
| Renderer CPU as a share of React | 102–188% | 124–280% |
| GPU process CPU as a share of React | 26–56% | 23–71% |
| Vertical Tabs total CPU above React | 1.7–9.8% | 58.7–59.8% |
| Basic floating bar total CPU above React | 0.2–4.1% | 7.5–17.5% |

Each range uses ratios of matched medians. Both Carousel variants and Search Select used less total interaction CPU than React in both themes on both backends. **Vertical Tabs on CanvasKit** showed the largest total CPU gap against React. In light mode the renderer used 553.8 ms against 197.8 ms for React, while the GPU process used 175.0 ms against 254.1 ms. Dark mode showed a similar split.

In the passive windows, Carousel used 9–13% of React's total CPU on Skwasm and 6–9% on CanvasKit. The other four demos used more passive CPU than React in both themes on both backends.

### Callback pacing and transfer size

The interval counts cover 36 interaction windows per framework per run. The three thresholds in each column are cumulative. No passive interval exceeded 20 ms. Every candidate Flutter interaction window had a 95th percentile callback interval of about 16.67 ms. Callback intervals measure browser scheduling and cannot establish frame presentation or input latency.

| Run | Flutter intervals >20 / >33.33 / >50 ms | React intervals >20 / >33.33 / >50 ms | Warm readiness in ms, Flutter / React | Served MiB, Flutter / React |
|---|---:|---:|---:|---:|
| before-wasm | 8 / 4 / 0 | 20 / 8 / 0 | 127.3 / 106.6 | 5.68 / 0.56 |
| after-wasm | 11 / 5 / 0 | 15 / 6 / 0 | 127.1 / 105.9 | 5.70 / 0.56 |
| before-js | 41 / 22 / 0 | 11 / 6 / 0 | 141.7 / 105.0 | 6.06 / 0.56 |
| after-js | 42 / 26 / 0 | 14 / 6 / 0 | 142.5 / 107.1 | 6.08 / 0.56 |

CanvasKit reached 50.00 ms in both runs. The candidate had 26 of 3,161 intervals above 33.33 ms on CanvasKit and 5 of 3,200 on Skwasm. Warm readiness uses different milestones for each framework. React waits for fonts and glass hosts, while Flutter waits for a viewport-sized canvas. Neither measures the first presented frame.

Served size counts each distinct requested file once across the six demos, using the benchmark server's compression policy, including files served uncompressed. These values come from `artifacts.*.served.transferredBytesWithServerCompression`. Candidate uncompressed totals were 9.68 MiB for Skwasm, 11.66 MiB for CanvasKit and 1.44 MiB for React. These figures describe the benchmark assets only.

Median interaction changes in `JSHeapUsedSize` rose from 3.27 to 4.59 MiB for Skwasm and from 1.88 to 2.19 MiB for CanvasKit. React medians ranged from 0.77 to 0.86 MiB. These figures exclude WasmGC, linear Wasm memory, worker heaps and GPU surfaces. They cannot establish total memory use.

## Focused Vertical Tabs repeats

The first dark CanvasKit comparison showed a 111% increase relative to the Flutter baseline. The three baseline samples used 301.8, 342.2 and 720.6 ms of CPU. Each ran for over 1,500 ms with four pointer events and 90 callbacks. The windows were complete. The measurements do not identify the cause of the variation.

Four more serialized runs repeated only Vertical Tabs with both themes, three repetitions and both frameworks. All 48 samples passed the contention checks. The table gives Flutter median total interaction CPU in milliseconds.

| Run | Light | Dark |
|---|---:|---:|
| before-wasm | 492.1 | 504.4 |
| after-wasm | 523.9 | 476.8 |
| before-js | 736.4 | 705.2 |
| after-js | 732.6 | 610.8 |

The repeat did not reproduce the original 34% pooled CanvasKit increase. The dark baseline moved from 342.2 to 705.2 ms and the candidate from 722.1 to 610.8 ms. Skwasm changed in opposite directions across themes. With three samples per condition, the measurements support neither a consistent large regression nor a statistically reliable speedup.

The experiment does not establish a universal 50× or 100× gain. No physical phone result is available for dev.4. Earlier phone results retain their original revision. The experiment archive holds the raw runs, and the published aggregates include their hashes, medians, minima and maxima.
