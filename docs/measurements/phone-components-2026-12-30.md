# Phone popup cached-frost rerun · 2026-12-30

> Completes the missing physical-phone rerun for the published popup-only cached
> Gaussian frost change in PUBLIC runtime `23b54865209402bbcae9a783182c38be809f2aed`.
> Compared against the 2026-12-29 baseline measured from `9f21f9ead5ee2d1b66f5c4aec6b4345cc8924655`.
> The prepared immutable snapshot/APK (`snapshot-23b5486`, APK SHA-256
> `9327da30c12927f7a8ff74204ccb4270e909636549a76d5d4880f8202bf51ed4`)
> was already present in PRIVATE; no runtime source was edited by this rerun.

## Provenance and validity

- **Published runtime:** PUBLIC HEAD `5593e3b` has runtime files
  (`pkg/droplets_ui/lib`, `shaders`, `pubspec.yaml`, component demos) identical to
  `23b5486`; the prepared snapshot is `git archive 23b5486` + harness-only
  metadata patch/dedicated package rename. Uncommitted working-tree edits present
  in PUBLIC on 2026-12-30 were **not** in the immutable snapshot/APK.
- **Measured snapshot artifacts:** APK SHA-256
  `9327da30c12927f7a8ff74204ccb4270e909636549a76d5d4880f8202bf51ed4`;
  snapshot benchmark Dart SHA-256 `9d05fca51c9cd35d266257c2f915d37d5057cbed3d2b508d0cb22d5400f90b30`
  (the `a7e2df8` chunked-protocol/LayoutBuilder harness patch; the `23b5486`
  commit file itself is `0049b1149b9d915227294be175269ac1ce0112c4e2ff91b8c1c7a8d1871a9282`);
  tool Python SHA-256 `1ee54aed91218a27d1a418f0a917ac775fc62ebf11dabf81f4deb181f77814a7`;
  library tree `abc0fea7a45078f056e02593dae66b61ff73cd1b96d6ce17bc832fb777e9c878`;
  `cohesion_edge_frost_prefiltered.frag` present in `pubspec.yaml` and verified
  inside the APK assets.
- **Run:** 54/54 windows (27 component/state pairs × 2 rotated rounds, order
  matches the rotated schedule), 0 errors, `ok: true`, 4157 total measured frames,
  54/54 stage records, 54/54 GED windows with readings (1959 readings, 24–56 per
  window, 0 poll errors), awake at start/end `true/true`.
- **Device/context:** M2007J22G (`cannong`, mt6853), Android 15 / API 35,
  1080×2340 physical, 60.0 Hz, 2.75 DPR → logical viewport ~392.73×850.91
  (stage rects: width 344.727 at x=24; unchanged from baseline). Light theme,
  `DropletQuality.reference`, profile ARM64. Battery 42% → 43% (charging),
  battery temperature 29.5 → 29.1 °C, thermal status 0, CPU/GPU/NPU 41.4 °C,
  SKIN 28.0 °C at start/end. Baseline context was 85% battery, 27.4–28.0 °C.
- **Adbd / cleanup:** original adbd non-root (`service.adb.root=0`, shell uid
  2000); rooted only read-only for GED sampling; restored to shell `true`
  (verified root prop 0 / uid 2000 after run). Dedicated benchmark package
  `com.example.droplets_ui_bench` installed only for this run and uninstalled
  afterward (verified absent). Animation scales remained `1.0/1.0/1.0`; no
  governor/brightness/volume/security/display settings changed. Process was
  force-stopped; foreground returned to the pre-run Settings screen; Chrome/user
  apps and tabs untouched.
- **Harness metadata caveat:** the app's `START` line still reported
  `logicalWidth/Height 0×0`, `physical 0×0`, DPR `1.0`, despite the LayoutBuilder
  patch — the first layout frame still has 0×0 constraints before Android view
  metrics propagate. Timing, geometry, stage rects, memory and GED sampling are
  unaffected; the viewport above is derived from the display and per-trial stage
  rects. A follow-up fix now waits for nonzero layout metrics before emitting
  `START` in PUBLIC `component_phone_benchmark.dart` (new hash
  `5d5b4d190df713a33e27870b73ead4e6a6225d7173db7f664c1004e64613de86`); it was
  not in the measured immutable APK. GED summary key naming (`gpuMedianMHz`,
  `gpuMedianLoadingPercent` instead of doubled `...Median`) and the table
  renderer's matching lookup were also fixed after this run; this report uses
  the raw JSON values.

