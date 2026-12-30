# Browser cost benchmark summary

- Generated: 2026-12-30T17:09:55.839Z
- Scope: 6 demo(s) [glass-carousel-basic, glass-carousel-vertical, glass-select-search, glass-tabs-vertical, glass-tab-bar-basic, glass-tab-bar-lens], themes light/dark, platforms react/flutter, modes warm, 3 repetitions, seed 20261228.
- Viewport: 680×520 CSS px, DPR 1; sample window 1500 ms passive + 1500 ms pointer interaction, settle 500 ms; server compression: gzip.
- Cross-origin isolation headers (both origins): COOP `same-origin`, COEP `credentialless`. Flutter backend policy: `skwasm`; observed: skwasm.
- Host: 10 logical CPUs, loadavg(1m/5m/15m) start 2.84/6.82/7.58 → end 3.21/4.72/6.38; max 1-min sample load 4.48; background compilation contention suspected: **no** (suspected when 1-min loadavg > logicalCpus*0.75 or rises by > logicalCpus*0.5 during the run).
- Browser: 159.0.8154.112 at `<home>/.t3/tools/chrome-headless-shell/mac-arm64/159.0.8154.112/chrome-headless-shell`; launch args: --use-angle=metal --ignore-gpu-blocklist --enable-gpu; GPU renderer: ANGLE (Apple, ANGLE Metal Renderer: Apple M5, Unspecified Version) (hardware/ANGLE); process CPU deltas: enabled (CDP SystemInfo.getProcessInfo).
- Labels: React reference build; Flutter observed backend(s): skwasm (disk artifact: Flutter dual-target artifact (dart2wasm/skwasm + dart2js/canvaskit)). Artifact capability metadata from files on disk only. The actual executed backend (skwasm vs canvaskit) is verified per sample from real browser network requests, not inferred from filenames.
- Acceptance policies: host contention=fail, interactions=matched.
- Overhead disclosure: No CDP Tracing, no screenshots, no readPixels, no fake timers. One rAF probe loop runs from document start; CDP Performance.getMetrics and optional browser-root SystemInfo.getProcessInfo snapshots are taken only at phase boundaries outside the frame windows. A one-time DOM/canvas render probe runs after readiness and before settle (outside measured windows).
- Cache disclosure: Local benchmark server sends Cache-Control: public, max-age=31536000 for reproducible warm HTTP cache behavior, which differs from production hosting no-cache headers in tool/hosting/gallery.inc.
- React tree sha256 `4f563bd880363949f2a5423c31dc752299065168ef952316355558f2cfb78e7b` (14 files, 2.39 MiB); Flutter tree sha256 `82cef2c94a4b105cc794a8de877ba81062e066e3082e9158d878f1cffdf2f1c5` (231 files, 48.21 MiB). Artifacts unchanged during run.
- Sample order: 72 seeded interleaved tasks recorded in raw.json schedule.order.

## Verified Flutter runtime backends (from actual network requests)

- Observed backend(s): skwasm (36/36 passed `--flutter-backend skwasm` network verification).
- Cross-origin isolated: 36/36; `SharedArrayBuffer`: 36/36; `Worker`: 36/36.
- Matched canvas selector(s): `flt-glass-pane.shadowRoot > flt-scene-host flt-scene flt-canvas-container canvas`.
- Shader compilation proof: **not claimed** (`unobserved-public-api`).

## Readiness definitions (different by design)

- React: Final readiness: second consecutive rAF timestamp when #root has a visible element child, document.fonts.ready is resolved with status "loaded", AND every [data-glass-host] element carries data-glass-ready (when no glass hosts exist this marker clause is vacuously true). mountMs separately records the first rAF where only the visible #root child + fonts gate holds. A missing glass-ready marker times out rather than timing the CSS fallback.
- Flutter (Flutter observed backend(s): skwasm): Final readiness: second consecutive rAF timestamp after a Flutter rendering <canvas> is found via a robust selector chain covering flt-glass-pane.shadowRoot (flt-scene-host > flt-scene > flt-canvas-container > canvas, flt-scene-host canvas, canvas) and flutter-view canvas layouts AND its CSS box and backing store match at least 90% of the viewport (innerWidth/innerHeight * devicePixelRatio), preventing premature timing on Skwasm's initial 300x150 default placeholder <canvas>. mountMs separately records the first rAF where any non-zero canvas exists. Records the matched selector and DOM flags. Standard Flutter web builds do not expose per-widget shader-vs-BackdropFilter fallback state to JS; NO shader-compilation proof is claimed.
- Caveat: Framework-specific milestones, not equivalent paint or user-perceived readiness. React waits for DOM mount + web fonts + glass host markers (if any); Flutter waits for viewport-sized canvas allocation + two rAF frames (plus a one-time post-readiness pixel probe outside measured windows), which still does not prove every asset/font, shader compilation, or the first presented GPU frame is complete. Both record the rAF callback timestamp relative to performance.timeOrigin.

