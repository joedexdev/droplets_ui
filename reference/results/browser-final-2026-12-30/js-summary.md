# Browser cost benchmark summary

- Generated: 2026-12-30T17:15:04.042Z
- Scope: 6 demo(s) [glass-carousel-basic, glass-carousel-vertical, glass-select-search, glass-tabs-vertical, glass-tab-bar-basic, glass-tab-bar-lens], themes light/dark, platforms react/flutter, modes warm, 3 repetitions, seed 20261228.
- Viewport: 680×520 CSS px, DPR 1; sample window 1500 ms passive + 1500 ms pointer interaction, settle 500 ms; server compression: gzip.
- Cross-origin isolation headers (both origins): COOP `same-origin`, COEP `credentialless`. Flutter backend policy: `canvaskit`; observed: canvaskit.
- Host: 10 logical CPUs, loadavg(1m/5m/15m) start 3.21/4.72/6.38 → end 1.81/2.90/5.02; max 1-min sample load 3.21; background compilation contention suspected: **no** (suspected when 1-min loadavg > logicalCpus*0.75 or rises by > logicalCpus*0.5 during the run).
- Browser: 159.0.8154.112 at `<home>/.t3/tools/chrome-headless-shell/mac-arm64/159.0.8154.112/chrome-headless-shell`; launch args: --use-angle=metal --ignore-gpu-blocklist --enable-gpu; GPU renderer: ANGLE (Apple, ANGLE Metal Renderer: Apple M5, Unspecified Version) (hardware/ANGLE); process CPU deltas: enabled (CDP SystemInfo.getProcessInfo).
- Labels: React reference build; Flutter observed backend(s): canvaskit (disk artifact: Flutter dart2js (dual renderer)). Artifact capability metadata from files on disk only. The actual executed backend (skwasm vs canvaskit) is verified per sample from real browser network requests, not inferred from filenames.
- Acceptance policies: host contention=fail, interactions=matched.
- Overhead disclosure: No CDP Tracing, no screenshots, no readPixels, no fake timers. One rAF probe loop runs from document start; CDP Performance.getMetrics and optional browser-root SystemInfo.getProcessInfo snapshots are taken only at phase boundaries outside the frame windows. A one-time DOM/canvas render probe runs after readiness and before settle (outside measured windows).
- Cache disclosure: Local benchmark server sends Cache-Control: public, max-age=31536000 for reproducible warm HTTP cache behavior, which differs from production hosting no-cache headers in tool/hosting/gallery.inc.
- React tree sha256 `4f563bd880363949f2a5423c31dc752299065168ef952316355558f2cfb78e7b` (14 files, 2.39 MiB); Flutter tree sha256 `a611667a9251539e93744e56a04e3a9ae997c57bb85b0529b01efd4021e50a84` (229 files, 45.13 MiB). Artifacts unchanged during run.
- Sample order: 72 seeded interleaved tasks recorded in raw.json schedule.order.

## Verified Flutter runtime backends (from actual network requests)

- Observed backend(s): canvaskit (36/36 passed `--flutter-backend canvaskit` network verification).
- Cross-origin isolated: 36/36; `SharedArrayBuffer`: 36/36; `Worker`: 36/36.
- Matched canvas selector(s): `flt-glass-pane.shadowRoot > flt-scene-host flt-scene flt-canvas-container canvas`.
- Shader compilation proof: **not claimed** (`unobserved-public-api`).

## Readiness definitions (different by design)

- React: Final readiness: second consecutive rAF timestamp when #root has a visible element child, document.fonts.ready is resolved with status "loaded", AND every [data-glass-host] element carries data-glass-ready (when no glass hosts exist this marker clause is vacuously true). mountMs separately records the first rAF where only the visible #root child + fonts gate holds. A missing glass-ready marker times out rather than timing the CSS fallback.
- Flutter (Flutter observed backend(s): canvaskit): Final readiness: second consecutive rAF timestamp after a Flutter rendering <canvas> is found via a robust selector chain covering flt-glass-pane.shadowRoot (flt-scene-host > flt-scene > flt-canvas-container > canvas, flt-scene-host canvas, canvas) and flutter-view canvas layouts AND its CSS box and backing store match at least 90% of the viewport (innerWidth/innerHeight * devicePixelRatio), preventing premature timing on Skwasm's initial 300x150 default placeholder <canvas>. mountMs separately records the first rAF where any non-zero canvas exists. Records the matched selector and DOM flags. Standard Flutter web builds do not expose per-widget shader-vs-BackdropFilter fallback state to JS; NO shader-compilation proof is claimed.
- Caveat: Framework-specific milestones, not equivalent paint or user-perceived readiness. React waits for DOM mount + web fonts + glass host markers (if any); Flutter waits for viewport-sized canvas allocation + two rAF frames (plus a one-time post-readiness pixel probe outside measured windows), which still does not prove every asset/font, shader compilation, or the first presented GPU frame is complete. Both record the rAF callback timestamp relative to performance.timeOrigin.

## Artifact hashes

