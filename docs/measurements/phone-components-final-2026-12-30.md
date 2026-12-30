# Final phone component measurements · 2026-12-30

> Frozen PUBLIC revision `d5d261a53c41dc7c16d125e08ab7fe2375349912` measured on
> the physical Android phone from an immutable `git archive` snapshot plus
> harness-only package rename/keep-screen-on. Full 54 measured windows (27
> component/state pairs × 2 rotated rounds), compared against today's published
> `23b5486` rerun and the original `9f21f9ea` baseline.
>
> Runtime/fix context supplied by root: Select clone-equivalence fix removes one
> handle clone (not texture allocation), material legacy shader unchanged,
> eligibility query blur 0; floating bars use complete authoritative springs and
> rest/ticker fixes/new geometry. Current startup Layout metadata fix is included
> in this harness.

## Provenance, integrity and actual used artifacts

- **Frozen SHA:** `d5d261a53c41dc7c16d125e08ab7fe2375349912`.
  Snapshot: PRIVATE
  `build/phone-components-2026-12-30/snapshot-d5d261a5/` (`git archive d5d261a5`
  + dedicated benchmark package rename `com.example.droplets_ui_bench`,
  keep-screen-on `MainActivity`, bench label; gitignored Gradle wrapper and
  `local.properties` restored from the local cache). Later HEAD commits after
  the freeze were not used.
- **Used APK SHA-256:** `cd84774856cad96b98fd0d438cbacbf7537004132560e1ac65cbf2501d0866b5`
  (`26 MiB`, profile ARM64, `COMPONENT_PHONE_ROUNDS=2`; prefiltered cohesion
  shader present in APK assets and pubspec).
- **Source/harness hashes:** benchmark Dart
  `5d5b4d190df713a33e27870b73ead4e6a6225d7173db7f664c1004e64613de86`
  (same at frozen commit; includes `_waitForViewportMetrics` startup fix),
  collector tool `22926de94f9be90c3a98d5dc34540d63b2f2229a675b9167f41817ae17c43458`,
  summarizer `17cda4699323e43c47898281216e56b12f9355921a4cfc0a32bb55ffcd20d064`,
  demo file `tab_bar_support.dart` `1776e8fb896bb31ee507dd523a65dbeca76bd2e4ee5589f084d184c63b0b7aec`
  (all other demo hashes unchanged from `23b5486`), library tree
  `34655e97a34a4b6dc23f7aef3aedd11136d3f4bddd1e9a7b5c3f04eaa58cf7b1`
  (sha256 of sorted `<file sha256>  <repo-relative path>` manifest under
  `pkg/droplets_ui/lib`), `pubspec.lock` `3ced10a68f17ca0e5a7270fa36c855ef4c376d7cb8fe0731ced2049dc4246f66`
  (matches frozen commit), prefiltered shader
  `b9e1feb9a17e7cdb0f9beed78274fe456306c9e2068e0810391925198765e791`,
  Flutter `3.50.4` / Dart `3.14.4` / engine `6aa67838bbe1e919781ec2a6ce134be17d726f7e`.
- **Run validity:** 54/54 samples, 54/54 stage records, 0 errors, `ok: true`,
  4147 frames total, 2/2 rounds, 54/54 GED windows with readings. Startup
  metadata is now accurate: logical **392.727×850.909**, physical
  **1080×2340**, DPR **2.75**, refresh **60.0 Hz** (startup Layout fix verified;
  stage rects unchanged: widths 344.727/316.534, x 24/38.097).
- **Device/context:** M2007J22G (`cannong`, mt6853), Android 15 / API 35,
  light theme, `DropletQuality.reference`. Battery 53% → 54% (charging/status 2),
  battery temperature 31.1 → 30.9 °C, thermal status 0, CPU/GPU/NPU 41.419 °C,
  SKIN 28.0 °C at start/end; awake `true/true`. Baseline `23b5486` context was
  42→43% battery, 29.5→29.1 °C; original `9f21f9ea` was 85% and 27.4→28.0 °C.