## Artifact hashes

### React reference build

- Path: `<private-workspace>/build/browser-final-2026-12-30/react-64e81488/dist`; tree sha256: `4f563bd880363949f2a5423c31dc752299065168ef952316355558f2cfb78e7b`; 14 files, 2.39 MiB raw.
- `assets/index-8OVuA14c.js`: `ad9a7f723fbff371b351ed6381e4fc0dd11bf12c8351e6c5c2ccac0158c5fc73`
- `assets/index-CWXAfMTL.css`: `2ab651e44cd94d54b4d00bb13cf912460aadcd38f937deea48aff3303b43ddd7`
- `index.html`: `3b3f8f14446844bcbb80ac2ee51e954d29c4a7975ce444eb47738f8296dc4134`
- Served/requested files (cold union): 4 files, 1.44 MiB raw, 571.5 KiB with server gzip compression.

### Flutter observed backend(s): skwasm

- Path: `<private-workspace>/build/browser-final-2026-12-30/flutter-d5d261a5-wasm/pkg/droplets_ui/example/build/web`; tree sha256: `82cef2c94a4b105cc794a8de877ba81062e066e3082e9158d878f1cffdf2f1c5`; 231 files, 48.21 MiB raw.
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
- `flutter_bootstrap.js`: `34789b0324fae90c03bcd2064f6baa368118cab4577f313adf0ffd61dedf3ab0`
- `index.html`: `3d33de2a455d1257163570119cb73ea274ef8da4e730483cc7978538d6688aa5`
- `main.dart.js`: `dbdbce47752f32314e34885f19b7060248858ebe2400fa9fe589298bbeaa1f77`
- `main.dart.mjs`: `f5f9682f5e6208de3094bca545bb92c103da2a9e4d1c841e5889ae1f4b995cdd`
- `main.dart.wasm`: `b4bf02d6112a58c4896467eb8aa6cb3a99f013c88bb73f0fc0f6be5352296df1`
- `version.json`: `9b068f9cecdc648f8d491f0994291d3e3f3a62a6173e65e6a8d671a0861457b1`
- Served/requested files (cold union): 25 files, 8.11 MiB raw, 4.15 MiB with server gzip compression.

## Startup to readiness (median [IQR] (min–max) ms)

| demo / theme | react warm | flutter warm |
| --- | --- | --- |
| glass-select-search|dark | 88.0 [9.4] (87.0–105.8) | 123.2 [9.5] (107.1–126.2) |
| glass-tab-bar-lens|dark | 92.9 [10.5] (87.8–108.7) | 139.1 [19.4] (103.9–142.7) |
| glass-carousel-basic|light | 105.5 [1.2] (103.6–105.9) | 127.9 [11.0] (122.7–144.8) |
| glass-tab-bar-lens|light | 109.6 [13.4] (87.0–113.9) | 127.4 [6.3] (126.4–139.0) |
| glass-carousel-vertical|light | 105.8 [1.6] (105.1–108.3) | 144.3 [11.4] (121.9–144.7) |
| glass-tabs-vertical|light | 88.6 [10.9] (86.2–108.0) | 108.3 [12.2] (103.4–127.7) |
| glass-tab-bar-basic|dark | 109.4 [9.2] (108.0–126.4) | 128.2 [14.6] (104.6–133.8) |
| glass-tab-bar-basic|light | 107.7 [10.6] (88.3–109.4) | 127.7 [11.8] (104.4–128.1) |
| glass-carousel-vertical|dark | 105.9 [2.0] (105.8–109.7) | 144.3 [0.1] (144.2–144.4) |
| glass-carousel-basic|dark | 107.5 [1.5] (107.0–110.0) | 144.4 [9.1] (126.8–144.9) |
| glass-select-search|light | 88.1 [1.7] (87.7–91.0) | 124.9 [0.9] (123.1–124.9) |
| glass-tabs-vertical|dark | 108.6 [5.7] (106.1–117.6) | 126.2 [12.7] (105.5–130.9) |

