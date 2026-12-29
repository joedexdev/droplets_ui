# Browser cost benchmark summary

- Generated: 2026-12-28T22:19:44.825Z
- Scope: 6 demo(s) [glass-carousel-basic, glass-carousel-vertical, glass-select-search, glass-tab-bar-basic, glass-tab-bar-lens, glass-tabs-vertical], themes light/dark, platforms react/flutter, modes warm, 3 repetitions, seed 20261229.
- Viewport: 680×520 CSS px, DPR 1; sample window 1000 ms passive + 1000 ms pointer interaction, settle 500 ms; server compression: gzip.
- Host: 10 logical CPUs, loadavg(1m/5m/15m) start 2.52/4.69/5.39 → end 1.95/3.14/4.53; max 1-min sample load 2.55; background compilation contention suspected: **no** (suspected when 1-min loadavg > logicalCpus*0.75 or rises by > logicalCpus*0.5 during the run).
- Browser: 159.0.8154.112 at `$HOME/.t3/tools/chrome-headless-shell/mac-arm64/159.0.8154.112/chrome-headless-shell`; launch args: --use-angle=metal --ignore-gpu-blocklist --enable-gpu; GPU renderer: ANGLE (Apple, ANGLE Metal Renderer: Apple M5, Unspecified Version) (hardware/ANGLE).
- Labels: React reference build; Flutter dart2js (CanvasKit renderer). Flutter artifact is a dart2js JavaScript compilation, not a Wasm-compiled Flutter build. CanvasKit uses a bundled WebAssembly engine; its linear memory is not part of JS heap metrics.
- Overhead disclosure: No CDP Tracing, no screenshots, no readPixels, no fake timers. One rAF probe loop runs from document start; CDP Performance.getMetrics snapshots are taken only at phase boundaries outside the frame windows. A one-time DOM/canvas render probe runs after readiness and before settle (outside measured windows).
- React tree sha256 `4f563bd880363949f2a5423c31dc752299065168ef952316355558f2cfb78e7b` (14 files, 2.39 MiB); Flutter tree sha256 `c48f21f7d793b7f32cd574aa5875491e19bdb3dccbe860610f32eef8f1c7f504` (219 files, 44.58 MiB). Artifacts unchanged during run.
- Sample order: 72 seeded interleaved tasks recorded in raw.json schedule.order.

## Readiness definitions (different by design)

- React: Final readiness: second consecutive rAF timestamp when #root has a visible element child, document.fonts.ready is resolved with status "loaded", AND every [data-glass-host] element carries data-glass-ready (when no glass hosts exist this marker clause is vacuously true). mountMs separately records the first rAF where only the visible #root child + fonts gate holds. A missing glass-ready marker times out rather than timing the CSS fallback.
- Flutter (Flutter dart2js (CanvasKit renderer)): Final readiness: second consecutive rAF timestamp after flt-glass-pane.shadowRoot contains flt-scene-host > flt-scene > flt-canvas-container > canvas with non-zero backing-store width and height. A pre-timing non-blank canvas pixel probe and scene-host structural check fail hard if the CanvasKit canvas is missing or blank. mountMs separately records the first rAF with the scene canvas allocated.
- Caveat: Framework-specific milestones, not equivalent paint or user-perceived readiness. React waits for DOM mount + web fonts + glass host markers (if any); Flutter waits for scene-canvas allocation + a decoded non-blank canvas + two frames, which still does not prove every asset/font or the first presented GPU frame is complete. Both record the rAF callback timestamp relative to performance.timeOrigin.

## Artifact hashes

### React reference build

- Path: `./build/fidelity-03/before/react/dist`; tree sha256: `4f563bd880363949f2a5423c31dc752299065168ef952316355558f2cfb78e7b`; 14 files, 2.39 MiB raw.
- `assets/index-8OVuA14c.js`: `ad9a7f723fbff371b351ed6381e4fc0dd11bf12c8351e6c5c2ccac0158c5fc73`
- `assets/index-CWXAfMTL.css`: `2ab651e44cd94d54b4d00bb13cf912460aadcd38f937deea48aff3303b43ddd7`
- `index.html`: `3b3f8f14446844bcbb80ac2ee51e954d29c4a7975ce444eb47738f8296dc4134`
- Served/requested files (cold union): 4 files, 1.44 MiB raw, 571.5 KiB with server gzip compression.