### React reference build

- Path: `<private-workspace>/build/browser-final-2026-12-30/react-64e81488/dist`; tree sha256: `4f563bd880363949f2a5423c31dc752299065168ef952316355558f2cfb78e7b`; 14 files, 2.39 MiB raw.
- `assets/index-8OVuA14c.js`: `ad9a7f723fbff371b351ed6381e4fc0dd11bf12c8351e6c5c2ccac0158c5fc73`
- `assets/index-CWXAfMTL.css`: `2ab651e44cd94d54b4d00bb13cf912460aadcd38f937deea48aff3303b43ddd7`
- `index.html`: `3b3f8f14446844bcbb80ac2ee51e954d29c4a7975ce444eb47738f8296dc4134`
- Served/requested files (cold union): 4 files, 1.44 MiB raw, 571.5 KiB with server gzip compression.

### Flutter observed backend(s): canvaskit

- Path: `<private-workspace>/build/browser-final-2026-12-30/flutter-d5d261a5-js/pkg/droplets_ui/example/build/web`; tree sha256: `a611667a9251539e93744e56a04e3a9ae997c57bb85b0529b01efd4021e50a84`; 229 files, 45.13 MiB raw.
- `canvaskit/canvaskit.js`: `4719b51c8e2a4e2371c3b35286db039efdf76dcf7459fb810bf5fccaa22ee36c`
- `canvaskit/canvaskit.wasm`: `f3c2ff164f324217ebe1d84900110e425c0195fc63f34e8b58de842a047e0c1c`
- `canvaskit/chromium/canvaskit.js`: `b836e30a284ba783ffc91cc6adbedaa54efe95d1816e42781bb7234a7f0d3160`
- `canvaskit/chromium/canvaskit.wasm`: `e269e717aad848981ed07db8573b4f7923ccd557d2e696f2944f541f4ff3df9f`
- `canvaskit/skwasm.js`: `02e82120e4ebcc4517d6592ce23c3923380937ce63d00c7fd08c4db7ead30643`
- `canvaskit/skwasm.wasm`: `eee8d9962314004a929380cfcc44ccdec7319710647529265fb9abd3a05cc2a7`
- `canvaskit/skwasm_heavy.js`: `545e678be9cdb965395a9c24593d72cfe88f90759d53b3509c4f8b1df03acb15`
- `canvaskit/skwasm_heavy.wasm`: `7f038b46cf04e0237a80a506cfab62af7195d487a4a00949c99274737a88373b`
- `canvaskit/webparagraph/canvaskit.js`: `6a95972eb213d410941a4b092715cab960b2572e46ca9459af6ead7dd5cac073`
- `canvaskit/webparagraph/canvaskit.wasm`: `01f0337c620a2afe20b92578ab5ec8db8e5bb6eccdef751d30bac9d1d683988e`
- `canvaskit/wimp.js`: `7a8fd95fc849389c510bcb142331a5a9d7890fa0f5881401dbb32a52a63bd2f4`
- `canvaskit/wimp.wasm`: `ff8c68c4930436f8b0e9e18d75e8dd643c4f0c6fc26acb52de6ed7196b05d113`
- `flutter_bootstrap.js`: `df1995cdb6a90f3372eba1027154274a14df57608a6bd2e12fdf5800fe01fad0`
- `index.html`: `3d33de2a455d1257163570119cb73ea274ef8da4e730483cc7978538d6688aa5`
- `main.dart.js`: `dbdbce47752f32314e34885f19b7060248858ebe2400fa9fe589298bbeaa1f77`
- `version.json`: `9b068f9cecdc648f8d491f0994291d3e3f3a62a6173e65e6a8d671a0861457b1`
- Served/requested files (cold union): 24 files, 10.08 MiB raw, 4.53 MiB with server gzip compression.

## Startup to readiness (median [IQR] (min–max) ms)

| demo / theme | react warm | flutter warm |
| --- | --- | --- |
| glass-select-search|dark | 88.9 [2.8] (88.0–93.5) | 141.4 [10.8] (120.2–141.8) |
| glass-tab-bar-lens|dark | 89.6 [9.9] (88.2–108.1) | 157.7 [7.0] (147.1–161.1) |
| glass-carousel-basic|light | 105.0 [2.9] (104.7–110.5) | 158.1 [9.6] (141.4–160.6) |
| glass-tab-bar-lens|light | 107.2 [7.6] (92.2–107.3) | 147.1 [6.7] (145.0–158.4) |
| glass-carousel-vertical|light | 106.2 [1.4] (104.3–107.1) | 146.7 [4.7] (146.2–155.6) |
| glass-tabs-vertical|light | 107.0 [7.7] (94.9–110.4) | 157.6 [10.6] (140.7–161.9) |
| glass-tab-bar-basic|dark | 113.2 [13.4] (86.8–113.5) | 141.2 [11.2] (119.9–142.4) |
| glass-tab-bar-basic|light | 107.2 [10.0] (87.3–107.3) | 141.6 [0.9] (140.3–142.1) |
| glass-carousel-vertical|dark | 106.6 [0.9] (105.7–107.5) | 156.2 [8.1] (144.5–160.8) |
| glass-carousel-basic|dark | 105.6 [1.4] (105.4–108.2) | 138.2 [12.6] (119.8–145.1) |
| glass-select-search|light | 88.0 [1.7] (86.6–90.1) | 142.8 [10.6] (126.1–147.4) |
| glass-tabs-vertical|dark | 108.9 [12.2] (86.8–111.2) | 142.0 [9.7] (138.6–158.1) |

