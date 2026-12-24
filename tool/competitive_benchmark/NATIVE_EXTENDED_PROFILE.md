# Independent native profile workloads (verified snapshot)

These are instrumented native workloads, not competitor timing trials.
Prior integration and focused-test results are not measured benchmark
acceptance. All validation snapshots are read-only inputs; do not copy the
driver into them or build there.

After the exclusive native slot is granted, from repository root:

```powershell
# Use the identity of the actually accepted final validation snapshot.
$id = 'D:/your-frozen-validation/source-identity.json'
$sdk = 'D:/liquid-reference-pinned-54339a38/sdk-3.50.0/flutter'
# One build, 18 short/cold/lifecycle cases × 3 independent processes.
& tool/competitive_benchmark/run_native_extended_profile.ps1 -Out D:/liquid-profile-extended-01 -SourceIdentity $id -FlutterRoot $sdk -Scenarios @('B10','B11','B09','B02','B03','B04','B05','B06','B07','B08')
# Alternatively include B12 in that same batch (19 cases × 3 processes).
# B12 is deliberately opt-in: three independent >=30 minute measurements.
# If B12 must run separately, a fresh output and another verified build are required.
```

Invoke inside PowerShell so array arguments are passed as arrays.
Use a new output path for each batch. `-BuildOnly` stages and builds without
launching trials; it does not create a resumable batch. The host script checks
the canonical digest, source HEAD format, lock identity, reparse-point ancestry,
required manifest members and complete authored inventory before copying.
The snapshot must contain its driver and corresponding production scene/diagnostic sources. The current
driver depends on the new capture-generation witness; the historical source6
add-on route is no longer compatible. Source6 evidence remains unchanged.
The runner copies the exact
snapshot to a separate D: stage and temp directory,
resolves the copied lock offline, builds a Profile executable with
`LIQUID_PROFILE_DIAGNOSTICS=true`, rechecks source hashes, freezes and hashes the
entire bundle including `data/app.so`, and records actual SDK/build/driver/lock
and machine identity. The existing `create_dependency_manifest.py` records
actual package resolution and dependency bytes before build; the runner verifies
the manifest, external resolved package trees, package config, lock, local
authored sources and driver after build and around each trial. A separate
post-build closure and transition report retain generated local file deltas
while verifying exact authored and external package bytes. Once the transition
is accepted, the actual post-build dependency inventory (including recorded
generated local files) is checked around every trial; generated local files
are not counted as authored source. It does not claim cryptographic provenance for the entire
SDK or the system's actual GPU backend. The required explicit `-FlutterRoot`
must point to the isolated D: Flutter 3.50.0 SDK (framework
`ab2912035e160d9cad6306df307576da6128ebdb`, engine
`371f77202a73e8dff57a8b3bff75bca55c090aee`, Dart 3.14.0).
The runner checks Git HEAD, engine/Dart cache stamps, actual version
commands and selected tool hashes before and after build and at successful
batch completion; the resolved Flutter SDK packages must point into that SDK.
It does not resolve Flutter or Dart through PATH. Inspect retained
`sdk-before-evidence.json`, `sdk-after-build-evidence.json`,
`sdk-after-trials-evidence.json` and `batch-completion.json` (the latter two
are only present for a completed trial batch), plus `pub.log`, `build.log`,
`package_config.json`, `host-identity.json`, `bundle-manifest.json`,
`source-identity.json`, `staged-source-identity.json`, `dependency-manifest.json`
and `dependency-after-build.json`, `dependency-after-build-transition.json`. Abort
on lock/cache/build failure; do not regenerate the snapshot's lock.

Each trial uses one owned native process, independent warmup >=5 s, measured
wall time >=30 s (B12 >=1800 s), actual window DPR, no fake clock or tester.
B10 instead uses a fresh process, zero warmup and no application shader
precache; it measures first-use milestones separately from steady-state.
B11 must complete exactly 100 measured mount/resize/unmount cycles; its wall
time may exceed 30 s. A trial timeout (default 1800 s, extended automatically
for B12) kills only the owned process and preserves incomplete evidence. No
concurrent native trials, browsers or builds. The runner stops on a failed
trial rather than silently excluding it. Keep the window visible and do not
interact during the automated gestures. For an already frozen bundle the
entrypoint accepts `--scenario=B11 --trial=1 --seconds=30 --warmup=5
--out=<new-dir> --identity=<host-identity.json>`. B06 uses
`--shapes=2|4|5`; B02 uses `--shapes=10|50|100 --density=dense|distributed`;
B04 uses `--speed=slow|fast`; B10 uses `--seconds=0 --warmup=0`.
The output parent must exist. Use the exact retained identity from this build.

## Scenario evidence and limitations

