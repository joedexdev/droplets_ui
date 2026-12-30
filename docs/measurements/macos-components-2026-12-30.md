# macOS native component measurements · 2026-12-30

Final native Flutter **profile** measurements of the six component demos on Apple Silicon (Impeller Metal), comparing the frozen PUBLIC commit `d5d261a53c41dc7c16d125e08ab7fe2375349912` (**quiet run**, `contentionSuspected: false`) against the earlier pre-freeze baseline `5593e3bc94b3a85a223ed1ff07c052c07555662a` (**contended run**, `contentionSuspected: true`). Both bundles were built from immutable `git archive` snapshots with a snapshot-only temporary bundle ID rename (`com.example.dropletsUiBenchMac`).

> **Scope & rejected run:** An earlier partial interrupted macOS run was rejected and archived at PRIVATE `build/fidelity-05/rejected-interrupted-macos.json`; it is excluded from all tables below. A post-freeze font fix touched Gallery assets only and did not change this benchmark fixture. No widget tests are claimed as native hardware acceptance, no Android / `adb` commands were used, and no equivalence is claimed with React desktop Chromium rAF/CDP/JS-heap measurements.

## Environment, provenance, and host load context

- **Host:** MacBook Air (`Mac17,3`), **Apple M5** (10 cores: 4 Super + 6 Efficiency, 10 logical CPUs), **16 GB** RAM, `arm64`.
- **GPU / backend:** **Apple M5** 8-core GPU, **Metal 4**, Flutter **Impeller (MetalSDF)** (verified from stderr on both runs: `Using the Impeller rendering backend (MetalSDF).`).
- **OS / toolchain:** macOS **27.3** (`26C62`), Xcode **27.3** (`27C47`), **Flutter 3.50.4** (stable) / **Dart 3.14.4** / engine `6aa67838bbe1e919781ec2a6ce134be17d726f7e` (revision `9cd60c2018`).
- **Display (CoreGraphics, both runs):** `1470×956` logical, `2940×1912` backing pixels, **2.0 DPR**, **60.0 Hz** (Built-in Liquid Retina panel `2560×1664`).
- **App viewport (reported by `START`, both runs):** `800×600` logical, `1600×1200` physical, **2.0 DPR**, **60.0 Hz** (no zero-size metadata caveat).
- **Budget / tolerance:** **16.667 ms** nominal from 60.0 Hz; tolerance **+0.5 ms** → **17.167 ms**. Over-budget = `buildDuration` or `rasterDuration` exceeding the limit.
- **Bundle / lifecycle:** dedicated temporary bundle ID `com.example.dropletsUiBenchMac` (snapshot `macos/Runner/Configs/AppInfo.xcconfig` only), ad-hoc signed universal Mach-O (`x86_64 arm64`), `67.6 MB`, light theme, `DropletQuality.reference`. Closed cleanly after each run (`exitCode: 0`, `appClosedAfterRun: true`, zero leftover process); user apps, display, volume, and security settings untouched.
- **Harness & collector:** reused [component_phone_benchmark.dart](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/pkg/droplets_ui/example/lib/component_phone_benchmark.dart) with [component_macos_profile.py](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/pkg/droplets_ui/example/tool/component_macos_profile.py) (`ce41755f47ef1afd7d6a4642bab4dfaf8e53339887962931a644ceb55e213aa0`); unit tests [component_macos_profile_test.py](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/pkg/droplets_ui/example/tool/component_macos_profile_test.py) (`7/7` passing). The frozen snapshot includes the +17-line benchmark layout fix (`component_phone_benchmark.dart` SHA-256 `5d5b4d19…de86`).
- **Schedule (both runs):** **54** measured windows = 27 component/state pairs × 2 rotated rounds (`round 0` unrotated, `round 1` shifted by 11 entries). Window durations match the phone fixture: idle `1.2 s`, rebuild/selection/pointer `1.6 s`, autoplay `2.4 s` after `0.9 s` warm-up, select open/query `1.7 s`, select selection `2.1 s`, `0.3 s` mount settle, `0.6 s` timing drain.