## Initial mount milestone (median ms; distinct from final readiness)

| demo / theme | react warm | flutter warm |
| --- | --- | --- |
| glass-select-search|dark | 22.2 | 124.7 |
| glass-tab-bar-lens|dark | 39.6 | 127.8 |
| glass-carousel-basic|light | 21.7 | 141.4 |
| glass-tab-bar-lens|light | 40.7 | 130.4 |
| glass-carousel-vertical|light | 22.8 | 130.1 |
| glass-tabs-vertical|light | 43.7 | 124.2 |
| glass-tab-bar-basic|dark | 20.1 | 124.5 |
| glass-tab-bar-basic|light | 23.8 | 124.9 |
| glass-carousel-vertical|dark | 23.3 | 127.5 |
| glass-carousel-basic|dark | 24.8 | 104.9 |
| glass-select-search|light | 21.3 | 126.2 |
| glass-tabs-vertical|dark | 42.3 | 125.4 |

## Across-repetition variance (p95 / IQR) for key costs

| demo / theme | platform | startup cold p95 ms | startup warm p95 ms | interaction Task p95 ms | interaction Task IQR ms | interaction Script p95 ms | interaction Script IQR ms | passive Task p95 ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | — | 93.1 | 582.8 ms | 124.8 ms | 216.8 ms | 39.1 ms | 21.8 ms |
| glass-select-search|dark | flutter | — | 141.8 | 408.5 ms | 38.4 ms | 372.7 ms | 34.3 ms | 20.7 ms |
| glass-tab-bar-lens|dark | react | — | 106.2 | 230.4 ms | 60.9 ms | 124.4 ms | 36.7 ms | 25.4 ms |
| glass-tab-bar-lens|dark | flutter | — | 160.8 | 338.8 ms | 41.0 ms | 318.8 ms | 40.1 ms | 17.6 ms |
| glass-carousel-basic|light | react | — | 109.9 | 247.4 ms | 35.2 ms | 94.1 ms | 14.1 ms | 171.1 ms |
| glass-carousel-basic|light | flutter | — | 160.3 | 219.1 ms | 9.1 ms | 190.6 ms | 6.0 ms | 19.4 ms |
| glass-tab-bar-lens|light | react | — | 107.3 | 237.2 ms | 11.8 ms | 126.4 ms | 6.9 ms | 25.6 ms |
| glass-tab-bar-lens|light | flutter | — | 157.2 | 372.4 ms | 32.6 ms | 347.9 ms | 28.4 ms | 17.7 ms |
| glass-carousel-vertical|light | react | — | 107.0 | 230.3 ms | 23.5 ms | 93.7 ms | 10.5 ms | 185.6 ms |
| glass-carousel-vertical|light | flutter | — | 154.7 | 249.6 ms | 16.2 ms | 219.9 ms | 13.9 ms | 21.0 ms |
| glass-tabs-vertical|light | react | — | 110.0 | 162.6 ms | 22.7 ms | 105.4 ms | 12.8 ms | 29.3 ms |
| glass-tabs-vertical|light | flutter | — | 161.5 | 308.5 ms | 26.9 ms | 286.1 ms | 25.8 ms | 20.1 ms |
| glass-tab-bar-basic|dark | react | — | 113.5 | 195.4 ms | 27.3 ms | 102.7 ms | 15.8 ms | 20.8 ms |
| glass-tab-bar-basic|dark | flutter | — | 142.3 | 359.1 ms | 22.0 ms | 333.6 ms | 19.9 ms | 18.6 ms |
| glass-tab-bar-basic|light | react | — | 107.3 | 245.7 ms | 36.3 ms | 123.8 ms | 18.0 ms | 27.2 ms |
| glass-tab-bar-basic|light | flutter | — | 142.0 | 364.0 ms | 15.6 ms | 339.7 ms | 16.5 ms | 18.2 ms |
| glass-carousel-vertical|dark | react | — | 107.4 | 267.6 ms | 23.4 ms | 109.3 ms | 7.3 ms | 181.9 ms |
| glass-carousel-vertical|dark | flutter | — | 160.4 | 240.3 ms | 13.4 ms | 211.8 ms | 10.9 ms | 23.8 ms |
| glass-carousel-basic|dark | react | — | 107.9 | 241.8 ms | 87.2 ms | 94.7 ms | 35.4 ms | 147.3 ms |
| glass-carousel-basic|dark | flutter | — | 144.4 | 243.8 ms | 57.5 ms | 214.2 ms | 49.2 ms | 19.0 ms |
| glass-select-search|light | react | — | 89.9 | 387.9 ms | 87.2 ms | 159.1 ms | 35.9 ms | 20.6 ms |
| glass-select-search|light | flutter | — | 146.9 | 401.3 ms | 10.6 ms | 367.4 ms | 9.0 ms | 17.5 ms |
| glass-tabs-vertical|dark | react | — | 111.0 | 167.6 ms | 25.3 ms | 110.2 ms | 20.1 ms | 23.0 ms |
| glass-tabs-vertical|dark | flutter | — | 156.5 | 297.8 ms | 39.7 ms | 276.7 ms | 37.9 ms | 19.6 ms |