- **Cleanup:** original adbd non-root shell (`service.adb.root=0`, uid 2000),
  rooted only read-only for GED sampling, restored to shell **true** (verified
  root prop 0 / uid 2000). Benchmark package installed for this run and
  uninstalled afterward (verified absent). Animation scales preserved at
  `1.0/1.0/1.0`; no governor/brightness/volume/security/thermal/display settings
  changed; Chrome/user apps and tabs untouched; dedicated process force-stopped.
- **Harness note:** GED sampler cadence remained the same as prior runs for
  comparability (actual busy-poll ≈12–13 Hz: 2042 readings / ~155 s, 22–60 per
  window; intended 0.45 s ≈2 Hz is not what this code does). Whole-device GED
  window medians for this run: loading 0–70%, frequency 390–923 MHz, 0 poll
  errors.

## Final native Flutter profile results (2 rotated rounds)

Pair medians of per-round percentiles/medians. `Frames per round` is
`round 0/round 1`; `Over budget (tol.)` sums missed frames across both rounds
(16.667 ms budget; 17.167 ms with +0.5 ms tolerance). All 54 per-round results
are in the raw JSON.

| Component / state | Frames per round | UI p50/p95/p99 (ms) | Raster p50/p95/p99 (ms) | Total p50/p95/p99 (ms) | Over budget (tol.) | PSS/RSS (KiB) | GED median |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `carousel-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 150736/256060 | 0.0% @ 390.0 MHz |
| `carousel-basic/rebuild` | 98/98 | 3.31/4.78/5.92 | 3.30/6.14/7.18 | 7.77/11.88/13.11 | 0 (0) | 153202/260040 | 69.0% @ 400.0 MHz |
| `carousel-basic/autoplay` | 146/146 | 1.55/2.82/3.58 | 3.92/8.75/12.00 | 6.67/11.84/15.71 | 1 (0) | 153640/260478 | 68.5% @ 405.0 MHz |
| `carousel-basic/selection` | 97/98 | 1.89/3.32/5.01 | 4.46/8.92/12.79 | 7.48/12.63/16.24 | 0 (0) | 153990/260816 | 66.25% @ 390.0 MHz |
| `carousel-basic/pointer` | 99/96 | 1.72/3.48/4.27 | 4.33/9.76/11.67 | 7.07/13.67/15.36 | 0 (0) | 154296/261126 | 67.0% @ 390.0 MHz |
| `carousel-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 154275/261104 | 0.0% @ 390.0 MHz |
| `carousel-vertical/rebuild` | 97/98 | 3.66/5.08/6.94 | 5.01/8.76/15.45 | 9.83/14.10/21.04 | 1 (1) | 154792/261626 | 49.5% @ 888.0 MHz |
| `carousel-vertical/autoplay` | 146/146 | 1.91/3.68/4.98 | 5.13/9.37/15.21 | 7.86/13.31/19.16 | 2 (2) | 149027/255954 | 61.25% @ 756.25 MHz |
| `carousel-vertical/selection` | 97/97 | 2.19/4.28/6.38 | 4.70/7.84/11.10 | 8.04/12.29/15.62 | 0 (0) | 149104/255790 | 57.5% @ 730.5 MHz |
| `carousel-vertical/pointer` | 97/97 | 2.48/3.83/4.96 | 5.90/9.68/12.40 | 9.50/14.54/16.87 | 0 (0) | 149186/254884 | 68.75% @ 577.0 MHz |
| `tab-bar-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 148778/254482 | 0.0% @ 619.0 MHz |
| `tab-bar-basic/rebuild` | 98/98 | 1.87/3.41/4.38 | 2.89/4.97/5.96 | 5.87/8.54/9.32 | 0 (0) | 147756/253536 | 22.0% @ 390.0 MHz |
| `tab-bar-basic/selection` | 80/98 | 1.41/2.97/4.18 | 3.40/6.35/159.56 | 5.80/9.62/162.91 | 1 (1) | 150586/256360 | 25.75% @ 390.0 MHz |
| `tab-bar-basic/pointer` | 97/98 | 1.34/2.93/3.48 | 3.69/6.62/8.33 | 5.90/9.67/11.91 | 0 (0) | 150878/256502 | 26.0% @ 390.0 MHz |
| `tab-bar-lens/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 150860/256484 | 0.0% @ 390.0 MHz |
| `tab-bar-lens/rebuild` | 98/98 | 2.42/4.18/6.36 | 2.58/5.43/6.46 | 6.19/9.40/11.33 | 0 (0) | 150162/255922 | 37.0% @ 390.0 MHz |
| `tab-bar-lens/selection` | 98/98 | 1.74/3.86/5.38 | 2.89/6.02/8.13 | 5.75/9.91/11.90 | 0 (0) | 150324/256092 | 42.0% @ 390.0 MHz |
| `tab-bar-lens/pointer` | 98/98 | 1.56/3.04/3.80 | 2.83/6.77/8.36 | 5.49/10.52/11.85 | 0 (0) | 149232/254686 | 41.0% @ 390.0 MHz |
| `tabs-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 149454/254802 | 5.0% @ 390.0 MHz |
| `tabs-vertical/rebuild` | 97/98 | 2.35/4.43/6.03 | 2.80/4.69/5.91 | 6.47/9.20/10.78 | 0 (0) | 148866/253950 | 19.0% @ 390.0 MHz |
| `tabs-vertical/selection` | 97/97 | 1.23/2.86/4.88 | 2.80/5.38/6.47 | 5.34/8.77/10.47 | 0 (0) | 149130/254194 | 21.0% @ 390.0 MHz |
| `tabs-vertical/pointer` | 98/98 | 1.16/3.52/6.52 | 2.67/4.97/5.94 | 5.11/8.27/11.35 | 0 (0) | 148817/253856 | 22.0% @ 390.0 MHz |
| `select-search/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 148907/253960 | 0.0% @ 390.0 MHz |
| `select-search/rebuild` | 98/98 | 1.46/2.61/3.96 | 2.77/4.80/5.87 | 5.69/8.70/10.71 | 0 (0) | 149292/254332 | 17.0% @ 390.0 MHz |
| `select-search/open` | 85/96 | 1.34/5.51/11.42 | 7.73/25.26/148.63 | 10.79/41.95/166.75 | 15 (15) | 184524/290582 | 25.5% @ 923.0 MHz |
| `select-search/query` | 76/75 | 1.02/4.51/8.74 | 8.85/11.12/12.22 | 10.99/13.19/13.50 | 0 (0) | 184820/290800 | 63.0% @ 857.5 MHz |
| `select-search/selection` | 63/61 | 1.41/4.67/11.94 | 5.34/18.61/47.13 | 9.34/38.83/67.05 | 9 (9) | 185456/291430 | 15.5% @ 390.0 MHz |