## Initial mount milestone (median ms; distinct from final readiness)

| demo / theme | react warm | flutter warm |
| --- | --- | --- |
| glass-select-search|dark | 20.3 | 73.2 |
| glass-tab-bar-lens|dark | 25.4 | 72.4 |
| glass-carousel-basic|light | 22.2 | 61.2 |
| glass-tab-bar-lens|light | 20.4 | 76.4 |
| glass-carousel-vertical|light | 24.9 | 77.7 |
| glass-tabs-vertical|light | 24.7 | 58.3 |
| glass-tab-bar-basic|dark | 26.1 | 78.2 |
| glass-tab-bar-basic|light | 41.0 | 77.7 |
| glass-carousel-vertical|dark | 26.4 | 77.7 |
| glass-carousel-basic|dark | 26.7 | 77.7 |
| glass-select-search|light | 21.0 | 74.9 |
| glass-tabs-vertical|dark | 41.9 | 76.2 |

## Across-repetition variance (p95 / IQR) for key costs

| demo / theme | platform | startup cold p95 ms | startup warm p95 ms | interaction Task p95 ms | interaction Task IQR ms | interaction Script p95 ms | interaction Script IQR ms | passive Task p95 ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | — | 104.0 | 339.3 ms | 44.0 ms | 137.7 ms | 13.1 ms | 22.6 ms |
| glass-select-search|dark | flutter | — | 125.9 | 204.7 ms | 17.5 ms | 154.7 ms | 19.5 ms | 21.0 ms |
| glass-tab-bar-lens|dark | react | — | 107.1 | 243.7 ms | 69.1 ms | 129.6 ms | 37.2 ms | 23.9 ms |
| glass-tab-bar-lens|dark | flutter | — | 142.4 | 155.4 ms | 36.2 ms | 132.5 ms | 31.9 ms | 18.5 ms |
| glass-carousel-basic|light | react | — | 105.9 | 235.9 ms | 60.5 ms | 87.8 ms | 24.0 ms | 136.3 ms |
| glass-carousel-basic|light | flutter | — | 143.1 | 115.7 ms | 28.3 ms | 86.0 ms | 21.2 ms | 20.7 ms |
| glass-tab-bar-lens|light | react | — | 113.5 | 245.7 ms | 69.7 ms | 126.5 ms | 35.5 ms | 23.5 ms |
| glass-tab-bar-lens|light | flutter | — | 137.9 | 136.5 ms | 20.3 ms | 112.6 ms | 16.4 ms | 19.0 ms |
| glass-carousel-vertical|light | react | — | 108.0 | 283.0 ms | 92.0 ms | 123.1 ms | 42.4 ms | 196.0 ms |
| glass-carousel-vertical|light | flutter | — | 144.7 | 114.7 ms | 31.6 ms | 84.6 ms | 23.2 ms | 21.1 ms |
| glass-tabs-vertical|light | react | — | 106.0 | 160.8 ms | 18.7 ms | 102.6 ms | 8.9 ms | 22.1 ms |
| glass-tabs-vertical|light | flutter | — | 125.8 | 103.3 ms | 25.0 ms | 83.0 ms | 19.9 ms | 17.8 ms |
| glass-tab-bar-basic|dark | react | — | 124.7 | 261.7 ms | 28.4 ms | 133.5 ms | 15.1 ms | 20.7 ms |
| glass-tab-bar-basic|dark | flutter | — | 133.2 | 150.2 ms | 9.2 ms | 122.6 ms | 8.8 ms | 19.3 ms |
| glass-tab-bar-basic|light | react | — | 109.2 | 250.3 ms | 82.9 ms | 127.8 ms | 44.1 ms | 22.4 ms |
| glass-tab-bar-basic|light | flutter | — | 128.0 | 162.0 ms | 3.6 ms | 134.2 ms | 3.5 ms | 21.6 ms |
| glass-carousel-vertical|dark | react | — | 109.3 | 275.4 ms | 30.3 ms | 117.9 ms | 13.0 ms | 218.1 ms |
| glass-carousel-vertical|dark | flutter | — | 144.4 | 121.5 ms | 8.8 ms | 90.9 ms | 7.5 ms | 21.4 ms |
| glass-carousel-basic|dark | react | — | 109.8 | 272.6 ms | 19.3 ms | 107.4 ms | 10.7 ms | 180.7 ms |
| glass-carousel-basic|dark | flutter | — | 144.9 | 114.0 ms | 3.6 ms | 83.9 ms | 3.1 ms | 19.5 ms |
| glass-select-search|light | react | — | 90.7 | 372.1 ms | 56.7 ms | 159.7 ms | 26.8 ms | 21.4 ms |
| glass-select-search|light | flutter | — | 124.9 | 193.3 ms | 6.1 ms | 147.7 ms | 7.2 ms | 25.4 ms |
| glass-tabs-vertical|dark | react | — | 116.7 | 172.1 ms | 42.8 ms | 111.1 ms | 26.8 ms | 23.3 ms |
| glass-tabs-vertical|dark | flutter | — | 130.4 | 124.0 ms | 23.1 ms | 98.4 ms | 21.1 ms | 18.6 ms |