## Passive frames and idle renderer work (median across repetitions; no pointer input)

Raw `>16.67 ms` fires on healthy 60 Hz rAF jitter (16.7–16.8 ms); `>20 ms`, `>33.33 ms`, and `>50 ms` provide nominal jitter tolerance.

| demo / theme | platform | frames | p50 ms | p95 ms | p99 ms | >16.67 | >20 | >33.33 | >50 | rAF/s | Task ms/s | Script ms/s | Layout ms/s | Recalc ms/s |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | 90 | 16.7 | 16.7 | 16.7 | 15 | 0 | 0 | 0 | 60.0 | 13.7 | 3.6 | 0.0 | 0.0 |
| glass-select-search|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 10.1 | 1.9 | 0.0 | 0.0 |
| glass-tab-bar-lens|dark | react | 91 | 16.7 | 16.7 | 16.7 | 12 | 0 | 0 | 0 | 60.0 | 15.5 | 4.7 | 0.0 | 0.0 |
| glass-tab-bar-lens|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 9.4 | 2.0 | 0.0 | 0.0 |
| glass-carousel-basic|light | react | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 95.1 | 61.4 | 0.3 | 4.6 |
| glass-carousel-basic|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 15 | 0 | 0 | 0 | 60.0 | 12.2 | 2.5 | 0.0 | 0.0 |
| glass-tab-bar-lens|light | react | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 15.2 | 4.8 | 0.0 | 0.0 |
| glass-tab-bar-lens|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 15 | 0 | 0 | 0 | 60.0 | 9.2 | 1.9 | 0.0 | 0.0 |
| glass-carousel-vertical|light | react | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 120.8 | 84.2 | 0.2 | 5.2 |
| glass-carousel-vertical|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 15 | 0 | 0 | 0 | 60.0 | 12.5 | 2.7 | 0.0 | 0.0 |
| glass-tabs-vertical|light | react | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 12.5 | 3.5 | 0.0 | 0.0 |
| glass-tabs-vertical|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 12.7 | 2.9 | 0.0 | 0.0 |
| glass-tab-bar-basic|dark | react | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 12.1 | 2.9 | 0.0 | 0.0 |
| glass-tab-bar-basic|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 12.0 | 2.5 | 0.0 | 0.0 |
| glass-tab-bar-basic|light | react | 90 | 16.7 | 16.7 | 16.7 | 13 | 0 | 0 | 0 | 60.0 | 13.6 | 3.6 | 0.0 | 0.0 |
| glass-tab-bar-basic|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 13 | 0 | 0 | 0 | 60.0 | 11.0 | 2.3 | 0.0 | 0.0 |
| glass-carousel-vertical|dark | react | 90 | 16.7 | 16.7 | 16.7 | 18 | 0 | 0 | 0 | 60.0 | 118.8 | 80.1 | 0.2 | 5.3 |
| glass-carousel-vertical|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 15 | 0 | 0 | 0 | 60.0 | 12.3 | 2.6 | 0.0 | 0.0 |
| glass-carousel-basic|dark | react | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 79.6 | 51.4 | 0.3 | 4.5 |
| glass-carousel-basic|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 6.0 | 1.3 | 0.0 | 0.0 |
| glass-select-search|light | react | 90 | 16.7 | 16.7 | 16.7 | 17 | 0 | 0 | 0 | 60.0 | 12.9 | 3.5 | 0.0 | 0.0 |
| glass-select-search|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 10.5 | 2.1 | 0.0 | 0.0 |
| glass-tabs-vertical|dark | react | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 13.2 | 4.7 | 0.0 | 0.0 |
| glass-tabs-vertical|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 11.9 | 2.5 | 0.0 | 0.0 |

## Matched real pointer interaction: frame pacing and CDP main-thread deltas (median)

