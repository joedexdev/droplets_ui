# Performance and architecture experiment 01

**Review status:** experimental; not approved for merge or beta release.

Baseline: `c4eb7780c8e8fe2e3b375141e26f03395100218a` (main). Branch: `pref-experiment-01`. SDK: Flutter 3.50.2 / Dart 3.14.2, Windows x64. CPU: Ryzen 5 3500U, 4 cores / 8 logical processors. The 20–50x target applies to demonstrated workloads, not an assumed whole-library speedup.

## Changes and reasoning

1. **Scene notifications:** publish neighbor entries and cache versions immediately, but coalesce repaint notifications into one microtask per synchronous burst. Explicit geometry invalidation stays synchronous. This removes redundant listener traversal without skipping neighbor mutations or changing capture/shader algorithms. Regression: `test/liquid_scene_neighbor_batch_test.dart` in `pkg/liquid_ui`.
2. **Spring integration:** skip expensive analytic calculations when position is exactly the target and velocity is zero, after validation. Preserve the overdamped numeric-range check and moving-state equations. Rename solver temporaries to descriptive physical quantities. Regression: `test/liquid_geometry_motion_test.dart`.
3. **Widgets-first boundaries:** replace nine direct design-system imports with framework widgets imports or the existing theme compatibility boundary. Share accessibility-motion checks. Move Material `InputDecoration` adaptation into the editor shell, leaving animated feedback independent of that API. Preserve existing theme brightness resolution rather than silently changing dark-mode behavior. No new dependencies, shader edits or control constructor changes.

## Measured results

The new scene regression failed on the baseline at 1,024 notifications for 32 registrations and 1,024 for removals, with 32 subscribed listeners. After the change, both counts are 32 (32x fewer listener invocations; 96.875% reduction). This is an operation count, not elapsed frame time. The test also checks captured RGBA pixels, immediate neighbor state, cache reuse, unchanged registrations, synchronous explicit invalidation and absence of redundant background capture.

### AOT spring microbenchmark

Actual production solver, 256 states, 20,000 steps/state/sample, 5,120,000 calls/sample. At 120 Hz time steps, active targets alternate every 12 steps. 1,000 warmup frames/workload; five samples/launch, three launches/variant. Serial launch order: before, after, after, before, before, after. Median of 15 samples per variant, milliseconds:

| Workload | Baseline | Candidate | Baseline/candidate | Interpretation |
| --- | ---: | ---: | ---: | --- |
| All settled | 281.532 | 97.118 | 2.899x | Faster |
| 64 of 256 active | 280.184 | 142.033 | 1.973x | Faster |
| All active | 253.034 | 262.227 | 0.965x | 3.6% longer median time |

The active-workload ranges overlap; the slowdown is a review risk, not an established statistically significant regression. Recheck on representative devices and active animation workloads before accepting. All measured step counts, moving-step counts and aggregate terminal position/velocity witnesses match exactly. These are not per-state trajectory comparisons; the existing analytic trajectory and retargeting tests provide additional coverage.

Raw samples, executable hashes and method: [spring benchmark JSON](pref-experiment-01-spring-benchmark.json). Harness: [`tool/benchmark_springs.dart`](../tool/benchmark_springs.dart). For reproduction, use the same harness on the baseline and candidate physics source in separate worktrees with the same SDK, compile each with `dart compile exe tool/benchmark_springs.dart -o <output>`, then run the executables in alternating order without concurrent benchmarks.

## Verification

- Baseline: 31 focused tests passed (geometry/spring, popup motion, morph, surface, capture plan).
- New scene regression reproduced the baseline inefficiency; after the fix, it and the two existing scene freshness tests passed.
- Final post-change run: 70 tests passed across 16 files, covering the preceding cases, widgets-only host, input geometry, content swaps, tabs, button-group geometry, native-control contracts and signature controls. `flutter analyze --no-pub` in `pkg/liquid_ui`: no issues.
- The widgets-only host test uses framework widgets and exercises switch pointer activation, keyboard activation, semantics, reduced motion and passive surface/card composition without a Material or Cupertino app ancestor.
- Intermediate analyzer/test compilation errors during the input adapter move were fixed; the complete focused suite was rerun successfully.
- Some package widget tests used shader fallback, as on baseline. These results do not establish native GPU pixel/animation parity, full-gallery parity, physical-device frame pacing or an end-to-end 20–50x improvement.

Reproduce focused tests from `pkg/liquid_ui`:

```sh
flutter test --no-pub --concurrency=1 --reporter expanded test/liquid_geometry_motion_test.dart test/liquid_popup_motion_test.dart test/liquid_morph_test.dart test/liquid_ui_test.dart test/liquid_scene_capture_plan_test.dart test/liquid_scene_neighbor_batch_test.dart test/api/liquid_scene_freshness_test.dart test/liquid_reference_track_controls_test.dart test/liquid_controls_theme_test.dart test/liquid_native_controls_test.dart test/liquid_signature_controls_test.dart test/liquid_input_geometry_test.dart test/liquid_content_swap_test.dart test/liquid_tabs_optical_test.dart test/liquid_button_group_geometry_test.dart test/liquid_widgets_host_test.dart
flutter analyze --no-pub
```

## Dependency migration: current boundary and next review gates

Direct production source files importing `material_ui` or `cupertino_ui`: 44 before, 35 after (`rg -l 'package:(material_ui|cupertino_ui)' pkg/liquid_ui/lib`). This is a 20.5% reduction in direct import sites, not a dependency-graph reduction. Both packages remain in the manifest; public native-control types and the existing theme compatibility layer still depend on them.

Prioritize native widget primitives available in the pinned SDK: `ToggleableStateMixin`, `RawRadio`, `RadioGroup`, `RawMenuAnchor`, `MenuController`, `RawTooltip`, `EditableText`, `FormField`, `FocusableActionDetector` and `RawDialogRoute`. Replace design-system wrappers only where their native input, focus, semantics, sizing and rendering behavior can be matched. Do not reimplement an entire design system just to eliminate an import. No generic RawSlider was found in the inspected SDK. Treat slider, text input, menu/route and public style compatibility migrations as explicit design decisions.

Before merge: review the public API boundary and descriptive naming incrementally; prove native visual and motion equivalence in light/dark, RTL and input states using the existing paired-capture fixtures; measure representative build/raster p95/p99 and idle work against this same main baseline; resolve the active spring benchmark risk; and remove manifest dependencies only after clean consumer and native interaction coverage. Retain historical evidence and existing quality thresholds. Main and PRD remain unchanged.

## Windows Profile follow-up

Compare df3bf3b (before, b) with f604090 (after, a). Both include the earlier
scene and spring changes. The baseline used the same untracked fixture.
Flutter 3.50.2, Dart 3.14.2, engine 243fd893673d44defeb76ee3f6d310a5f386b419,
Windows x64, 1264 × 681, DPR 1, 60 Hz. The adjacent
[payload and frame data](pref-experiment-01-range-profile.json) includes
the verified bundle and fixture hashes. Each order token gives the control
count, launch order and repetition. Each frame array follows frameColumns.

Six synthetic touch cycles per trial drove native recognizers. The parent
rejected proposals to hold every interval at .25–.75. Preflight required
explicit shader painters. Each control reported six starts, six ends and
twelve requests. All twelve interleaved trials completed with zero observed
idle frames. Separate earlier runs failed preflight once on each revision.
The first baseline fixture lacked a readiness wait. Even after that fix,
the initial candidate batch stopped at eight fallback painters despite valid
sources. Cause unresolved. Neither partial batch enters this comparison.

Nearest-rank percentiles per launch, then median across three launches.
Times in microseconds. Ratios divide before by after.

| Metric | 1 before | 1 after | Ratio | 8 before | 8 after | Ratio |
|---|---:|---:|---:|---:|---:|---:|
| Frames | 464 | 468 | — | 455 | 457 | — |
| Build p50 | 571 | 453 | 1.26 | 2048 | 1395 | 1.47 |
| Build p95 | 965 | 750 | 1.29 | 3727 | 2513 | 1.48 |
| Build p99 | 1207 | 1015 | 1.19 | 4561 | 3629 | 1.26 |
| Raster p50 | 1730 | 1570 | 1.10 | 4503 | 4255 | 1.06 |
| Raster p95 | 3022 | 3047 | 0.99 | 18609 | 17823 | 1.04 |
| Raster p99 | 4159 | 3868 | 1.08 | 24538 | 23800 | 1.03 |
| Total span p95 | 5547 | 5060 | 1.10 | 28919 | 28334 | 1.02 |
| Sum build | 285620 | 229103 | 1.25 | 1023085 | 725409 | 1.41 |
| Sum raster | 877191 | 833817 | 1.05 | 3122178 | 3094395 | 1.01 |
| Peak sampled RSS bytes | 102076416 | 101384192 | 1.007 | 114159616 | 108769280 | 1.05 |

At eight controls raster p95 ranged from 15.974–20.559 ms before and
15.721–19.709 ms after. The median number of raster samples above 16.667 ms
fell from 39 to 32. The ranges overlap and the tail still exceeds budget.
One-control raster p95 increased 25 µs. No 20–50× rendering gain is established.
FrameTiming includes framework work without isolating layout, CPU execution,
GPU cost or display presentation. RSS samples cannot establish allocation
counts. These short trials cover identical intervals only.

### Ownership and interaction changes