### Flutter dart2js (CanvasKit renderer)

- Path: `./build/fidelity-03/after/flutter`; tree sha256: `c48f21f7d793b7f32cd574aa5875491e19bdb3dccbe860610f32eef8f1c7f504`; 219 files, 44.58 MiB raw.
- `canvaskit/canvaskit.js`: `4719b51c8e2a4e2371c3b35286db039efdf76dcf7459fb810bf5fccaa22ee36c`
- `canvaskit/canvaskit.wasm`: `f3c2ff164f324217ebe1d84900110e425c0195fc63f34e8b58de842a047e0c1c`
- `canvaskit/chromium/canvaskit.js`: `b836e30a284ba783ffc91cc6adbedaa54efe95d1816e42781bb7234a7f0d3160`
- `canvaskit/chromium/canvaskit.wasm`: `e269e717aad848981ed07db8573b4f7923ccd557d2e696f2944f541f4ff3df9f`
- `flutter_bootstrap.js`: `c7ddb9aba70bddea82f012d8e9439ec443c6d201a36d66aa723c94884728de56`
- `index.html`: `0e6bb10856b1fdb2793d4cc177333b166aed3d92fbeb27e82cdef6a8b4024c6a`
- `main.dart.js`: `b48cafe7451415c7e6c863912d3cf407bdadcb4fe2c4d0da518dd7d785175c42`
- `version.json`: `9b068f9cecdc648f8d491f0994291d3e3f3a62a6173e65e6a8d671a0861457b1`
- Served/requested files (cold union): 21 files, 9.96 MiB raw, 4.43 MiB with server gzip compression.

## Startup to readiness (median [IQR] (min–max) ms)

| demo / theme | react warm | flutter warm |
| --- | --- | --- |
| glass-tab-bar-basic|light | 125.4 [9.7] (107.5–126.9) | 145.6 [8.3] (142.4–159.0) |
| glass-carousel-vertical|light | 104.5 [0.0] (104.5–104.6) | 142.6 [0.5] (142.6–143.7) |
| glass-select-search|light | 87.9 [0.6] (87.4–88.6) | 142.4 [0.3] (142.1–142.7) |
| glass-carousel-basic|light | 105.0 [0.4] (104.6–105.3) | 142.2 [0.8] (141.4–142.9) |
| glass-tabs-vertical|light | 108.1 [11.5] (87.1–110.1) | 141.9 [10.3] (124.0–144.6) |
| glass-tab-bar-lens|light | 108.6 [0.3] (108.2–108.9) | 144.8 [8.1] (142.1–158.3) |
| glass-carousel-vertical|dark | 105.1 [0.6] (104.5–105.7) | 142.2 [0.6] (142.2–143.3) |
| glass-tabs-vertical|dark | 108.8 [0.6] (108.5–109.7) | 142.6 [1.0] (141.8–143.8) |
| glass-carousel-basic|dark | 105.3 [0.5] (105.3–106.3) | 142.6 [0.5] (141.8–142.8) |
| glass-select-search|dark | 88.7 [1.5] (88.6–91.7) | 142.4 [0.9] (141.8–143.7) |
| glass-tab-bar-lens|dark | 109.9 [0.3] (109.4–110.0) | 142.6 [0.8] (141.4–142.9) |
| glass-tab-bar-basic|dark | 110.6 [1.0] (108.7–110.8) | 141.8 [1.4] (140.9–143.8) |

## Initial mount milestone (median ms; distinct from final readiness)