## Final vs today's published `23b5486` baseline (all 27 pairs)

Cells show `23b5486 → d5d261a5 final` (percent change of medians). Same schedule,
same device, same day, different runtime/build and shifted context (battery
42–43% → 53–54%, battery temp 29.5 → 30.9 °C, whole-process PSS median
159.3 → 146.3 MiB).

| State | Raster p50 (ms) | Raster p95 (ms) | Raster p99 (ms) | Total p95 (ms) | UI p95 (ms) | Tol. misses | PSS med. (KiB) |
| --- | --- | --- | --- | --- | --- | ---: | --- |
| `carousel-basic/idle` | — | — | — | — | — | 0 → 0 | 159452 → 150736 (-5.5%) |
| `carousel-basic/rebuild` | 3.66 → 3.30 (-9.7%) | 6.23 → 6.14 (-1.5%) | 7.62 → 7.18 (-5.7%) | 12.19 → 11.88 (-2.5%) | 4.66 → 4.78 (+2.6%) | 0 → 0 | 160830 → 153202 (-4.7%) |
| `carousel-basic/autoplay` | 4.04 → 3.92 (-3.1%) | 8.69 → 8.75 (+0.7%) | 11.90 → 12.00 (+0.8%) | 12.00 → 11.84 (-1.3%) | 3.16 → 2.82 (-10.7%) | 1 → 0 | 161602 → 153640 (-4.9%) |
| `carousel-basic/selection` | 4.22 → 4.46 (+5.6%) | 8.51 → 8.92 (+4.8%) | 12.97 → 12.79 (-1.4%) | 12.51 → 12.63 (+0.9%) | 3.69 → 3.32 (-10.0%) | 0 → 0 | 161866 → 153990 (-4.9%) |
| `carousel-basic/pointer` | 4.67 → 4.33 (-7.3%) | 8.49 → 9.76 (+15.1%) | 13.68 → 11.67 (-14.7%) | 12.10 → 13.67 (+13.0%) | 3.33 → 3.48 (+4.4%) | 0 → 0 | 162157 → 154296 (-4.8%) |
| `carousel-vertical/idle` | — | — | — | — | — | 0 → 0 | 162193 → 154275 (-4.9%) |
| `carousel-vertical/rebuild` | 4.76 → 5.01 (+5.2%) | 9.67 → 8.76 (-9.4%) | 11.59 → 15.45 (+33.3%) | 15.20 → 14.10 (-7.2%) | 5.03 → 5.08 (+1.0%) | 0 → 1 | 162430 → 154792 (-4.7%) |
| `carousel-vertical/autoplay` | 5.16 → 5.13 (-0.5%) | 10.35 → 9.37 (-9.4%) | 13.18 → 15.21 (+15.4%) | 13.79 → 13.31 (-3.5%) | 3.61 → 3.68 (+1.9%) | 0 → 2 | 163296 → 149027 (-8.7%) |
| `carousel-vertical/selection` | 5.26 → 4.70 (-10.8%) | 10.30 → 7.84 (-23.8%) | 13.47 → 11.10 (-17.6%) | 14.64 → 12.29 (-16.0%) | 3.79 → 4.28 (+12.9%) | 0 → 0 | 163324 → 149104 (-8.7%) |
| `carousel-vertical/pointer` | 6.00 → 5.90 (-1.6%) | 11.09 → 9.68 (-12.7%) | 13.81 → 12.40 (-10.2%) | 15.44 → 14.54 (-5.8%) | 4.17 → 3.83 (-8.0%) | 0 → 0 | 163738 → 149186 (-8.9%) |
| `tab-bar-basic/idle` | — | — | — | — | — | 0 → 0 | 163072 → 148778 (-8.8%) |
| `tab-bar-basic/rebuild` | 2.92 → 2.89 (-0.9%) | 4.38 → 4.97 (+13.5%) | 5.49 → 5.96 (+8.6%) | 8.43 → 8.54 (+1.4%) | 3.51 → 3.41 (-2.9%) | 0 → 0 | 159744 → 147756 (-7.5%) |
| `tab-bar-basic/selection` | 3.32 → 3.40 (+2.4%) | 7.05 → 6.35 (-9.9%) | 140.65 → 159.56 (+13.4%) | 10.02 → 9.62 (-3.9%) | 2.80 → 2.97 (+6.0%) | 1 → 1 | 161844 → 150586 (-7.0%) |
| `tab-bar-basic/pointer` | 3.40 → 3.69 (+8.7%) | 6.71 → 6.62 (-1.4%) | 7.61 → 8.33 (+9.5%) | 9.63 → 9.67 (+0.5%) | 2.83 → 2.93 (+3.6%) | 0 → 0 | 161853 → 150878 (-6.8%) |
| `tab-bar-lens/idle` | — | — | — | — | — | 0 → 0 | 161646 → 150860 (-6.7%) |
| `tab-bar-lens/rebuild` | 2.43 → 2.58 (+6.0%) | 5.21 → 5.43 (+4.1%) | 6.05 → 6.46 (+6.8%) | 9.44 → 9.40 (-0.4%) | 3.62 → 4.18 (+15.5%) | 0 → 0 | 161026 → 150162 (-6.7%) |
| `tab-bar-lens/selection` | 2.70 → 2.89 (+7.1%) | 5.35 → 6.02 (+12.6%) | 6.79 → 8.13 (+19.7%) | 8.67 → 9.91 (+14.3%) | 3.64 → 3.86 (+6.2%) | 0 → 0 | 161100 → 150324 (-6.7%) |
| `tab-bar-lens/pointer` | 3.04 → 2.83 (-6.9%) | 6.44 → 6.77 (+5.1%) | 7.12 → 8.36 (+17.5%) | 9.51 → 10.52 (+10.6%) | 3.53 → 3.04 (-14.0%) | 0 → 0 | 159281 → 149232 (-6.3%) |
| `tabs-vertical/idle` | — | — | — | — | — | 0 → 0 | 160625 → 149454 (-7.0%) |
| `tabs-vertical/rebuild` | 2.68 → 2.80 (+4.5%) | 4.40 → 4.69 (+6.6%) | 5.32 → 5.91 (+11.2%) | 8.53 → 9.20 (+7.8%) | 3.83 → 4.43 (+15.5%) | 0 → 0 | 159837 → 148866 (-6.9%) |
| `tabs-vertical/selection` | 3.07 → 2.80 (-8.8%) | 4.92 → 5.38 (+9.3%) | 7.04 → 6.47 (-8.1%) | 7.99 → 8.77 (+9.7%) | 2.79 → 2.86 (+2.8%) | 0 → 0 | 160097 → 149130 (-6.8%) |
| `tabs-vertical/pointer` | 2.86 → 2.67 (-6.6%) | 4.94 → 4.97 (+0.7%) | 5.60 → 5.94 (+6.1%) | 8.07 → 8.27 (+2.4%) | 3.02 → 3.52 (+16.5%) | 0 → 0 | 159924 → 148817 (-6.9%) |
| `select-search/idle` | — | — | — | — | — | 0 → 0 | 159974 → 148907 (-6.9%) |
| `select-search/rebuild` | 2.76 → 2.77 (+0.3%) | 4.56 → 4.80 (+5.4%) | 5.52 → 5.87 (+6.3%) | 8.02 → 8.70 (+8.5%) | 2.42 → 2.61 (+8.0%) | 0 → 0 | 160350 → 149292 (-6.9%) |
| `select-search/open` | 4.63 → 7.73 (+67.2%) | 26.18 → 25.26 (-3.5%) | 43.86 → 148.63 (+238.9%) | 47.75 → 41.95 (-12.1%) | 5.35 → 5.51 (+2.9%) | 19 → 15 | 179815 → 184524 (+2.6%) |
| `select-search/query` | 9.02 → 8.85 (-1.9%) | 10.65 → 11.12 (+4.4%) | 11.74 → 12.22 (+4.0%) | 12.99 → 13.19 (+1.5%) | 4.78 → 4.51 (-5.6%) | 0 → 0 | 179266 → 184820 (+3.1%) |
| `select-search/selection` | 7.59 → 5.34 (-29.7%) | 21.70 → 18.61 (-14.2%) | 43.71 → 47.13 (+7.8%) | 46.12 → 38.83 (-15.8%) | 5.11 → 4.67 (-8.7%) | 11 → 9 | 181762 → 185456 (+2.0%) |