| demo / theme | platform | recipe | p50 ms | p95 ms | p99 ms | >16.67 | >20 | >33.33 | >50 | Task ms | Script ms | Layout ms | Recalc ms | JS heap Δ | DOM Nodes Δ | Documents Δ |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | select-search-popover | 16.7 | 16.7 | 21.3 | 20 | 1 | 1 | 0 | 378.3 ms | 146.6 ms | 27.9 ms | 117.4 ms | 1.35 MiB | 82 | 0 |
| glass-select-search|dark | flutter | select-search-popover | 16.7 | 16.7 | 33.3 | 21 | 2 | 1 | 0 | 366.2 ms | 337.1 ms | 3.5 ms | 1.4 ms | 8.52 MiB | 14 | 0 |
| glass-tab-bar-lens|dark | react | tab-bar-lens-clicks | 16.7 | 16.7 | 16.7 | 23 | 0 | 0 | 0 | 178.6 ms | 95.1 ms | 6.2 ms | 14.7 ms | 1008.8 KiB | 114 | 14 |
| glass-tab-bar-lens|dark | flutter | tab-bar-lens-clicks | 16.7 | 16.7 | 16.7 | 20 | 0 | 0 | 0 | 286.9 ms | 269.8 ms | 0.0 ms | 0.1 ms | 3.94 MiB | 0 | 0 |
| glass-carousel-basic|light | react | carousel-horizontal-drag | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 212.5 ms | 79.1 ms | 1.9 ms | 54.2 ms | 2.43 MiB | 0 | 0 |
| glass-carousel-basic|light | flutter | carousel-horizontal-drag | 16.7 | 16.7 | 16.7 | 18 | 0 | 0 | 0 | 211.4 ms | 186.6 ms | 0.0 ms | 0.0 ms | 706.7 KiB | 0 | 0 |
| glass-tab-bar-lens|light | react | tab-bar-lens-clicks | 16.7 | 16.7 | 16.7 | 19 | 0 | 0 | 0 | 216.1 ms | 115.3 ms | 7.0 ms | 18.0 ms | 876.2 KiB | 114 | 14 |
| glass-tab-bar-lens|light | flutter | tab-bar-lens-clicks | 16.7 | 16.7 | 16.7 | 23 | 0 | 0 | 0 | 358.9 ms | 338.8 ms | 0.0 ms | 0.1 ms | 4.29 MiB | 0 | 0 |
| glass-carousel-vertical|light | react | carousel-vertical-drag | 16.7 | 16.7 | 16.7 | 25 | 0 | 0 | 0 | 200.2 ms | 77.2 ms | 0.0 ms | 59.8 ms | 94.5 KiB | 0 | 0 |
| glass-carousel-vertical|light | flutter | carousel-vertical-drag | 16.7 | 16.7 | 33.3 | 22 | 2 | 2 | 0 | 242.8 ms | 216.2 ms | 0.0 ms | 0.0 ms | 623.5 KiB | 0 | 0 |
| glass-tabs-vertical|light | react | tabs-vertical-clicks | 16.7 | 16.7 | 18.7 | 20 | 1 | 1 | 0 | 156.3 ms | 97.8 ms | 1.2 ms | 2.7 ms | 1.70 MiB | 102 | 16 |
| glass-tabs-vertical|light | flutter | tabs-vertical-clicks | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 303.1 ms | 284.0 ms | 0.0 ms | 0.1 ms | 3.41 MiB | 0 | 0 |
| glass-tab-bar-basic|dark | react | tab-bar-basic-clicks | 16.7 | 16.7 | 16.7 | 21 | 0 | 0 | 0 | 172.8 ms | 88.0 ms | 5.9 ms | 13.4 ms | 1.67 MiB | 118 | 16 |
| glass-tab-bar-basic|dark | flutter | tab-bar-basic-clicks | 16.7 | 16.7 | 16.7 | 20 | 0 | 0 | 0 | 348.2 ms | 323.1 ms | 0.0 ms | 0.1 ms | 1.02 MiB | 0 | 0 |
| glass-tab-bar-basic|light | react | tab-bar-basic-clicks | 16.7 | 16.7 | 16.7 | 21 | 0 | 0 | 0 | 211.6 ms | 109.4 ms | 7.9 ms | 16.7 ms | 1.57 MiB | 118 | 16 |
| glass-tab-bar-basic|light | flutter | tab-bar-basic-clicks | 16.7 | 16.7 | 18.8 | 24 | 1 | 0 | 0 | 343.0 ms | 320.8 ms | 0.0 ms | 0.1 ms | 4.34 MiB | 0 | 0 |
| glass-carousel-vertical|dark | react | carousel-vertical-drag | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 247.2 ms | 97.2 ms | 0.0 ms | 69.0 ms | 452.2 KiB | 0 | 0 |
| glass-carousel-vertical|dark | flutter | carousel-vertical-drag | 16.7 | 16.7 | 18.8 | 22 | 1 | 1 | 0 | 232.0 ms | 204.7 ms | 0.0 ms | 0.0 ms | 231.5 KiB | 0 | 0 |
| glass-carousel-basic|dark | react | carousel-horizontal-drag | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 237.7 ms | 90.7 ms | 2.9 ms | 63.9 ms | -508.6 KiB | 0 | 0 |
| glass-carousel-basic|dark | flutter | carousel-horizontal-drag | 16.7 | 16.7 | 16.7 | 20 | 0 | 0 | 0 | 234.0 ms | 206.9 ms | 0.0 ms | 0.0 ms | 689.2 KiB | 0 | 0 |
| glass-select-search|light | react | select-search-popover | 16.7 | 16.7 | 16.7 | 21 | 0 | 0 | 0 | 385.2 ms | 156.7 ms | 26.3 ms | 111.6 ms | -424.3 KiB | -485 | -3 |
| glass-select-search|light | flutter | select-search-popover | 16.7 | 16.7 | 33.3 | 20 | 2 | 1 | 0 | 386.1 ms | 353.5 ms | 3.6 ms | 1.4 ms | 8.39 MiB | 14 | 0 |
| glass-tabs-vertical|dark | react | tabs-vertical-clicks | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 156.7 ms | 102.4 ms | 1.1 ms | 2.1 ms | 1.72 MiB | 102 | 16 |
| glass-tabs-vertical|dark | flutter | tabs-vertical-clicks | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 269.8 ms | 249.8 ms | 0.0 ms | 0.1 ms | -19.2 KiB | 0 | 0 |