| demo / theme | react warm | flutter warm |
| --- | --- | --- |
| glass-tab-bar-basic|light | 26.9 | 125.7 |
| glass-carousel-vertical|light | 21.2 | 126.0 |
| glass-select-search|light | 21.3 | 125.5 |
| glass-carousel-basic|light | 21.6 | 125.6 |
| glass-tabs-vertical|light | 24.7 | 125.2 |
| glass-tab-bar-lens|light | 25.6 | 125.5 |
| glass-carousel-vertical|dark | 21.7 | 125.5 |
| glass-tabs-vertical|dark | 41.9 | 125.9 |
| glass-carousel-basic|dark | 21.9 | 125.9 |
| glass-select-search|dark | 22.1 | 125.1 |
| glass-tab-bar-lens|dark | 26.6 | 125.9 |
| glass-tab-bar-basic|dark | 43.9 | 125.1 |

## Across-repetition variance (p95 / IQR) for key costs

| demo / theme | platform | startup cold p95 ms | startup warm p95 ms | interaction Task p95 ms | interaction Task IQR ms | interaction Script p95 ms | interaction Script IQR ms | passive Task p95 ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-tab-bar-basic|light | react | — | 126.8 | 171.2 ms | 1.3 ms | 88.0 ms | 1.2 ms | 16.9 ms |
| glass-tab-bar-basic|light | flutter | — | 157.7 | 280.0 ms | 28.7 ms | 262.6 ms | 27.2 ms | 11.7 ms |
| glass-carousel-vertical|light | react | — | 104.6 | 228.2 ms | 16.0 ms | 102.6 ms | 11.5 ms | 133.6 ms |
| glass-carousel-vertical|light | flutter | — | 143.6 | 213.8 ms | 11.4 ms | 191.4 ms | 9.6 ms | 12.0 ms |
| glass-select-search|light | react | — | 88.5 | 282.9 ms | 8.7 ms | 125.4 ms | 6.5 ms | 15.6 ms |
| glass-select-search|light | flutter | — | 142.7 | 369.3 ms | 47.2 ms | 343.2 ms | 46.6 ms | 12.0 ms |
| glass-carousel-basic|light | react | — | 105.3 | 208.2 ms | 5.2 ms | 79.5 ms | 2.0 ms | 106.8 ms |
| glass-carousel-basic|light | flutter | — | 142.8 | 207.7 ms | 2.1 ms | 185.3 ms | 2.1 ms | 11.4 ms |
| glass-tabs-vertical|light | react | — | 109.9 | 146.0 ms | 7.0 ms | 93.5 ms | 6.4 ms | 19.6 ms |
| glass-tabs-vertical|light | flutter | — | 144.3 | 363.5 ms | 84.7 ms | 352.2 ms | 86.5 ms | 11.6 ms |
| glass-tab-bar-lens|light | react | — | 108.9 | 196.6 ms | 11.6 ms | 105.6 ms | 6.9 ms | 16.6 ms |
| glass-tab-bar-lens|light | flutter | — | 157.0 | 283.0 ms | 21.5 ms | 267.3 ms | 20.1 ms | 11.6 ms |
| glass-carousel-vertical|dark | react | — | 105.6 | 240.7 ms | 10.7 ms | 104.3 ms | 8.4 ms | 144.0 ms |
| glass-carousel-vertical|dark | flutter | — | 143.2 | 197.3 ms | 7.7 ms | 178.0 ms | 7.1 ms | 10.5 ms |
| glass-tabs-vertical|dark | react | — | 109.6 | 153.7 ms | 8.3 ms | 95.1 ms | 2.6 ms | 18.2 ms |
| glass-tabs-vertical|dark | flutter | — | 143.7 | 231.7 ms | 8.9 ms | 214.8 ms | 7.5 ms | 11.5 ms |
| glass-carousel-basic|dark | react | — | 106.2 | 203.4 ms | 7.8 ms | 75.9 ms | 3.3 ms | 103.6 ms |
| glass-carousel-basic|dark | flutter | — | 142.8 | 206.7 ms | 5.9 ms | 184.3 ms | 5.0 ms | 11.7 ms |
| glass-select-search|dark | react | — | 91.4 | 266.4 ms | 42.7 ms | 129.0 ms | 23.0 ms | 16.5 ms |
| glass-select-search|dark | flutter | — | 143.6 | 291.3 ms | 9.1 ms | 265.7 ms | 8.2 ms | 10.6 ms |
| glass-tab-bar-lens|dark | react | — | 110.0 | 196.6 ms | 8.4 ms | 106.1 ms | 4.6 ms | 16.3 ms |
| glass-tab-bar-lens|dark | flutter | — | 142.9 | 258.9 ms | 12.7 ms | 244.9 ms | 11.8 ms | 11.7 ms |
| glass-tab-bar-basic|dark | react | — | 110.8 | 175.7 ms | 10.8 ms | 88.3 ms | 4.0 ms | 14.8 ms |
| glass-tab-bar-basic|dark | flutter | — | 143.6 | 286.4 ms | 25.3 ms | 268.0 ms | 23.4 ms | 11.4 ms |

