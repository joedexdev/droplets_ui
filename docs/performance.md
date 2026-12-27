# Performance experiments

Start with [scene selection and Android device measurements](scene-performance.md)
for the portable renderer. The [native GPU benchmarks](../pkg/droplets_ui_gpu/example/tool/PRODUCTION_BENCHMARK.md#wave-3-archived-results)
measure a separate experimental backend.

## Widgets modal sampling

The macOS debug integration test `dialog_radial_native_test.dart` reported
zero mean error for its warp oracle on entry (13,964 samples), at rest
(15,144) and on exit (15,000). Entry and exit mapping checks passed too.
These samples compare optical rendering with the shader oracle. They
measure neither React visual parity nor release frame times. Escape on
a focused editor initially left the sheet of text visible. The route
now handles Escape on dismissible dialogs outside active composition.
Both native cases passed on rerun.


## Automatic button cohesion · 2026-12-20

[Metal profile samples](../reference/results/widgets-controls/cohesion.json)
use 80 × 48 capsules with a 2 px gap, synchronized hover, DPR 2, 60 Hz.
Build the normal grid target with `--dart-define=COHESION_PROFILE=true`
to alternate joined and independent optics. The first attempt returned
zero joined bodies and was rejected. The recorded run includes an idle
lead-in and checks the actual suppression count after warmup.

| Count | Joined raster p95, ms | Independent raster p95, ms |
| --- | --- | --- |
| 2 | 1.067, 1.531 | 0.993, 0.904 |
| 4 | 1.654, 1.525 | 0.914, 0.920 |

One warm capture, zero replacements, zero build or raster stages over
8.33 ms. These are framework timings on a 60 Hz display. The union adds
visible pixels and member-dependent shading. Keep it for fidelity. A
promising next experiment is pruning empty shadow tiles for separated
pairs while preserving identical alpha across the whole caster.


## Widgets button grid · 2026-12-20

[Profile samples](../reference/results/widgets-controls/button-grid.json)
compare 126448e and 52dce01 on macOS arm64, Flutter 3.50.3, Metal Impeller,
DPR 2 and a 60 Hz display. The benchmark alternates hover via widget states.
This is a static scene with independent buttons. There is no merged optical
work or pointer dispatch. Each six-second window reused one warm capture.
At 64 buttons build p95 was 5.094 and 5.034 ms before, 4.932 and 4.548 ms
after. Raster p95 moved in both directions, 2.707 and 2.736 ms before,
3.137 and 2.540 ms after. At 32 controls the second candidate run had one
frame over 16.67 ms. The 90/120 counts are threshold comparisons only.
FrameTiming measures framework stages, excluding physical display latency.
Discard the first unbounded runs because they included drain frames.

To reproduce, use independent copies of each revision. Copy revision 310565c of
`example/lib/button_profile_benchmark.dart` into both examples. For the
legacy control comparison only, replace the Widgets import and WidgetsApp
host in both temporary copies with the material_ui import and
`runApp(const MaterialApp(home: Material(child: _Grid())));`.
Build with `flutter build macos --profile -t lib/button_profile_benchmark.dart`.
Run the two Profile executables in candidate, baseline, baseline, candidate
order. Collect GRID_RESULT lines. The normal harness uses WidgetsApp.


Do not compare frame rate across different quality/source paths. Each optical
comparison needs the same pixels, dimensions, motion, freshness and foreground.

## 2026-12-19 · Range and spring experiments

The [integrated preview](beta-progress.md#native-range-results) adds native
Mac measurements, an allocation comparison for changing intervals, a
rejected texture crop and a reproducible multi-process runner.

See the [engineering review](performance-review.md) for the Windows range
trial analysis, Apple M5 spring rerun and proposed raster and fidelity tests.
The experiment is separate from main. Its 32× reduction in listener calls
measures one synchronous burst.

## 2026-12-12 · Idle slider rebuilds

A Flutter widget test rebuilds four settled sliders with new closures and
unchanged values. Immediately after that pump, the binding reported four
transient callbacks on `9c5f89c` and zero after the fix. The test also taps
the first control and verifies the replacement callback runs. Reproduce in
`pkg/liquid_ui` with `flutter test test/liquid_reference_track_controls_test.dart
--plain-name "resting sliders"`. This measures avoided scheduling only.
The [paired gallery review](visual-audit.md) uses headless screenshots,
which cannot establish raster latency or throughput.

## Historical experiment outcomes

1. **Runtime Shaders beat `flutter_gpu` on fresh & multi-surface scenes:**
   Offscreen `flutter_gpu` (`Texture.fromImage` / `asImage`) improved median
   throughput only on retained single-lens microbenchmarks and lost on every
   fresh-source and multi-lens workload due to offscreen target export & RSS
   overhead. Direct Flutter **Runtime Shaders** remain the production default.
2. **Specialized static shader variants eliminated monolithic stalls:**
   Splitting the `571 KB` monolithic shader into specialized variants (edge,
   radial, bezel × clear/frost × press/reflection/prefiltered) eliminated native
   compilation/execution stalls and kept uniform ABI intact.
3. **1-Read Separable Prefiltered Gaussian Frost + Zero-Alloc Dart Runtime
   delivered the biggest real speedup (2026-12-10, Linux Impeller AOT):**
   Replacing 128-read (edge) and 384-read (bezel) per-fragment frost loops with
   hardware-linear separable prefiltered textures (`1–3` reads/px) plus
   zero-allocation Dart hot paths cut raster p95 by **2.07×–2.77×**, build p95
   by **2.20×–2.34×**, and max raster spikes by **>5.3×** at `reference`
   quality.
4. **What did NOT win (rejected experiments):**
   - Full-frost sharp-sample elimination regressed moving-live raster p95
     (`7.15 → 8.10 ms`) and failed pixel equivalence → **rejected**.
   - Regional crop capture (`liquid_scene_capture_plan.dart`) cut pixel area by
     60–68% but failed strict byte-identical boundary rounding (1-level edge
     diff) → **held out of production**.

---

## 2026-12-10 — Linux Impeller AOT Profile Optimization Cohort

Host: Linux x64, Flutter **3.50.2**, Dart **3.14.2**, Impeller OpenGLES AOT
Profile (`pkg/liquid_ui/example/lib/production_benchmark.dart`), `reference`
quality, before vs after:
- **Shader changes:** 1-read separable hardware Gaussian prefiltered frost
  (`surface_{edge,radial,bezel}_frost_prefiltered.frag`,
  `surface_edge_frost_press_prefiltered.frag`) with bounded per-sigma caches on
  `LiquidSceneFrame` & explicit `LiquidSurface`, plus zero-MAE algebraic wins
  (flat-interior SDF/normal skip on 60–85% of pixels, deferred `base` read,
  `frostMix >= 0.9999` `lensSplit` skip, collapsed `lensDim`, multiply-chain
  Fresnel, precomputed gather spiral, symmetric paired Gaussian sweep).
- **Dart runtime changes:** Synchronous `LiquidShaderPrograms.cachedAsset`,
  zero-alloc uniform binders & `Paint` reuse, replaced all 45 `MediaQuery.of`
  calls with aspect selectors, zero child rebuilds during `LiquidLens` spring
  ticks, hoisted dark `LiquidTheme._darkDefault`.

| Workload (`reference` quality) | Metric | Before (µs) | After (µs) | Speedup |
| --- | --- | ---: | ---: | ---: |
| `explicit/large` | Build p95 | 1,371 | 623 | **2.20×** |
| `explicit/large` | Raster p95 | 5,494 | 2,277 | **2.41×** |
| `explicit/large` | Raster max | 14,247 | 2,645 | **5.39×** |
| `scene/multi` | Build p95 | 2,455 | 1,105 | **2.22×** |
| `scene/multi` | Raster p95 | 6,588 | 2,381 | **2.77×** |
| `scene/multi` | Raster max | 14,701 | 2,747 | **5.35×** |
| `live/multi` | Build p95 | 1,943 | 831 | **2.34×** |
| `live/multi` | Raster p95 | 6,661 | 3,215 | **2.07×** |

Optical calibration verified on the same Linux Impeller GPU host (`surface_test.dart`):
`edge-isolated-1x` MAE `0.051`, `edge-isolated-2x` MAE `0.047`,
`frost-isolated-1x` MAE `2.623` (p95 `7`, `outsideMaxError 0`),
`LIVE_SURFACE` MAE `0.000027`/`0.0`.

---

## Experiment Protocol & Historical Windows Matrix

| Experiment | Evidence required |
| --- | --- |
| E00 portable baseline | No effect and stock blur; device frame timings |
| E01 runtime shader | Orientation, outside pixels and displacement, then matched timings |
| E02 engine filter | Backdrop pixel correctness, capture reach, motion and DPR |
| E03 Flutter GPU interop | Native texture import/output, clear pass; separate correctness test |
| E04 GPU optical pass | Same source and optical equations as E01; actual texture and composition costs |
| E05 optimization trials | Single/multiple shapes, cache, blur and merge; quality held fixed |

For performance acceptance use profile/release, >=5 seconds warmup, three
independent >=30-second trials, alternate order and keep raw timings. UI and
raster durations are not GPU hardware time. Separate cold start, idle and
capture costs. Record exact commit, SDK, renderer, device, DPR and refresh rate.
Do not use debug integration tests as GPU performance measurements.

The [physical Android trials](visual-audit.md#android-and-simultaneous-touches--2026-12-13)
cover four moving frosted surfaces. Matched mobile competitor timings and
sustained simultaneous button fusion remain open.

## 2026-12-08 — correctness checkpoint (Windows debug)

- E01/E02: real explicit and backdrop pixel tests passed; each changed 1547
  pixels, with no input Y flip. The test checks unchanged corner samples.
- E03: Flutter GPU image round trip byte-exact; offscreen blue clear verified.
- E04: same 512x288 synthetic input and shared optical GLSL, lens ROI
  x=[130,382), y=[75,213), 104328 RGB channel samples. MAE=0, p95=0,
  inputFlip=false, outputFlip=false, linear=false, runtimeFlip=false.
- E04 is not upstream fidelity validation or a performance measurement.
  Both renderers use the provisional optical model. The adapter comparison
  searches orientation and sampling candidates, so preserve the selected
  configuration for repeat timing runs. No hardware GPU counters collected.

## 2026-12-08 — Windows matched offscreen profile matrix

Host: Ryzen 5 3500U / Radeon Vega 8, driver 31.0.21923.11000; 60 Hz,
10,607,665,152 bytes reported physical memory. Flutter 3.50.0, Dart 3.14.0,
Impeller OpenGLES. The complete raw capture is
`reference/results/windows-profile-matrix.json`; reproduction commands and
metric definitions are in `experiments/flutter_gpu_probe/WINDOWS_BENCHMARK.md`.
Five scenarios, two adapters, three repetitions (2 s warmup / 6 s timed per
trial). All 10 matched-pixel preflights passed; maximum MAE 0.000249/255,
p95 zero. This is a short screening matrix, not the PRD's 30 s acceptance run.

Median of three trial statistics (cycle times are wall-clock ms, not GPU time):

| Workload | Adapter | Cycles/s | Cycle p50 | Cycle p95 | Cycle p99 | Capture p50 | Render p50 | Composition p50 | Peak process RSS MiB |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 320×180 retained | Runtime | 43.43 | 17.02 | 34.16 | 98.61 | 0 | 11.62 | 8.09 | 2811 |
| 320×180 retained | GPU | 57.28 | 16.86 | 18.07 | 33.02 | 0 | 8.34 | 8.49 | 3107 |
| 640×360 retained | Runtime | 26.70 | 18.47 | 129.82 | 264.94 | 0 | 14.21 | 7.85 | 2288 |
| 640×360 retained | GPU | 38.44 | 16.93 | 66.78 | 165.53 | 0 | 6.82 | 10.54 | 3084 |
| 640×360 scroll | Runtime | 3.31 | 201.09 | 750.86 | 1400.38 | 169.22 | 2.99 | 6.02 | 893 |
| 640×360 scroll | GPU | 1.97 | 353.04 | 1781.39 | 1781.39 | 335.58 | 3.79 | 9.40 | 764 |
| 640×360 DPR2 three lenses | Runtime | 22.73 | 32.60 | 149.52 | 262.70 | 7.82 | 9.28 | 10.16 | 4311 |
| 640×360 DPR2 three lenses | GPU | 11.60 | 40.56 | 149.69 | 832.34 | 8.14 | 19.61 | 11.47 | 3172 |
| 960×540 DPR2 three lenses | Runtime | 13.78 | 49.89 | 310.29 | 524.34 | 13.45 | 14.98 | 9.42 | 4856 |
| 960×540 DPR2 three lenses | GPU | 7.40 | 33.91 | 658.98 | 1874.96 | 12.45 | 12.38 | 9.05 | 4717 |

Peak RSS is the maximum of the sampled per-trial peaks, not GPU memory.
The raw data includes UI/raster distributions, process kernel/user CPU deltas,
estimated skipped refresh intervals, setup/first-frame observations and raw
cycles. Composition is UI scheduling through endOfFrame, not presentation.
No hardware GPU counters or observed dropped-frame counts are available.

GPU improves median throughput in the two retained workloads, but loses in all
three fresh-source workloads. The extremely large tails and multi-GiB RSS (and
cross-trial carryover on this shared host) mean the results are not a reliable
steady-state speed ranking or release acceptance. Re-run individual scenarios
in fresh processes, with controlled memory pressure and long trials. Reusing
the retained source removes repeated capture work when freshness permits;
retained and moving content are distinct semantics and must not be swapped
silently. The benchmark reuses runtime shaders and GPU pipeline/vertex buffer,
but creates fresh output targets to avoid overwriting composited images.
Direct production runtime drawing avoids this particular offscreen export loop;
its actual throughput needs a separate profile test. Do not add an atlas or
target-pooling policy until measured and synchronized correctly.

Exact benchmark assets (before the later frost/corner refinements) are saved
in `reference/results/benchmark-assets/`. Shared GLSL SHA256:
`66b0e3dfad416bcf6c8f78bec6530bea3b97c9befb99fc3b050d3b6b883bf147`.
GPU shaderbundle SHA256:
`4e603705a188aae4f6424a1c82fac5eea77686a1192828b3583c331735c62ebb`.
Compiled runtime asset SHA256:
`cae7ff4a8400538e9f4818fdddf1c99dade2c82ab17ee0d54f0aab75a9648bc`.
The measured profile app emitted BENCH_DONE with all 30 trials, then disconnected
normally. The preceding analyze command reported one unnecessary import (fixed).

## 2026-12-08 — direct production Profile smoke

The new benchmark uses the actual public LiquidSurface API, not the earlier
offscreen probe, with three separate processes from one hashed Profile bundle.
On the same host, small 320x240 scrolling workload, efficient quality,
1 s warmup and 2 s timed, the committed phases/s for baseline, explicit and
live were 30.29, 30.10 and 30.03 respectively. Raster p95 was 3.208, 4.576
and 5.448 ms; peak sampled process RSS was 113.81, 114.57 and 105.14 MiB.
All three activity/exterior preflights passed. However, the explicit/live
matched-pixel comparison failed (RGB MAE 9.9322, p95 60, 28003 changed
pixels), so their timings are diagnostic and not a quality-equivalent ranking.

The first baseline run wrote a complete report but the Windows PowerShell
5.1 launcher lost its exit code. The corrected launcher retains the process
handle immediately; the repeated three-mode batch passed all exit/report,
source/binary integrity and artifact checks. See the reproduction guide in
`pkg/liquid_ui/example/tool/PRODUCTION_BENCHMARK.md`. The retained static
background cohort is separate from scrolling and evaluates reference quality.

### Sustained retained reference-quality cohort

Nine fresh processes, four moving surfaces over a static 640x360 background,
5 s warmup and 30 s measurement each. All three static explicit/scene pixel
comparisons passed at MAE 0/p95 0 (105156 changed pixels each). The scene
published two captures per process, including deliberate preflight refresh.
Median trial statistics (milliseconds; RSS is peak across trials):

| Path | Phases/s | UI p95 | Raster p95 | Raster p99 | Total p95 | Cycle p95 | RSS MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Baseline | 60.636 | 0.542 | 4.469 | 5.652 | 6.452 | 18.055 | 116.12 |
| Explicit | 60.824 | 0.976 | 8.531 | 10.731 | 11.017 | 17.940 | 118.24 |
| Scene | 61.235 | 1.027 | 10.962 | 13.870 | 13.689 | 17.960 | 110.40 |

The shared scene was not faster by median raster tail in this workload.
The difference in committed phase rates is not evidence of presentation FPS.
The intended alternating order was baseline/explicit/scene, then reverse,
then forward; the third repetition actually remained reversed because the
PowerShell array was not independently cloned. The launcher now clones the
array before reversal; the raw observed order and input hashes remain intact.
Source/bundle integrity passed in the measured batch. Raw reports, pixel
preflights and provenance are in `reference/results/production-milestone/`
under `production-smoke` and `production-retained-reference`; frozen bundles
remain locally under ignored `.dart_tool/`. The retained subset satisfies
the duration/repetition protocol, not the full cross-workload, competitor,
hardware or platform performance gates.

## Renderer convergence: notification and preflight improvements

The current Windows native scene regression validates same-configuration
background replacement (freshness RGBA MAE 9.303704, matching explicit
RGBA MAE 0) while the inherited consumer build count remains 2. Separate
DPR1/2 capture tests still match explicit output exactly and retain the
expected capture counts. These debug tests establish fewer inherited
rebuilds for the tested publication path, not a sustained Profile speedup.

The production Profile harness now checks phases 0, 30 and 90 for moving
cases, outside the timed loop; the retained cohort preserves its single
phase-30 check and capture count. New batches retain each PNG/raw RGBA
preflight. The comparison tool requires matched phase lists and reports
the worst MAE/p95 across them; legacy reports remain readable without
retroactively upgrading their single-phase evidence. The launcher verifies
each phase artifact before accepting a process report. Re-run current-source
matched cohorts before making performance claims.

### Current-source moving Profile smoke

Portable checkpoint `7d2c275` plus the recorded benchmark working-tree
changes: three fresh processes, one frozen AOT bundle, efficient quality,
320×240 moving source, 1 s warmup and 2 s timed. Explicit/live matched
changed-region RGB MAE by phase: 0.000096, 0.007359, 1.763401; p95 0, 0, 9.
All three phase gates pass (previous single-phase MAE 9.9322/p95 60).
All mode-specific exterior maximum errors are zero.

| Path | Committed phases/s | Raster p95 ms | Raster p99 ms | Capture p50 ms | Peak sampled process RSS MiB |
| --- | ---: | ---: | ---: | ---: | ---: |
| Baseline | 30.55 | 3.329 | 3.875 | 3.624 | 118.1 |
| Explicit | 30.27 | 4.574 | 6.001 | 4.765 | 116.8 |
| Live | 29.90 | 5.812 | 7.711 | 5.183 | 114.0 |

Live has higher raster tails in this screening run; do not claim a speedup.
Phase 90 has the largest residual discrepancy despite passing; investigate
source coordinates/frost sampling and the staged composition before claiming
full convergence. Raw results, hashes and captures are in
`reference/results/convergence/production-moving-smoke/`; the frozen bundle
remains under `.dart_tool/convergence-moving-smoke/profile-bundle`.
This is not the required sustained multi-run protocol or competitor ranking.