| Run | Public commit | Loadavg 1m / 5m / 15m (start → end) | `contentionSuspected` | Validity / errors / chunks | Total frames | Budget (tol.) misses | `ps` RSS med. (min–max MiB) | Dart RSS med. (MiB) |
| --- | --- | --- | --- | --- | ---: | ---: | ---: | ---: |
| **Baseline** | `5593e3bc94b3a85a223ed1ff07c052c07555662a` | `15.74 → 7.10` / `10.51 → 9.76` / `6.93 → 7.31` | **`true`** (concurrent captures/build/tests) | `ok: true`, `54/54`, `0`, `0` | 4,288 | 2 (2) | 69.8 (49.1–131.5) | 67.8 |
| **Final** | `d5d261a53c41dc7c16d125e08ab7fe2375349912` | `3.58 → 4.42` / `7.82 → 5.92` / `9.58 → 8.46` | **`false`** (quiet run) | `ok: true`, `54/54`, `0`, `0` | 4,290 | **0 (0)** | 179.8 (155.0–186.0) | 179.8 |

### Artifact hashes (sanitized JSONs git-ignored under `reference/results/macos-components-2026-12-30/`)

- **Final JSON:** `native-final-d5d261a5.json` (`119,318` bytes, `capturedAt: 2026-12-30T11:22:16.645553+00:00`, sanitization check `[]`)
  - `source-meta`: PRIVATE `build/macos-components-2026-12-30/source-meta-d5d261a5.json`
  - `benchmarkDartSha256`: `5d5b4d190df713a33e27870b73ead4e6a6225d7173db7f664c1004e64613de86`
  - `libraryTreeSha256`: `0a2b47a63c3b98a66b27e9d226920f4742a0490c4ff088d1a1768bc213fc2299`
  - `pubspecLockSha256`: `3ced10a68f17ca0e5a7270fa36c855ef4c376d7cb8fe0731ced2049dc4246f66`
  - `appBinarySha256` (`Contents/MacOS/droplets_ui_bench_mac`): `cc8ebe6937c87e66cb05715c4e2d906512595af1f7eaba1a823eec5228effcdf`
  - `appFrameworkSha256` (`Contents/Frameworks/App.framework/Versions/A/App`): `f33280691a243df0bf7d98817728e0c08cb1606d071e5a11e68e880751dfc52c`
- **Baseline JSON:** `native-baseline-5593e3bc.json` (`118,996` bytes, sanitization check `[]`)
  - `benchmarkDartSha256`: `9d05fca51c9cd35d266257c2f915d37d5057cbed3d2b508d0cb22d5400f90b30`
  - `libraryTreeSha256`: `abc0fea7a45078f056e02593dae66b61ff73cd1b96d6ce17bc832fb777e9c878`
  - `pubspecLockSha256`: `060a6decd1f7d786efa65bd74c2afe161bc98c757d0d9e693ee5ecd36635da2b`
  - `appBinarySha256` (`Contents/MacOS/droplets_ui_bench_mac`): `8ae06213add675d15a6d633fcaafb908639f1a51a8be5f871f084ff6e7d48a56`

Both JSONs passed `find_forbidden_keys_or_values` (zero PIDs, serial numbers, hardware UUIDs, UDIDs, or `/Users/` paths).

## Final measured results (`d5d261a5`, quiet run, 2 rotated rounds)

Directly measured values (medians of per-round percentiles across `round 0` and `round 1`). `Frames r0/r1` lists retained frames per rotated round; `Over budget (tol.)` sums missed frames (`build` or `raster` > `16.667` / `17.167 ms`). `RSS med. (MiB)` is **process RSS** from macOS `ps -o rss=` (not JS heap; GPU resident bytes not included).