## Passive frames and idle renderer work (median across repetitions; no pointer input)

| demo / theme | platform | frames | p50 ms | p95 ms | p99 ms | >16.67 ms | rAF/s | Task ms/s | Script ms/s | Layout ms/s | Recalc ms/s |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-tab-bar-basic|light | react | 60 | 16.7 | 16.7 | 16.8 | 36 | 60.0 | 14.0 | 4.0 | 0.0 | 0.0 |
| glass-tab-bar-basic|light | flutter | 61 | 16.7 | 16.8 | 16.8 | 37 | 60.0 | 11.5 | 1.7 | 0.0 | 0.0 |
| glass-carousel-vertical|light | react | 60 | 16.7 | 16.8 | 16.8 | 34 | 60.0 | 127.0 | 77.5 | 0.4 | 8.9 |
| glass-carousel-vertical|light | flutter | 60 | 16.7 | 16.8 | 16.8 | 35 | 60.0 | 11.9 | 1.7 | 0.0 | 0.0 |
| glass-select-search|light | react | 60 | 16.7 | 16.7 | 16.8 | 37 | 60.0 | 15.1 | 4.0 | 0.0 | 0.0 |
| glass-select-search|light | flutter | 60 | 16.7 | 16.7 | 16.7 | 39 | 60.0 | 10.7 | 1.5 | 0.0 | 0.0 |
| glass-carousel-basic|light | react | 60 | 16.7 | 16.7 | 16.7 | 38 | 60.0 | 105.3 | 63.0 | 0.4 | 7.4 |
| glass-carousel-basic|light | flutter | 60 | 16.7 | 16.7 | 16.8 | 36 | 60.0 | 10.6 | 1.5 | 0.0 | 0.0 |
| glass-tabs-vertical|light | react | 60 | 16.7 | 16.7 | 16.8 | 37 | 60.0 | 16.7 | 6.1 | 0.0 | 0.0 |
| glass-tabs-vertical|light | flutter | 60 | 16.7 | 16.8 | 16.8 | 37 | 60.0 | 10.8 | 1.6 | 0.0 | 0.0 |
| glass-tab-bar-lens|light | react | 60 | 16.7 | 16.7 | 16.7 | 38 | 60.0 | 16.4 | 5.7 | 0.0 | 0.0 |
| glass-tab-bar-lens|light | flutter | 60 | 16.7 | 16.7 | 16.8 | 36 | 60.0 | 11.2 | 1.6 | 0.0 | 0.0 |
| glass-carousel-vertical|dark | react | 60 | 16.7 | 16.7 | 16.8 | 37 | 60.0 | 115.3 | 77.0 | 0.4 | 6.2 |
| glass-carousel-vertical|dark | flutter | 61 | 16.7 | 16.8 | 16.8 | 36 | 60.0 | 9.7 | 1.5 | 0.0 | 0.0 |
| glass-tabs-vertical|dark | react | 60 | 16.7 | 16.7 | 16.8 | 37 | 60.0 | 17.8 | 6.2 | 0.0 | 0.0 |
| glass-tabs-vertical|dark | flutter | 60 | 16.7 | 16.8 | 16.8 | 35 | 60.0 | 10.9 | 1.6 | 0.0 | 0.0 |
| glass-carousel-basic|dark | react | 60 | 16.7 | 16.8 | 16.8 | 35 | 60.0 | 85.3 | 52.1 | 0.3 | 6.0 |
| glass-carousel-basic|dark | flutter | 60 | 16.7 | 16.8 | 16.8 | 36 | 60.0 | 11.4 | 1.7 | 0.0 | 0.0 |
| glass-select-search|dark | react | 60 | 16.7 | 16.7 | 16.7 | 38 | 60.0 | 15.6 | 4.0 | 0.0 | 0.0 |
| glass-select-search|dark | flutter | 60 | 16.7 | 16.7 | 16.8 | 36 | 60.0 | 10.0 | 1.5 | 0.0 | 0.0 |
| glass-tab-bar-lens|dark | react | 60 | 16.7 | 16.8 | 16.8 | 35 | 60.0 | 16.1 | 5.6 | 0.0 | 0.0 |
| glass-tab-bar-lens|dark | flutter | 60 | 16.7 | 16.7 | 16.7 | 37 | 60.0 | 9.7 | 1.5 | 0.0 | 0.0 |
| glass-tab-bar-basic|dark | react | 60 | 16.7 | 16.7 | 16.8 | 37 | 60.0 | 13.9 | 3.9 | 0.0 | 0.0 |
| glass-tab-bar-basic|dark | flutter | 60 | 16.7 | 16.8 | 16.8 | 36 | 60.0 | 10.8 | 1.6 | 0.0 | 0.0 |

