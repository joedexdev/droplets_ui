# Actual adaptive quality workload (Windows Profile)

The target is `lib/adaptive_workload.dart`, not the production benchmark
entrypoint. Its CLI is positional:

```text
liquidglass_ui_example.exe <new absolute report.json> <auto|high> <seconds per stage>
```

Every invocation requires a new report path and Profile mode. The workload
retains one explicit source image, runs nine independently overlapping
moving lenses plus cohesion during warmup/pressure, then one moving lens
plus cohesion during recovery. A fixed reference-quality surface is the
witness. There is a hardcoded five-second unmeasured warmup, then 30 seconds
each of pressure and recovery, with 1.5-second timing callback drains around
stages. Captures occur outside the timed loops. Three repetitions per policy
mean six fresh processes, not three measured stages in one process.

## Reproducible commands

Run only after the prime's frozen benchmark finishes. Close other GPU-heavy
work and keep display, window placement, power state and host conditions
stable. From `pkg/liquidglass_ui/example`, build the dedicated target once (no
diagnostic defines), then immediately preserve its full Profile bundle:

```powershell
flutter build windows --profile -t lib/adaptive_workload.dart
# Check the build exit code before continuing.
if ($LASTEXITCODE -ne 0) { throw 'Adaptive Profile build failed' }
$adaptiveBundle = 'adaptive-profile-bundle'
if (Test-Path -LiteralPath $adaptiveBundle) { throw 'Choose a new bundle directory' }
Copy-Item -LiteralPath build/windows/x64/runner/Profile -Destination $adaptiveBundle -Recurse
& ./tool/run_adaptive_workload.ps1 -ProfileBundle $adaptiveBundle -OutputDirectory adaptive-results-001
python ./tool/compare_adaptive_workload.py adaptive-results-001 adaptive-results-001/analysis.json
```

The runner does **not** compile, alter the caller's bundle, or require SDK
execution. Pass a dedicated prebuilt bundle rather than the mutable shared
build output. Keep the build command/log, source hashes, git status, exact
SDK version and diagnostic define settings in separate provenance records
at build time. The workload report itself does not attest these settings;
the runner hashes the actual executable, engine DLL, AOT `data/app.so`,
ICU data and every asset, and the real report confirms Profile mode and
the entrypoint contract. A hash is identity/custody, not proof of a source
commit or build options.

The output directory must not exist. A complete frozen copy of the bundle
is saved under `profile-bundle/`; manifests are checked before and after
each process and at batch completion. No simultaneous measured processes
are launched by this runner. It does not monitor unrelated processes;
the operator must serialize this with all other benchmarks. Only a timed-out
process launched by the runner is terminated. All reports and partial
artifacts are retained if a trial fails. Do not reuse the directory or
remove failed runs from the record.

Order defaults to auto/high, high/auto, auto/high. This balances position
as closely as possible for three pairs; exact balance is impossible with
an odd pair count. If conducting a second independent batch, use
`-FirstQuality high` and a different output directory.

## Evidence contract

Each trial retains the exact JSON report, stdout/stderr, and five PNGs
(`fixed-before`, `initial`, `pressure`, `recovery`, `fixed-after`).
The index records positional arguments, process ID and exit, UTC process
interval and SHA-256/size of every artifact. Batch status records completion
and final bundle verification. The comparator independently checks:

- Actual Profile report identity, six successful serial processes, expected
  order, hashes, same display/refresh budget and policy across runs.
- Real raw FrameTiming and committed cycle arrays in both stages, at least
  30 samples of each, contiguous phases, increasing stage clocks, requested
  duration, RSS cadence, and exact reproduction of reported nearest-rank
  p50/p95/p99/max and counts. Additional total timing/throughput/sample RSS
  metrics are calculated from the raw arrays. Small-sample p99 is noisy.
- Auto transitions move one tier at a time, their stage/phase chronology
  agrees with the cycle observations, a downgrade occurs during warmup or
  pressure, at least one policy window's worth (30) of pressure cycles
  observe lower quality, and a real recovery transition returns to high.
  The final cycle and final controller tier must both be high. Fixed high
  must report no policy transitions and only high samples.
- Fixed witness raw equality flag and unchanged positive build count, plus
  independently decoded PNG pixel identity. Every PNG must have a valid
  header, CRCs, complete RGB/RGBA pixel data and expected DPR dimensions.
  Initial and fixed starting pixels must also match across all six runs.

The comparator returns zero only for a complete accepted policy batch.
It emits a new JSON summary for a valid batch with policy failures as well
as structurally invalid evidence (exit 1). Lack of a transition is an
observed policy gate failure, not permission to synthesize timings or
change the workload after seeing results.

## Interpretation

The policy observes actual Flutter FrameTiming callbacks throughout its
enabled lifetime. Measurement callbacks are collected only during the
two stages and their final drains. Warmup data and some intermediate
callbacks are missing, so exact hysteresis replay is not possible from
the report. The `callbackQuality` and `callbackStage` fields describe
when the callback arrived, not necessarily the tier/stage of each
individual rendered frame. Cycle qualities are observations at the end
of the committed cycle. The comparator checks stage/phase consistency,
allowing callbacks on either side of the cycle record within a phase.

The captures during/after pressure and recovery are of the last committed
phase, which can differ across runs. They are not matched optical fixtures.
The fixed witness checks unaffected reference quality only; it does not
prove equivalent quality of adaptive lenses. Auto intentionally trades
optical quality for performance; aggregate timing statistics are descriptive
policy measurements, **never an equal-optical-quality ranking**. No speedup
or winner is calculated. The measurements are Flutter build/raster/total
timing and committed-cycle throughput, not GPU execution or displayed FPS.
RSS is sampled every 30 cycles, not continuous peak memory.

Source validation only until the prime executes a dedicated batch. No
retained adaptive report was found during preparation; field names and
semantics follow the actual schema-1 Dart report writer and policy source.