| Component / state | Frames r0/r1 | UI p50/p95/p99 (ms) | Raster p50/p95/p99 (ms) | Total p50/p95/p99 (ms) | Over budget (tol.) | RSS med. (MiB) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `carousel-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 167.3 |
| `carousel-basic/rebuild` | 96/96 | 1.07/2.07/3.01 | 1.17/2.15/2.48 | 2.85/4.78/5.91 | 0 (0) | 170.0 |
| `carousel-basic/autoplay` | 144/144 | 0.63/1.00/1.15 | 2.14/2.65/3.22 | 3.45/4.32/4.83 | 0 (0) | 171.4 |
| `carousel-basic/selection` | 96/96 | 0.97/1.87/3.03 | 2.08/3.78/4.91 | 3.70/5.58/7.30 | 0 (0) | 172.1 |
| `carousel-basic/pointer` | 96/96 | 0.78/1.34/1.81 | 1.78/3.47/4.81 | 3.23/5.07/6.17 | 0 (0) | 175.8 |
| `carousel-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 176.9 |
| `carousel-vertical/rebuild` | 96/96 | 1.49/1.92/2.10 | 1.80/2.45/2.96 | 3.92/4.93/5.30 | 0 (0) | 177.9 |
| `carousel-vertical/autoplay` | 144/144 | 0.84/1.06/1.16 | 2.55/3.02/3.78 | 4.08/4.71/6.03 | 0 (0) | 178.6 |
| `carousel-vertical/selection` | 96/96 | 0.92/1.64/3.74 | 1.79/2.71/2.95 | 3.59/4.90/6.33 | 0 (0) | 178.3 |
| `carousel-vertical/pointer` | 96/96 | 1.33/2.08/2.40 | 2.23/3.25/4.90 | 4.30/5.51/8.15 | 0 (0) | 176.6 |
| `tab-bar-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 177.7 |
| `tab-bar-basic/rebuild` | 96/96 | 0.89/1.16/1.36 | 0.91/1.18/1.91 | 2.48/3.04/3.36 | 0 (0) | 179.7 |
| `tab-bar-basic/selection` | 86/96 | 0.61/0.94/1.41 | 1.01/1.91/2.47 | 2.25/3.57/99.98 | 0 (0) | 180.5 |
| `tab-bar-basic/pointer` | 96/96 | 0.57/0.86/1.51 | 1.05/2.29/3.48 | 2.27/3.64/4.88 | 0 (0) | 180.6 |
| `tab-bar-lens/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 179.9 |
| `tab-bar-lens/rebuild` | 96/96 | 1.12/1.58/1.70 | 1.03/1.39/1.58 | 2.79/3.65/4.37 | 0 (0) | 180.9 |
| `tab-bar-lens/selection` | 96/96 | 0.69/1.21/1.91 | 1.13/1.76/2.21 | 2.49/3.41/4.09 | 0 (0) | 180.8 |
| `tab-bar-lens/pointer` | 96/96 | 0.72/1.04/1.81 | 1.24/1.99/4.21 | 2.56/3.59/5.44 | 0 (0) | 180.4 |
| `tabs-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 180.1 |
| `tabs-vertical/rebuild` | 96/96 | 0.75/1.03/1.30 | 0.57/0.80/0.90 | 1.95/2.46/2.82 | 0 (0) | 179.3 |
| `tabs-vertical/selection` | 95/95 | 0.29/0.67/1.34 | 0.56/0.80/2.22 | 1.44/2.00/3.77 | 0 (0) | 179.1 |
| `tabs-vertical/pointer` | 96/96 | 0.33/0.71/1.05 | 0.56/0.74/0.81 | 1.47/1.96/2.24 | 0 (0) | 179.2 |
| `select-search/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 181.0 |
| `select-search/rebuild` | 96/96 | 0.11/0.16/0.24 | 0.14/0.21/0.49 | 0.82/0.95/1.24 | 0 (0) | 180.7 |
| `select-search/open` | 98/100 | 0.12/0.38/1.09 | 0.20/0.93/1.46 | 0.89/1.74/28.28 | 0 (0) | 184.3 |
| `select-search/query` | 102/102 | 0.21/0.66/1.13 | 0.25/0.35/0.67 | 1.05/2.13/2.44 | 0 (0) | 184.4 |
| `select-search/selection` | 126/126 | 0.27/0.90/1.96 | 0.39/1.38/1.83 | 1.31/3.15/4.26 | 0 (0) | 181.4 |

