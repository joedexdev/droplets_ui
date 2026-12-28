# Visual Scoring Upgrade & Six-Port Measurements (2026-12-28)

## Scope & Provenance

- **Tooling updated (PRIVATE):**
  - [`tool/score_gallery.py`](/Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui/tool/score_gallery.py)
  - [`tool/test_score_gallery.py`](/Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui/tool/test_score_gallery.py)
- **Prior review addressed:** [`docs/reviews/helium-metrics-optics-2026-12-28.md`](/Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui/docs/reviews/helium-metrics-optics-2026-12-28.md) (Section H7).
- **Existing captures scored read-only (no new captures, no overwrites):**
  - Light: `build/fidelity-02/after/light/capture.json` — `pin: 64e81488d06060c6e5d3a4625a25d8fcf31afc0b`, `theme: light`, `viewport: 680x520`, `dpr: 1`, `warmupMs: 2400`, `clockStepMs: 16`, `densePhaseOnsetMs: 128`, `traceEndMs: 6000`, `flutterMainSha256: 1f0a7eec5c7e71f71c0890892da00a1fb5944659ff9a61615c122638ff9878f7`, `sourceIndexSha256: 3b3f8f14446844bcbb80ac2ee51e954d29c4a7975ce444eb47738f8296dc4134`, `driverSha256: 4648ea1905024b936277814d7d200e9956f42ebf5481f6458f0e626f60b793e7`, `motionDriverSha256: ad7abd9e03b24e53d339e890976ab87d753296be9cdfd5be415463188424896c`, `flutterBuildSummary.fileCount: 279` (17 demos listed).
  - Light orphan pair: `glass-tabs-vertical-{r,f}.png` (mtime `22:50`) exists in `build/fidelity-02/after/light/` from an earlier run and is **not** listed in the `23:00` `capture.json` (`1f0a7eec...`). Scored separately via `measure()` below; **do not treat it as verified against `1f0a7eec...`**.
  - Dark: `build/fidelity-02/after/dark/capture.json` — same `pin` and `flutterMainSha256: 1f0a7eec...` (7 demos listed; **5 of the 6 new ports have no dark capture**).
- **Important capture caveat:** These PNGs predate any `locale`/`timezoneId` pinning, glass-readiness gate, or dirty working-tree edits noted in `docs/reviews/helium-new-components-2026-12-28.md`.

## Metric Definitions & Honest Boundaries

All existing keys (`stageMAE`, `subjectMAE`, `overlap`, `peakMAE`, `peakOrigin`, and top-level `pin`/`theme`/`dpr`/`viewport`/`warmupMs`/`clockStepMs`/`flutterMainSha256`/`sourceIndexSha256`) are preserved verbatim, along with strict checks for missing `capture.json`/keys, invalid `pin`, empty/duplicate/path-traversal `demos`, non-static captures (`traceIntervalMs`/`hover`), missing PNGs, exact dimensions, `RGB`/`RGBA` mode with opaque alpha, and non-empty foreground masks in both renderers.

