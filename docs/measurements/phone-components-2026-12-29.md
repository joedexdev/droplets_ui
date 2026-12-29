# Phone component measurements · 2026-12-29

> Measured from the final PUBLIC runtime commit `9f21f9ead5ee2d1b66f5c4aec6b4345cc8924655`
> via an immutable `git archive` snapshot plus harness-only benchmark/tool/test files
> (the dedicated benchmark package id is a snapshot-only rename).

Native Flutter profile measurements of the six new component demos on a physical Android 15
phone, plus a short actual-phone Chrome CDP baseline of the archived immutable React reference
build. Native FrameTiming and browser rAF are **different metrics** and are not compared as
the same clock.

## Environment and provenance

- Device: M2007J22G (`cannong`, mt6853), Android 15 / API 35; no serial or process identifiers retained.
- Display: 1080×2340 physical, 440 dpi → **2.75 DPR**, render rate **60.0 Hz**; logical viewport **392.73×850.91** (derived from per-trial stage rects; the harness startup MediaQuery read reported 0×0/DPR 1 before platform metrics propagated, see caveat below).
- App: dedicated test package `com.example.droplets_ui_bench` (renamed only inside the snapshot; normal gallery package left installed), Flutter 3.50.4 / Dart 3.14.4 / engine 6aa67838bbe1e919781ec2a6ce134be17d726f7e, profile ARM64 (`lib/component_phone_benchmark.dart (profile, android-arm64, COMPONENT_PHONE_ROUNDS=2)`), light theme, `DropletQuality.reference`.
- Native harness: `pkg/droplets_ui/example/lib/component_phone_benchmark.dart`; collector: `pkg/droplets_ui/example/tool/component_phone_profile.py`; table renderer: `pkg/droplets_ui/example/tool/summarize_component_phone.py`.
- Native source hashes: benchmark Dart `ca300dedb9fe571f9e6a41e31f2ce55a789fa4ce99fc6b712b18bc0eb4bdedcc`, library tree `9f73e85289ced484dabb82d3dd55f89cca2f6810fe01c00c6d3810852bfbb670`, tool `1ee54aed91218a27d1a418f0a917ac775fc62ebf11dabf81f4deb181f77814a7`, APK `695bc557f10c72c9a0dffc4c006c7402b7028fdfdc55c272a3c69a343658b29d`. (The public harness copy was later reformatted by `dart format` to `0049b1149b9d915227294be175269ac1ce0112c4e2ff91b8c1c7a8d1871a9282`; wrapping-only diff.)
- Metric definition: `ui.FrameTiming.buildDuration` (UI), `rasterDuration` (raster), `totalSpan` (includes scheduling/vsync wait). Budget **16.667 ms** from 60.00 Hz; tolerance **+0.5 ms** → **17.167 ms**. Over-budget = build or raster over the limit.
- Schedule: 54 measured windows = 27 component/state pairs × 2 rotated rounds (`round 0` unrotated, `round 1` shifted by 11 entries), ordered to spread thermal drift. Per-state windows: idle 1.2 s; rebuild/selection/pointer 1.6 s; autoplay 2.4 s after 0.9 s warm-up; select open/query 1.7 s; select selection 2.1 s; 0.3 s unmeasured mount settle; 0.6 s drain before unregistering the timing callback.
- State fixtures: fresh remount per window; `rebuild` re-creates the public demo widget each frame via a host ticker (State preserved, demo `build` re-runs); `autoplay` taps the real Play control; `selection` dispatches real touch pointer events at measured widget centers (carousel indicator dots, tab-bar slots, vertical track rows, select rows); `pointer` dispatches real touch down/move/up drags over the carousel/tab bar/vertical track; `open` taps the trigger then an outside barrier point; `query` drives `EditableTextState.updateEditingValue` with `a → an → turkiye → zzz → empty` (real IME update path, no platform soft keyboard); `selection` opens the popup and taps visible city rows.
- Collector: 54 samples; adbd originally non-root (`service.adb.root=0`, shell uid) → rooted read-only for GED sampling → **restored to shell: True**; `ro.debuggable=1`. Awake at start/end: True/True. Never changed governors, thermal/battery/animation/display settings.
- Context: per-trial PSS/RSS from `dumpsys meminfo -s`; battery/thermal from `dumpsys battery` / `dumpsys thermalservice` at run start and end; GED `current_freqency`/`gpu_utilization` sampled ~2 Hz as root (median of samples inside each host-timed window; 1629 total readings, poll errors 0).