## Matched real pointer interaction: frame pacing and CDP main-thread deltas (median)

| demo / theme | platform | recipe | p50 ms | p95 ms | p99 ms | >16.67 ms | Task ms | Script ms | Layout ms | Recalc ms | JS heap Δ | DOM Nodes Δ | Documents Δ |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-tab-bar-basic|light | react | tab-bar-basic-clicks | 16.7 | 16.7 | 16.8 | 36 | 170.8 ms | 86.9 ms | 5.9 ms | 12.6 ms | 2.88 MiB | 118 | 16 |
| glass-tab-bar-basic|light | flutter | tab-bar-basic-clicks | 16.7 | 16.7 | 16.8 | 37 | 257.1 ms | 240.2 ms | 0.0 ms | 0.1 ms | 4.92 MiB | 0 | 0 |
| glass-carousel-vertical|light | react | carousel-vertical-drag | 16.7 | 16.7 | 16.8 | 38 | 217.2 ms | 95.5 ms | 0.0 ms | 56.1 ms | -1650272 B | 10 | 2 |
| glass-carousel-vertical|light | flutter | carousel-vertical-drag | 16.7 | 16.8 | 33.3 | 36 | 212.5 ms | 191.2 ms | 0.0 ms | 0.0 ms | 4.82 MiB | 0 | 0 |
| glass-select-search|light | react | select-search-popover | 16.7 | 16.8 | 33.3 | 34 | 278.0 ms | 121.5 ms | 21.4 ms | 82.7 ms | 2.55 MiB | 81 | 0 |
| glass-select-search|light | flutter | select-search-popover | 16.7 | 20.9 | 33.3 | 36 | 290.2 ms | 262.4 ms | 3.4 ms | 1.3 ms | 7.71 MiB | 14 | 0 |
| glass-carousel-basic|light | react | carousel-horizontal-drag | 16.7 | 16.8 | 16.8 | 34 | 207.5 ms | 76.3 ms | 2.1 ms | 60.1 ms | -1580000 B | 0 | 0 |
| glass-carousel-basic|light | flutter | carousel-horizontal-drag | 16.7 | 16.8 | 33.3 | 35 | 204.5 ms | 182.6 ms | 0.0 ms | 0.0 ms | 3.83 MiB | 0 | 0 |
| glass-tabs-vertical|light | react | tabs-vertical-clicks | 16.7 | 16.8 | 23.9 | 36 | 142.3 ms | 93.2 ms | 1.2 ms | 2.5 ms | 2.16 MiB | 102 | 16 |
| glass-tabs-vertical|light | flutter | tabs-vertical-clicks | 16.7 | 16.8 | 23.8 | 34 | 231.8 ms | 215.2 ms | 0.0 ms | 0.1 ms | 5.05 MiB | 0 | 0 |
| glass-tab-bar-lens|light | react | tab-bar-lens-clicks | 16.7 | 16.7 | 16.8 | 37 | 195.6 ms | 102.1 ms | 5.8 ms | 15.9 ms | 1.73 MiB | 114 | 14 |
| glass-tab-bar-lens|light | flutter | tab-bar-lens-clicks | 16.7 | 16.7 | 16.8 | 37 | 255.4 ms | 241.4 ms | 0.0 ms | 0.1 ms | 1.44 MiB | 0 | 0 |
| glass-carousel-vertical|dark | react | carousel-vertical-drag | 16.7 | 16.7 | 16.8 | 37 | 223.3 ms | 89.3 ms | 0.0 ms | 62.7 ms | -1520592 B | 0 | 0 |
| glass-carousel-vertical|dark | flutter | carousel-vertical-drag | 16.7 | 16.7 | 23.9 | 37 | 191.8 ms | 171.8 ms | 0.0 ms | 0.0 ms | 4.81 MiB | 0 | 0 |
| glass-tabs-vertical|dark | react | tabs-vertical-clicks | 16.7 | 16.7 | 23.7 | 36 | 143.9 ms | 92.5 ms | 1.3 ms | 2.6 ms | 2.03 MiB | 102 | 16 |
| glass-tabs-vertical|dark | flutter | tabs-vertical-clicks | 16.7 | 16.7 | 23.8 | 37 | 229.6 ms | 214.4 ms | 0.0 ms | 0.1 ms | 5.00 MiB | 0 | 0 |
| glass-carousel-basic|dark | react | carousel-horizontal-drag | 16.7 | 16.8 | 16.8 | 36 | 191.5 ms | 72.6 ms | 1.8 ms | 55.3 ms | -1455996 B | 0 | 0 |
| glass-carousel-basic|dark | flutter | carousel-horizontal-drag | 16.7 | 16.8 | 33.3 | 36 | 196.8 ms | 175.5 ms | 0.0 ms | 0.0 ms | 3.90 MiB | 0 | 0 |
| glass-select-search|dark | react | select-search-popover | 16.7 | 16.8 | 23.9 | 36 | 249.7 ms | 120.6 ms | 15.6 ms | 60.0 ms | 3.35 MiB | 81 | 0 |
| glass-select-search|dark | flutter | select-search-popover | 16.7 | 20.9 | 33.3 | 37 | 280.7 ms | 256.6 ms | 3.2 ms | 1.2 ms | 7.50 MiB | 14 | 0 |
| glass-tab-bar-lens|dark | react | tab-bar-lens-clicks | 16.7 | 16.8 | 16.8 | 35 | 195.1 ms | 105.2 ms | 5.8 ms | 15.6 ms | 1.73 MiB | 114 | 14 |
| glass-tab-bar-lens|dark | flutter | tab-bar-lens-clicks | 16.7 | 16.7 | 23.8 | 36 | 255.6 ms | 241.4 ms | 0.0 ms | 0.1 ms | 1.64 MiB | 0 | 0 |
| glass-tab-bar-basic|dark | react | tab-bar-basic-clicks | 16.7 | 16.8 | 16.8 | 38 | 170.8 ms | 88.1 ms | 6.0 ms | 12.7 ms | 3.14 MiB | 118 | 16 |
| glass-tab-bar-basic|dark | flutter | tab-bar-basic-clicks | 16.7 | 16.7 | 16.8 | 37 | 252.9 ms | 237.5 ms | 0.0 ms | 0.1 ms | 4.71 MiB | 0 | 0 |

