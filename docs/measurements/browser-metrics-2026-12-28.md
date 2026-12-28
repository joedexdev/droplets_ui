# Browser cost baseline · 2026-12-28

Honest browser cost measurement of the archived PRIVATE React reference gallery versus the existing Flutter web build, produced by `tool/benchmark_gallery.mjs` with checked tests in `tool/benchmark_gallery_test.mjs`. Raw per-sample evidence and the generated tables live in git-ignored `build/fidelity-03/bench-agent/raw.json` and `summary.md`.

## Scope (partial matrix, explicitly stated)

- **Demos**: the six new pass demos — `glass-carousel-basic`, `glass-carousel-vertical`, `glass-select-search`, `glass-tabs-vertical`, `glass-tab-bar-basic`, `glass-tab-bar-lens`.
- **Theme**: light only in this baseline run. Dark exists in the tool and remains unmeasured here due to the 12-minute delivery limit and shared-machine contention; do not generalize these numbers to dark.
- **Modes/platforms/repetitions**: both `cold` (fresh browser context, empty HTTP cache) and `warm` (same context after one unmeasured prior navigation), React and Flutter, 3 repetitions each, seeded interleaved order with platform order alternating R→F / F→R per repetition.
- **Viewport**: 680×520 CSS px, DPR 1, fresh ephemeral Chromium context per sample, locale `en-US`, timezone `UTC`, service workers blocked, page titles untouched.
- **Timing**: real clocks only, no fake timers, no screenshots, no CDP tracing, no `readPixels` inside measurement windows. `--sample-ms 1000` (minimum allowed; default 1500) for the passive window and separately for the matched pointer interaction window, with 250 ms settle after readiness/load and before passive timing.

## Artifacts and environment

- React reference build (immutable existing artifact) `build/fidelity-02/after/react/dist`: tree sha256 `4f563bd880363949f2a5423c31dc752299065168ef952316355558f2cfb78e7b` (14 files, 2.39 MiB raw). Key files: `assets/index-8OVuA14c.js` `ad9a7f72…c5fc73`, `assets/index-CWXAfMTL.css` `2ab651e4…3b43ddd7`, `index.html` `3b3f8f14…96dc4134`.
- Flutter web build `build/fidelity-02/after/flutter`: **dart2js compilation with the CanvasKit renderer (not a Wasm-compiled Flutter build)**; tree sha256 `f2919dba1e45b1e9eb88136342dfdd76faf34a83bc1b5cb3c71131918b8b0616` (219 files, 44.54 MiB raw). Key files: `main.dart.js` `1f0a7eec…87f8f7`, `flutter_bootstrap.js` `a09561ce…6db1bb`, `canvaskit/chromium/canvaskit.wasm` `e269e717…f3df9f`, `canvaskit/canvaskit.wasm` `f3c2ff16…e0c1c`, `index.html` `0e6bb108…4024c6a`.
- Both artifacts were hashed before and after the run and verified unchanged. They are served read-only by a path-safe local static server (symlink/traversal escapes rejected; gzip transfer encoding enabled; `Cache-Control: public, max-age=31536000`).
- Browser: `/Users/youssefdawoud/.t3/tools/chrome-headless-shell/mac-arm64/159.0.8154.112/chrome-headless-shell` (version 159.0.8154.112), Node v26.15.1, Playwright loaded from `$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules`. Launch args `--use-angle=metal --ignore-gpu-blocklist --enable-gpu` select hardware ANGLE Metal (Apple M5); the default headless-shell software SwiftShader path was ~15–30× slower on the React WebGL2 glass engine and is not the reported baseline. GPU renderer string, launch args, host CPU count, per-task/run loadavg and the contention flag are recorded in `raw.json`; background compilation contention is flagged from the 1-min loadavg heuristic (`> logicalCpus*0.75` or rise `> logicalCpus*0.5`).

## Readiness definitions (different by design)