## Passive frames and idle renderer work (median across repetitions; no pointer input)

Raw `>16.67 ms` fires on healthy 60 Hz rAF jitter (16.7–16.8 ms); `>20 ms`, `>33.33 ms`, and `>50 ms` provide nominal jitter tolerance.

| demo / theme | platform | frames | p50 ms | p95 ms | p99 ms | >16.67 | >20 | >33.33 | >50 | rAF/s | Task ms/s | Script ms/s | Layout ms/s | Recalc ms/s |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | 90 | 16.7 | 16.7 | 16.7 | 12 | 0 | 0 | 0 | 60.0 | 10.5 | 3.2 | 0.0 | 0.0 |
| glass-select-search|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 11.0 | 2.4 | 0.0 | 0.0 |
| glass-tab-bar-lens|dark | react | 90 | 16.7 | 16.7 | 16.7 | 18 | 0 | 0 | 0 | 60.0 | 14.9 | 4.6 | 0.0 | 0.0 |
| glass-tab-bar-lens|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 13 | 0 | 0 | 0 | 60.0 | 5.2 | 1.1 | 0.0 | 0.0 |
| glass-carousel-basic|light | react | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 40.6 | 27.5 | 0.1 | 1.6 |
| glass-carousel-basic|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 11.6 | 2.5 | 0.0 | 0.0 |
| glass-tab-bar-lens|light | react | 90 | 16.7 | 16.7 | 16.7 | 13 | 0 | 0 | 0 | 60.0 | 14.4 | 3.6 | 0.0 | 0.0 |
| glass-tab-bar-lens|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 11.8 | 2.6 | 0.0 | 0.0 |
| glass-carousel-vertical|light | react | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 110.2 | 81.3 | 0.2 | 2.8 |
| glass-carousel-vertical|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 19 | 0 | 0 | 0 | 60.0 | 11.2 | 2.4 | 0.0 | 0.0 |
| glass-tabs-vertical|light | react | 90 | 16.7 | 16.7 | 16.7 | 13 | 0 | 0 | 0 | 60.0 | 10.9 | 2.9 | 0.0 | 0.0 |
| glass-tabs-vertical|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 10.1 | 2.3 | 0.0 | 0.0 |
| glass-tab-bar-basic|dark | react | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 13.7 | 3.5 | 0.0 | 0.0 |
| glass-tab-bar-basic|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 17 | 0 | 0 | 0 | 60.0 | 11.1 | 2.5 | 0.0 | 0.0 |
| glass-tab-bar-basic|light | react | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 12.0 | 3.2 | 0.0 | 0.0 |
| glass-tab-bar-basic|light | flutter | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 14.0 | 3.1 | 0.0 | 0.0 |
| glass-carousel-vertical|dark | react | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 127.8 | 89.2 | 0.2 | 5.2 |
| glass-carousel-vertical|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 17 | 0 | 0 | 0 | 60.0 | 13.0 | 2.9 | 0.0 | 0.0 |
| glass-carousel-basic|dark | react | 90 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 119.3 | 75.4 | 0.3 | 5.3 |
| glass-carousel-basic|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 13 | 0 | 0 | 0 | 60.0 | 12.1 | 2.7 | 0.0 | 0.0 |
| glass-select-search|light | react | 90 | 16.7 | 16.7 | 16.7 | 12 | 0 | 0 | 0 | 60.0 | 11.4 | 3.0 | 0.0 | 0.0 |
| glass-select-search|light | flutter | 91 | 16.7 | 16.7 | 16.7 | 15 | 0 | 0 | 0 | 60.0 | 14.2 | 3.0 | 0.0 | 0.0 |
| glass-tabs-vertical|dark | react | 91 | 16.7 | 16.7 | 16.7 | 16 | 0 | 0 | 0 | 60.0 | 12.4 | 3.4 | 0.0 | 0.0 |
| glass-tabs-vertical|dark | flutter | 90 | 16.7 | 16.7 | 16.7 | 14 | 0 | 0 | 0 | 60.0 | 11.9 | 2.2 | 0.0 | 0.0 |