## Native Flutter profile results (2 rotated rounds)

Values are medians of the per-round percentiles/medians; `Frames per round` lists frames retained in each rotated round; `Over budget (tol.)` sums missed frames across rounds, first against 16.667 ms then against the +0.5 ms tolerance.

| Component / state | Frames per round | UI p50/p95/p99 (ms) | Raster p50/p95/p99 (ms) | Total p50/p95/p99 (ms) | Over budget (tol.) | PSS/RSS med. (KiB) | GED median |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| `carousel-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 152566/252472 | 0.0% @ 552.5 MHz |
| `carousel-basic/rebuild` | 98/98 | 3.22/5.14/6.46 | 3.32/5.92/7.09 | 7.56/11.12/12.13 | 0 (0) | 154115/256776 | 67.0% @ 400.0 MHz |
| `carousel-basic/autoplay` | 146/146 | 1.56/2.69/3.40 | 4.65/10.63/17.70 | 7.28/14.20/20.18 | 4 (3) | 151674/254476 | 53.5% @ 570.0 MHz |
| `carousel-basic/selection` | 97/97 | 2.00/3.75/8.53 | 4.76/9.13/10.59 | 7.99/12.50/16.35 | 0 (0) | 152018/254836 | 67.0% @ 390.0 MHz |
| `carousel-basic/pointer` | 97/97 | 1.81/3.32/4.42 | 4.61/9.14/12.97 | 7.59/12.98/16.49 | 0 (0) | 152234/255230 | 68.5% @ 390.0 MHz |
| `carousel-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 152281/255278 | 0.0% @ 390.0 MHz |
| `carousel-vertical/rebuild` | 98/98 | 3.92/5.25/5.46 | 5.19/8.67/10.54 | 10.33/14.35/16.69 | 0 (0) | 152550/255560 | 49.5% @ 884.0 MHz |
| `carousel-vertical/autoplay` | 146/146 | 2.01/3.37/4.48 | 5.37/8.43/10.62 | 8.34/12.45/14.97 | 0 (0) | 150883/253870 | 57.0% @ 745.0 MHz |
| `carousel-vertical/selection` | 97/98 | 2.29/4.32/6.91 | 5.28/9.10/10.73 | 8.64/12.97/16.00 | 0 (0) | 150422/253240 | 59.5% @ 728.5 MHz |
| `carousel-vertical/pointer` | 97/97 | 2.81/3.87/4.89 | 6.46/10.60/12.39 | 10.14/14.76/17.04 | 0 (0) | 150980/253798 | 70.0% @ 577.0 MHz |
| `tab-bar-basic/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 150552/253394 | 0.0% @ 731.0 MHz |
| `tab-bar-basic/rebuild` | 98/98 | 1.91/2.68/3.72 | 3.02/4.98/6.07 | 5.77/7.93/9.21 | 0 (0) | 148519/252250 | 19.5% @ 431.5 MHz |
| `tab-bar-basic/selection` | 82/98 | 1.46/2.83/5.42 | 3.26/6.07/144.74 | 5.63/9.62/150.34 | 1 (1) | 151524/255306 | 25.5% @ 390.0 MHz |
| `tab-bar-basic/pointer` | 98/98 | 1.46/2.61/5.20 | 3.69/6.33/7.90 | 6.12/9.21/11.30 | 0 (0) | 151880/255656 | 26.0% @ 390.0 MHz |
| `tab-bar-lens/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 151645/255440 | 0.0% @ 390.0 MHz |
| `tab-bar-lens/rebuild` | 98/98 | 2.59/3.63/5.13 | 2.70/5.47/6.39 | 6.61/9.27/11.59 | 0 (0) | 151254/255094 | 37.0% @ 390.0 MHz |
| `tab-bar-lens/selection` | 98/98 | 1.87/3.32/4.13 | 3.07/5.64/7.43 | 6.15/9.42/10.54 | 0 (0) | 151268/255094 | 41.5% @ 390.0 MHz |
| `tab-bar-lens/pointer` | 98/98 | 1.70/3.07/3.90 | 3.38/6.41/8.61 | 6.22/9.93/11.65 | 0 (0) | 151683/255518 | 41.5% @ 390.0 MHz |
| `tabs-vertical/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 151966/255802 | 0.0% @ 390.0 MHz |
| `tabs-vertical/rebuild` | 98/98 | 2.59/3.14/3.77 | 3.48/5.45/6.45 | 6.83/9.20/10.52 | 0 (0) | 151766/255606 | 18.0% @ 390.0 MHz |
| `tabs-vertical/selection` | 97/97 | 1.28/2.79/4.99 | 3.32/5.86/6.70 | 5.42/8.97/11.03 | 0 (0) | 151978/255832 | 21.25% @ 390.0 MHz |
| `tabs-vertical/pointer` | 98/98 | 1.31/2.78/3.48 | 3.50/4.99/7.32 | 5.85/8.03/10.73 | 0 (0) | 151836/255674 | 22.0% @ 390.0 MHz |
| `select-search/idle` | 0/0 | —/—/— | —/—/— | —/—/— | 0 (0) | 151573/255426 | 0.0% @ 390.0 MHz |
| `select-search/rebuild` | 98/98 | 1.82/2.21/2.57 | 3.30/5.34/6.50 | 5.99/8.44/9.83 | 0 (0) | 151981/255818 | 17.0% @ 390.0 MHz |
| `select-search/open` | 96/94 | 1.76/6.69/14.62 | 8.13/24.68/49.27 | 11.63/49.19/90.77 | 20 (19) | 182294/290214 | 44.75% @ 914.75 MHz |
| `select-search/query` | 77/78 | 1.33/5.19/8.99 | 2.15/4.33/6.28 | 4.28/9.60/13.63 | 0 (0) | 179313/286376 | 61.5% @ 853.75 MHz |
| `select-search/selection` | 62/62 | 1.46/6.86/9.89 | 8.13/20.16/47.88 | 11.98/54.24/77.73 | 11 (11) | 184952/287616 | 28.0% @ 390.0 MHz |

### Native findings and limits

- **Idle is genuinely quiet:** all 6 idle state pairs produced **0** frames and **0** host rebuilds across 2 rounds (~1.2 s each).
- **Parent-triggered rebuild:** across all six demos, UI p50 1.82–3.92 ms, raster p95 4.98–8.67 ms, total p95 7.93–14.35 ms; tolerance misses 0.
- **Carousel autoplay** (both orientations, 2.4 s window after 0.9 s warm-up covering the 3 s interval transition): 8.43–10.63 ms raster p95, total p95 12.45–14.20 ms, tolerance misses 3; frames per window 146.
- **Carousel pointer drags** are the heaviest continuous carousel state: raster p95 9.14 and 10.60 ms, total p95 12.98 and 14.76 ms, tolerance misses 0.
- **Select · Search popup dominates raster cost:** `open` raster p95 **24.68 ms** (total p95 49.19 ms, 19 tolerance misses), `selection` raster p95 **20.16 ms** (11 misses), while `query` stays at 4.33 ms but schedules only **155** frames across 2 rounds versus ~206 expected at 60 Hz because edits are discrete and idle pauses schedule no frames. UI build stays ≤ 6.86 ms p95 in every state.
- **Highest raster p95 states:** `select-search/open` 24.68 ms, `select-search/selection` 20.16 ms, `carousel-basic/autoplay` 10.63 ms, `carousel-vertical/pointer` 10.60 ms, `carousel-basic/pointer` 9.14 ms.
- **Highest total p95 states:** `select-search/selection` 54.24 ms, `select-search/open` 49.19 ms, `carousel-vertical/pointer` 14.76 ms, `carousel-vertical/rebuild` 14.35 ms, `carousel-basic/autoplay` 14.20 ms.
- **Highest UI p95 states:** `select-search/selection` 6.86 ms, `select-search/open` 6.69 ms, `carousel-vertical/rebuild` 5.25 ms, `select-search/query` 5.19 ms, `carousel-basic/rebuild` 5.14 ms.
- **Process memory context:** per-trial PSS median 152758 KiB (149.2 MiB), range 143.2–182.4 MiB; RSS median 248.8 MiB. Idle PSS medians 147.0–149.0 MiB; highest state median `select-search/selection` 180.6 MiB, lowest `tab-bar-basic/rebuild` 145.0 MiB. One shared process accumulates caches across trials, so these are context snapshots, not per-state allocation attribution; GPU memory is not included.
- **Thermal/battery context (sampled at run start and end):** thermal status values [0], CPU temperature 41.4 °C, skin 28.0 °C, battery 27.4–28.0 °C, level 85% (USB powered).
- **GED GPU context (whole device, other clients included):** window medians loading 0–70%, frequency 390–924 MHz (54/54 trials had readings, 19–55 readings/window). These are DVFS/system counters, **not** per-frame GPU time and not attributable to one component.
- **Harness metadata caveat:** the app startup `START` message read `MediaQuery`/`View` before platform metrics propagated and therefore recorded `0×0`, DPR `1.0` and physical `0×0`; every trial uses real constraints. Per-trial stage rects (e.g. width 344.727 at x=24, center y 425.455), the 1080×2340 display and 440 dpi density establish the real 392.73×850.91 logical viewport at 2.75 DPR. This affects only three metadata fields, not timing, geometry fixes, memory or counters.
- **Limits:** one physical device and light theme; 1.2–2.4 s windows give ~60–140 frames per active trial so p99 is coarse (1–2 frames); two rotated rounds reduce but do not remove drift; FrameTiming excludes input-to-photon latency, display dropped frames, true GPU execution time and browser/Wasm metrics; soft keyboard/IME was not opened in the native query state; memory is whole-process and GPU resident bytes are not exposed.

## React reference on the actual phone Chrome (CDP baseline)

- Archived immutable React build `build/fidelity-03/before/react/dist` served read-only on loopback through `adb reverse`; tree sha256 `ce35590b72501a3f894df5076b497e78c458935c407a23d5b18689377d624b71` (14 files, 2.39 MiB), unchanged before/after: True.
- Browser: actual phone `Chrome/159.0.8154.112` via adb devtools CDP `127.0.0.1:9222`; only tool-owned tabs created with `Target.createTarget`, activated, and closed with `Target.closeTarget`; user's existing tabs untouched. CDP viewport **392.73×850.91 CSS px @ DPR 2.75** (rounded to integer 393×851 CSS px by Android CDP), mobile/touch emulation, light emulated media — matched logical viewport/DPR to the native Flutter view.
- Source readiness proof: Second consecutive real rAF where #root has a visible child, document.fonts.status==="loaded", and every visible [data-glass-host] carries data-glass-ready. Samples: 12 (2 rotated rounds × 6 demos, 1500 ms passive + 1500 ms matched pointer interaction, 300 ms settle).
- Visible `[data-glass-host]` count: 1–5; all visible hosts carried `data-glass-ready`: **True**; demos with zero host markers (root+fonts gate only): none.
- rAF budget: 16.667 ms nominal 60 Hz, tolerance +0.5 ms. rAF intervals are callback pacing, **not** presentation timestamps; on a 60 Hz phone nominal cadence quantizes near 16.7 ms. Browser rAF and native FrameTiming are not the same metric.

| Demo | Samples | Passive frames | Passive p50/p95/p99 (ms) | Interaction p50/p95/p99 (ms) | Interaction > tol. | JS heap after (KiB) | Visible glass hosts |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `glass-carousel-basic` | 2 | 86 | 16.55/17.05/58.40 | 16.50/32.95/33.50 | 8.5 | 4682 | 2 |
| `glass-carousel-vertical` | 2 | 80 | 16.50/25.30/90.80 | 16.50/41.35/49.60 | 12 | 6242 | 5 |
| `glass-select-search` | 2 | 90.5 | 16.50/16.65/21.75 | 49.50/173.40/296.80 | 20 | 5702 | 1 |
| `glass-tab-bar-basic` | 2 | 90.5 | 16.50/16.65/27.25 | 16.50/32.95/140.20 | 4.5 | 4709 | 1 |
| `glass-tab-bar-lens` | 2 | 91.5 | 16.50/16.60/19.50 | 16.50/101.70/140.40 | 11.5 | 4972 | 2 |
| `glass-tabs-vertical` | 2 | 90.5 | 16.50/16.60/22.30 | 16.50/16.60/17.20 | 0.5 | 3477 | 1 |

- Whole-browser `com.android.chrome*` process-group PSS (dumpsys meminfo sums, pre/post sample): before 408.3–708.1 MiB, after 418.6–718.9 MiB; proportional shared pages and not per-demo (user tab and browser processes included).
- GED context samples before each interaction: frequency 390–941 MHz, loading 0–34% (whole-device; before/after values per sample are in the JSON).
- **Interaction-plan gap:** `glass-tabs-vertical` did not match its expected interactive DOM selector on the phone layout (actions recorded as `missing`), so its interaction window contains no pointer actions and reads like a second passive/idle sample; exclude it from interaction comparisons. The other five demos dispatched all planned pointer actions.
- adbd root for GED: True; restored shell: True. JS heap values are CDP `Performance.getMetrics` JS heap only and exclude CSS/compositor/GPU surfaces; not comparable to native PSS.
- **Limits:** 2 rounds only, 1.5 s windows, one phone, light theme, no HTTP compression (not a network/startup benchmark); Chrome URL bar/crop still uses the device display while CDP emulates the full logical viewport; readiness is marker-based, not user-perceived first paint; pointer actions are CDP-injected touch events, not OS touchscreen latency; mobile Chrome shares one browser process group with the device browser UI and user tab. Treat this as a phone baseline, not a final clean release claim.

## Reproduce

From `pkg/droplets_ui/example` with one attached physical Android ARM64 phone (unlocked, awake):

```sh
# 1. Immutable snapshot of the measured PUBLIC commit, dedicated test package id:
git archive 9f21f9ead5ee2d1b66f5c4aec6b4345cc8924655 | tar -x -C /tmp/phone-bench
cd /tmp/phone-bench/pkg/droplets_ui/example   # rename namespace/applicationId to com.example.droplets_ui_bench + keep-screen-on activity
flutter pub get --offline
flutter build apk --profile --target-platform android-arm64 -t lib/component_phone_benchmark.dart --dart-define=COMPONENT_PHONE_ROUNDS=2