## Final (`d5d261a5`, quiet) vs baseline (`5593e3bc`, contended)

**Measured vs derived:** `base → final` values are directly measured per-run summary medians. `(Δ)` values are **derived cross-run differences (`final − baseline`, ms)** and are **not** causally attributed to code changes alone because the two runs had different host load regimes (`loadavg 15.74 → 7.10` contended vs `3.58 → 4.42` quiet), which affect Apple Silicon DVFS, P/E-core placement, and macOS VM memory compression.

| Component / state | UI p95 base → final (Δ) | Raster p95 base → final (Δ) | Total p95 base → final (Δ) | Misses (tol.) base → final | RSS MiB base → final |
| --- | ---: | ---: | ---: | ---: | ---: |
| `carousel-basic/idle` | — | — | — | 0 (0) → 0 (0) | 102.9 → 167.3 |
| `carousel-basic/rebuild` | 1.62 → 2.07 (+0.45) | 0.92 → 2.15 (+1.23) | 2.95 → 4.78 (+1.83) | 0 (0) → 0 (0) | 102.5 → 170.0 |
| `carousel-basic/autoplay` | 0.63 → 1.00 (+0.38) | 1.73 → 2.65 (+0.92) | 3.10 → 4.32 (+1.21) | 0 (0) → 0 (0) | 94.7 → 171.4 |
| `carousel-basic/selection` | 0.94 → 1.87 (+0.93) | 1.45 → 3.78 (+2.33) | 3.23 → 5.58 (+2.35) | 0 (0) → 0 (0) | 79.2 → 172.1 |
| `carousel-basic/pointer` | 0.61 → 1.34 (+0.73) | 1.37 → 3.47 (+2.10) | 3.67 → 5.07 (+1.39) | 0 (0) → 0 (0) | 85.9 → 175.8 |
| `carousel-vertical/idle` | — | — | — | 0 (0) → 0 (0) | 76.5 → 176.9 |
| `carousel-vertical/rebuild` | 1.03 → 1.92 (+0.89) | 0.91 → 2.45 (+1.54) | 2.66 → 4.93 (+2.27) | 0 (0) → 0 (0) | 77.3 → 177.9 |
| `carousel-vertical/autoplay` | 0.50 → 1.06 (+0.56) | 0.96 → 3.02 (+2.06) | 2.15 → 4.71 (+2.56) | 0 (0) → 0 (0) | 76.7 → 178.6 |
| `carousel-vertical/selection` | 1.63 → 1.64 (+0.00) | 2.70 → 2.71 (+0.01) | 5.12 → 4.90 (-0.22) | 1 (1) → 0 (0) | 76.4 → 178.3 |
| `carousel-vertical/pointer` | 0.83 → 2.08 (+1.25) | 1.02 → 3.25 (+2.24) | 2.50 → 5.51 (+3.01) | 0 (0) → 0 (0) | 78.4 → 176.6 |
| `tab-bar-basic/idle` | — | — | — | 0 (0) → 0 (0) | 76.5 → 177.7 |
| `tab-bar-basic/rebuild` | 0.55 → 1.16 (+0.61) | 0.45 → 1.18 (+0.73) | 3.12 → 3.04 (-0.08) | 0 (0) → 0 (0) | 73.2 → 179.7 |
| `tab-bar-basic/selection` | 0.52 → 0.94 (+0.41) | 0.81 → 1.91 (+1.10) | 2.55 → 3.57 (+1.02) | 0 (0) → 0 (0) | 74.7 → 180.5 |
| `tab-bar-basic/pointer` | 0.78 → 0.86 (+0.08) | 1.03 → 2.29 (+1.27) | 2.30 → 3.64 (+1.34) | 1 (1) → 0 (0) | 62.0 → 180.6 |
| `tab-bar-lens/idle` | — | — | — | 0 (0) → 0 (0) | 60.6 → 179.9 |
| `tab-bar-lens/rebuild` | 0.94 → 1.58 (+0.64) | 0.63 → 1.39 (+0.76) | 2.23 → 3.65 (+1.43) | 0 (0) → 0 (0) | 55.5 → 180.9 |
| `tab-bar-lens/selection` | 0.59 → 1.21 (+0.62) | 0.71 → 1.76 (+1.05) | 2.22 → 3.41 (+1.19) | 0 (0) → 0 (0) | 58.6 → 180.8 |
| `tab-bar-lens/pointer` | 0.54 → 1.04 (+0.50) | 0.79 → 1.99 (+1.19) | 3.79 → 3.59 (-0.20) | 0 (0) → 0 (0) | 63.3 → 180.4 |
| `tabs-vertical/idle` | — | — | — | 0 (0) → 0 (0) | 65.0 → 180.1 |
| `tabs-vertical/rebuild` | 0.74 → 1.03 (+0.29) | 0.55 → 0.80 (+0.26) | 1.99 → 2.46 (+0.47) | 0 (0) → 0 (0) | 65.0 → 179.3 |
| `tabs-vertical/selection` | 0.57 → 0.67 (+0.10) | 0.53 → 0.80 (+0.27) | 2.29 → 2.00 (-0.30) | 0 (0) → 0 (0) | 65.8 → 179.1 |
| `tabs-vertical/pointer` | 0.50 → 0.71 (+0.21) | 0.52 → 0.74 (+0.22) | 1.65 → 1.96 (+0.31) | 0 (0) → 0 (0) | 59.9 → 179.2 |
| `select-search/idle` | — | — | — | 0 (0) → 0 (0) | 59.8 → 181.0 |
| `select-search/rebuild` | 0.45 → 0.16 (-0.29) | 0.44 → 0.21 (-0.23) | 1.65 → 0.95 (-0.70) | 0 (0) → 0 (0) | 58.9 → 180.7 |
| `select-search/open` | 1.04 → 0.38 (-0.66) | 1.23 → 0.93 (-0.30) | 4.11 → 1.74 (-2.37) | 0 (0) → 0 (0) | 71.5 → 184.3 |
| `select-search/query` | 0.91 → 0.66 (-0.25) | 0.53 → 0.35 (-0.18) | 2.00 → 2.13 (+0.13) | 0 (0) → 0 (0) | 76.0 → 184.4 |
| `select-search/selection` | 0.65 → 0.90 (+0.26) | 0.90 → 1.38 (+0.49) | 2.39 → 3.15 (+0.76) | 0 (0) → 0 (0) | 76.9 → 181.4 |