| Field(s) | Exact definition |
|---|---|
| `refPixels`, `flutterPixels`, `unionPixels`, `intersectionPixels` | Pixel counts of foreground masks `max(|rgb - bg|) > 14` (configurable `--threshold`). |
| `overlap` | Mask IoU `intersectionPixels / unionPixels`. |
| `overlapMAE` | Mean RGB abs error `mean(|r_c - f_c|)` over `ref & flutter`; `null` when `intersectionPixels == 0` (never reported as `0.0`). |
| `bbox`, `bboxPad`, `bboxPixels`, `bboxMAE` | Symmetric union bounding box of both masks at primary threshold, padded by `--bbox-pad` logical px (default `16`, scaled by `dpr`) and clamped to image bounds; `[x0, y0, x1, y1]` half-open. Captures faint shadows/rims below threshold `14`. |
| `stageRMSE`, `subjectRMSE`, `bboxRMSE` | RGB channel RMSE `sqrt(mean((r_c - f_c)^2))` over `0..255` for full stage, union mask, and padded bbox. |
| `stageErrorOver40Fraction`, `subjectErrorOver40Fraction`, `bboxErrorOver40Fraction` | Fraction of pixels where **mean RGB abs delta** `> 40` (strict inequality). Note: stricter than `max`-channel `> 40`, so values are smaller than max-channel counts reported in `helium-new-components-2026-12-28.md`. |
| `centroidDx`, `centroidDy` | **Unregistered** foreground mask centroid offset (`flutter - reference`, px). **Not image registration** — no images are shifted before scoring, and asymmetric extra/missing controls shift the centroid even when shared pixels align. |
| `lowOverlap`, `warnings` | Flags `overlap < 0.30` (configurable `--low-overlap`) with `warnings: ["low_overlap"]`. |
| `byThreshold` | Per-threshold stats (`"2"`, `"7"`, `"14"` by default via `--thresholds`) exposing mask areas, IoU, `subjectMAE`, `overlapMAE`, and padded `bboxMAE` for faint glass/shadows. |
| `flutterBuildSummary`, `driverSha256`, `motionDriverSha256`, `densePhaseOnsetMs`, `traceEndMs`, optional `locale`/`timezoneId`/`capturedAt`/`timing`/`browser`/`renderer`, `scoring` | Retained provenance and exact scoring parameters without duplicating the full 279-file hash map. |

**Intentionally omitted:** **SSIM** is not implemented (no local Gaussian/uniform windowing yet) and is explicitly noted in `report["scoring"]["ssimNote"]`.

## Skeptical Measurements — Six Newly Added Ports

### Primary threshold (`> 14`), padded bbox (`16 px`), `680x520 @ DPR=1`

| Theme | Demo | Provenance | `stageMAE` | `stageRMSE` | `stage>40` | `subjectMAE` | `subjectRMSE` | `subj>40` | `overlapMAE` | `bboxMAE` | `overlap` (IoU) | `refPx` / `fltPx` | `centroidDx, Dy` | `peakMAE` `@origin` | Flag |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---|
| light | `glass-carousel-basic` | `capture.json` (`1f0a7eec`) | 3.261 | 12.450 | 2.822% | 7.059 | 19.461 | 7.02% | 5.021 | 3.784 | 0.8696 | 141,690 / 124,230 | -4.630, -6.677 | 55.242 `@[0,200]` | - |
| light | `glass-carousel-vertical` | `capture.json` (`1f0a7eec`) | 1.269 | 6.860 | 0.692% | 3.911 | 13.871 | 3.01% | 1.410 | 2.025 | 0.8526 | 80,211 / 70,518 | +6.667, +13.777 | 12.296 `@[240,0]` | - |
| light | `glass-tab-bar-basic` | `capture.json` (`1f0a7eec`) | 1.753 | 5.762 | 0.301% | 18.848 | 23.249 | 6.57% | 13.970 | 5.729 | **0.2307** | 7,296 / 12,667 | -24.063, -15.337 | 23.545 `@[160,240]` | `low_overlap` |
| light | `glass-tab-bar-lens` | `capture.json` (`1f0a7eec`) | 3.536 | 8.263 | 0.612% | 21.332 | 25.039 | 7.82% | 24.783 | 13.377 | **0.1234** | 10,014 / 21,056 | -32.731, -22.725 | 22.730 `@[160,280]` | `low_overlap` |
| light | `glass-tabs-vertical` | **Orphan PNG** (`22:50`, not in `capture.json`) | 1.280 | 6.411 | 0.613% | 28.823 | 34.552 | 20.06% | 28.605 | 6.819 | **0.1805** | 2,741 / 10,018 | -43.719, -21.301 | 19.920 `@[240,200]` | `low_overlap` |
| light | `glass-select-search` | `capture.json` (`1f0a7eec`) | 0.632 | 6.407 | 0.156% | 15.498 | 42.407 | 7.34% | 1.925 | 1.164 | 0.6966 | 6,009 / 6,782 | -1.128, -16.692 | 28.492 `@[240,80]` | - |
| dark | `glass-tab-bar-lens` | `capture.json` (`1f0a7eec`) | 1.059 | 4.293 | 0.199% | 8.392 | 13.571 | 2.06% | 17.106 | 4.436 | **0.1624** | 34,084 / 5,556 | -31.744, +11.276 | 11.049 `@[280,200]` | `low_overlap` |
| dark | other 5 new ports | **Missing PNGs** | — | — | — | — | — | — | — | — | — | — | — | — | unmeasured |