- **React final readiness**: second consecutive real `requestAnimationFrame` timestamp when `#root` has a visible element child (non-zero layout box), `document.fonts.ready` is resolved with `document.fonts.status === "loaded"`, **and every `[data-glass-host]` carries `data-glass-ready`** (vacuously true when no glass hosts exist). A missing glass-ready marker times out instead of timing the CSS fallback. `mountMs` separately records the first rAF where only visible mount + fonts hold (distinct initial-mount metric).
- **Flutter final readiness**: second consecutive rAF timestamp after `flt-glass-pane.shadowRoot` contains `flt-scene-host > flt-scene > flt-canvas-container > canvas` with non-zero backing dimensions; a pre-timing canvas pixel probe must be non-uniform (fail hard if blank/missing), and a structural scene-host check runs. `mountMs` separately records the first rAF with the scene canvas allocated.
- These are **framework-specific deterministic milestones, not equivalent first paint or user-perceived readiness**. Flutter's scene-canvas allocation/decoded frame does not prove every font/asset or the first presented GPU frame is complete; React's marker gate proves the first glass frame drew on its hosts, not every image/font.
- Before each measured window the tool also verifies visible DOM layout (React) / CanvasKit scene structure + non-blank pixel probe (Flutter); failures abort rather than silently scoring fallback rendering.

## Measurement limits

- **JS heap only**: `JSHeapUsedSize`/`JSHeapTotalSize` come from CDP `Performance.getMetrics` and cover the JavaScript heap only. For Flutter they exclude the CanvasKit WebAssembly linear memory, external/ArrayBuffer allocations, GPU buffers, raster surfaces, fonts and Skia caches; for React they exclude GPU/compositor and CSS backdrop-filter surfaces. Wasm linear memory is not exposed by this dart2js CanvasKit build (`wasmLinearMemoryBytes: null`). Do not add JS heap to GPU/Wasm memory or compare heap totals as total app memory.
- **Main-thread vs raster clock**: CDP `TaskDuration`, `ScriptDuration`, `LayoutDuration`, `RecalcStyleDuration` describe renderer main-thread work. Flutter draws into a CanvasKit canvas, so its near-zero Layout/Recalc deltas are not evidence of less layout or paint work; Skia/WebGL work can run off the DOM path or on worker/GPU threads. Do not read these columns as React event-loop time versus total Flutter raster cost.
- **Frame pacing**: rAF callback interval p50/p95/p99 describe callback pacing on this headless Chrome build, not GPU presentation timestamps or input-to-photon latency. Headless rAF ticks are quantized near 16.7 ms, slightly above 16.67 ms, so the `>16.67 ms` count includes nominal 60 Hz cadence (use p95/p99 and extremes for misses).
- **CPU contention**: other agents compiled/tested Flutter concurrently during this pass; the raw report records `os.loadavg()`, logical CPU count (10) and a contention flag per run plus loadavg before/after every sample. Treat small deltas as noise and re-run on an idle host for release claims.
- **Renderer parity**: only dart2js + CanvasKit was measured. No Skwasm/Wasm-compiled Flutter build and no COOP/COEP headers were tested; do not conflate this row with Wasm parity.
- **Scope**: light theme, six new demos, single machine/GPU, 1-second windows, 3 repetitions. Not a full 59-demo or device benchmark.

## Measured results

**Provisional / contended baseline:** background compilation contention was flagged (max 1-min loadavg 11.72 on 10 logical CPUs; loadavg start 11.72/9.29/6.42 → end 6.46/7.62/6.28). Do not present these figures as clean performance wins or release claims; re-run on an idle host for final paired comparison. Per-sample loadavg, order and raw CDP snapshots are in `raw.json`.

Host/browser: 10 logical CPUs; loadavg(1m/5m/15m) 11.72/9.29/6.42 → 6.46/7.62/6.28; max 1-min sample load 11.72; background contention suspected: **YES** (heuristic: suspected when 1-min loadavg > logicalCpus*0.75 or rises by > logicalCpus*0.5 during the run). Chromium 159.0.8154.112; GPU: ANGLE (Apple, ANGLE Metal Renderer: Apple M5, Unspecified Version); launch args: `--use-angle=metal --ignore-gpu-blocklist --enable-gpu`.

