# macOS native component measurements · 2026-12-30 (CONTENDED BASELINE)

> **Contention warning:** Host 1-minute loadavg was **15.74** at run start and **7.10** at run end on 10 logical CPUs (`context.contentionSuspected = true`, 5m `10.51 → 9.76`, 15m `6.93 → 7.31`). Concurrent static dark captures and runtime build/test work were active on the host during this run. All five `totalMax > 17.167 ms` outliers — including both budget/tolerance misses — occurred in **round 0** under the heavier load; **round 1** had **0** budget/tolerance misses and `totalMax ≤ 14.09 ms` across all 27 states. Treat this as a **contended pre-freeze baseline** of commit `5593e3bc94b3a85a223ed1ff07c052c07555662a` and coordinate a quiet post-freeze rerun on the final runtime commit.

Native Flutter **profile** measurements of the six component demos on an Apple Silicon Mac (Impeller Metal), built from an immutable `git archive` snapshot of PUBLIC baseline commit `5593e3bc94b3a85a223ed1ff07c052c07555662a` (excluding uncommitted working-tree runtime edits). No widget tests are used as native hardware acceptance. No Android / `adb` commands were run.

## Environment and provenance

- **Host:** MacBook Air (`Mac17,3`), **Apple M5** (10 cores: 4 Super + 6 Efficiency), **16 GB** RAM, `arm64`, 10 logical CPUs.
- **GPU / backend:** **Apple M5** 8-core GPU, **Metal 4**, Flutter **Impeller (MetalSDF)** (verified from app stderr: `Using the Impeller rendering backend (MetalSDF).`).
- **OS / toolchain:** macOS **27.3** (`26C62`), Xcode **27.3** (`27C47`), **Flutter 3.50.4** (stable) / **Dart 3.14.4** / engine `6aa67838bbe1e919781ec2a6ce134be17d726f7e` (revision `9cd60c2018`).
- **Main display (CoreGraphics):** `1470×956` logical, `2940×1912` backing pixels, **2.0 DPR**, **60.0 Hz** (Built-in Liquid Retina panel `2560×1664`).
- **App viewport (reported by `START`):** `800×600` logical, `1600×1200` physical, **2.0 DPR**, **60.0 Hz** (no zero-size startup metadata caveat).
- **Budget / tolerance:** **16.667 ms** nominal from 60.0 Hz; tolerance **+0.5 ms** → **17.167 ms**. Over-budget = `buildDuration` or `rasterDuration` exceeding the limit.
- **App bundle:** dedicated temporary bundle ID `com.example.dropletsUiBenchMac` (renamed only inside the snapshot `macos/Runner/Configs/AppInfo.xcconfig`), ad-hoc signed (`CODE_SIGN_IDENTITY = "-"`, no Team ID), universal Mach-O (`x86_64 arm64`), `67.6 MB`, light theme, `DropletQuality.reference`. Closed cleanly after run (`exitCode: 0`, `appClosedAfterRun: true`, zero leftover process); user apps, display, volume, and security settings untouched.
- **Harness & collector (reusable without editing runtime):**
  - Reused existing [component_phone_benchmark.dart](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/pkg/droplets_ui/example/lib/component_phone_benchmark.dart) unchanged (`9d05fca51c9cd35d266257c2f915d37d5057cbed3d2b508d0cb22d5400f90b30`); no `component_desktop_benchmark.dart` adaptation was needed.
  - Collector: [component_macos_profile.py](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/pkg/droplets_ui/example/tool/component_macos_profile.py) (`ce41755f47ef1afd7d6a4642bab4dfaf8e53339887962931a644ceb55e213aa0`); unit tests: [component_macos_profile_test.py](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/pkg/droplets_ui/example/tool/component_macos_profile_test.py) (`7/7` passing).
- **Source hashes (immutable `git archive 5593e3bc` snapshot):**
  - Public HEAD: `5593e3bc94b3a85a223ed1ff07c052c07555662a`
  - Library tree (`pkg/droplets_ui/lib`): `abc0fea7a45078f056e02593dae66b61ff73cd1b96d6ce17bc832fb777e9c878`
  - `example/pubspec.lock`: `060a6decd1f7d786efa65bd74c2afe161bc98c757d0d9e693ee5ecd36635da2b`
  - Built profile binary (`Contents/MacOS/droplets_ui_bench_mac`): `8ae06213add675d15a6d633fcaafb908639f1a51a8be5f871f084ff6e7d48a56`
- **Schedule:** **54** measured windows = 27 component/state pairs × 2 rotated rounds (`round 0` unrotated, `round 1` shifted by 11 entries). Window durations match the phone fixture: idle `1.2 s`, rebuild/selection/pointer `1.6 s`, autoplay `2.4 s` after `0.9 s` warm-up, select open/query `1.7 s`, select selection `2.1 s`, `0.3 s` mount settle, `0.6 s` timing drain.
- **Validity:** `ok: true`, `54/54` samples, `54/54` stages, `0` errors, `0` incomplete protocol chunks, `1` stderr line (Impeller Metal backend announcement).
- **Sanitized JSON:** `reference/results/macos-components-2026-12-30/native-baseline-5593e3bc.json` (git-ignored; verified free of PIDs, serial numbers, hardware UUIDs, UDIDs, and `/Users/` paths).

