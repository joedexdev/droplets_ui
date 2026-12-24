# Performance and fidelity review · 2026-12-19

This is the pre-integration assessment. See [beta progress](beta-progress.md)
for the changes taken, rejected experiments and follow-up measurements.

**Recommendation — integrate selectively.** Start with neighbor notification
batching and range repaint isolation in separate changes. Keep the portable
runtime shaders. The experiment reduces scheduling and build work, but the
eight-control Windows workload still exceeds the 60 Hz raster budget. There
is no measured 10× frame speedup or improvement against the upstream images.
RC1 stays open against the [PRD](../PRD.md) and [gate matrix](prd-gates.md).

## What was reviewed

At review time `main` was `5fa7eae`. [pref-experiment-01 at 44d03ef](https://github.com/joedexdev/droplets_ui/tree/44d03ef48a82c93b0b61214f1a6174559b26f6c6)
forked at `c4eb778` and has 17 unique commits. Main has six, including
simultaneous pulls, tinted material, gallery timing and Select geometry fixes.
A trial merge conflicted in `docs/STATUS.md` and `docs/public-api.md` only.
Keep the current API and status documents. Port verified examples individually.

The four retired remote branches were fully reachable from main. Their
tips remain in history — `feat/parity-fidelity-perf` at `f2d76c5`,
`feat/fidelity-overhaul` at `c4eb778`, `feat/pull-cohesion` at `764897a`
and `feat/theme-and-source-completion` at `5fa7eae`. The experiment remains
separate. No renderer or public API changes were integrated by this review.

## What the measurements support

### Range interaction on Windows

I recomputed nearest-rank percentiles per launch and took their medians
from the 12 recorded trials (historical archived revision 44d03ef48a82c93b0b61214f1a6174559b26f6c6; source path docs/pref-experiment-01-range-profile.json, not part of the public Git history).
The comparison is **df3bf3b → f604090**. Both already contain the scene and
spring changes. The fixture (historical archived revision f604090d71295288c16fab41be863227804da11c; source path pkg/liquid_ui/example/lib/range_profile_benchmark.dart, not part of the public Git history)
hash matches both records. Each launch used six synthetic touch cycles,
60 Hz, DPR 1, identical intervals and a parent rejecting every update.
All completed trials recorded zero idle frames. Two earlier preflight
failures are documented in the experiment report (historical archived revision 44d03ef48a82c93b0b61214f1a6174559b26f6c6; source path docs/pref-experiment-01.md, not part of the public Git history).

| Median per launch, ms | One before | One after | Eight before | Eight after |
| --- | ---: | ---: | ---: | ---: |
| Build p95 | 0.965 | 0.750 | 3.727 | 2.513 |
| Raster p95 | 3.022 | 3.047 | 18.609 | 17.823 |
| Raster p99 | 4.159 | 3.868 | 24.538 | 23.800 |
| Total span p95 | 5.547 | 5.060 | 28.919 | 28.334 |

Eight-control build p95 improved 1.48×. Raster p95 improved 1.04× and
total p95 only 1.02×. Candidate raster p99 was **18.593, 28.241 and
23.800 ms**. In those runs 14/457, 45/451 and 32/460 raster samples
exceeded 16.667 ms. These are framework timings. Actual display misses
and GPU time require separate instrumentation. Trials lasted 7.4–7.6 s,
and the two variants' raster ranges overlap. This is a useful screening
result with no sustained ranking or attribution to an individual patch.

### Spring solver on Apple M5

I compiled the same harness (historical archived revision 44d03ef48a82c93b0b61214f1a6174559b26f6c6; source path tool/benchmark_springs.dart, not part of the public Git history)
against each revision's `liquid_motion.dart` using Dart 3.14.3 AOT on
macOS arm64. [Serial samples, hashes and shared witnesses](../reference/results/springs-macos-2026-12-19.json)
cover four launches per revision, five samples per mode per launch, 256
states and 5,120,000 steps per sample. A preliminary run overlapping Flutter
verification was excluded. Step counts and terminal position and velocity
sums matched throughout. Individual trajectories still need their own tests.

| Median elapsed ms | Main | Experiment | Main / experiment |
| --- | ---: | ---: | ---: |
| Settled | 67.710 | 18.963 | 3.57× |
| 64 active | 64.173 | 26.806 | 2.39× |
| All active | 46.262 | 47.712 | 0.97× |

All four active launch medians increased versus their paired controls.
The pooled median rose 3.1%, consistent in direction with the recorded
Windows increase of 3.6%. Avoid scheduling settled work at its owner first.
Hold the solver change until a real distribution of moving states justifies
the tradeoff. These timings isolate CPU integration.

To reproduce from the repository root with both commits available, use
Flutter's Dart on PATH and keep the host otherwise idle.

```bash
set -e
out="$(mktemp -d)"
solver=pkg/liquid_ui/lib/src/physics/liquid_motion.dart
for rev in 5fa7eae 44d03ef; do
  mkdir -p "$out/$rev/tool" "$out/$rev/$(dirname "$solver")"
  git show "44d03ef:tool/benchmark_springs.dart" > "$out/$rev/tool/benchmark_springs.dart"
  git show "$rev:$solver" > "$out/$rev/$solver"
  dart compile exe "$out/$rev/tool/benchmark_springs.dart" -o "$out/$rev/solver"
done
i=0
for rev in 5fa7eae 44d03ef 44d03ef 5fa7eae 5fa7eae 44d03ef 44d03ef 5fa7eae; do
  i=$((i+1))
  "$out/$rev/solver" > "$out/$rev-$i.json"
done
echo "$out"
```

## Integration order and risks

I applied only the two proposed test changes from `d8ac95f` and `e9b4064`
to a disposable copy of main. Six tests passed and the two new assertions
failed as expected. Both library patches then applied cleanly. All eight
tests passed across `liquid_scene_neighbor_batch_test.dart`,
`api/liquid_scene_freshness_test.dart` and `liquid_range_optics_test.dart`.
The following counts therefore hold without texture sharing, solver
changes or the checkbox rewrite.

1. **Batch neighbors (`d8ac95f`).** Mutations and version changes are
   immediate, notifications share a microtask. The 32-listener fixture fell
   from 1,024 calls to 32 per burst. Test disposal before dispatch and
   simultaneous pulls on current main. Count actual composites too.
   [imageWithNeighbors](../pkg/liquid_ui/lib/src/foundation/liquid_scene.dart)
   can still rasterize a full image on a version miss.
2. **Isolate range updates (`e9b4064`).** Native slider configuration
   replacements fell from 24 to zero over 24 press frames. Both builds
   produced 24 visual updates. Check accepted continuous drags, discrete
   steps, crossing thumbs, RTL and keyboard focus. Native
   geometry is observed after paint, so measure lens alignment frame by frame.
3. **Conditionally take texture sharing (`0ea7952`).** The 32 identical
   controls used one image. Changing progress or endpoints changes the key.
   The range cache (historical archived revision 44d03ef48a82c93b0b61214f1a6174559b26f6c6; source path pkg/liquid_ui/lib/src/controls/liquid_reference_track.dart#L118-L171, not part of the public Git history)
   returns on an unchanged key before checking activity. A mounted, idle
   range can keep its last image. Measure unique intervals, peak live bytes,
   eviction on view/DPR changes, and release after scrolling offscreen.
4. **Separate accessibility from speed work.** The checkbox replaces a
   native control with gestures, focus, actions and semantics. Verify mixed
   state announcements, keyboard activation, disabled-during-press and
   screen readers. Keep reduced-motion fixes independently reviewable.
   Reducing direct imports from 44 to 35 leaves both dependencies in place.

**Reproduced on main and the combined sources.** Hover a checked
`LiquidCheckbox` six logical pixels right of center in an 800 × 600 widget
test. Set `motion` to `LiquidMotion.none`, move to (10, 10), restore
`LiquidMotion.elastic` and settle after each step. The cap's
`material.optics.pressLight?.directionalMix` stayed at 1 until the next
move to (12, 10), then cleared. The [checkbox](../pkg/liquid_ui/lib/src/controls/liquid_checkbox.dart)
snaps its springs while retaining stale pointer proximity. Clear or
recompute proximity and aim on policy transitions. Add the above regression
and a stationary nearby pointer case before taking the input rewrite.

## Next experiments and the 10× target

1. **Establish a valid baseline first.** Pin the same SDK, host, renderer,
   viewport, DPR, source age, gestures and quality on current main and each
   isolated candidate. Record cold-start failures separately. The range
   fixture counts private painter names on preflight and checks aggregate
   starts and ends. Record per-control requests and successful optical
   draws throughout measurement. Reject fallback, stale sources and
   incomplete gestures. Use [existing counters](../pkg/liquid_ui/lib/src/foundation/liquid_diagnostics.dart)
   in diagnostic runs and time equivalent uninstrumented builds.
2. **Identify raster cost.** Compare 1 and 8 identical, distinct and
   continuously changing ranges. Trace raster passes, picture creation,
   layer area and texture bytes. Isolate the shadow, clear refraction and
   partial-opacity `_FrostPainter` in diagnostic builds. The latter uses
   a saved layer and nine rounded rectangles. If dominant, prototype one
   bounded distance-field pass with equivalent alpha and edge behavior.
   If changing track images dominate, prototype evaluating the rounded
   track at refracted coordinates instead of rebuilding a padded image.
   Keep [previously rejected crops and frost shortcuts](performance.md)
   out of the baseline.
3. **Target a measured 10× reduction in raster overruns**, from 6.96% to
   ≤0.696% if the current eight-range baseline reproduces. Rebase the
   ratio on the new baseline. Separately enforce PRD §14 at 60 Hz, UI and
   raster p99 ≤16.67 ms each and measured display misses ≤1%. Run ≥5 s
   warmup and ≥3 alternating ≥30 s launches per variant. Repeat on a
   physical phone with simultaneous moving groups, including sustained
   thermal and memory checks. A literal 10× raster p95 from 17.823 ms
   would require 1.782 ms. Nothing measured here supports that forecast.
4. **Reduce a named fidelity error.** The [current paired traces](../reference/results/theme-fidelity-2026-12/)
   place custom tabs first at 123.12/104.59 ms light/dark timing distance,
   then Select at 52.49/65.74 ms. Timing distance describes movement
   distribution, independent of input latency. Isolate lens travel, digit
   fade and dark Select rim on open and reopen. Recheck at 16 ms intervals
   with the shadow-aware clock, both themes and fixed hit areas. Establish
   repeatability before targeting a 10× reduction in local motion error.
   Preserve PRD §13 masks, untouched pixels, p95 optical displacement ≤1
   physical pixel, p95 motion position error ≤1 logical pixel and existing
   exact comparisons. Keep typography and native hit geometry separate.

The branch motion data (historical archived revision 44d03ef48a82c93b0b61214f1a6174559b26f6c6; source path docs/pref-experiment-01-motion.json, not part of the public Git history)
has 120 identical Flutter pairs (`c4eb778` vs `96a755c`) and 120 identical
repeated React pairs for checkbox, switch and slider. The Flutter-to-React
differences persist. Switch timing distance is 59.63/54.99 ms. The upstream
single slider cannot certify the dual-thumb extension.

## Local validation

Flutter 3.50.3, Dart 3.14.3, Node 24.24.0 and Python 3.12.14 on macOS.
The portable suite passed shader checks, 51 Node and 35 Python tests,
three analyzers and 301 package, 47 gallery and five clean-consumer tests.
Known notice and lock checks passed. A further four Node and 91 Python
tests passed across transient frames, API tooling, reference capture and
competitive benchmarks. The latter used the [pinned source setup](../tool/competitive_benchmark/README.md#new-isolated-synthetic-shader-workload)
in a disposable clone. All three corrected package README
snippets analyzed in the consumer. In an isolated export of the automatic
code merge, locked offline resolution and all three analyzers passed, with
311 package, 47 gallery and five consumer tests passing. The separate
checkbox probe above is outside those totals. Widget tests logged shader
fallbacks. Native pixels, browser comparisons and phone timings here rely
on archived evidence. See [status](STATUS.md) for remaining release gates.