Against the original `9f21f9ea` baseline for context: `select-search/open` raster
p95 24.68 → 25.26 ms, total p95 49.19 → 41.95 ms, tolerance misses 19 → 15;
`selection` raster p95 20.16 → 18.61 ms, total p95 54.24 → 38.83 ms, misses
11 → 9; `query` raster p50/p95 2.15/4.33 → 8.85/11.12 ms (+157% p95), total p95
9.60 → 13.19 ms, 0 misses. Floating bars vs `9f21f9ea`: `tab-bar-basic`
pointer/selection raster p95 6.33/6.07 → 6.62/6.35 ms; `tab-bar-lens`
pointer/selection 6.41/5.64 → 6.77/6.02 ms.

## Findings, hotspots and same-day variation

- **All idle windows remain genuinely quiet:** all 6 idle pairs × 2 rounds = 12
  trials produced **0 frames and 0 host rebuilds**. Active total: 4147 frames
  across 42 active trials.
- **Same-day variation is material relative to small deltas.** Within the final
  run, median |round1−round0|/mean was **11.8%** for raster p95 (max 36.5%),
  **7.1%** for total p95 (max 21.7%) and **7.4%** for UI p95 (max 40.9%).
  Between today's `23b5486` and final runs, median absolute raster-p95 change
  was 6.6% across active states (max 23.8%), and 5.9% (max 15.1%) across
  non-select rebuild/pointer/autoplay states; PSS median moved 159.3 → 146.3 MiB
  and battery temp 29.5 → 31.1 °C. Small (<~10–15%) deltas are within observed
  run-to-run variation/context and are not causally attributable to one change.