## Key findings, outliers, and limits

- **Zero build/raster budget misses in final:** across **54/54** windows (`4,290` frames) on `d5d261a5`, `missedBudgetTotal = 0` and `missedToleranceTotal = 0` (vs `2 (2)` in the contended baseline).
- **Quiet idle & verified actions:** all 6 `idle` states produced **0** frames and **0** host builds in both rounds (`1.2 s` windows); action-audit check reported `[]` anomalies across all 54 trials (every `rebuild`, `selection`, `pointer`, `open`, `query`, and select-row interaction fired as designed).
- **Active p50/p95 ranges (21 states, final):** UI p50 `0.11–1.49 ms` / p95 `0.16–2.08 ms`; raster p50 `0.14–2.55 ms` / p95 `0.21–3.78 ms`; total p50 `0.82–4.30 ms` / p95 `0.95–5.58 ms`.
- **Two scheduling-only `totalMax > 17.167 ms` outliers (both round 0 of final; build & raster stayed far under budget):**
  - `tab-bar-basic/selection` round 0: `totalMax = 196.49 ms` (`86` frames; `buildMax = 1.40 ms`, `rasterMax = 3.42 ms`). Round 1: `totalMax = 3.47 ms` (`96` frames).
  - `select-search/open` round 0: `totalMax = 54.71 ms` (`98` frames; `buildMax = 1.28 ms`, `rasterMax = 2.22 ms`). Round 1: `totalMax = 2.05 ms` (`100` frames).