### Multi-threshold foreground breakdown (`t = 2, 7, 14`)

| Theme | Demo | `t=2`: `ref`/`flt` · IoU · `sMAE` / `oMAE` / `bMAE` | `t=7`: `ref`/`flt` · IoU · `sMAE` / `oMAE` / `bMAE` | `t=14`: `ref`/`flt` · IoU · `sMAE` / `oMAE` / `bMAE` |
|---|---|---|---|---|
| light | `glass-carousel-basic` | 196,209/174,324 · 0.8807 · 5.826 / 5.366 / 3.678 | 184,692/156,206 · 0.8387 · 5.980 / 4.911 / 3.710 | 141,690/124,230 · 0.8696 · 7.059 / 5.021 / 3.784 |
| light | `glass-carousel-vertical` | 110,019/93,774 · 0.7992 · 3.919 / 2.080 / 2.011 | 102,847/83,316 · 0.7648 · 3.954 / 1.557 / 2.025 | 80,211/70,518 · 0.8526 · 3.911 / 1.410 / 2.025 |
| light | `glass-tab-bar-basic` | 53,833/22,151 · 0.4087 · 11.037 / 15.559 / 3.599 | 31,720/17,390 · 0.3759 · 14.289 / 16.420 / 3.873 | 7,296/12,667 · 0.2307 · 18.848 / 13.970 / 5.729 |
| light | `glass-tab-bar-lens` | 99,284/36,838 · 0.3683 · 12.245 / 18.389 / 9.807 | 66,335/28,472 · 0.2880 · 14.760 / 20.559 / 12.071 | 10,014/21,056 · 0.1234 · 21.332 / 24.783 / 13.377 |
| light | `glass-tabs-vertical` *(orphan)* | 37,927/34,184 · 0.8917 · 11.746 / 12.098 / 5.742 | 32,441/29,458 · 0.7483 · 12.311 / 11.120 / 6.061 | 2,741/10,018 · 0.1805 · 28.823 / 28.605 / 6.819 |
| light | `glass-select-search` | 22,448/22,284 · 0.7605 · 8.692 / 8.004 / 0.779 | 16,169/11,541 · 0.4073 · 9.862 / 5.963 / 0.856 | 6,009/6,782 · 0.6966 · 15.498 / 1.925 / 1.164 |
| dark | `glass-tab-bar-lens` | 43,078/35,076 · 0.8141 · 7.495 / 8.187 / 4.409 | 36,063/34,770 · 0.9636 · 8.153 / 8.224 / 4.409 | 34,084/5,556 · 0.1624 · 8.392 / 17.106 / 4.436 |

### Diagnostic proof on previously flagged demos (`capture.json`, `1f0a7eec...`)

