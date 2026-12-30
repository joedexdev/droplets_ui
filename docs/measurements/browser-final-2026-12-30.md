# Frozen runtime browser costs · 2026-12-30

Final clean browser measurements of the frozen PUBLIC runtime **`d5d261a53c41dc7c16d125e08ab7fe2375349912`** against a byte-exact reconstruction of the upstream React reference **`64e81488d06060c6e5d3a4625a25d8fcf31afc0b`**. Six component recipes, both themes (`light`, `dark`), three rotated warm repetitions per renderer, `680×520 @ DPR 1`, `gzip`, `COOP: same-origin` / `COEP: credentialless`, `--interaction-policy matched`, `--contention-policy fail`. Two serialized **72-sample** runs cover **dart2wasm/Skwasm** and **dart2js/CanvasKit** against the same React dist.

> **Contention, rejected attempt & timestamp verification:** Both accepted runs passed strict `--contention-policy fail` with **`suspected: false`** (`wasm`: `17:04:56.983Z → 17:09:55.839Z`, `maxLoad1 = 4.48`; `js`: `17:10:00.364Z → 17:15:04.042Z`, `maxLoad1 = 3.21` on 10 logical CPUs). Verified zero overlap with the full catalog walk: `build/fidelity-05/final-catalog/` was first created at `19:15:24` local (`17:15:24Z`; first screenshot `17:15:26Z`), ~20 seconds **after** CanvasKit exited. An earlier strict Skwasm attempt finished 72 samples (`start 4.51`, `end 3.09`) but hit a transient `maxLoad1 = 9.07` spike mid-run, so `--contention-policy fail` rejected it (retained for diagnostics at PRIVATE `build/browser-final-2026-12-30/wasm-out-rejected-contended/`, excluded below). This 6-recipe audit entrypoint is distinct from the full Docs/Gallery build (`build/fidelity-05/release-c89031e`).

## Environment, provenance, and verification

- **Browser / host:** `chrome-headless-shell 159.0.8154.112`, Node `v26.15.1`, macOS `27.3.0` (`arm64`, 10 logical CPUs, 16 GB RAM), GPU `ANGLE (Apple, ANGLE Metal Renderer: Apple M5, Unspecified Version)`, launch args `--use-angle=metal --ignore-gpu-blocklist --enable-gpu`.
- **Tool:** `tool/benchmark_gallery.mjs` SHA-256 `220fbb44d5064b67d423f3cad44f6c516d252db2d601f5999399de9ee86955b5` (identical in PUBLIC and PRIVATE). Flags: `--demos glass-carousel-basic,glass-carousel-vertical,glass-select-search,glass-tabs-vertical,glass-tab-bar-basic,glass-tab-bar-lens --themes light,dark --platforms react,flutter --modes warm --interaction-policy matched --contention-policy fail --process-cpu on --repetitions 3 --sample-ms 1500 --settle-ms 500 --seed 20261228 --compression gzip`.
- **Artifacts:**
  - **React reference (`64e81488d06060c6e5d3a4625a25d8fcf31afc0b`, byte-exact match to 2026-12-29):** `14` files, `2,505,911` bytes, `treeSha256: 4f563bd880363949f2a5423c31dc752299065168ef952316355558f2cfb78e7b` (`index.html: 3b3f8f14…4134`, `assets/index-8OVuA14c.js: ad9a7f72…fc73`, `assets/index-CWXAfMTL.css: 2ab651e4…ddd7`).
  - **Flutter Wasm / Skwasm (`d5d261a53c41dc7c16d125e08ab7fe2375349912`, `build_component_audit.py --wasm`):** `231` files, `50,549,453` bytes, `treeSha256: 82cef2c94a4b105cc794a8de877ba81062e066e3082e9158d878f1cffdf2f1c5` (`flutter_bootstrap.js: 34789b03…3ab0`, `main.dart.wasm: b4bf02d6…6df1`, `main.dart.mjs: f5f9682f…5cdd`, `main.dart.js: dbdbce47…1f77`, `index.html: 3d33de2a…8aa5`). *(Note: `audit-build.json` uses Python `rglob` ordering and reports `407e6c13…a2c`; `benchmark_gallery.mjs` reports the JS-ordered tree hash above.)*
  - **Flutter JS / CanvasKit (`d5d261a53c41dc7c16d125e08ab7fe2375349912`, `build_component_audit.py --no-wasm`):** `229` files, `47,318,149` bytes, `treeSha256: a611667a9251539e93744e3a9ae997c57bb85b0529b01efd4021e50a84` (`flutter_bootstrap.js: df1995cd…fad0`, `main.dart.js: dbdbce47…1f77`, `index.html: 3d33de2a…8aa5`). *(Python `rglob` ordering: `5c88e32d…659`.)*