## Passive CDP deltas (median): DOM + JS heap

| demo / theme | platform | Task ms | Script ms | Layout ms | Recalc ms | JS heap used Δ | JS heap total Δ | Nodes Δ | Documents Δ | LayoutCount Δ | RecalcStyleCount Δ |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-tab-bar-basic|light | react | 14.0 ms | 4.0 ms | 0.0 ms | 0.0 ms | 98.9 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|light | flutter | 11.5 ms | 1.7 ms | 0.0 ms | 0.0 ms | 15.5 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-vertical|light | react | 127.3 ms | 77.6 ms | 0.4 ms | 8.9 ms | 2.15 MiB | 0 B | 23 | 4 | 4 | 77 |
| glass-carousel-vertical|light | flutter | 12.0 ms | 1.7 ms | 0.0 ms | 0.0 ms | 15.7 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|light | react | 15.2 ms | 4.0 ms | 0.0 ms | 0.0 ms | 40.4 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|light | flutter | 10.7 ms | 1.5 ms | 0.0 ms | 0.0 ms | 15.9 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-basic|light | react | 105.9 ms | 63.4 ms | 0.4 ms | 7.4 ms | 2.58 MiB | 1.25 MiB | 11 | 2 | 4 | 41 |
| glass-carousel-basic|light | flutter | 10.7 ms | 1.5 ms | 0.0 ms | 0.0 ms | 15.9 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|light | react | 16.8 ms | 6.1 ms | 0.0 ms | 0.0 ms | 42.5 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|light | flutter | 10.8 ms | 1.6 ms | 0.0 ms | 0.0 ms | 15.9 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|light | react | 16.4 ms | 5.7 ms | 0.0 ms | 0.0 ms | 36.3 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|light | flutter | 11.2 ms | 1.6 ms | 0.0 ms | 0.0 ms | 15.7 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-vertical|dark | react | 116.8 ms | 78.0 ms | 0.5 ms | 6.2 ms | 2.47 MiB | 0 B | 33 | 6 | 4 | 78 |
| glass-carousel-vertical|dark | flutter | 9.7 ms | 1.5 ms | 0.0 ms | 0.0 ms | 16.0 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|dark | react | 17.9 ms | 6.3 ms | 0.0 ms | 0.0 ms | 42.8 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|dark | flutter | 11.0 ms | 1.6 ms | 0.0 ms | 0.0 ms | 15.9 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-basic|dark | react | 85.8 ms | 52.4 ms | 0.3 ms | 6.1 ms | 2.41 MiB | 1.00 MiB | 11 | 2 | 4 | 41 |
| glass-carousel-basic|dark | flutter | 11.4 ms | 1.7 ms | 0.0 ms | 0.0 ms | 15.9 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|dark | react | 15.7 ms | 4.1 ms | 0.0 ms | 0.0 ms | 40.3 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|dark | flutter | 10.1 ms | 1.5 ms | 0.0 ms | 0.0 ms | 15.5 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|dark | react | 16.2 ms | 5.6 ms | 0.0 ms | 0.0 ms | 37.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|dark | flutter | 9.7 ms | 1.5 ms | 0.0 ms | 0.0 ms | 15.8 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|dark | react | 13.9 ms | 3.9 ms | 0.0 ms | 0.0 ms | 98.8 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|dark | flutter | 10.8 ms | 1.6 ms | 0.0 ms | 0.0 ms | 15.8 KiB | 0 B | 0 | 0 | 0 | 0 |