## Browser-root CDP process CPU deltas (median ms; includes workers & GPU process)

Aggregates all matched Chromium processes via `SystemInfo.getProcessInfo` (not per-widget attribution; started/exited PIDs excluded).

| demo / theme | platform | passive total ms | passive renderer ms | passive gpu ms | passive browser ms | interaction total ms | interaction renderer ms | interaction gpu ms | interaction browser ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | 60.6 | 37.4 | 20.3 | 1.3 | 805.8 | 441.5 | 344.2 | 16.9 |
| glass-select-search|dark | flutter | 59.0 | 38.5 | 16.9 | 2.8 | 756.8 | 598.5 | 150.9 | 7.0 |
| glass-tab-bar-lens|dark | react | 68.1 | 39.4 | 23.0 | 1.7 | 619.5 | 246.3 | 360.7 | 12.6 |
| glass-tab-bar-lens|dark | flutter | 45.5 | 32.7 | 11.9 | 0.9 | 608.3 | 450.7 | 150.1 | 6.2 |
| glass-carousel-basic|light | react | 503.1 | 196.0 | 302.2 | 2.6 | 578.7 | 253.0 | 306.6 | 19.1 |
| glass-carousel-basic|light | flutter | 62.6 | 45.4 | 16.2 | 1.5 | 558.3 | 456.6 | 85.6 | 16.3 |
| glass-tab-bar-lens|light | react | 65.9 | 37.9 | 22.7 | 2.9 | 695.2 | 278.9 | 399.5 | 16.4 |
| glass-tab-bar-lens|light | flutter | 44.2 | 31.7 | 12.7 | 1.2 | 743.9 | 569.0 | 165.8 | 6.5 |
| glass-carousel-vertical|light | react | 599.2 | 236.6 | 360.3 | 2.3 | 565.1 | 249.1 | 298.2 | 17.5 |
| glass-carousel-vertical|light | flutter | 65.3 | 46.8 | 17.7 | 1.7 | 600.4 | 485.3 | 95.2 | 18.7 |
| glass-tabs-vertical|light | react | 49.3 | 32.4 | 16.0 | 1.8 | 458.3 | 196.4 | 250.9 | 10.7 |
| glass-tabs-vertical|light | flutter | 65.9 | 46.4 | 16.9 | 1.7 | 699.3 | 523.7 | 170.5 | 5.0 |
| glass-tab-bar-basic|dark | react | 52.7 | 32.5 | 18.3 | 1.6 | 516.4 | 220.3 | 283.1 | 13.0 |
| glass-tab-bar-basic|dark | flutter | 60.8 | 43.6 | 15.5 | 1.7 | 734.7 | 547.4 | 177.6 | 6.6 |
| glass-tab-bar-basic|light | react | 61.6 | 36.7 | 21.4 | 2.4 | 678.2 | 278.7 | 381.2 | 17.9 |
| glass-tab-bar-basic|light | flutter | 58.0 | 41.3 | 15.1 | 1.8 | 709.8 | 537.2 | 168.2 | 7.1 |
| glass-carousel-vertical|dark | react | 608.0 | 233.0 | 358.4 | 2.6 | 705.7 | 303.5 | 381.5 | 20.7 |
| glass-carousel-vertical|dark | flutter | 65.3 | 44.8 | 18.7 | 2.1 | 584.5 | 472.0 | 92.6 | 17.9 |
| glass-carousel-basic|dark | react | 422.8 | 166.0 | 258.3 | 2.2 | 667.6 | 301.2 | 343.8 | 22.6 |
| glass-carousel-basic|dark | flutter | 36.6 | 26.1 | 9.1 | 1.4 | 609.3 | 498.5 | 94.0 | 16.7 |
| glass-select-search|light | react | 57.5 | 34.9 | 19.7 | 2.0 | 832.1 | 471.6 | 344.3 | 16.2 |
| glass-select-search|light | flutter | 65.7 | 41.8 | 18.4 | 1.6 | 772.0 | 591.6 | 172.6 | 7.3 |
| glass-tabs-vertical|dark | react | 51.8 | 30.4 | 18.6 | 2.4 | 489.3 | 211.8 | 266.5 | 8.5 |
| glass-tabs-vertical|dark | flutter | 67.3 | 45.4 | 19.2 | 2.1 | 669.0 | 503.0 | 160.4 | 5.6 |