## Matched real pointer interaction: frame pacing and CDP main-thread deltas (median)

| demo / theme | platform | recipe | p50 ms | p95 ms | p99 ms | >16.67 | >20 | >33.33 | >50 | Task ms | Script ms | Layout ms | Recalc ms | JS heap Δ | DOM Nodes Δ | Documents Δ |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | select-search-popover | 16.7 | 16.7 | 18.7 | 24 | 1 | 1 | 0 | 295.0 ms | 116.9 ms | 21.1 ms | 91.0 ms | 1.29 MiB | 82 | 0 |
| glass-select-search|dark | flutter | select-search-popover | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 177.9 ms | 137.6 ms | 5.3 ms | 1.6 ms | 6.14 MiB | 14 | 0 |
| glass-tab-bar-lens|dark | react | tab-bar-lens-clicks | 16.7 | 16.7 | 18.8 | 22 | 1 | 1 | 0 | 192.5 ms | 101.6 ms | 6.1 ms | 14.4 ms | 858.4 KiB | 114 | 14 |
| glass-tab-bar-lens|dark | flutter | tab-bar-lens-clicks | 16.7 | 16.7 | 16.7 | 20 | 0 | 0 | 0 | 111.4 ms | 93.0 ms | 0.0 ms | 0.1 ms | 5.12 MiB | 0 | 0 |
| glass-carousel-basic|light | react | carousel-horizontal-drag | 16.7 | 16.7 | 16.7 | 20 | 0 | 0 | 0 | 188.9 ms | 69.2 ms | 2.7 ms | 53.9 ms | -569.8 KiB | 0 | 0 |
| glass-carousel-basic|light | flutter | carousel-horizontal-drag | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 109.4 ms | 79.1 ms | 0.0 ms | 0.0 ms | 707.6 KiB | 0 | 0 |
| glass-tab-bar-lens|light | react | tab-bar-lens-clicks | 16.7 | 16.7 | 18.8 | 21 | 1 | 0 | 0 | 218.0 ms | 110.5 ms | 6.8 ms | 17.8 ms | 778.1 KiB | 114 | 14 |
| glass-tab-bar-lens|light | flutter | tab-bar-lens-clicks | 16.7 | 16.7 | 16.7 | 23 | 0 | 0 | 0 | 126.0 ms | 104.4 ms | 0.0 ms | 0.1 ms | 1.20 MiB | 0 | 0 |
| glass-carousel-vertical|light | react | carousel-vertical-drag | 16.7 | 16.7 | 16.7 | 20 | 0 | 0 | 0 | 246.8 ms | 105.7 ms | 0.0 ms | 61.2 ms | 74.4 KiB | 0 | 0 |
| glass-carousel-vertical|light | flutter | carousel-vertical-drag | 16.7 | 16.7 | 16.7 | 21 | 0 | 0 | 0 | 82.0 ms | 58.6 ms | 0.0 ms | 0.0 ms | 874.2 KiB | 0 | 0 |
| glass-tabs-vertical|light | react | tabs-vertical-clicks | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 159.2 ms | 94.7 ms | 0.9 ms | 2.1 ms | 1.81 MiB | 102 | 16 |
| glass-tabs-vertical|light | flutter | tabs-vertical-clicks | 16.7 | 16.7 | 16.7 | 23 | 0 | 0 | 0 | 95.2 ms | 76.8 ms | 0.0 ms | 0.1 ms | 6.22 MiB | 0 | 0 |
| glass-tab-bar-basic|dark | react | tab-bar-basic-clicks | 16.7 | 16.7 | 16.7 | 20 | 0 | 0 | 0 | 246.9 ms | 121.6 ms | 9.6 ms | 21.3 ms | 1.60 MiB | 118 | 16 |
| glass-tab-bar-basic|dark | flutter | tab-bar-basic-clicks | 16.7 | 16.7 | 16.7 | 21 | 0 | 0 | 0 | 144.7 ms | 117.6 ms | 0.0 ms | 0.1 ms | 3.19 MiB | 0 | 0 |
| glass-tab-bar-basic|light | react | tab-bar-basic-clicks | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 176.7 ms | 87.8 ms | 7.0 ms | 14.0 ms | 1.61 MiB | 118 | 16 |
| glass-tab-bar-basic|light | flutter | tab-bar-basic-clicks | 16.7 | 16.7 | 16.7 | 22 | 0 | 0 | 0 | 159.9 ms | 130.3 ms | 0.0 ms | 0.1 ms | 3.90 MiB | 0 | 0 |
| glass-carousel-vertical|dark | react | carousel-vertical-drag | 16.7 | 16.7 | 16.7 | 24 | 0 | 0 | 0 | 258.5 ms | 112.0 ms | 0.0 ms | 57.4 ms | 316.4 KiB | 0 | 0 |
| glass-carousel-vertical|dark | flutter | carousel-vertical-drag | 16.7 | 16.7 | 16.7 | 19 | 0 | 0 | 0 | 113.8 ms | 82.8 ms | 0.0 ms | 0.0 ms | 859.8 KiB | 0 | 0 |
| glass-carousel-basic|dark | react | carousel-horizontal-drag | 16.7 | 16.7 | 16.7 | 25 | 0 | 0 | 0 | 267.5 ms | 105.9 ms | 3.0 ms | 66.7 ms | -532.7 KiB | 0 | 0 |
| glass-carousel-basic|dark | flutter | carousel-horizontal-drag | 16.7 | 16.7 | 16.7 | 23 | 0 | 0 | 0 | 112.0 ms | 81.0 ms | 0.0 ms | 0.0 ms | 759.0 KiB | 0 | 0 |
| glass-select-search|light | react | select-search-popover | 16.7 | 16.7 | 19.0 | 22 | 1 | 1 | 0 | 365.5 ms | 150.4 ms | 24.9 ms | 99.2 ms | -446.2 KiB | -485 | -3 |
| glass-select-search|light | flutter | select-search-popover | 16.7 | 16.7 | 16.7 | 23 | 0 | 0 | 0 | 192.4 ms | 143.1 ms | 5.7 ms | 1.6 ms | 6.65 MiB | 14 | 0 |
| glass-tabs-vertical|dark | react | tabs-vertical-clicks | 16.7 | 16.7 | 16.7 | 20 | 0 | 0 | 0 | 158.4 ms | 106.1 ms | 1.0 ms | 2.0 ms | 1.71 MiB | 102 | 16 |
| glass-tabs-vertical|dark | flutter | tabs-vertical-clicks | 16.7 | 16.7 | 16.7 | 21 | 0 | 0 | 0 | 100.2 ms | 81.4 ms | 0.0 ms | 0.1 ms | 5.66 MiB | 0 | 0 |