- **Sanitized evidence (git-ignored, zero `/Users/` paths):**
  - `reference/results/browser-final-2026-12-30/wasm.json` and `wasm-summary.md`
  - `reference/results/browser-final-2026-12-30/js.json` and `js-summary.md`

| Run | UTC window | Loadavg 1m / 5m / 15m (start → end) | `minLoad1` / `maxLoad1` | `suspected` | COI / SAB / Worker | Backends / MIME valid | Errors / failed req. / proc churn | `>20` / `>33.33` / `>50 ms` (R / F total across 144 phases) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **WASM (`skwasm`)** | `17:04:56 → 17:09:55` | `2.84 → 3.21` / `6.82 → 4.72` / `7.58 → 6.38` | `2.70` / `4.48` | **`false`** | `72/72` / `72/72` / `72/72` | `skwasm: 36/36` (`36/36`) | `0` / `0` / `0` | `14/4` / `11/2` / `0/0` |
| **JS (`canvaskit`)** | `17:10:00 → 17:15:04` | `3.21 → 1.81` / `4.72 → 2.90` / `6.38 → 5.02` | `1.60` / `3.21` | **`false`** | `72/72` / `72/72` / `72/72` | `canvaskit: 36/36` (`36/36`) | `0` / `0` / `0` | `12/24` / `9/14` / `2/0` |

## Recorded results

Values are medians across 3 rotated warm repetitions (`totalMatchedCpuDeltaSec × 1000 / (durationMs / 1000)` in `ms/s` across all matched Chromium processes: browser, renderer/workers, and GPU).

### WASM run (`dart2wasm` / `skwasm`, 72 samples, `suspected: false`)

| Demo / theme | React passive CPU ms/s | Flutter passive CPU ms/s | React interaction CPU ms/s | Flutter interaction CPU ms/s | Flutter interaction rAF p95 ms | React interaction rAF p95 ms |
|---|---:|---:|---:|---:|---:|---:|
| carousel-basic / light | 146.9 | 44.0 | 338.1 | 345.9 | 16.67 | 16.67 |
| carousel-basic / dark | 401.0 | 47.5 | 489.6 | 353.2 | 16.67 | 16.67 |
| carousel-vertical / light | 339.6 | 39.5 | 484.0 | 231.3 | 16.67 | 16.67 |
| carousel-vertical / dark | 413.9 | 47.7 | 497.9 | 317.6 | 16.67 | 16.67 |
| select-search / light | 32.3 | 53.5 | 521.0 | 488.5 | 16.67 | 16.67 |
| select-search / dark | 29.9 | 43.2 | 412.4 | 439.9 | 16.67 | 16.67 |
| tabs-vertical / light | 28.8 | 38.4 | 278.2 | 334.9 | 16.67 | 16.67 |
| tabs-vertical / dark | 34.8 | 43.8 | 313.1 | 303.1 | 16.67 | 16.67 |
| tab-bar-basic / light | 37.1 | 50.7 | 378.0 | 460.7 | 16.67 | 16.67 |
| tab-bar-basic / dark | 36.6 | 38.3 | 478.7 | 430.4 | 16.67 | 16.67 |
| tab-bar-lens / light | 38.4 | 44.7 | 441.7 | 401.1 | 16.67 | 16.67 |
| tab-bar-lens / dark | 40.1 | 20.9 | 397.1 | 372.8 | 16.67 | 16.67 |

Zero frames exceeded `50 ms` on either platform. Maximum `>20 ms` / `>33.33 ms` count in any single phase was `2` (React `tab-bar-lens/dark` rep 1 interaction). All 12 demo/theme pairs held median interaction rAF p95 at `16.67 ms`.