## Passive CDP deltas (median): DOM + JS heap

| demo / theme | platform | Task ms | Script ms | Layout ms | Recalc ms | JS heap used Δ | JS heap total Δ | Nodes Δ | Documents Δ | LayoutCount Δ | RecalcStyleCount Δ |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | 20.6 ms | 5.4 ms | 0.0 ms | 0.0 ms | 41.1 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|dark | flutter | 15.1 ms | 2.9 ms | 0.0 ms | 0.0 ms | 76.8 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|dark | react | 23.3 ms | 7.1 ms | 0.0 ms | 0.0 ms | 40.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|dark | flutter | 14.0 ms | 3.1 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-basic|light | react | 142.8 ms | 92.2 ms | 0.5 ms | 7.0 ms | 541.2 KiB | 1.50 MiB | 12 | 2 | 4 | 41 |
| glass-carousel-basic|light | flutter | 18.3 ms | 3.7 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|light | react | 22.8 ms | 7.2 ms | 0.0 ms | 0.0 ms | 40.1 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|light | flutter | 13.9 ms | 2.8 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-vertical|light | react | 181.6 ms | 126.6 ms | 0.4 ms | 7.8 ms | -1.07 MiB | 512.0 KiB | 33 | 6 | 4 | 77 |
| glass-carousel-vertical|light | flutter | 18.8 ms | 4.0 ms | 0.0 ms | 0.0 ms | 76.8 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|light | react | 18.8 ms | 5.3 ms | 0.0 ms | 0.0 ms | 43.7 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|light | flutter | 19.1 ms | 4.3 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|dark | react | 18.1 ms | 4.4 ms | 0.0 ms | 0.0 ms | 102.7 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|dark | flutter | 18.0 ms | 3.8 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|light | react | 20.5 ms | 5.4 ms | 0.0 ms | 0.0 ms | 101.4 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|light | flutter | 16.5 ms | 3.4 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-vertical|dark | react | 178.4 ms | 120.3 ms | 0.3 ms | 8.0 ms | 1.82 MiB | 256.0 KiB | 33 | 6 | 4 | 77 |
| glass-carousel-vertical|dark | flutter | 18.5 ms | 3.9 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-basic|dark | react | 119.5 ms | 77.1 ms | 0.4 ms | 6.7 ms | 645.9 KiB | 1.50 MiB | 12 | 2 | 4 | 42 |
| glass-carousel-basic|dark | flutter | 9.1 ms | 1.9 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|light | react | 19.4 ms | 5.2 ms | 0.0 ms | 0.0 ms | 41.1 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|light | flutter | 15.8 ms | 3.1 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|dark | react | 19.8 ms | 7.0 ms | 0.0 ms | 0.0 ms | 43.8 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|dark | flutter | 17.8 ms | 3.7 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |

## Network load per navigation (median across cold+warm samples of that platform)

| demo / theme | platform | mode | requests | transfer | encoded body | decoded body | cache hits |
| --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-select-search|dark | flutter | warm | 17 | 0 B | 4.34 MiB | 9.89 MiB | 17 |
| glass-tab-bar-lens|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-lens|dark | flutter | warm | 17 | 0 B | 4.36 MiB | 9.92 MiB | 17 |
| glass-carousel-basic|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-basic|light | flutter | warm | 16 | 0 B | 4.29 MiB | 9.85 MiB | 16 |
| glass-tab-bar-lens|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-lens|light | flutter | warm | 17 | 0 B | 4.36 MiB | 9.92 MiB | 17 |
| glass-carousel-vertical|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-vertical|light | flutter | warm | 16 | 0 B | 4.29 MiB | 9.85 MiB | 16 |
| glass-tabs-vertical|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tabs-vertical|light | flutter | warm | 18 | 0 B | 4.38 MiB | 9.94 MiB | 18 |
| glass-tab-bar-basic|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-basic|dark | flutter | warm | 16 | 0 B | 4.32 MiB | 9.88 MiB | 16 |
| glass-tab-bar-basic|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-basic|light | flutter | warm | 16 | 0 B | 4.32 MiB | 9.88 MiB | 16 |
| glass-carousel-vertical|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-vertical|dark | flutter | warm | 16 | 0 B | 4.29 MiB | 9.85 MiB | 16 |
| glass-carousel-basic|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-basic|dark | flutter | warm | 16 | 0 B | 4.29 MiB | 9.85 MiB | 16 |
| glass-select-search|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-select-search|light | flutter | warm | 17 | 0 B | 4.34 MiB | 9.89 MiB | 17 |
| glass-tabs-vertical|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tabs-vertical|dark | flutter | warm | 18 | 0 B | 4.38 MiB | 9.94 MiB | 18 |

## Interaction recipes