# 2. Native profile run (roots adbd only for read-only GED sampling, then restores shell):
python3 tool/component_phone_profile.py /tmp/native.json \
  --serial "$ANDROID_SERIAL" --apk build/app/outputs/flutter-apk/app-profile.apk \
  --source-meta /tmp/source-meta.json
python3 tool/summarize_component_phone.py /tmp/native.json

# 3. Optional phone Chrome React baseline (serves archived dist read-only; creates/closes only its own tabs):
node tool/component_phone_chrome.mjs \
  --dist /path/to/PRIVATE/build/fidelity-03/before/react/dist --out /tmp/chrome.json \
  --serial "$ANDROID_SERIAL" --width 392.73 --height 850.91 --dpr 2.75 \
  --sample-ms 1500 --settle-ms 300 --rounds 2 --ged

# 4. Focused checks:
flutter analyze --no-pub lib/component_phone_benchmark.dart test/component_phone_benchmark_test.dart
flutter test --no-pub test/component_phone_benchmark_test.dart
PYTHONPATH=tool python3 -m unittest tool/component_phone_profile_test.py
node --test tool/component_phone_chrome_test.mjs
```

Sanitized raw evidence (no serial, PID or system logs): PRIVATE
`reference/results/phone-components-2026-12-29/native-final-9f21f9ea.json` and
`chrome-final-9f21f9ea.json`.


## Final popup optimization remeasurement blocked

The runtime then added an opt-in cached Gaussian for anchored popup cohesion at commit 23b54865209402bbcae9a783182c38be809f2aed. The physical phone disconnected before its rerun; ADB and the host USB inventory no longer listed it. An ARM64 profile APK was prepared (SHA-256 9327da30c12927f7a8ff74204ccb4270e909636549a76d5d4880f8202bf51ed4), but no optimized-device numbers are claimed. The tables above measure 9f21f9ea. Shader fixture, sharing, lifetime and fallback tests pass for the optimization; see popup-prefilter-2026-12-29.md. Reconnect the phone to complete the same 54-window before/after run. The prior profiling session had already restored shell adbd and removed the test package.