- **Select popup remains the dominant hotspot, with modest improvement in
  open/selection and no improvement in query.**
  - `open`: raster p95 25.26 ms (25.18 baseline), total p95 41.95 ms (-12.1%),
    tolerance misses 19 → 15, but raster p50 4.63 → 7.73 ms and round 0 had a
    single **245.23 ms** raster outlier (85 frames; p99 245.23 ms) while round 1
    was 96 frames / max 52.04 ms. `selection`: raster p95 18.61 ms (-14.2% vs
    `23b5486`, -7.7% vs `9f21f9ea`), total p95 38.83 ms (-15.8%), tolerance
    misses 11 → 9, raster p50 7.59 → 5.34 ms.
  - `query`: unchanged/regressed vs `23b5486` (raster p50/p95 9.02/10.65 →
    8.85/11.12 ms, +4.4% p95; total p95 12.99 → 13.19 ms; 0 tolerance misses),
    still ~2.6× the `9f21f9ea` raster p95 (4.33 ms). The clone-equivalence fix
    did not move this state in this run; see diagnostic trace below for mechanism.
  - Select accounts for 24 of the final 28 tolerance misses (open 15, selection 9).
- **Total tolerance misses improved overall:** 28 final vs 32 in `23b5486`
  (budget misses 29 vs 35), even with 3 new small misses outside Select
  (`carousel-vertical/rebuild` r1 one frame max 20.52 ms;
  `carousel-vertical/autoplay` r0 two frames max 19.51 ms; p95s remain 8.76 and
  9.37 ms). `carousel-basic/autoplay` improved to 0 tolerance misses (1 frame at
  17.13 ms is over budget but within +0.5 ms tolerance).