## Native Flutter profile results (2 rotated rounds)

Medians of per-round percentiles/medians. `Frames per round` is `round 0/round 1`;
`Over budget (tol.)` sums missed frames across both rounds (16.667 ms base,
17.167 ms with +0.5 ms tolerance). 54 results are in the raw JSON; the 27
pair-median rows below cover every one of them.

| Component / state | Frames per round | UI p50/p95/p99 (ms) | Raster p50/p95/p99 (ms) | Total p50/p95/p99 (ms) | Over budget (tol.) | PSS/RSS (KiB) | GED median |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `carousel-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 159452/264612 | 0.0% @ 390.0 MHz |
| `carousel-basic/rebuild` | 98/98 | 3.18/4.66/8.21 | 3.66/6.23/7.62 | 7.71/12.19/13.58 | 0 (0) | 160830/268004 | 69.5% @ 410.0 MHz |
| `carousel-basic/autoplay` | 146/145 | 1.64/3.16/4.04 | 4.04/8.69/11.90 | 6.90/12.00/15.67 | 1 (1) | 161602/268838 | 68.0% @ 410.0 MHz |
| `carousel-basic/selection` | 97/97 | 1.83/3.69/7.32 | 4.22/8.51/12.97 | 7.18/12.51/17.28 | 0 (0) | 161866/269106 | 65.5% @ 390.0 MHz |
| `carousel-basic/pointer` | 97/97 | 1.75/3.33/4.16 | 4.67/8.49/13.68 | 7.61/12.10/16.94 | 0 (0) | 162157/269398 | 49.5% @ 623.75 MHz |
| `carousel-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 162193/269436 | 0.0% @ 473.0 MHz |
| `carousel-vertical/rebuild` | 97/98 | 3.31/5.03/5.42 | 4.76/9.67/11.59 | 8.57/15.20/17.25 | 0 (0) | 162430/269698 | 48.75% @ 880.0 MHz |
| `carousel-vertical/autoplay` | 146/146 | 1.86/3.61/4.14 | 5.16/10.35/13.18 | 7.91/13.79/16.68 | 0 (0) | 163296/270534 | 62.5% @ 689.5 MHz |
| `carousel-vertical/selection` | 97/97 | 2.21/3.79/5.07 | 5.26/10.30/13.47 | 8.41/14.64/16.99 | 0 (0) | 163324/270560 | 62.5% @ 642.25 MHz |
| `carousel-vertical/pointer` | 97/97 | 2.36/4.17/4.85 | 6.00/11.09/13.81 | 9.03/15.44/19.51 | 0 (0) | 163738/270974 | 66.5% @ 587.5 MHz |
| `tab-bar-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 163072/270288 | 0.0% @ 674.5 MHz |
| `tab-bar-basic/rebuild` | 97/98 | 1.92/3.51/4.35 | 2.92/4.38/5.49 | 5.82/8.43/9.32 | 0 (0) | 159744/267424 | 22.5% @ 390.0 MHz |
| `tab-bar-basic/selection` | 82/98 | 1.34/2.80/3.33 | 3.32/7.05/140.65 | 5.50/10.02/143.99 | 1 (1) | 161844/269534 | 25.75% @ 390.0 MHz |
| `tab-bar-basic/pointer` | 98/97 | 1.32/2.83/3.70 | 3.40/6.71/7.61 | 5.71/9.63/10.60 | 0 (0) | 161853/269844 | 26.5% @ 390.0 MHz |
| `tab-bar-lens/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 161646/269632 | 0.0% @ 390.0 MHz |
| `tab-bar-lens/rebuild` | 98/97 | 2.31/3.62/5.46 | 2.43/5.21/6.05 | 5.70/9.44/10.99 | 0 (0) | 161026/269294 | 37.0% @ 390.0 MHz |
| `tab-bar-lens/selection` | 98/98 | 1.59/3.64/4.61 | 2.70/5.35/6.79 | 5.40/8.67/10.20 | 0 (0) | 161100/269334 | 41.5% @ 390.0 MHz |
| `tab-bar-lens/pointer` | 98/98 | 1.63/3.53/4.51 | 3.04/6.44/7.12 | 5.39/9.51/10.48 | 0 (0) | 159281/268214 | 41.0% @ 390.0 MHz |
| `tabs-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 160625/268540 | 1.0% @ 390.0 MHz |
| `tabs-vertical/rebuild` | 98/98 | 2.33/3.83/4.89 | 2.68/4.40/5.32 | 5.84/8.53/9.82 | 0 (0) | 159837/267910 | 18.0% @ 390.0 MHz |
| `tabs-vertical/selection` | 97/97 | 1.29/2.79/4.67 | 3.07/4.92/7.04 | 5.49/7.99/11.13 | 0 (0) | 160097/268138 | 22.0% @ 390.0 MHz |
| `tabs-vertical/pointer` | 98/98 | 1.33/3.02/4.07 | 2.86/4.94/5.60 | 5.44/8.07/9.18 | 0 (0) | 159924/267976 | 22.0% @ 390.0 MHz |
| `select-search/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 159974/268026 | 0.0% @ 390.0 MHz |
| `select-search/rebuild` | 98/97 | 1.61/2.42/3.70 | 2.76/4.56/5.52 | 5.56/8.02/8.90 | 0 (0) | 160350/268408 | 17.0% @ 390.0 MHz |
| `select-search/open` | 92/96 | 1.56/5.35/10.26 | 4.63/26.18/43.86 | 8.30/47.75/65.79 | 22 (19) | 179815/295104 | 44.5% @ 941.0 MHz |
| `select-search/query` | 78/77 | 1.20/4.78/7.47 | 9.02/10.65/11.74 | 11.20/12.99/13.62 | 0 (0) | 179266/294562 | 62.5% @ 850.0 MHz |
| `select-search/selection` | 63/63 | 1.47/5.11/13.40 | 7.59/21.70/43.71 | 11.21/46.12/59.56 | 11 (11) | 181762/297074 | 16.0% @ 390.0 MHz |