- `carousel-horizontal-drag`: Real pointer drag on the centre carousel slide: (445,190) -> (225,190), then release.
- `carousel-vertical-drag`: Real pointer drag on the centre vertical carousel slide: (340,320) -> (340,170), then release.
- `select-search-popover`: Real pointer sequence: open city popover (340,92), focus its search field (340,154), dismiss outside (560,430), reopen (340,92).
- `tabs-vertical-clicks`: Real pointer clicks down the vertical segmented track at y=194, 238, 283, 327 (x=237).
- `tab-bar-basic-clicks`: Real pointer clicks across the floating tab bar at (205,252), (300,252), (388,252), (476,252).
- `tab-bar-lens-clicks`: Real pointer clicks across both bars: top (300,192),(388,192); bottom (300,312),(476,312).
- `generic-pointer-sweep`: Generic matched real pointer sweep across the stage centre with a drag and a click; no demo-specific control target.

## Memory exclusions (explicit)

- Reported metric: CDP Performance.getMetrics JSHeapUsedSize / JSHeapTotalSize (V8 JS heap only).
- Excluded (React): GPU textures/buffers/shaders, compositor and CSS backdrop-filter raster surfaces, decoded images and fonts, external ArrayBuffers.
- Excluded (Flutter dart2js/CanvasKit): CanvasKit WebAssembly linear memory (canvaskit.wasm), GPU textures/buffers/FBOs/shaders, compositor raster surfaces, decoded images and fonts, external ArrayBuffers.
- Excluded (Flutter dart2wasm/Skwasm): Dart WasmGC heap (main.dart.wasm), Skwasm WebAssembly linear memory (skwasm.wasm / skwasm_heavy.wasm), Skwasm Web Worker heaps/stacks, GPU textures/buffers/FBOs/shaders, compositor raster surfaces, decoded images and fonts, external ArrayBuffers.

## Limits and interpretation

- CDP JSHeapUsedSize/JSHeapTotalSize count V8 JavaScript heap only. For Flutter dart2js/CanvasKit this excludes CanvasKit WebAssembly linear memory; for Flutter dart2wasm/Skwasm this ALSO excludes the Dart WasmGC object heap (main.dart.wasm), Skwasm C++ WebAssembly linear memory (skwasm.wasm/skwasm_heavy.wasm), and Skwasm Web Worker heaps. Both platforms exclude GPU textures/buffers/FBOs/shaders, compositor and backdrop-filter raster surfaces, fonts, decoded images, and external ArrayBuffers.
- CDP Performance durations describe the renderer main thread only: TaskDuration, ScriptDuration, LayoutDuration and RecalcStyleDuration. Flutter paints into a CanvasKit or Skwasm canvas, so its near-zero DOM layout/style deltas are NOT evidence of less layout or paint work; Skwasm Web Workers and Skia/WebGL/Metal GPU work run off the main thread. Do not compare React main-thread ScriptDuration directly against Flutter Skwasm main-thread ScriptDuration without process-level CPU deltas.
- Browser-root CDP SystemInfo.getProcessInfo CPU deltas (when available) aggregate all Chromium processes/threads (including gpu-process and renderer workers). They help expose off-main-thread Skwasm and GPU work, but cannot isolate per-widget cost or exclude background browser housekeeping.
- Raw >16.67 ms rAF interval count fires on healthy 60 Hz frames due to normal 16.7-16.8 ms callback jitter. Interpret >20 ms (slight miss), >33.33 ms (dropped 60 Hz frame / 2+ vsyncs), and >50 ms (severe stall / 3+ vsyncs) alongside raw >16.67 ms. rAF timestamps are callback pacing on headless Chrome, not GPU presentation timestamps or input-to-photon latency.
- Startup readiness definitions differ by framework (see readiness). They are deterministic milestones, not equivalent user-perceived first paint. No shader-compilation proof (vs BackdropFilter fallback) is claimed for Flutter because public JS API does not expose per-widget fallback state.
- Desktop headless Chrome with ANGLE/Metal is NOT representative of mobile Chrome/Android GPUs, touch latency, thermal throttling, or real display compositor vsync.
- Wasm linear memory, Dart WasmGC heap, Skwasm Web Worker heaps, and GPU memory are NOT measured (wasmLinearMemoryBytes, wasmGcHeapBytes, gpuMemoryBytes are all null).
- Local server sends Cache-Control: public, max-age=31536000 for reproducible warm HTTP cache behavior, which differs from production hosting no-cache headers.
- With repetitions=3 (n=3), across-repetition p95 is close to the observed maximum; report medians, IQRs, and min-max ranges rather than treating n=3 p95 as a reliable tail estimate.
- Network bytes come from same-origin Resource Timing; warm samples start from an already-warmed context HTTP cache (service workers blocked). Transfer sizes include response headers and are rounded by the browser.
- Sequential isolation: one Chromium process, one page/context at a time, no concurrent React/Flutter pages. Host loadavg is sampled before/after each task; background compilation contention may still add noise and is flagged from 1-min loadavg, not eliminated.