### Startup to readiness (median [IQR] ms)

| demo | React cold | React warm | Flutter cold | Flutter warm |
| --- | --- | --- | --- | --- |
| glass-tab-bar-basic | 103.5 [0.9] | 103.6 [14.5] | 320.3 [47.7] | 119.9 [0.0] |
| glass-tab-bar-lens | 103.1 [0.3] | 110.5 [19.7] | 319.3 [49.9] | 128.7 [4.6] |
| glass-carousel-vertical | 136.1 [0.0] | 106.6 [2.0] | 336.0 [33.5] | 120.9 [0.9] |
| glass-carousel-basic | 136.1 [16.5] | 105.5 [1.5] | 352.9 [50.3] | 156.5 [19.8] |
| glass-select-search | 120.2 [15.9] | 91.4 [3.9] | 319.5 [16.8] | 123.0 [3.0] |
| glass-tabs-vertical | 103.0 [0.4] | 88.0 [1.3] | 338.4 [19.0] | 123.7 [3.7] |

Initial mount milestone (median ms, distinct from final readiness; React mount = visible root + fonts, Flutter mount = scene canvas allocated):

| demo | React cold | React warm | Flutter cold | Flutter warm |
| --- | --- | --- | --- | --- |
| glass-tab-bar-basic | 53.6 | 22.5 | 303.7 | 103.3 |
| glass-tab-bar-lens | 36.5 | 24.2 | 302.7 | 112.0 |
| glass-carousel-vertical | 119.5 | 23.3 | 302.7 | 104.1 |
| glass-carousel-basic | 119.4 | 22.1 | 336.4 | 139.8 |
| glass-select-search | 53.6 | 8.1 | 302.8 | 106.4 |
| glass-tabs-vertical | 41.3 | 20.1 | 321.7 | 107.0 |

### Frame pacing, idle renderer work and matched interaction CDP deltas (median over 3 reps, cold+warm combined)

| demo | platform | passive frames | passive p50/p95 ms | passive >16.67 ms | idle rAF/s | idle Task/Script ms/s | interaction p50/p95/p99 ms | interaction >16.67 ms | interaction Task/Script/Layout/Recalc ms | JS heap Δ | Nodes Δ |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-tab-bar-basic | react | 60 | 16.7 / 16.8 | 36 | 60.0 | 7.3 / 1.8 | 16.7 / 16.7 / 16.8 | 37 | 94.7 / 45.7 / 2.6 / 5.8 | 1946.0 KiB | 118 |
| glass-tab-bar-basic | flutter | 60 | 16.7 / 16.7 | 37 | 60.0 | 8.1 / 1.0 | 16.7 / 16.8 / 20.3 | 35 | 199.1 / 186.5 / 0.0 / 0.1 | 3973.4 KiB | 0 |
| glass-tab-bar-lens | react | 60 | 16.7 / 16.7 | 37 | 60.0 | 21.9 / 11.3 | 16.7 / 16.7 / 16.8 | 37 | 97.1 / 48.0 / 2.6 / 7.2 | 1887.4 KiB | 116 |
| glass-tab-bar-lens | flutter | 60 | 16.7 / 16.8 | 36 | 60.0 | 10.6 / 1.1 | 16.7 / 16.7 / 16.8 | 37 | 232.4 / 219.5 / 0.0 / 0.1 | 6007.2 KiB | 0 |
| glass-carousel-vertical | react | 60 | 16.7 / 16.7 | 38 | 60.0 | 51.9 / 30.9 | 16.7 / 16.7 / 16.8 | 37 | 83.6 / 35.9 / 0.1 / 19.6 | 1137.2 KiB | 23 |
| glass-carousel-vertical | flutter | 60 | 16.7 / 16.7 | 38 | 60.0 | 7.9 / 0.9 | 16.7 / 16.7 / 16.8 | 37 | 21.6 / 14.1 / 0.0 / 0.0 | 2392.8 KiB | 0 |
| glass-carousel-basic | react | 60 | 16.7 / 16.7 | 37 | 60.0 | 34.0 / 19.1 | 16.7 / 16.7 / 16.8 | 36 | 76.9 / 26.9 / 0.8 / 17.5 | -680.8 KiB | 1 |
| glass-carousel-basic | flutter | 60 | 16.7 / 16.8 | 36 | 60.0 | 7.9 / 0.7 | 16.7 / 16.7 / 16.8 | 36 | 21.5 / 15.7 / 0.0 / 0.0 | 2337.8 KiB | 0 |
| glass-select-search | react | 60 | 16.7 / 16.7 | 37 | 60.0 | 7.1 / 2.1 | 16.7 / 16.8 / 20.4 | 35 | 170.0 / 71.8 / 12.0 / 41.5 | 1998.9 KiB | 81 |
| glass-select-search | flutter | 60 | 16.7 / 16.7 | 37 | 60.0 | 7.3 / 1.0 | 16.7 / 31.3 / 100.4 | 30 | 428.3 / 398.3 / 3.5 / 1.0 | 7365.2 KiB | 14 |
| glass-tabs-vertical | react | 60 | 16.7 / 16.7 | 36 | 60.0 | 7.4 / 2.6 | 16.7 / 16.8 / 16.8 | 36 | 57.5 / 32.7 / 0.5 / 0.9 | 2005.2 KiB | 102 |
| glass-tabs-vertical | flutter | 60 | 16.7 / 16.7 | 38 | 60.0 | 8.8 / 1.0 | 16.7 / 16.7 / 16.8 | 37 | 130.0 / 119.5 / 0.0 / 0.1 | 3785.7 KiB | 0 |