## Before → after comparison (all 27 pairs)

Cells show baseline `9f21f9ea` → new `23b5486` (percent change of medians).
Both runs used the same 54-window/2-round schedule on the same device; this is a
cross-day comparison, not a same-session controlled A/B (see limits).

| State | Raster p50 (ms) | Raster p95 (ms) | Raster p99 (ms) | Total p95 (ms) | UI p95 (ms) | Tol. misses | PSS med. (KiB) |
| --- | --- | --- | --- | --- | --- | ---: | --- |
| `carousel-basic/idle` | — | — | — | — | — | 0 → 0 | 152566 → 159452 (+4.5%) |
| `carousel-basic/rebuild` | 3.32 → 3.66 (+10.0%) | 5.92 → 6.23 (+5.3%) | 7.09 → 7.62 (+7.4%) | 11.12 → 12.19 (+9.7%) | 5.14 → 4.66 (-9.2%) | 0 → 0 | 154115 → 160830 (+4.4%) |
| `carousel-basic/autoplay` | 4.65 → 4.04 (-13.1%) | 10.63 → 8.69 (-18.3%) | 17.70 → 11.90 (-32.8%) | 14.20 → 12.00 (-15.5%) | 2.69 → 3.16 (+17.3%) | 3 → 1 | 151674 → 161602 (+6.5%) |
| `carousel-basic/selection` | 4.76 → 4.22 (-11.4%) | 9.13 → 8.51 (-6.7%) | 10.59 → 12.97 (+22.4%) | 12.50 → 12.51 (+0.1%) | 3.75 → 3.69 (-1.7%) | 0 → 0 | 152018 → 161866 (+6.5%) |
| `carousel-basic/pointer` | 4.61 → 4.67 (+1.4%) | 9.14 → 8.49 (-7.1%) | 12.97 → 13.68 (+5.4%) | 12.98 → 12.10 (-6.8%) | 3.32 → 3.33 (+0.5%) | 0 → 0 | 152234 → 162157 (+6.5%) |
| `carousel-vertical/idle` | — | — | — | — | — | 0 → 0 | 152281 → 162193 (+6.5%) |
| `carousel-vertical/rebuild` | 5.19 → 4.76 (-8.1%) | 8.67 → 9.67 (+11.6%) | 10.54 → 11.59 (+9.9%) | 14.35 → 15.20 (+6.0%) | 5.25 → 5.03 (-4.2%) | 0 → 0 | 152550 → 162430 (+6.5%) |
| `carousel-vertical/autoplay` | 5.37 → 5.16 (-3.9%) | 8.43 → 10.35 (+22.7%) | 10.62 → 13.18 (+24.1%) | 12.45 → 13.79 (+10.8%) | 3.37 → 3.61 (+7.0%) | 0 → 0 | 150883 → 163296 (+8.2%) |
| `carousel-vertical/selection` | 5.28 → 5.26 (-0.4%) | 9.10 → 10.30 (+13.2%) | 10.73 → 13.47 (+25.6%) | 12.97 → 14.64 (+12.9%) | 4.32 → 3.79 (-12.2%) | 0 → 0 | 150422 → 163324 (+8.6%) |
| `carousel-vertical/pointer` | 6.46 → 6.00 (-7.2%) | 10.60 → 11.09 (+4.6%) | 12.39 → 13.81 (+11.5%) | 14.76 → 15.44 (+4.7%) | 3.87 → 4.17 (+7.7%) | 0 → 0 | 150980 → 163738 (+8.5%) |
| `tab-bar-basic/idle` | — | — | — | — | — | 0 → 0 | 150552 → 163072 (+8.3%) |
| `tab-bar-basic/rebuild` | 3.02 → 2.92 (-3.3%) | 4.98 → 4.38 (-12.1%) | 6.07 → 5.49 (-9.6%) | 7.93 → 8.43 (+6.2%) | 2.68 → 3.51 (+30.9%) | 0 → 0 | 148519 → 159744 (+7.6%) |
| `tab-bar-basic/selection` | 3.26 → 3.32 (+2.0%) | 6.07 → 7.05 (+16.3%) | 144.74 → 140.65 (-2.8%) | 9.62 → 10.02 (+4.1%) | 2.83 → 2.80 (-1.2%) | 1 → 1 | 151524 → 161844 (+6.8%) |
| `tab-bar-basic/pointer` | 3.69 → 3.40 (-8.0%) | 6.33 → 6.71 (+6.0%) | 7.90 → 7.61 (-3.6%) | 9.21 → 9.63 (+4.5%) | 2.61 → 2.83 (+8.6%) | 0 → 0 | 151880 → 161853 (+6.6%) |
| `tab-bar-lens/idle` | — | — | — | — | — | 0 → 0 | 151645 → 161646 (+6.6%) |
| `tab-bar-lens/rebuild` | 2.70 → 2.43 (-9.8%) | 5.47 → 5.21 (-4.7%) | 6.39 → 6.05 (-5.4%) | 9.27 → 9.44 (+1.9%) | 3.63 → 3.62 (-0.3%) | 0 → 0 | 151254 → 161026 (+6.5%) |
| `tab-bar-lens/selection` | 3.07 → 2.70 (-12.0%) | 5.64 → 5.35 (-5.2%) | 7.43 → 6.79 (-8.6%) | 9.42 → 8.67 (-8.0%) | 3.32 → 3.64 (+9.6%) | 0 → 0 | 151268 → 161100 (+6.5%) |
| `tab-bar-lens/pointer` | 3.38 → 3.04 (-10.0%) | 6.41 → 6.44 (+0.4%) | 8.61 → 7.12 (-17.3%) | 9.93 → 9.51 (-4.3%) | 3.07 → 3.53 (+15.1%) | 0 → 0 | 151683 → 159281 (+5.0%) |
| `tabs-vertical/idle` | — | — | — | — | — | 0 → 0 | 151966 → 160625 (+5.7%) |
| `tabs-vertical/rebuild` | 3.48 → 2.68 (-23.0%) | 5.45 → 4.40 (-19.3%) | 6.45 → 5.32 (-17.6%) | 9.20 → 8.53 (-7.3%) | 3.14 → 3.83 (+22.0%) | 0 → 0 | 151766 → 159837 (+5.3%) |
| `tabs-vertical/selection` | 3.32 → 3.07 (-7.6%) | 5.86 → 4.92 (-16.1%) | 6.70 → 7.04 (+5.2%) | 8.97 → 7.99 (-10.9%) | 2.79 → 2.79 (+0.0%) | 0 → 0 | 151978 → 160097 (+5.3%) |
| `tabs-vertical/pointer` | 3.50 → 2.86 (-18.5%) | 4.99 → 4.94 (-1.2%) | 7.32 → 5.60 (-23.5%) | 8.03 → 8.07 (+0.5%) | 2.78 → 3.02 (+8.6%) | 0 → 0 | 151836 → 159924 (+5.3%) |
| `select-search/idle` | — | — | — | — | — | 0 → 0 | 151573 → 159974 (+5.5%) |
| `select-search/rebuild` | 3.30 → 2.76 (-16.3%) | 5.34 → 4.56 (-14.6%) | 6.50 → 5.52 (-15.1%) | 8.44 → 8.02 (-4.9%) | 2.21 → 2.42 (+9.3%) | 0 → 0 | 151981 → 160350 (+5.5%) |
| `select-search/open` | 8.13 → 4.63 (-43.1%) | 24.68 → 26.18 (+6.1%) | 49.27 → 43.86 (-11.0%) | 49.19 → 47.75 (-2.9%) | 6.69 → 5.35 (-20.0%) | 19 → 19 | 182294 → 179815 (-1.4%) |
| `select-search/query` | 2.15 → 9.02 (+318.8%) | 4.33 → 10.65 (+146.0%) | 6.28 → 11.74 (+87.1%) | 9.60 → 12.99 (+35.3%) | 5.19 → 4.78 (-7.9%) | 0 → 0 | 179313 → 179266 (-0.0%) |
| `select-search/selection` | 8.13 → 7.59 (-6.6%) | 20.16 → 21.70 (+7.6%) | 47.88 → 43.71 (-8.7%) | 54.24 → 46.12 (-15.0%) | 6.86 → 5.11 (-25.5%) | 11 → 11 | 184952 → 181762 (-1.7%) |