## Native Flutter profile results (2 rotated rounds, CONTENDED)

Values are medians of the per-round percentiles; `Frames r0/r1` lists retained frames per rotated round; `Over budget (tol.)` sums missed frames across both rounds, first against `16.667 ms` then against `17.167 ms`. `RSS med. (MiB)` is **process RSS** from macOS `ps -o rss=` (not JS heap; GPU resident bytes not included).

| Component / state | Frames r0/r1 | UI p50/p95/p99 (ms) | Raster p50/p95/p99 (ms) | Total p50/p95/p99 (ms) | Over budget (tol.) | RSS med. (MiB) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `carousel-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 102.9 |
| `carousel-basic/rebuild` | 95/96 | 0.67/1.62/3.31 | 0.67/0.92/2.18 | 1.98/2.95/18.07 | 0 (0) | 102.5 |
| `carousel-basic/autoplay` | 144/144 | 0.31/0.63/4.17 | 0.73/1.73/2.14 | 1.69/3.10/5.76 | 0 (0) | 94.7 |
| `carousel-basic/selection` | 96/96 | 0.34/0.94/4.66 | 0.68/1.45/2.14 | 1.77/3.23/6.49 | 0 (0) | 79.2 |
| `carousel-basic/pointer` | 96/96 | 0.34/0.61/1.03 | 0.74/1.37/1.89 | 1.73/3.67/6.71 | 0 (0) | 85.9 |
| `carousel-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 76.5 |
| `carousel-vertical/rebuild` | 96/96 | 0.64/1.03/5.29 | 0.71/0.91/1.07 | 1.96/2.66/7.30 | 0 (0) | 77.3 |
| `carousel-vertical/autoplay` | 144/144 | 0.30/0.50/0.71 | 0.75/0.96/1.92 | 1.69/2.15/3.89 | 0 (0) | 76.7 |
| `carousel-vertical/selection` | 96/96 | 0.47/1.63/2.83 | 0.74/2.70/10.17 | 1.85/5.12/12.15 | 1 (1) | 76.4 |
| `carousel-vertical/pointer` | 96/96 | 0.47/0.83/1.08 | 0.70/1.02/2.57 | 1.83/2.50/4.54 | 0 (0) | 78.4 |
| `tab-bar-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 76.5 |
| `tab-bar-basic/rebuild` | 96/96 | 0.35/0.55/2.09 | 0.37/0.45/0.58 | 1.34/3.12/7.75 | 0 (0) | 73.2 |
| `tab-bar-basic/selection` | 96/96 | 0.25/0.52/1.75 | 0.42/0.81/3.06 | 1.30/2.55/5.93 | 0 (0) | 74.7 |
| `tab-bar-basic/pointer` | 94/96 | 0.26/0.78/24.45 | 0.55/1.03/3.17 | 1.40/2.30/28.35 | 1 (1) | 62.0 |
| `tab-bar-lens/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 60.6 |
| `tab-bar-lens/rebuild` | 96/96 | 0.47/0.94/1.32 | 0.48/0.63/2.19 | 1.58/2.23/6.72 | 0 (0) | 55.5 |
| `tab-bar-lens/selection` | 95/96 | 0.30/0.59/0.77 | 0.47/0.71/1.30 | 1.39/2.22/13.59 | 0 (0) | 58.6 |
| `tab-bar-lens/pointer` | 96/96 | 0.32/0.54/0.84 | 0.53/0.79/1.65 | 1.46/3.79/9.05 | 0 (0) | 63.3 |
| `tabs-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 65.0 |
| `tabs-vertical/rebuild` | 96/96 | 0.50/0.74/0.98 | 0.42/0.55/1.05 | 1.56/1.99/2.87 | 0 (0) | 65.0 |
| `tabs-vertical/selection` | 95/95 | 0.22/0.57/3.00 | 0.38/0.53/1.63 | 1.24/2.29/8.53 | 0 (0) | 65.8 |
| `tabs-vertical/pointer` | 96/96 | 0.24/0.50/0.93 | 0.38/0.52/0.69 | 1.21/1.65/2.53 | 0 (0) | 59.9 |
| `select-search/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 59.8 |
| `select-search/rebuild` | 96/96 | 0.27/0.45/0.61 | 0.29/0.44/1.11 | 1.16/1.65/2.39 | 0 (0) | 58.9 |
| `select-search/open` | 90/100 | 0.31/1.04/3.43 | 0.44/1.23/3.58 | 1.43/4.11/87.84 | 0 (0) | 71.5 |
| `select-search/query` | 102/102 | 0.28/0.91/1.22 | 0.38/0.53/1.02 | 1.26/2.00/4.33 | 0 (0) | 76.0 |
| `select-search/selection` | 126/126 | 0.32/0.65/1.47 | 0.44/0.90/1.30 | 1.40/2.39/5.74 | 0 (0) | 76.9 |