### Network load per navigation (median across samples; cold = empty cache, warm = warmed HTTP cache)

| platform | mode | requests | transfer | encoded body | decoded body | cache hits |
| --- | --- | --- | --- | --- | --- | --- |
| react | cold | 4 | 572.7 KiB | 571.5 KiB | 1478.8 KiB | 0 |
| react | warm | 4 | 0.0 KiB | 571.5 KiB | 1478.8 KiB | 4 |
| flutter | cold | 16 | 4412.2 KiB | 4407.5 KiB | 10065.7 KiB | 0 |
| flutter | warm | 16 | 0.0 KiB | 4407.5 KiB | 10065.7 KiB | 16 |

Cold vs warm cache verification: React warm requests report transfer 0 B (4 cache hits); Flutter warm likewise serves from cache after one unmeasured warmup navigation. Server-side gzip sizes for unique requested files: React 4 files, 1.44 MiB raw → 571.5 KiB gzip; Flutter 15 unique files, 9.80 MiB raw → 4.27 MiB gzip (cold-union; 16 Resource Timing entries include navigation/duplicate resource).

All 72 samples (6 demos × 2 platforms × 2 modes × 3 reps) are recorded with order, seed, per-sample loadavg, per-sample render probes and phase raw CDP before/after values in `raw.json`; generated full tables are in `summary.md`. Reproduce command is below; tests: `node --test tool/benchmark_gallery_test.mjs` → 8/8 pass.

## Reproduce

```sh
NODE_PATH="$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules" \
/opt/homebrew/bin/node tool/benchmark_gallery.mjs \
  --demos glass-carousel-basic,glass-carousel-vertical,glass-select-search,glass-tabs-vertical,glass-tab-bar-basic,glass-tab-bar-lens \
  --themes light --modes cold,warm --repetitions 3 --sample-ms 1000 --settle-ms 250 \
  --out build/fidelity-03/bench-agent
/opt/homebrew/bin/node --test tool/benchmark_gallery_test.mjs
```

Drop `--themes light` for the light/dark matrix; raise `--sample-ms` (default 1500) and repetitions for more stable results. See `--help` for all options.