## Findings and actual hotspots

- **Idle remains quiet:** all 6 idle pairs × 2 rounds produced **0 frames** and
  **0 host rebuilds** (same as baseline); 12 of 54 trials are idle.
- **Popup open/selection still dominate raster and total cost.** In the new run
  `select-search/open` is the highest raster p95 (`26.18 ms`) and second-highest
  total p95 (`47.75 ms`, 22 budget / 19 tolerance misses); `select-search/selection`
  is highest total p95 (`46.12 ms`) and second raster p95 (`21.70 ms`, 11/11
  misses). Together they account for **30 of 32 tolerance misses** and all 33
  budget misses outside the two single-frame outliers below.
- **Cached popup frost does not show a clear raster-p95 win in this run.**
  Versus baseline, open/selection raster p50 improved (`8.13→4.63`, `8.13→7.59 ms`),
  raster p99 improved (`49.27→43.86`, `47.88→43.71 ms`), total p95 improved
  (`49.19→47.75`, `54.24→46.12 ms`) and UI p95 improved (`6.69→5.35`, `6.86→5.11 ms`);
  but raster p95 moved slightly the other way (`24.68→26.18 ms`, +6.1%;
  `20.16→21.70 ms`, +7.6%) and tolerance misses were unchanged (19 and 11).
  Round spread was large (open p95 29.35 vs 23.02 ms; selection 22.57 vs 20.83 ms).