- Equivalent active tracks in one view share an image until the final owner
  releases it. The key includes extent, ratio, surface and painted track.
  Per-lens sampling regions remain independent. The 32-control test went
  from 32 distinct images to one and checks changed colors and progress.
- The optical range subtree follows the spring independently. Native range
  configurations replaced over 24 press frames fell from 24 to zero.
  Retain Material RangeSlider for thumb arbitration, keyboard and semantics.
  The upstream single slider has no exact dual-thumb counterpart.
- The checkbox uses framework gestures, focus, actions and semantics.
  Removing the transparent Material control eliminated 32 hidden ticks on
  32 motion-disabled value changes. Theme and CheckboxTheme preserve error
  colors, brightness and cursor behavior. The direct file count remains 35.
- Subsequent commit 7ae4ea7 is outside the Profile timing comparison. In
  separate 32-control tests, resting checkbox mount ticks, motion-disabled
  pointer routes and resting switch disable ticks each fell from 32 to zero.
  Enabled reflections still track nearby motion in their own view.

## Integrated review at 96a755c

The control and page layers now use the same system motion check for
Gather, Sweep, Morph, action buttons, search, badge marquee, toast, date reel,
progress, optical submenus and range controls. Explicit local motion choices
and ticker availability still belong to each owner. With accessible navigation
enabled the original range lens was at 0 on the first sampled press frame.
It now snaps to 1 while the native control still proposes changes and the
parent can reject them. Release returns it to 0.

Package tests passed 304/304 and gallery tests 44/44. Both analyzers
reported no issues after cleanup. The package run included shader fallback
warnings. The benchmark at f604090 is the measured fixture. A later
comment explains the narrow analyzer exception for internal preflight
diagnostics. Check out the measured file from Git when reproducing its hash.

### Rendered web comparisons

[Frame hashes and comparisons](pref-experiment-01-motion.json) cover
680 × 520 desktop Chromium, Flutter web and the pinned React export.
The existing gallery mapping pairs range-slider with the single-value slider.
Each trace uses 20 paired frames, 64 ms apart, from rest through press or drag
and release. The two hashes per frame are ordered senior, candidate.
The r series checks repeated React captures and f checks Flutter revisions.
Across both themes, all 120 Flutter pairs matched in every RGB channel.
The 120 repeated React pairs also matched.

| Control | Theme | Rest pixels differing from React | Timing distance (ms) | Motion error |
|---|---|---:|---:|---:|
| Checkbox | Light | 4643 | 20.41 | 0.729 |
| Checkbox | Dark | 4143 | 8.97 | 0.749 |
| Switch | Light | 2234 | 59.63 | 0.731 |
| Switch | Dark | 2237 | 54.99 | 0.763 |
| Slider | Light | 4354 | 11.37 | 0.503 |
| Slider | Dark | 4387 | 19.97 | 0.491 |

The same scores apply to both Flutter revisions. Timing distance compares
normalized accumulated movement. Motion error measures disagreement in
signed RGB change. Both include stage layout differences. The checkbox
demo, for example, places the two caps 48 logical pixels apart in Flutter
and 38 in React. The 48-pixel hit areas must stay accessible. A lower
whole-stage mean can hide large local errors. Upstream parity remains open.

The first light checkbox reference showed only text at rest. Its 121.39 ms
timing result includes lazy renderer startup and is excluded. Both builds
were rerun using the existing compare_gallery and gallery_motion tools,
with Windows command dispatch in an isolated copy. After clock pause,
replace the 80 ms advance with 1200 ms virtual time, 1500 ms wall time,
then 160 ms virtual time before traceMotion. The trace clock, gestures,
phase checks and comparator were unchanged. Use TRACE_MS=64, pattern
`^(checkbox|switch|range-slider)$` and both themes. Inspect initial frames
before scoring. Warmup alone cannot guarantee readiness on another host.

The native Windows suite at 7ae4ea7 passed 76/76. The action page test
logged a hit-test warning on the Deploy text finder. Its assertions passed.
For range refraction, RTL start and LTR end each changed 182 samples
(interior MAE 0.653885). RTL end and LTR start each changed 184
(MAE 0.717091). All four exterior maxima were zero. These repeat the
pre-refactor counterfactual measurements, distinct from the React audit.

The integrated 96a755c rerun passed all 76 native tests in 7m52s after
build. The four range measurements matched exactly and the hit-test warning
recurred. This includes the shared policy changes. The native suite covers
scene binding, grouped surfaces, input, nested menus and page effects.
These results support preserving the current work on the experiment branch.
Beta acceptance remains open pending the raster tail, intermittent shader
readiness, inherited upstream differences, mobile coverage and sustained
device performance. No package dependency or public native contract was
removed in this follow-up.