## Browser-root CDP process CPU deltas (median ms; includes workers & GPU process)

Aggregates all matched Chromium processes via `SystemInfo.getProcessInfo` (not per-widget attribution; started/exited PIDs excluded).

| demo / theme | platform | passive total ms | passive renderer ms | passive gpu ms | passive browser ms | interaction total ms | interaction renderer ms | interaction gpu ms | interaction browser ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | 44.9 | 27.7 | 15.8 | 1.3 | 619.2 | 348.8 | 259.3 | 11.1 |
| glass-select-search|dark | flutter | 64.8 | 47.3 | 15.2 | 2.3 | 660.1 | 481.1 | 171.4 | 7.3 |
| glass-tab-bar-lens|dark | react | 60.2 | 37.4 | 21.0 | 1.6 | 596.5 | 236.7 | 348.3 | 11.5 |
| glass-tab-bar-lens|dark | flutter | 31.3 | 24.1 | 7.7 | 1.2 | 559.8 | 396.7 | 154.8 | 6.9 |
| glass-carousel-basic|light | react | 220.7 | 83.6 | 135.5 | 1.6 | 507.4 | 232.2 | 257.3 | 17.4 |
| glass-carousel-basic|light | flutter | 66.2 | 48.2 | 16.1 | 1.7 | 519.6 | 391.5 | 109.9 | 17.7 |
| glass-tab-bar-lens|light | react | 57.7 | 37.1 | 18.5 | 1.1 | 662.9 | 273.0 | 372.5 | 17.0 |
| glass-tab-bar-lens|light | flutter | 67.2 | 48.9 | 15.8 | 1.4 | 602.0 | 445.0 | 147.2 | 7.4 |
| glass-carousel-vertical|light | react | 509.8 | 199.5 | 308.0 | 2.3 | 726.6 | 312.7 | 390.7 | 22.1 |
| glass-carousel-vertical|light | flutter | 59.4 | 43.7 | 13.5 | 2.2 | 347.5 | 257.5 | 75.6 | 14.4 |
| glass-tabs-vertical|light | react | 43.3 | 28.2 | 13.7 | 1.4 | 417.9 | 188.6 | 220.6 | 8.5 |
| glass-tabs-vertical|light | flutter | 57.7 | 42.0 | 14.6 | 1.1 | 502.6 | 354.4 | 142.6 | 5.5 |
| glass-tab-bar-basic|dark | react | 55.0 | 36.0 | 17.2 | 1.7 | 718.8 | 316.4 | 383.1 | 19.1 |
| glass-tab-bar-basic|dark | flutter | 57.5 | 42.1 | 14.0 | 1.5 | 646.2 | 466.8 | 171.8 | 6.5 |
| glass-tab-bar-basic|light | react | 55.7 | 32.5 | 19.9 | 2.7 | 567.6 | 234.2 | 319.1 | 14.0 |
| glass-tab-bar-basic|light | flutter | 76.2 | 54.7 | 18.4 | 2.8 | 691.9 | 513.7 | 175.3 | 6.8 |
| glass-carousel-vertical|dark | react | 621.8 | 251.3 | 366.6 | 3.8 | 747.9 | 326.7 | 398.8 | 22.4 |
| glass-carousel-vertical|dark | flutter | 71.7 | 52.7 | 16.8 | 2.8 | 476.9 | 355.7 | 103.3 | 18.2 |
| glass-carousel-basic|dark | react | 602.3 | 244.9 | 353.2 | 3.9 | 735.4 | 331.2 | 380.3 | 23.3 |
| glass-carousel-basic|dark | flutter | 71.4 | 50.8 | 17.3 | 3.0 | 530.5 | 400.2 | 113.3 | 17.9 |
| glass-select-search|light | react | 48.5 | 30.1 | 15.9 | 2.2 | 782.2 | 445.5 | 321.1 | 15.4 |
| glass-select-search|light | flutter | 80.4 | 57.5 | 20.5 | 2.7 | 733.8 | 530.1 | 199.4 | 8.1 |
| glass-tabs-vertical|dark | react | 52.4 | 33.8 | 16.2 | 2.3 | 470.0 | 209.4 | 252.6 | 8.0 |
| glass-tabs-vertical|dark | flutter | 65.8 | 47.9 | 15.9 | 2.4 | 455.0 | 315.3 | 134.1 | 5.6 |