- **New hotspot/regression to investigate before claiming success:
  `select-search/query`.** Frame count is unchanged (78/77 vs 77/78; 155 total)
  and UI p95 improved (5.19→4.78 ms), but raster p50 jumped `2.15→9.02 ms`
  (+319%), raster p95 `4.33→10.65 ms` (+146%), raster p99 `6.28→11.74 ms`,
  total p95 `9.60→12.99 ms` (+35%). The query state keeps the popup open while
  IME edits resize/filter the popup; this points at the popup prefilter path
  invalidating/re-blurring on query/resize or its sampling/lease cost. Root
  approval is required before touching runtime files to investigate/fix.
- **Carousel-vertical is the heaviest non-popup group.** Raster p95 is
  9.67–11.09 ms and total p95 13.79–15.44 ms in rebuild/autoplay/selection/pointer
  (all 0 tolerance misses); raster p95 regressed vs baseline by +11.6% rebuild,
  +22.7% autoplay, +13.2% selection, +4.6% pointer, while carousel-basic/autoplay
  improved (10.63→8.69 ms raster p95, 14.20→12.00 ms total p95, 3→1 misses).
- **Single-frame outlier:** `tab-bar-basic/selection` round 0 had one 274.29 ms
  raster frame (82 frames vs ~98; p99 140.65 ms median across rounds) and one
  tolerance miss; round 1 was normal (98 frames, max 7.01 ms). Baseline round 0
  showed the same pattern (82 frames, 284.13 ms max). It is not a broad state cost
  but should be explained separately.