- **New floating-bar geometry is stable within budget:** `tab-bar-basic`
  pointer/selection 0 misses, raster p95 6.62/6.35 ms, total p95 9.67/9.62 ms;
  `tab-bar-lens` pointer/selection 0 misses, raster p95 6.77/6.02 ms, total p95
  10.52/9.91 ms. Versus `23b5486`, `tab-bar-basic` is slightly better/equal and
  `tab-bar-lens` is modestly higher (+5.1%/+12.6% raster p95, +10.6%/+14.3%
  total p95) but still well inside the 17.167 ms tolerance; UI p95 ≤3.94 ms.
  `tab-bar-basic/selection` round 0 again had a single **312.46 ms** raster frame
  with 80 frames (1 tolerance miss), round 1 was normal (98 frames, max 6.66 ms);
  the same round-0 single-frame pattern was present before (`284.13`/`274.29` ms).
- **Carousel-vertical is the heaviest non-popup group** but improved over
  `23b5486` at p95: raster p95 7.84–9.68 ms (selection -23.8%, pointer -12.7%,
  autoplay -9.4%, rebuild -9.4%), total p95 12.29–14.54 ms. `carousel-basic`
  pointer/selection/pointer p95 8.92–9.76 ms, total p95 11.84–13.67 ms.
- **UI build is not the bottleneck:** highest UI p95 is 5.51 ms
  (`select-search/open`), all states <5.6 ms; highest total p95 values are the
  same Select states plus carousel-vertical pointer/rebuild (14.54/14.10 ms).