## Passive CDP deltas (median): DOM + JS heap

| demo / theme | platform | Task ms | Script ms | Layout ms | Recalc ms | JS heap used Δ | JS heap total Δ | Nodes Δ | Documents Δ | LayoutCount Δ | RecalcStyleCount Δ |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | 15.7 ms | 4.8 ms | 0.0 ms | 0.0 ms | 41.1 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|dark | flutter | 16.6 ms | 3.6 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|dark | react | 22.4 ms | 6.9 ms | 0.0 ms | 0.0 ms | 40.1 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|dark | flutter | 7.8 ms | 1.7 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-basic|light | react | 61.0 ms | 41.3 ms | 0.2 ms | 2.4 ms | 565.2 KiB | 1.75 MiB | 12 | 2 | 4 | 41 |
| glass-carousel-basic|light | flutter | 17.4 ms | 3.8 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|light | react | 21.6 ms | 5.5 ms | 0.0 ms | 0.0 ms | 41.1 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-lens|light | flutter | 17.7 ms | 3.9 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-vertical|light | react | 165.4 ms | 122.0 ms | 0.3 ms | 4.3 ms | 1.75 MiB | 256.0 KiB | 33 | 6 | 4 | 77 |
| glass-carousel-vertical|light | flutter | 16.8 ms | 3.6 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|light | react | 16.3 ms | 4.4 ms | 0.0 ms | 0.0 ms | 43.8 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|light | flutter | 15.2 ms | 3.5 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|dark | react | 20.6 ms | 5.3 ms | 0.0 ms | 0.0 ms | 101.4 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|dark | flutter | 16.7 ms | 3.7 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|light | react | 18.1 ms | 4.8 ms | 0.0 ms | 0.0 ms | 102.7 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tab-bar-basic|light | flutter | 21.0 ms | 4.7 ms | 0.0 ms | 0.0 ms | 76.8 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-vertical|dark | react | 192.0 ms | 134.0 ms | 0.3 ms | 7.8 ms | 1.77 MiB | 0 B | 33 | 6 | 4 | 77 |
| glass-carousel-vertical|dark | flutter | 19.6 ms | 4.3 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-carousel-basic|dark | react | 179.4 ms | 113.2 ms | 0.5 ms | 8.0 ms | 573.8 KiB | 1.50 MiB | 12 | 2 | 4 | 41 |
| glass-carousel-basic|dark | flutter | 18.2 ms | 4.1 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|light | react | 17.1 ms | 4.5 ms | 0.0 ms | 0.0 ms | 41.1 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-select-search|light | flutter | 21.3 ms | 4.4 ms | 0.0 ms | 0.0 ms | 76.9 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|dark | react | 18.6 ms | 5.1 ms | 0.0 ms | 0.0 ms | 43.9 KiB | 0 B | 0 | 0 | 0 | 0 |
| glass-tabs-vertical|dark | flutter | 18.4 ms | 3.3 ms | 0.0 ms | 0.0 ms | 76.2 KiB | 0 B | 0 | 0 | 0 | 0 |