- **Unattributed cross-run shifts (do not over-claim causality):**
  - `select-search/rebuild`, `open`, and `query` p95 improved in final (`open` total p95 `4.11 → 1.74 ms`, `rebuild` raster p95 `0.44 → 0.21 ms`).
  - `carousel-*` and `tab-bar-*` p95 shifted higher (`+0.22` to `+2.33 ms` raster p95, e.g., `carousel-basic/selection` `r0: 5.25 ms`, `r1: 2.30 ms`), while still remaining well below the `16.667 ms` budget.
  - Process RSS median was `179.8 MiB` (`155.0–186.0 MiB`, matching Dart `ProcessInfo.currentRss` `179.8 MiB`) vs `69.8 MiB` (`49.1–131.5 MiB`) under heavy contention in the baseline. Both runs share one process with macOS virtual memory paging/compression; RSS excludes GPU resident memory and is **not** per-component allocation attribution or JS heap.
- **No equivalence with React desktop baseline:** [wasm-components-2026-12-29.md](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/docs/measurements/wasm-components-2026-12-29.md) and [browser-final-2026-12-29.md](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/docs/measurements/browser-final-2026-12-29.md) report headless Chromium rAF, CDP process CPU, and JS heap at `680×520 @ 1x` — different metrics and viewports from native macOS `ui.FrameTiming` and process RSS at `800×600 @ 2x`.
- **Limits:** single Apple M5 host, light theme only, `1.2–2.4 s` windows (~86–144 frames per active window so p99 reflects 1–2 frames), two rotated rounds, synthetic `PointerDeviceKind.touch` events, and no true GPU execution timer or input-to-photon latency. Not a whole-platform acceptance claim.

## Reproduce

```sh
# 1. Immutable git archive snapshot (no worktree, dedicated temporary bundle id):
mkdir -p "$SNAP"
git -C "$PUB" archive d5d261a53c41dc7c16d125e08ab7fe2375349912 | tar -x -C "$SNAP"
# In "$SNAP/pkg/droplets_ui/example/macos/Runner/Configs/AppInfo.xcconfig" only:
#   PRODUCT_NAME = droplets_ui_bench_mac
#   PRODUCT_BUNDLE_IDENTIFIER = com.example.dropletsUiBenchMac

# 2. Build macOS profile bundle:
cd "$SNAP/pkg/droplets_ui/example"
flutter pub get --offline --enforce-lockfile
flutter build macos --profile --no-pub \
  -t lib/component_phone_benchmark.dart \
  --dart-define=COMPONENT_PHONE_ROUNDS=2

# 3. Collect 54-window run and render table:
python3 "$SNAP/pkg/droplets_ui/example/tool/component_macos_profile.py" \
  "$PUB/reference/results/macos-components-2026-12-30/native-final-d5d261a5.json" \
  --app build/macos/Build/Products/Profile/droplets_ui_bench_mac.app \
  --expected-bundle-id com.example.dropletsUiBenchMac \
  --source-meta "$PRIV/build/macos-components-2026-12-30/source-meta-d5d261a5.json" \
  --timeout 480
python3 "$SNAP/pkg/droplets_ui/example/tool/component_macos_profile.py" \
  --render-table "$PUB/reference/results/macos-components-2026-12-30/native-final-d5d261a5.json"
```