## Network load per navigation (median across cold+warm samples of that platform)

| demo / theme | platform | mode | requests | transfer | encoded body | decoded body | cache hits |
| --- | --- | --- | --- | --- | --- | --- | --- |
| glass-tab-bar-basic|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-basic|light | flutter | warm | 15 | 0 B | 4.29 MiB | 9.82 MiB | 15 |
| glass-carousel-vertical|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-vertical|light | flutter | warm | 15 | 0 B | 4.27 MiB | 9.80 MiB | 15 |
| glass-select-search|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-select-search|light | flutter | warm | 17 | 0 B | 4.32 MiB | 9.86 MiB | 17 |
| glass-carousel-basic|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-basic|light | flutter | warm | 15 | 0 B | 4.27 MiB | 9.80 MiB | 15 |
| glass-tabs-vertical|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tabs-vertical|light | flutter | warm | 16 | 0 B | 4.33 MiB | 9.86 MiB | 16 |
| glass-tab-bar-lens|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-lens|light | flutter | warm | 16 | 0 B | 4.33 MiB | 9.86 MiB | 16 |
| glass-carousel-vertical|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-vertical|dark | flutter | warm | 15 | 0 B | 4.27 MiB | 9.80 MiB | 15 |
| glass-tabs-vertical|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tabs-vertical|dark | flutter | warm | 16 | 0 B | 4.33 MiB | 9.86 MiB | 16 |
| glass-carousel-basic|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-basic|dark | flutter | warm | 15 | 0 B | 4.27 MiB | 9.80 MiB | 15 |
| glass-select-search|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-select-search|dark | flutter | warm | 17 | 0 B | 4.32 MiB | 9.86 MiB | 17 |
| glass-tab-bar-lens|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-lens|dark | flutter | warm | 16 | 0 B | 4.33 MiB | 9.86 MiB | 16 |
| glass-tab-bar-basic|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-basic|dark | flutter | warm | 15 | 0 B | 4.29 MiB | 9.82 MiB | 15 |