## Network load per navigation (median across cold+warm samples of that platform)

| demo / theme | platform | mode | requests | transfer | encoded body | decoded body | cache hits |
| --- | --- | --- | --- | --- | --- | --- | --- |
| glass-select-search|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-select-search|dark | flutter | warm | 18 | 0 B | 3.96 MiB | 7.92 MiB | 18 |
| glass-tab-bar-lens|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-lens|dark | flutter | warm | 18 | 0 B | 3.98 MiB | 7.94 MiB | 18 |
| glass-carousel-basic|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-basic|light | flutter | warm | 17 | 0 B | 3.91 MiB | 7.87 MiB | 17 |
| glass-tab-bar-lens|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-lens|light | flutter | warm | 18 | 0 B | 3.98 MiB | 7.94 MiB | 18 |
| glass-carousel-vertical|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-vertical|light | flutter | warm | 17 | 0 B | 3.91 MiB | 7.87 MiB | 17 |
| glass-tabs-vertical|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tabs-vertical|light | flutter | warm | 19 | 0 B | 4.00 MiB | 7.96 MiB | 19 |
| glass-tab-bar-basic|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-basic|dark | flutter | warm | 17 | 0 B | 3.94 MiB | 7.90 MiB | 17 |
| glass-tab-bar-basic|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tab-bar-basic|light | flutter | warm | 17 | 0 B | 3.94 MiB | 7.90 MiB | 17 |
| glass-carousel-vertical|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-vertical|dark | flutter | warm | 17 | 0 B | 3.91 MiB | 7.87 MiB | 17 |
| glass-carousel-basic|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-carousel-basic|dark | flutter | warm | 17 | 0 B | 3.91 MiB | 7.87 MiB | 17 |
| glass-select-search|light | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-select-search|light | flutter | warm | 18 | 0 B | 3.96 MiB | 7.92 MiB | 18 |
| glass-tabs-vertical|dark | react | warm | 4 | 0 B | 571.5 KiB | 1.44 MiB | 4 |
| glass-tabs-vertical|dark | flutter | warm | 19 | 0 B | 4.00 MiB | 7.96 MiB | 19 |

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
