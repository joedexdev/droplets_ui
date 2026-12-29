# Wasm/Skwasm vs React reference baseline · 2026-12-29 (CONTENDED)

> **Contention warning:** Host 1-minute loadavg rose from **2.63** to **19.51** on 10 logical CPUs during this run (`host.end.contention.suspected = true`). Treat these numbers as a **contended pre-freeze baseline**, not a clean final benchmark. Re-run after code freeze with no concurrent compiles or test suites.

Honest browser cost measurement comparing the immutable React reference gallery (`64e81488d06060c6e5d3a4625a25d8fcf31afc0b`) against an isolated **dart2wasm / Skwasm** Flutter web audit build of the six new components (`be54534c332a23c10b4e7a93fcca2b6bb0622c34`).

Produced by:
- [build_component_audit.py](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui/tool/build_component_audit.py)
- [benchmark_gallery.mjs](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui/tool/benchmark_gallery.mjs)
- [benchmark_gallery_test.mjs](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui/tool/benchmark_gallery_test.mjs) (`11/11` passing)

Raw per-sample evidence and generated tables live in git-ignored `build/fidelity-03/bench-wasm-baseline/raw.json` and `summary.md`.

## Scope and verified runtime configuration

- **Demos (new six):** `glass-carousel-basic`, `glass-carousel-vertical`, `glass-select-search`, `glass-tabs-vertical`, `glass-tab-bar-basic`, `glass-tab-bar-lens`.
- **Themes / modes / reps:** `light` and `dark`, `warm` only (one unmeasured prior navigation warms the ephemeral context's HTTP cache), 3 repetitions each, seeded interleaved order (`seed 20261228`), **72 samples total** (36 React, 36 Flutter). `cold` mode is not measured in this baseline.
- **Viewport / timing:** `680×520` CSS px, DPR `1`, locale `en-US`, timezone `UTC`, service workers blocked, `--sample-ms 1000` (passive + matched pointer interaction each), `--settle-ms 250`, gzip transfer encoding.
- **Cross-origin isolation (both origins):** `Cross-Origin-Opener-Policy: same-origin`, `Cross-Origin-Embedder-Policy: credentialless`, `.wasm` served as `application/wasm`.
  - Observed `crossOriginIsolated`: **72/72** (`true`).
  - Observed `SharedArrayBuffer`: **36/36** Flutter samples.
  - Observed `Worker`: **36/36** Flutter samples.
- **Backend enforcement (`--flutter-backend skwasm`):** **36/36** Flutter samples verified from real network responses (`main.dart.wasm` + `main.dart.mjs` + `canvaskit/skwasm.wasm`, zero `main.dart.js` fallback, `wasmMimeValid: true`).
- **Canvas readiness:** **36/36** Flutter samples matched `flt-glass-pane.shadowRoot > flt-scene-host flt-scene flt-canvas-container canvas` at `680×520` (after fixing the premature `300×150` Skwasm placeholder canvas trap — see below), non-uniform post-readiness pixel probe (`0` uniform, `0` failed probes). **No shader-compilation proof is claimed** (`unobserved-public-api`).
- **Errors / process churn:** `0` page errors, `0` failed requests, `0` mid-window Chromium process starts/exits across all 72 samples.
- **Browser / host:** `chrome-headless-shell` `159.0.8154.112`, Node `v26.15.1`, launch args `--use-angle=metal --ignore-gpu-blocklist --enable-gpu`, GPU `ANGLE (Apple, ANGLE Metal Renderer: Apple M5, Unspecified Version)`, 10 logical CPUs, loadavg `2.63/2.84/2.37 → 19.51/7.35/4.17` (**contention suspected: YES**).
- **Cache header difference:** Benchmark static server sends `Cache-Control: public, max-age=31536000` for reproducible warm cache hits, which differs from production hosting `no-cache` headers in `tool/hosting/gallery.inc`.

## Artifacts (verified unchanged during run)

- **React reference (`build/fidelity-03/before/react/dist`, upstream `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`):**
  - `benchmark_gallery.mjs` tree sha256: `4f563bd880363949f2a5423c31dc752299065168ef952316355558f2cfb78e7b` (14 files, 2.39 MiB raw).
  - Warm navigation: 4 requests, `571.5 KiB` encoded body, `1.44 MiB` decoded body (all cache hits).
- **Flutter new6 audit build (`build/fidelity-03/wasm-audit-new6/pkg/droplets_ui/example/build/web`, public commit `be54534c332a23c10b4e7a93fcca2b6bb0622c34`):**
  - Built in isolated `git archive` snapshot via `tool/build_component_audit.py` matching `tool/compare_gallery.mjs`'s `DropletDocsApp(homeBuilder: ...)` wrapper, with `flutter pub get --enforce-lockfile` and `flutter build web --no-pub --no-web-resources-cdn --release --wasm -t lib/component_audit_main.dart` (`20.7s`).
  - `benchmark_gallery.mjs` tree sha256: `51308835cc66a5f0589e9bd4f43045e6e4a1278c96c431e57accf01460577f2f` (221 files, 47.62 MiB raw). *(Note: `audit-build.json` uses Python `rglob` sort order and reports `222ac72e…a55`; per-file hashes and counts match identically.)*
  - Key files: `main.dart.wasm` `0a9912af…69ef`, `main.dart.mjs` `f5f9682f…5cdd`, `main.dart.js` `dba5d74f…3cb5` (present on disk, **never requested**), `canvaskit/skwasm.wasm` `eee8d996…c2a7`, `flutter_bootstrap.js` `ccc13392…5302`.
  - Warm navigation: 16–18 requests, `3.89–3.95 MiB` encoded body, `7.82–7.88 MiB` decoded body (all cache hits).

## Smoke-run catch: Skwasm's initial 300×150 placeholder canvas

During the initial 1-demo smoke check, stopping at the first non-zero `<canvas>` timed Skwasm at **`92.7 ms`** with **`canvas: 300×150` and `minLuma=0, maxLuma=0`** (HTML default placeholder canvas prior to resize/first draw). `flutterReady` / `finalCheck` in `benchmark_gallery.mjs` now requires the canvas CSS box and backing store to reach ≥90% of the viewport (`680×520`) before counting two consecutive rAF frames. A diagnostic confirmed Skwasm resized to `680×520` with non-uniform pixels (`minLuma=220, maxLuma=241`).

## Startup to readiness (warm, median [IQR] (min–max) ms, n=3, CONTENDED)

Framework-specific milestones — **not equivalent user-perceived first paint**.

| demo / theme | react warm | flutter skwasm warm | react mount | flutter mount |
| --- | --- | --- | --- | --- |
| glass-carousel-basic / light | 86.8 [10.2] (86.7–107.1) | 104.6 [1.0] (103.2–105.3) | 20.1 | 54.6 |
| glass-carousel-basic / dark | 104.5 [0.6] (104.0–105.3) | 120.0 [11.2] (103.2–125.6) | 21.2 | 53.3 |
| glass-carousel-vertical / light | 89.2 [10.0] (87.0–107.0) | 103.0 [11.0] (103.0–125.0) | 22.6 | 53.0 |
| glass-carousel-vertical / dark | 104.4 [0.2] (104.0–104.4) | 103.9 [8.7] (103.0–120.5) | 21.1 | 53.8 |
| glass-select-search / light | 86.8 [1.9] (86.3–90.1) | 103.3 [11.1] (102.9–125.1) | 19.6 | 53.3 |
| glass-select-search / dark | 86.8 [1.7] (86.6–90.0) | 103.1 [10.2] (103.0–123.5) | 20.1 | 53.1 |
| glass-tabs-vertical / light | 87.7 [10.2] (86.1–106.5) | 103.0 [12.5] (103.0–128.0) | 19.4 | 53.0 |
| glass-tabs-vertical / dark | 104.7 [10.4] (86.8–107.7) | 120.0 [26.5] (103.5–156.6) | 38.1 | 53.5 |
| glass-tab-bar-basic / light | 86.8 [11.6] (86.2–109.4) | 145.0 [17.3] (119.7–154.3) | 20.2 | 71.0 |
| glass-tab-bar-basic / dark | 104.5 [10.9] (86.6–108.4) | 123.9 [17.7] (119.7–155.1) | 21.2 | 71.7 |
| glass-tab-bar-lens / light | 86.3 [10.3] (86.2–106.8) | 138.7 [11.3] (121.4–143.9) | 19.6 | 72.0 |
| glass-tab-bar-lens / dark | 86.9 [1.2] (86.5–89.0) | 121.8 [13.3] (103.1–129.6) | 20.2 | 55.2 |

## Frame pacing tolerance counts (median across reps, CONTENDED)

Every single passive window across all 72 samples reported **7–11 frames `>16.67 ms`** yet **`0` frames `>20 ms`, `>33.33 ms`, or `>50 ms`**. Across all 36 interaction samples, max observed `>20 / >33.33 / >50` counts were `1 / 1 / 1` (single outlier under contention; `glass-select-search|dark` Flutter rep 1 had `over20=1, over33=1, over50=0`; `glass-select-search|dark` React median had `p99=23.8 ms, over20=1`).

## Interaction: main-thread CDP vs browser-root process CPU (median ms, CONTENDED)

This table demonstrates why main-thread `TaskDuration` / `ScriptDuration` **alone** is misleading for Skwasm. `SystemInfo.getProcessInfo` aggregates all Chromium processes/threads (including Skwasm Web Workers and the `GPU` process), though it cannot isolate per-widget cost.

| demo / theme | platform | main Task ms | main Script ms | main Layout/Recalc ms | proc Total ms | proc Renderer ms | proc GPU ms | proc Browser ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-carousel-basic / light | react | 73.1 | 26.7 | 0.7 / 17.3 | 199.2 | 88.2 | 101.7 | 9.3 |
| glass-carousel-basic / light | flutter | 34.1 | 25.5 | 0.0 / 0.0 | 173.5 | 128.0 | 38.8 | 6.7 |
| glass-carousel-basic / dark | react | 65.8 | 24.4 | 0.8 / 16.1 | 183.8 | 80.9 | 94.8 | 8.1 |
| glass-carousel-basic / dark | flutter | 37.0 | 27.9 | 0.0 / 0.0 | 184.4 | 136.1 | 41.1 | 7.3 |
| glass-carousel-vertical / light | react | 56.8 | 21.8 | 0.1 / 14.4 | 166.3 | 70.6 | 89.1 | 6.8 |
| glass-carousel-vertical / light | flutter | 27.1 | 21.5 | 0.0 / 0.0 | 140.8 | 105.1 | 30.5 | 5.2 |
| glass-carousel-vertical / dark | react | 73.6 | 29.7 | 0.1 / 17.8 | 218.7 | 93.3 | 116.6 | 8.7 |
| glass-carousel-vertical / dark | flutter | 40.1 | 30.2 | 0.0 / 0.0 | 191.8 | 140.7 | 43.4 | 7.7 |
| glass-select-search / light | react | 151.3 | 68.2 | 11.4 / 38.6 | 337.1 | 183.2 | 145.2 | 8.6 |
| glass-select-search / light | flutter | 78.6 | 57.2 | 3.1 / 0.9 | 331.0 | 236.7 | 90.4 | 4.0 |
| glass-select-search / dark | react | 154.0 | 67.4 | 11.9 / 40.8 | 345.2 | 187.4 | 149.5 | 8.3 |
| glass-select-search / dark | flutter | 79.7 | 57.8 | 3.0 / 1.1 | 318.9 | 230.3 | 83.8 | 4.4 |
| glass-tabs-vertical / light | react | 58.8 | 33.3 | 0.6 / 1.0 | 159.4 | 70.7 | 84.0 | 4.8 |
| glass-tabs-vertical / light | flutter | 26.3 | 22.2 | 0.0 / 0.0 | 146.4 | 103.7 | 39.5 | 2.8 |
| glass-tabs-vertical / dark | react | 46.8 | 27.2 | 0.4 / 0.8 | 129.8 | 58.0 | 68.0 | 3.8 |
| glass-tabs-vertical / dark | flutter | 55.9 | 46.4 | 0.0 / 0.0 | 264.0 | 181.3 | 76.5 | 5.2 |
| glass-tab-bar-basic / light | react | 57.4 | 28.3 | 2.0 / 4.2 | 164.7 | 74.0 | 85.0 | 5.7 |
| glass-tab-bar-basic / light | flutter | 58.5 | 48.9 | 0.0 / 0.1 | 275.9 | 194.6 | 76.5 | 4.1 |
| glass-tab-bar-basic / dark | react | 82.5 | 39.4 | 2.5 / 5.9 | 232.6 | 102.8 | 121.8 | 8.1 |
| glass-tab-bar-basic / dark | flutter | 61.3 | 51.1 | 0.0 / 0.1 | 290.2 | 204.7 | 81.2 | 3.9 |
| glass-tab-bar-lens / light | react | 67.2 | 34.3 | 1.9 / 5.1 | 206.3 | 84.2 | 115.9 | 6.2 |
| glass-tab-bar-lens / light | flutter | 65.2 | 55.2 | 0.0 / 0.1 | 344.0 | 246.8 | 92.1 | 4.1 |
| glass-tab-bar-lens / dark | react | 52.1 | 27.2 | 1.2 / 3.5 | 161.4 | 64.5 | 92.0 | 4.7 |
| glass-tab-bar-lens / dark | flutter | 58.9 | 50.0 | 0.0 / 0.1 | 310.5 | 226.0 | 79.5 | 4.1 |

## Passive idle cost (median ms/s or ms, CONTENDED)

| demo / theme | platform | main Task ms/s | main Script ms/s | proc Total ms | proc Renderer ms | proc GPU ms |
| --- | --- | --- | --- | --- | --- | --- |
| glass-carousel-basic / light | react | 24.1 | 13.0 | 96.4 | 36.8 | 59.0 |
| glass-carousel-basic / light | flutter | 7.2 | 0.8 | 23.5 | 18.3 | 4.0 |
| glass-carousel-basic / dark | react | 29.2 | 15.9 | 111.9 | 43.9 | 66.8 |
| glass-carousel-basic / dark | flutter | 8.5 | 1.1 | 29.4 | 22.1 | 5.5 |
| glass-carousel-vertical / light | react | 44.9 | 27.3 | 180.0 | 67.7 | 111.1 |
| glass-carousel-vertical / light | flutter | 5.1 | 0.3 | 20.8 | 16.5 | 3.1 |
| glass-carousel-vertical / dark | react | 40.6 | 24.4 | 156.6 | 58.6 | 96.6 |
| glass-carousel-vertical / dark | flutter | 8.9 | 1.0 | 29.5 | 23.1 | 4.7 |
| glass-select-search / light | react | 6.5 | 1.9 | 18.4 | 11.2 | 5.6 |
| glass-select-search / light | flutter | 6.6 | 0.7 | 23.1 | 18.4 | 3.7 |
| glass-select-search / dark | react | 5.1 | 1.5 | 15.1 | 8.7 | 5.0 |
| glass-select-search / dark | flutter | 6.2 | 0.6 | 21.3 | 17.3 | 2.9 |
| glass-tabs-vertical / light | react | 4.0 | 1.5 | 11.1 | 6.5 | 3.7 |
| glass-tabs-vertical / light | flutter | 5.0 | 0.3 | 20.1 | 15.8 | 2.8 |
| glass-tabs-vertical / dark | react | 6.3 | 2.2 | 18.0 | 10.3 | 5.6 |
| glass-tabs-vertical / dark | flutter | 9.9 | 1.2 | 32.4 | 24.5 | 6.1 |
| glass-tab-bar-basic / light | react | 5.5 | 1.5 | 16.6 | 9.9 | 5.7 |
| glass-tab-bar-basic / light | flutter | 11.7 | 1.2 | 34.0 | 27.0 | 5.7 |
| glass-tab-bar-basic / dark | react | 7.1 | 1.9 | 22.5 | 12.3 | 8.2 |
| glass-tab-bar-basic / dark | flutter | 9.8 | 1.2 | 32.3 | 25.4 | 5.5 |
| glass-tab-bar-lens / light | react | 3.8 | 1.3 | 10.8 | 5.9 | 4.0 |
| glass-tab-bar-lens / light | flutter | 9.8 | 1.2 | 32.5 | 25.2 | 5.6 |
| glass-tab-bar-lens / dark | react | 4.6 | 1.6 | 12.5 | 7.2 | 4.3 |
| glass-tab-bar-lens / dark | flutter | 7.8 | 0.8 | 26.6 | 20.5 | 4.5 |

## Memory exclusions (explicit — do not compare heaps across backends)

- **Reported:** `CDP Performance.getMetrics JSHeapUsedSize / JSHeapTotalSize` (V8 JS heap only).
- **Excluded (React):** GPU textures/buffers/shaders, compositor and CSS `backdrop-filter` raster surfaces, decoded images and fonts, external ArrayBuffers.
- **Excluded (Flutter dart2js/CanvasKit):** CanvasKit WebAssembly linear memory (`canvaskit.wasm`), GPU textures/buffers/FBOs/shaders, compositor raster surfaces, decoded images and fonts, external ArrayBuffers.
- **Excluded (Flutter dart2wasm/Skwasm):** Dart WasmGC object heap (`main.dart.wasm`), Skwasm C++ WebAssembly linear memory (`skwasm.wasm` / `skwasm_heavy.wasm`), Skwasm Web Worker heaps/stacks, GPU textures/buffers/FBOs/shaders, compositor raster surfaces, decoded images and fonts, external ArrayBuffers.
- Passive Flutter Skwasm `JSHeapUsedSize Δ` was **negative** (`-6.35 MiB` to `-8.71 MiB`) alongside `Nodes Δ = -123, Documents Δ = -3` — V8 GC / bootstrap cleanup, **not** Dart app memory freed. `wasmLinearMemoryBytes`, `wasmGcHeapBytes`, and `gpuMemoryBytes` are all `null`.

## Second-engineer critique: claims we must reject

1. **"Flutter Skwasm beat React on main-thread `TaskDuration`, so it's cheaper overall." — FALSE.** On `glass-tab-bar-lens|light` interaction, main-thread `TaskDuration` looks tied (`65.2 ms` vs `67.2 ms`), while browser-root process CPU shows Skwasm burned **`344.0 ms` vs React `206.3 ms`** (`1.67×` higher; `246.8 ms` renderer CPU vs `84.2 ms`). Skwasm moves work off the main thread onto Web Workers, so main-thread CDP hides the majority of its CPU cost.
2. **"React uses less GPU work." — FALSE / REVERSED.** On interactive demos, React's `GPU` process CPU was **higher** than Skwasm (`68.0–149.5 ms` vs `30.5–92.1 ms`), and on idle Carousels React burned `59.0–111.1 ms` `GPU` CPU vs Skwasm `3.1–5.5 ms` (`8–9×` higher total idle CPU on React Carousels). Don't collapse renderer+GPU into a single slogan.
3. **"Raw `>16.67 ms` rAF counts mean dropped frames." — FALSE.** Healthy 60 Hz callbacks land at `16.7–16.8 ms`, triggering `7–11` raw misses per 60-frame window with zero `>20 ms`, `>33.33 ms`, or `>50 ms` misses.
4. **"Skwasm memory is smaller because `JSHeapUsedSize Δ` dropped `-8 MiB`." — FALSE.** Dart objects live in WasmGC memory (`main.dart.wasm`) and Skia lives in `skwasm.wasm` linear memory; V8 JS heap does not see either.
5. **"Canvas exists and is non-uniform, so custom glass shaders ran." — UNPROVEN.** Public JS API does not expose per-widget shader-vs-`BackdropFilter` fallback state.
6. **"Desktop warm numbers reflect production mobile performance." — FALSE.** Headless Chrome on Apple M5 ANGLE/Metal with `max-age=31536000` warm HTTP cache and `n=3` (where p95 ≈ max) does not represent Android/mobile GPUs, real touch latency, production `no-cache` headers, or compositor presentation timestamps.
7. **"These numbers are final." — NO.** Host loadavg spiked from `2.63 → 19.51` (`contention: true`). Use this as a baseline diagnostic; compare against clean serialized post-freeze runs before drawing regression/win conclusions.
8. **Prior CanvasKit-JS comparison caveat:** `docs/measurements/browser-metrics-2026-12-28.md` measured a different Flutter build (`dart2js`/CanvasKit, light-only, `build/fidelity-02/after/flutter`, no COOP/COEP, no process CPU, pre-viewport-size gate). Do not compute direct percentage deltas against it without re-running CanvasKit-JS with the updated harness in the same clean session.