- **Memory context:** final whole-process PSS median 149764 KiB = 146.3 MiB
  (range 142.6–181.8 MiB), RSS 249.3 MiB; `23b5486` was 159.3 MiB PSS / 263.5
  MiB RSS, `9f21f9ea` 149.2 MiB / 248.8 MiB. Non-popup states fell ~5–9% vs
  `23b5486`; Select popup states are 184.5–185.5 MiB PSS (+2–3% vs `23b5486`,
  near `9f21f9ea` 179.3–185.0 MiB). One process accumulates caches across trials;
  these are context snapshots, not per-state allocation attribution; GPU memory
  excluded.

## Diagnostic Select trace: derived vs measured (non-final)

A separate instrumented diagnostic trace was captured on the published
`23b5486` immutable APK (SHA `9327da30…51ed4`) before the freeze, with Perfetto
device v48.1 / trace_processor v60 (`sched_switch`, CPU/GPU frequency, CPU idle,
atrace app `gfx/view/input/res/wm`, SurfaceFlinger frame timeline, process stats;
288 MB trace buffers, 210.9 MB trace). It is **not** the final benchmark and not
a controlled A/B: trace overhead and a different context (battery 48→50%, temp
29.9→29.6 °C) apply. Raw trace and sanitized derived JSON:
PUBLIC `reference/results/phone-components-2026-12-30/diagnostic-select-trace-derived.json`;
raw trace gzip and raw protocol log PRIVATE
`build/phone-components-2026-12-30/select-trace/`.

"Measured" below is Flutter FrameTiming from that trace run's own protocol rows;
"derived" columns are trace slice/CPU wall times and whole-device GED samples
(3–5 samples/window at ~2.4 Hz in this runner). Slice durations overlap/nest and
are **not** GPU shader execution timestamps.

| State r | Measured Frames; raster p50/p95; total p95; tol. misses | Process CPU (ms); main / 1.raster CPU | Derived 1.raster `GPURasterizer::Draw` (ms, per frame) | Derived `AcquireNextSurface` wait (ms, % of Draw) | Derived `SurfaceFrame::Encode` (ms, per frame) | Derived `QueuePresentKHR` / `QueueSubmit` (ms) | GED whole-device: med MHz @ load%, max% |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `open` r0 | 97; 10.53/22.88; 43.28; 12 | 2087; 611 / 231 | 987 (10.39/f, n=95) | 711 (72%) | 134 (1.42/f) | 88 / 28 | 4 samples; 936 MHz @ 41%, max 87% |
| `query` r0 | 79; 2.66/4.30; 12.97; 0 | 650; 246 / 218 | 221 (2.77/f, n=80) | 24 (11%) | 117 (1.46/f) | 34 / 16 | 3; 850 MHz @ 63%, max 63% |
| `selection` r0 | 60; 2.95/14.83; 33.06; 3 | 1097; 463 / 195 | 334 (5.66/f, n=59) | 121 (36%) | 112 (1.89/f) | 62 / 19 | 5; 390 MHz @ 15%, max 99% |
| `open` r1 | 98; 10.80/22.87; 42.48; 8 | 1307; 556 / 263 | 1092 (11.26/f, n=97) | 811 (74%) | 147 (1.51/f) | 75 / 22 | 4; 826 MHz @ 29%, max 59% |
| `query` r1 | 78; 10.76/12.08; 15.38; 0 | 650; 242 / 218 | 820 (10.38/f, n=79) | 623 (76%) | 116 (1.47/f) | 35 / 15 | 4; 835 MHz @ 62.5%, max 63% |
| `selection` r1 | 62; 2.56/8.42; 28.70; 2 | 1106; 467 / 172 | 282 (4.62/f, n=61) | 84 (30%) | 95 (1.56/f) | 62 / 22 | 5; 390 MHz @ 18%, max 68% |