### JS run (`dart2js` / `canvaskit`, 72 samples, `suspected: false`)

| Demo / theme | React passive CPU ms/s | Flutter passive CPU ms/s | React interaction CPU ms/s | Flutter interaction CPU ms/s | Flutter interaction rAF p95 ms | React interaction rAF p95 ms |
|---|---:|---:|---:|---:|---:|---:|
| carousel-basic / light | 335.0 | 41.7 | 385.5 | 371.8 | 16.67 | 16.67 |
| carousel-basic / dark | 281.6 | 24.4 | 444.6 | 405.8 | 16.67 | 16.67 |
| carousel-vertical / light | 399.1 | 43.5 | 376.3 | 399.5 | 16.67 | 16.67 |
| carousel-vertical / dark | 404.9 | 43.5 | 470.1 | 389.4 | 16.67 | 16.67 |
| select-search / light | 38.3 | 43.7 | 554.4 | 514.1 | 16.67 | 16.67 |
| select-search / dark | 40.4 | 39.3 | 536.7 | 504.4 | 16.67 | 16.67 |
| tabs-vertical / light | 32.8 | 43.9 | 305.3 | 465.6 | 16.67 | 16.67 |
| tabs-vertical / dark | 34.5 | 44.8 | 325.8 | 445.7 | 16.67 | 16.67 |
| tab-bar-basic / light | 41.0 | 38.6 | 451.6 | 472.6 | 16.67 | 16.67 |
| tab-bar-basic / dark | 35.1 | 40.5 | 344.0 | 489.5 | 16.67 | 16.67 |
| tab-bar-lens / light | 43.9 | 29.5 | 463.1 | 495.5 | 16.67 | 16.67 |
| tab-bar-lens / dark | 45.4 | 30.3 | 412.8 | 405.2 | 16.67 | 16.67 |

Zero Flutter frames exceeded `50 ms` (all 12 median interaction rAF p95 values at `16.67 ms`). One React outlier (`select-search/dark` rep 3 interaction) had `>20 = 4`, `>33.33 = 4`, `>50 = 2`, `p95 = 21.67 ms`, `max = 233.32 ms`. On `canvaskit`, Flutter recorded more `>20` / `>33.33 ms` single-frame hiccups (`24` / `14`) than on `skwasm` (`4` / `2`), concentrated in `select-search` and `carousel-vertical`.

## Interpretation limits

- **Idle Carousel CPU** is substantially lower in Flutter on this fixture in both renderers (`39.5–47.7 ms/s` Skwasm, `24.4–43.5 ms/s` CanvasKit vs `146.9–413.9 ms/s` React in the paired runs). Non-carousel passive CPU is comparable (`20.9–53.5 ms/s` Flutter vs `28.8–45.4 ms/s` React).
- **Interaction CPU** depends on component, renderer, and theme (for example, Skwasm `carousel-vertical` `231.3`/`317.6` vs React `484.0`/`497.9 ms/s`; CanvasKit `tabs-vertical` `465.6`/`445.7` vs React `305.3`/`325.8 ms/s`; `tab-bar-basic/dark` CanvasKit `489.5` vs React `344.0 ms/s`). No universal speedup or 50×/100× claim is supported.
- **Metric caveats:** rAF is page callback pacing, not Flutter raster `FrameTiming` or presentation time. CDP main-thread `TaskDuration` excludes workers; browser-root `SystemInfo.getProcessInfo` sums all owned Chromium processes (including Skwasm workers and the GPU process) and cannot attribute per-widget cost. `JSHeap` excludes Dart WasmGC, linear memory, all workers, and GPU surfaces. Cold startup is not measured in these warm-context runs. Three repetitions make p95 coarse.
- **Comparison with 2026-12-29:** `browser-final-2026-12-29.md` measured runtime `23b54865` with a contended Wasm run (`maxLoad1 = 24.65`, `suspected: true`) and a quiet JS run (`maxLoad1 = 4.72`, `suspected: false`). Both `2026-12-30` runs are quiet (`suspected: false`).