## Interaction recipes

- `carousel-horizontal-drag`: Real pointer drag on the centre carousel slide: (445,190) -> (225,190), then release.
- `carousel-vertical-drag`: Real pointer drag on the centre vertical carousel slide: (340,320) -> (340,170), then release.
- `select-search-popover`: Real pointer sequence: open city popover (340,92), focus its search field (340,154), dismiss outside (560,430), reopen (340,92).
- `tabs-vertical-clicks`: Real pointer clicks down the vertical segmented track at y=194, 238, 283, 327 (x=237).
- `tab-bar-basic-clicks`: Real pointer clicks across the floating tab bar at (205,252), (300,252), (388,252), (476,252).
- `tab-bar-lens-clicks`: Real pointer clicks across both bars: top (300,192),(388,192); bottom (300,312),(476,312).
- `generic-pointer-sweep`: Generic matched real pointer sweep across the stage centre with a drag and a click; no demo-specific control target.

## Limits and interpretation

- CDP JSHeapUsedSize/JSHeapTotalSize count JavaScript heap only. For the Flutter dart2js build this excludes the CanvasKit WebAssembly linear memory used by the Skia engine, external/ArrayBuffer allocations, GPU buffers, raster surfaces, fonts and compositor memory. React heap likewise excludes GPU/compositor and CSS backdrop-filter surfaces.
- CDP Performance durations describe the renderer main thread: TaskDuration, ScriptDuration, LayoutDuration and RecalcStyleDuration. Flutter paints into a CanvasKit canvas, so its near-zero DOM layout/style deltas are not evidence of less layout or paint work; Skia/WebGL work can run off the measured DOM path or on worker/GPU threads. Do not read these columns as React event-loop time versus total Flutter raster cost.
- rAF interval percentiles describe callback pacing on this headless Chrome build, not GPU presentation timestamps or input-to-photon latency. Background load can cause missed frames on either platform.
- Startup readiness definitions differ (see readiness). They are deterministic framework milestones, not equivalent user-perceived first paint.
- The Flutter artifact is a dart2js build using the CanvasKit renderer, not a Wasm-compiled Flutter build. No Skwasm run or COOP/COEP headers were used; do not conflate this row with Wasm parity.
- Wasm linear memory is not exposed by this dart2js CanvasKit build (wasmLinearMemoryBytes is null); only JS heap is reported for both platforms and cannot be added to GPU/Skia memory.
- Network bytes come from same-origin Resource Timing; warm samples start from an already-warmed context HTTP cache (service workers blocked). Transfer sizes include response headers and are rounded by the browser.
- Sequential isolation: one Chromium process, one page/context at a time, no concurrent React/Flutter pages. Host loadavg is sampled before/after each task; background compilation contention may still add noise and is flagged from 1-min loadavg, not eliminated.