| Theme | Demo | Why single-threshold `subjectMAE` misled |
|---|---|---|
| light | `glass-tabs-basic` | `subjectMAE=122.779`, `subjectRMSE=149.091`, `subj>40=72.16%`, `overlap=0.2464` (`low_overlap`), while `overlapMAE=46.221` and `bboxMAE=13.327`. At `t=2`, `ref=18,214 / flt=14,320`, `overlap=0.6131`, `subjectMAE=43.745`, `overlapMAE=16.661`. The `>14` mask strips the soft glass track, isolating shifted text glyphs. |
| light | `glass-button-group-split` | `overlap=0.1200` (`low_overlap`, `ref=4,570 / flt=13,892`) and `overlapMAE=60.726 > subjectMAE=39.137`, showing real shading/opacity error *inside* the shared region plus faint-track mismatch (`t=2` IoU `0.6637`). |
| light | `glass-card-basic` | High IoU (`0.8513`), so `overlapMAE=17.794` closely tracks `subjectMAE=19.505`, while `peakMAE=61.639` and `subj>40=11.73%` expose localized high error (`bboxMAE=13.272`, `stageRMSE=19.507`). |
| dark | `glass-search-basic` | At `t=14`, `ref=21,946 / flt=3,780` (`overlap=0.1719`, `low_overlap`). At `t=7`, `ref=23,685 / flt=23,702` (**`overlap=0.9979`**!). The `>14` threshold bisected the dark glass surface tone. |

Overall `lowOverlap` counts in the `1f0a7eec...` captures: **4/17** light (`glass-tabs-basic`, `glass-button-group-split`, `glass-tab-bar-lens`, `glass-tab-bar-basic`) and **2/7** dark (`glass-search-basic`, `glass-tab-bar-lens`).

### Key skeptical takeaways on the six new ports

1. **Carousels look better in `subjectMAE` than in tail error:** `glass-carousel-basic` has `subjectMAE=7.059`, yet `stageRMSE=12.450`, `subj>40=7.02%`, and `peakMAE=55.242 @[0,200]`. `glass-carousel-vertical` has `subjectMAE=3.911` and `overlapMAE=1.410`, yet `subj>40=3.01%` and `centroidDy=+13.777` (mask/content asymmetry, not registration).
2. **`glass-select-search` hides sharp localized error behind a low `overlapMAE`:** `overlapMAE=1.925` and `stageMAE=0.632`, yet `subjectRMSE=42.407`, `subj>40=7.34%`, and `peakMAE=28.492 @[240,80]`.
3. **Tab bar / vertical tab `>14` IoU collapses because of threshold sensitivity, not pure disappearance:** `glass-tab-bar-lens` (dark) jumps from `overlap=0.1624` (`t=14`) to **`0.9636`** (`t=7`), and `glass-tabs-vertical` (light orphan) jumps from `0.1805` (`t=14`) to `0.7483` (`t=7`) / `0.8917` (`t=2`). Meanwhile `glass-tab-bar-basic` and `glass-tab-bar-lens` (light) still show genuine `t=2` area loss (`ref=53,833 / flt=22,151` and `ref=99,284 / flt=36,838`, reflecting missing/weaker soft shadows/bleed in Flutter).
4. **Dark coverage is incomplete:** only `glass-tab-bar-lens` has a dark capture among the six new ports; the other five require fresh, readiness-gated captures with pinned `locale`/`timezoneId` before claiming dark-mode parity.

## Verification

- `uv run --with numpy --with pillow python3 -B -m unittest discover -s tool -p 'test_score_gallery.py' -v` — **7/7 OK** (`0.023s`), covering:
  - existing 4: `test_identical_subject_has_zero_error`, `test_shift_counts_both_silhouettes`, `test_blank_pair_fails`, `test_peak_in_partial_tile`
  - new 3: `test_faint_shadow_captured_by_bbox_and_low_thresholds`, `test_partial_shift_separates_overlap_mae_and_warns_low_overlap`, `test_score_strict_checks_and_provenance` (missing PNG, wrong size, invalid pin, non-opaque RGBA, blank renderer, provenance retention, SSIM disclaimer)
- `python3 -B -m unittest -v tool/test_score_gallery.py` — **7 skipped cleanly** when optional Pillow/NumPy are absent from system Python.