Derived-vs-measured observations (diagnostic only):
- Query was **bimodal within the same traced process**: r0 measured raster
  p50/p95 2.66/4.30 ms vs r1 10.76/12.08 ms. Total process CPU (650 vs 650 ms),
  main CPU (246 vs 242 ms), 1.raster CPU (218 vs 218 ms), `SurfaceFrame::Encode`
  (117 vs 116 ms; 1.46 vs 1.47 ms/frame), and QueuePresent/QueueSubmit
  (34/16 vs 35/15 ms) were effectively identical. The wall difference sits almost
  entirely in `AcquireNextSurface`/dequeue-buffer waiting inside
  `GPURasterizer::Draw` (24 ms / 11% in fast r0 vs 623 ms / 76% in slow r1).
  GED whole-device values were also close (850 MHz/63% vs 835 MHz/62.5%).
- Open round r0/r1 spent 72%/74% of raster wall time in `AcquireNextSurface`
  waiting; SurfaceFrame::Encode stayed ~1.4–1.5 ms/frame. Selection had both
  Flutter raster draws (59/61) and Android RenderThread draws (52/51 frames,
  148/145 ms RenderThread CPU, ~190 ms dequeueBuffer wall), so two render/consumer
  paths overlap there.
- This trace does not measure GPU shader execution time; GED is whole-device
  DVFS/load and not attributable to the app. It only shows that the observed
  query raster jump tracked buffer-acquisition/presentation pacing rather than
  encode/CPU work under tracing, and cannot causally explain the formal final
  deltas.

## Limits

- One physical device, light theme only; two rotated rounds per state; 1.2–2.4 s
  windows give ~60–146 frames/active trial so p99 is coarse (1–2 frames) and
  single-frame outliers create large p99/max values. Round-to-round and
  same-day context variation are material (see above), so small deltas should
  not be attributed causally without repeated controlled runs.
- FrameTiming excludes input-to-photon latency, display dropped frames, true GPU
  shader execution time and browser/rAF metrics; soft keyboard/IME was not opened
  in query (EditableText update path only); memory is whole-process PSS/RSS, not
  per-state attribution, and excludes GPU resident bytes.
- GED is whole-device loading/frequency, with actual busy-poll cadence ≈12–13 Hz
  in formal runs; not per-frame GPU time and not attributable to one component.
- No claim is made toward the user's 100× aspiration beyond these measured
  numbers.

## Evidence, checks and reproduce

- Final raw sanitized JSON (54/54 rows, stages, context, GED):
  PUBLIC `reference/results/phone-components-2026-12-30/native-final-d5d261a5.json`
  (no serial/PID/system logs).
- Today's published baseline JSON:
  PUBLIC `reference/results/phone-components-2026-12-30/native-opt-23b5486.json`;
  original baseline: `reference/results/phone-components-2026-12-29/native-final-9f21f9ea.json`.
- Diagnostic derived JSON:
  PUBLIC `reference/results/phone-components-2026-12-30/diagnostic-select-trace-derived.json`;
  raw trace/config private evidence:
  PRIVATE `build/phone-components-2026-12-30/select-trace/` (gzip trace 49 MB,
  raw protocol log, GED samples, metadata).
- Immutable final snapshot/APK/source-meta:
  PRIVATE `build/phone-components-2026-12-30/snapshot-d5d261a5/`,
  `build/phone-components-2026-12-30/source-meta-final.json`,
  `build/phone-components-2026-12-30/native-final.log`.
- Reproduce from PUBLIC `pkg/droplets_ui/example` with the snapshot tool/APK:

```sh
python3 tool/component_phone_profile.py /tmp/native-final.json \
  --serial "$ANDROID_SERIAL" \
  --apk /path/to/snapshot-d5d261a5/pkg/droplets_ui/example/build/app/outputs/flutter-apk/app-profile.apk \
  --source-meta /path/to/source-meta-final.json
python3 tool/summarize_component_phone.py /tmp/native-final.json
```

Focused checks: `PYTHONPATH=tool python3 -m unittest tool/component_phone_profile_test.py`
(6 passed), `flutter analyze --no-pub lib/component_phone_benchmark.dart
test/component_phone_benchmark_test.dart` (no issues), `flutter test --no-pub
test/component_phone_benchmark_test.dart` (5 passed) were run on the same harness
files included in the frozen snapshot.