- **UI build is not the bottleneck:** highest UI p95 is 5.35 ms (`select-search/open`),
  5.11 ms (selection), 5.03 ms (carousel-vertical/rebuild), 4.78 ms (query); all
  states are below 5.4 ms UI p95.
- **Memory context:** whole-process PSS median 163160 KiB / 159.3 MiB (range
  148.2–181.3 MiB), RSS median 263.5 MiB; baseline was 149.2 MiB PSS (143.2–182.4)
  and 248.8 MiB RSS. PSS rose ~+5–9% in non-popup states (baseline shift across
  all states), while popup states were slightly lower (`open -1.4%`, `selection -1.7%`,
  `query ~0%`). One process accumulates caches across trials; values are context
  snapshots, not per-state attribution; GPU memory excluded.
- **GED GPU context (whole device, other clients included):** window medians
  loading 0–71%, frequency 390–950 MHz; 54/54 trials with readings, 24–56
  readings/window, 1959 total, 0 poll errors. DVFS/system counters, not per-frame
  GPU time.

## Limits

- Cross-day comparison: battery level differed (85% → 42–43%, both charging),
  battery temperature 27.4–28.0 → 29.1–30 °C, and whole-process PSS baseline
  shifted +~10 MiB; thermal status stayed 0. Treat deltas as observational, not
  a controlled A/B.
- One physical device, light theme only; 1.2–2.4 s windows yield ~60–146 frames
  per active trial so p99 is coarse (1–2 frames); two rotated rounds reduce but
  do not remove drift.
- FrameTiming excludes input-to-photon latency, display dropped frames, true GPU
  execution time and browser rAF; soft keyboard/IME was not opened (EditableText
  update path only); memory is whole-process and GPU resident bytes are not exposed.
- `START` metadata was 0×0/DPR 1.0 before metrics propagated (harness caveat above);
  viewport derived from display and stage rects. No claim is made toward the
  user's 100× aspiration beyond these measured numbers.

## Evidence and reproduce

- Sanitized raw JSON (54/54 rows, stages, context, GED):
  `reference/results/phone-components-2026-12-30/native-opt-23b5486.json`
  (PUBLIC; no serial/PID/system log).
- Baseline raw JSON:
  `reference/results/phone-components-2026-12-29/native-final-9f21f9ea.json`.
- Immutable snapshot/APK/source-meta (PRIVATE):
  `build/phone-components-2026-12-29/snapshot-23b5486/` and
  `build/phone-components-2026-12-29/source-meta-opt.json`.
- Run (from `pkg/droplets_ui/example`, single attached phone, no serial retained):

```sh
python3 tool/component_phone_profile.py /tmp/native-opt.json \
  --serial "$ANDROID_SERIAL" \
  --apk /path/to/snapshot-23b5486/pkg/droplets_ui/example/build/app/outputs/flutter-apk/app-profile.apk \
  --source-meta /path/to/source-meta-opt.json
python3 tool/summarize_component_phone.py /tmp/native-opt.json
```

Post-run focused checks in PUBLIC: `flutter analyze --no-pub lib/component_phone_benchmark.dart
test/component_phone_benchmark_test.dart` (no issues), `flutter test --no-pub
test/component_phone_benchmark_test.dart` (5 passed), `PYTHONPATH=tool python3 -m
unittest tool/component_phone_profile_test.py` (6 passed). A second final benchmark
rerun may be required after any approved runtime/harness changes.
