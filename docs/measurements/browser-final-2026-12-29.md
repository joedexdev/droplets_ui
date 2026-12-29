# Published runtime browser costs · 2026-12-29

Published implementation: public runtime 23b54865209402bbcae9a783182c38be809f2aed. Reference actual source 64e81488d06060c6e5d3a4625a25d8fcf31afc0b. Six demos, both themes, three rotated warm repetitions per renderer, 680×520 DPR 1. Two serialized runs cover actual dart2wasm/Skwasm and dart2js/CanvasKit against the same React dist. Each run has 72 samples. Both servers use identical gzip policy and COOP/COEP. Network requests fail the run if the requested Flutter backend falls back.

The runs began after builds, full tests and source-install verification completed. The benchmark records host load and a contention heuristic rather than assuming this removes all background OS work. Cold startup is not measured in these final warm-context runs. JS and Wasm runs are sequential, so their independently interleaved React samples provide separate controls.

rAF is page pacing, not Flutter raster frame time. CDP main-thread TaskDuration excludes workers. Browser-root process CPU includes renderer/worker/GPU processes and is therefore reported separately. JSHeap does not include Dart WasmGC, renderer linear memory, all workers or GPU memory. Unsupported values remain null. Process totals are whole owned-browser context, not per-widget attribution. Three repetitions make p95 coarse.

## Recorded results

### WASM run

Samples 72, browser 159.0.8154.112. Host contention record: {"heuristic": "suspected when 1-min loadavg > logicalCpus*0.75 or rises by > logicalCpus*0.5 during the run", "maxLoad1": 24.65283203125, "minLoad1": 4.29248046875, "suspected": true}.

| Demo / theme | React passive CPU ms/s | Flutter passive CPU ms/s | React interaction CPU ms/s | Flutter interaction CPU ms/s | Flutter interaction rAF p95 ms |
|---|---:|---:|---:|---:|---:|
| carousel-basic / light | 287.1 | 47.7 | 424.9 | 339.2 | 16.67 |
| carousel-basic / dark | 357.4 | 44.7 | 405.4 | 315.4 | 16.67 |
| carousel-vertical / light | 413.7 | 56.2 | 487.7 | 298.7 | 16.67 |
| carousel-vertical / dark | 458.1 | 59.4 | 542.2 | 332.0 | 16.67 |
| select-search / light | 47.6 | 46.9 | 578.4 | 474.3 | 16.67 |
| select-search / dark | 39.4 | 48.8 | 554.8 | 372.8 | 16.67 |
| tabs-vertical / light | 36.2 | 57.2 | 323.1 | 386.5 | 16.67 |
| tabs-vertical / dark | 41.8 | 41.3 | 274.4 | 352.4 | 16.67 |
| tab-bar-basic / light | 49.0 | 49.6 | 519.0 | 564.9 | 16.67 |
| tab-bar-basic / dark | 49.6 | 56.8 | 509.5 | 558.3 | 16.67 |
| tab-bar-lens / light | 42.5 | 50.4 | 535.9 | 535.7 | 16.67 |
| tab-bar-lens / dark | 42.9 | 50.0 | 503.8 | 487.1 | 16.67 |

Errors/failed requests: 0. Observed Flutter backends: ['skwasm'] (36 samples). All threshold counts (>20, >33.33 and >50 ms), raw >16.67 jitter counts, per-process CPU, main-thread durations, transfer/artifact hashes and memory limitations are retained in raw JSON.

### JS run

Samples 72, browser 159.0.8154.112. Host contention record: {"heuristic": "suspected when 1-min loadavg > logicalCpus*0.75 or rises by > logicalCpus*0.5 during the run", "maxLoad1": 4.71923828125, "minLoad1": 2.4580078125, "suspected": false}.

| Demo / theme | React passive CPU ms/s | Flutter passive CPU ms/s | React interaction CPU ms/s | Flutter interaction CPU ms/s | Flutter interaction rAF p95 ms |
|---|---:|---:|---:|---:|---:|
| carousel-basic / light | 352.7 | 53.6 | 436.4 | 412.8 | 16.67 |
| carousel-basic / dark | 348.3 | 52.2 | 493.9 | 424.3 | 16.67 |
| carousel-vertical / light | 442.2 | 48.5 | 508.3 | 345.6 | 16.67 |
| carousel-vertical / dark | 435.0 | 49.8 | 542.8 | 410.8 | 16.67 |
| select-search / light | 47.1 | 55.6 | 573.7 | 541.2 | 16.67 |
| select-search / dark | 43.4 | 49.6 | 618.7 | 528.9 | 16.67 |
| tabs-vertical / light | 46.1 | 46.9 | 361.6 | 480.9 | 16.67 |
| tabs-vertical / dark | 47.0 | 53.4 | 356.6 | 507.3 | 16.67 |
| tab-bar-basic / light | 48.6 | 48.3 | 498.1 | 528.5 | 16.67 |
| tab-bar-basic / dark | 46.4 | 47.4 | 499.3 | 520.6 | 16.67 |
| tab-bar-lens / light | 48.1 | 48.8 | 537.3 | 524.9 | 16.67 |
| tab-bar-lens / dark | 54.0 | 51.0 | 485.5 | 515.5 | 16.67 |

Errors/failed requests: 0. Observed Flutter backends: ['canvaskit'] (36 samples). All threshold counts (>20, >33.33 and >50 ms), raw >16.67 jitter counts, per-process CPU, main-thread durations, transfer/artifact hashes and memory limitations are retained in raw JSON.

## Interpretation limits

Idle Carousel CPU is lower in the port on this fixture. Interaction cost depends on component, renderer and theme; no universal speedup or 50× claim is supported. Use the two tables to identify regressions instead of comparing native FrameTiming to browser rAF. The physical Android report is separate; the optimized popup cache has no post-change phone run because the device disconnected.

Final documentation functional acceptance is independent of these small audit entrypoints: the full Gallery passed both Wasm and forced-JavaScript desktop/mobile previews, code views and editable recipe walkthroughs.