## Key findings and action verification

- **Idle is quiet:** all 6 idle states produced **0** frames and **0** host rebuilds in both rounds (`1.2 s` windows).
- **All interactive drivers fired on macOS:** every `selection` trial dispatched `5` taps/ups; every `pointer` trial dispatched `3–4` drags (`24–32` moves); `select-search/open` dispatched `2` open taps + `2` outside-barrier close taps; `select-search/query` dispatched `7` IME query edits; `select-search/selection` dispatched `2` row taps; every `rebuild` trial ran `95–96` host builds.
- **Steady-state p50/p95 frame times:** across all 21 active component/state pairs, UI p50 was `0.22–0.67 ms` (p95 `0.45–1.63 ms`), raster p50 was `0.29–0.75 ms` (p95 `0.44–2.70 ms`), and total p50 was `1.16–1.98 ms` (p95 `1.65–5.12 ms`).
- **Round-0 contention outliers (2 budget/tolerance misses total, 0 in round 1):**
  - `carousel-vertical/selection` round 0: `1` miss (`rasterMax = 18.90 ms`, `totalMax = 20.66 ms`). Round 1: `0` misses (`rasterP95 = 0.77 ms`, `totalMax = 3.65 ms`).
  - `tab-bar-basic/pointer` round 0: `1` miss (`buildMax = 48.38 ms`, `totalMax = 54.03 ms`). Round 1: `0` misses (`buildMax = 0.53 ms`, `totalMax = 2.67 ms`).
  - Scheduling-only (`totalMax > 17.167 ms`, build/raster within budget) also occurred only in round 0: `carousel-basic/rebuild` (`33.05 ms`), `tab-bar-lens/selection` (`25.17 ms`), and `select-search/open` (`172.58 ms`).
- **Process RSS (not JS heap):** `ps` RSS median **71,472 KiB (69.8 MiB)**, range **50,304–134,608 KiB (49.1–131.5 MiB)**; Dart `ProcessInfo.currentRss` median **71,131,136 bytes (67.8 MiB)**, range **46,480–134,608 KiB**. Because all trials run in one shared process with macOS virtual memory compression/paging and accumulated caches, these are context snapshots rather than per-component allocation attribution. GPU resident memory is excluded.
- **No equivalence claim with React desktop baseline:** previously measured React desktop baselines (see [wasm-components-2026-12-29.md](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/docs/measurements/wasm-components-2026-12-29.md) and [browser-final-2026-12-29.md](file:///Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public/docs/measurements/browser-final-2026-12-29.md)) record browser `requestAnimationFrame` pacing, CDP process CPU, and JS heap in headless Chromium at `680×520 @ 1x`. Those are **different metrics and viewports** from native macOS `ui.FrameTiming` and process RSS at `800×600 @ 2x`; no equivalence or direct ratio is claimed.
- **Limits:** single Apple M5 machine, light theme only, `1.2–2.4 s` windows (~90–144 frames per active window, so p99 reflects 1–2 frames), two rotated rounds, host contention (`loadavg 15.74 → 7.10` with concurrent captures/build/test work), and no true GPU-thread execution timer or input-to-photon latency. Synthetic `PointerDeviceKind.touch` events are reused from the phone harness. Do not generalize these baseline numbers as a whole-platform acceptance claim.

## Reproduce (post-freeze rerun)

```sh
# 1. Immutable git archive snapshot (no worktree, no uncommitted edits):
mkdir -p "$SNAP"
git -C "$PUB" archive "$COMMIT" | tar -x -C "$SNAP"
# Rename PRODUCT_NAME -> droplets_ui_bench_mac and
# PRODUCT_BUNDLE_IDENTIFIER -> com.example.dropletsUiBenchMac in
# "$SNAP/pkg/droplets_ui/example/macos/Runner/Configs/AppInfo.xcconfig" only.

# 2. Build macOS profile bundle:
cd "$SNAP/pkg/droplets_ui/example"
flutter pub get --offline --enforce-lockfile
flutter build macos --profile --no-pub \
  -t lib/component_phone_benchmark.dart \
  --dart-define=COMPONENT_PHONE_ROUNDS=2

# 3. Run collector and print table:
python3 "$PUB/pkg/droplets_ui/example/tool/component_macos_profile.py" \
  "$OUT_JSON" \
  --app build/macos/Build/Products/Profile/droplets_ui_bench_mac.app \
  --expected-bundle-id com.example.dropletsUiBenchMac \
  --source-meta "$SOURCE_META_JSON"
python3 "$PUB/pkg/droplets_ui/example/tool/component_macos_profile.py" \
  --render-table "$OUT_JSON"

# 4. Unit tests:
cd "$PUB/pkg/droplets_ui/example"
PYTHONPATH=tool python3 -m unittest -v component_macos_profile_test
```