| Scenario | Actual driver action and witnesses | Explicitly not covered |
| --- | --- | --- |
| B02 | 10/50/100 independently rendered 44x30 logical surfaces, actual scene-painter count, dense overlapping vs distributed nonoverlapping geometry, moving layout, measured scene draw/capture counters | No merge, composed overlap optics, no-glass incremental GPU baseline |
| B03 | Single moving full-source lens, >200 logical px observed travel, unchanged actual retained image handle and capture count; measured capture publication delta zero | Regional reservation/out-of-reservation recapture explicitly unsupported until production integration |
| B04 | Actual ScrollController-driven numbered ListView text, colored row markers and RGB24 sequence/offset marker, requested slow 160 / fast 800 logical px/s, actual offsets, asynchronous recaptures; untimed row0/row1 source PNGs, decoded marker/red/blue/glyph witnesses, distinct capture generation, actual bound draw generation and boundary-paint epoch; timed equal/behind/unknown epoch counters | Exact source age in displayed frames (retained descendant paints may bypass boundary paint), GPU timing or achieved physical scroll velocity claim |
| B05 | Native segmented-control hit-tested drag, four reversals while held, selection commit and immediate return interruption; actual callback, explicit-source painter, lens bounds/source IDs, held PNG | Physical input latency, independent paint isolation proof |
| B06 | Retained source and 2/4/5 circles through actual cohesion shader painter, oscillating spacing; shape bounds, signed distance at midpoint, separated/merged preflight PNGs | Unsupported >5 shapes; analytic midpoint is not rendered pixel proof |
| B07 | Outer overlapping surfaces plus nearest nested scene with independent actual source images and red/green pixel markers; overlap rectangles, source/capture identity | Ordered composed-glass sampling, GPU pass/copy measurement |
| B08 | Flutter CustomPainter background updates ~80 ms, explicit invalidate, actual source capture publication and duration, preflight red-to-blue pixel/identity change | External textures/video, per-frame source age and continuous current-frame proof |
| B09 | Scrollable 48-card mixed page, native switch/checkbox/slider/navigation, popover and typed dialog; hit-tested gestures, actual callbacks and source observations, scoped painter and preflight PNGs | Exact upstream or competitor workload equivalence |
| B10 | Fresh native process, no app precache or warmup, Dart elapsed first mount/source publication/observed optical draw readiness, hit-tested first tap and subsequent optical draw, real callback and raw FrameTiming evidence | OS/driver cache flush, shader compilation or GPU pipeline timing, presented first-frame latency |
| B11 | 100 measured cycles: new retained source and optical surface, real layout 640x420 -> 480x320 resize, distinct source image, unmount, wait for every published source clone group to close | OS rotation, window resize, background/resume stimuli; engine/GPU allocation lifetime |
| B12 | Same B09 workload for >=1800 s, periodic actual RSS/image-handle/capture counters; no idle substitute | Energy, thermal and throttling telemetry unless independently measured |

## Raw evidence and reading results

`frames.ndjson` stores actual engine frame timestamps and build/raster/total
spans, with callback-window labels. The measured summary selects actual engine
vsync timestamps in the reported (afterUs, throughUs] interval, including
late-delivered batches. The host reconstructs that selection and nearest-rank
statistics independently from the raw file, retaining excluded and drain rows.
Do not interpret these as exact display presentation or dropped-frame rates. The
summary uses nearest-rank p50/p95/p99/max and per-thread over-reported-refresh
budget counts when refresh is available. The instrumentation adds overhead;
do not combine with uninstrumented comparative trials as if equivalent.

`events.ndjson` records actual input and callbacks, published source identity,
geometry, image handle lifetime (detailed clone groups for B11), diagnostics,
RSS and periodic resource samples. Image callbacks are real Dart UI handle
creation/disposal events, not GPU memory accounting. Group closure uses actual
`isCloneOf`, not debug-only handle stack traces, and does not clone merely to
count. Unmatched disposals and other live handles are reported separately;
published-group closure does not prove no engine/GPU leaks. PNG readback is
limited to preflight outside measured cycles. Native callback witnesses and
optical painter presence are necessary gates but not complete visual fidelity.
No unsupported GPU/presentation/energy/thermal/source-age metric is synthesized.

`report.json` gives measured wall time, completed cycles, raw frame count,
diagnostic snapshots and limitations; a host-result JSON records actual exit,
timeout and SHA-256 of trial outputs. A completed report is measurement
completion only, not satisfaction of PRD thresholds. Inspect and retain all
raw data, failures and preflight images. Every input snapshot remains immutable,
including when a trial fails. Actual profile execution and runtime correctness
must be established for the selected source identity in the prime's serial slot.
