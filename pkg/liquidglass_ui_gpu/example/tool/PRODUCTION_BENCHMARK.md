# Matched optional GPU versus portable explicit runtime

Run only from a **fresh, unprepared writable D: native stage**. The
benchmark launcher invokes hardened runner preparation itself. Do not run
it in the live checkout, dependency-custody stage, previous native
validation stage, or a stage with an existing Windows runner, package
configuration or build. Review and commit the benchmark-specific scripts
and choose the exact reviewed Git commit first.

```powershell
$repo = (Get-Location).Path # repository root
$base = 'D:/liquid-reference-pinned-54339a38'
$snapshot = "$base/flutter-integrated-source-28" # or chosen reviewed immutable successor
$digest = '0859982376c671dbf46dae40ac4c6b6d642329f6dea32fb8b748c9ffd0e9b6c6'
$gpuHead = (git rev-parse HEAD).Trim() # after review/commit
$stage = "$base/gpu-benchmark-stage-1" # fresh D: directory per batch
$sdk = "$base/sdk-3.50.0/flutter"
$cache = "$env:LOCALAPPDATA/Pub/Cache"
python -B "$repo/tool/reference_capture/stage_gpu_native.py" --snapshot $snapshot --source-digest $digest --gpu-head $gpuHead --out $stage
if ($LASTEXITCODE -ne 0) { throw 'Benchmark staging failed' }
$marker = (Get-FileHash -LiteralPath "$stage/.gpu-native-stage.json" -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Location "$stage/pkg/liquidglass_ui_gpu/example"
$custody = @{ StageRoot = $stage; MarkerSha256 = $marker; FlutterRoot = $sdk; PubCache = $cache }
./tool/run_production_benchmark.ps1 @custody -Cases small -Modes baseline,explicit,gpu -Repetitions 1 -Seconds 2 -Warmup 1 -Quality efficient -OutputDirectory smoke-gpu
```

For each subsequent batch, create a **new** stage and marker with the
above procedure; use exactly one of the following commands in that stage:

```powershell
./tool/run_production_benchmark.ps1 @custody -Quality reference -OutputDirectory sustained-gpu
./tool/run_production_benchmark.ps1 @custody -Cases overlap,overlapRetained -Modes baseline,explicit,gpu -Quality efficient -OutputDirectory sustained-overlap
./tool/run_production_benchmark.ps1 @custody -Cases overlap,overlapRetained -Modes widget -Quality auto -OutputDirectory adaptive-widget-pressure
```

The stage28 digest is an example of a retained source identity, not a
native or optical acceptance claim. Use an authorized exclusive SDK slot,
already restored exact SDK and complete locked pub cache, Windows
C++ desktop toolchain, supported GPU context and stable physical display.
Python 3.11+ and Git are required for custody; no live Git checkout is
required inside the detached stage. Missing artifacts, source derivation
or SDK mismatch must fail rather than silently provision another SDK.
The local runner never performs online pub resolution or precache; offline
pub and no-pub builds are not a network firewall.

### Custody contract

The explicit stage marker SHA is captured when the fresh stage is created,
not reconstructed after changes. The helper checks every authored staged
file and lock, rejects unlisted library/shader bytes, verifies actual
SDK Git HEAD/engine/Dart stamps and hashes launcher, Dart VM, Flutter tools
snapshot and stamps. The launcher retains actual pre/post machine and
Dart VM versions. It checks root shader derivation, optional GPU
derivation and the existing comparator regression with the explicit
selected VM, then calls the hardened offline `prepare_windows.ps1`.
It builds exactly once with `flutter build windows --profile --no-pub
-t lib/production_benchmark.dart` using the selected absolute launcher.

The actual example package configuration must match its lock plus the
project exactly. Each hosted root must be inside the selected cache at
the locked version; each SDK root must be inside the selected SDK
(including `bin/cache/pkg/flutter_gpu` and `sky_engine`); local roots
must be the staged packages. Prebuild, postbuild and final inventories
compare config/lock hashes, resolved identities, external dependency
file bytes (excluding generated/cache directories), authored source and
generated runner source. They do not attest every SDK engine/toolchain
file or independently reconstruct every upstream archive.

OutputDirectory is a new single directory name under
`$stage/native-evidence/`. Retained evidence includes stage identity,
input and resolution inventories, version/command logs, actual Profile
bundle hashes, raw trial and optical gate hashes, index and batch status.
The entire copied Profile bundle is checked before trials and against
the actual built bundle at the end; actual completed trial reports and
both phase artifacts are hashed before comparison and rechecked at the
end. Logs and partial failure evidence are retained. The output inventory
excludes its own file and the subsequently written final status; the
bundle has its own full manifest. Final custody runs even on failure
when the corresponding initial inventory was captured.

All batches record `Experimental: true` and `RankingAuthorized: false`.
`MatchedTwoPhaseOptics` is true only on a complete successful
baseline/explicit/gpu cohort with both optical phases for every trial.
`SustainedMatchedInputsForReview` additionally requires at least three
repetitions, 30s measurement and 5s warmup. Neither flag is a speed
ranking, production eligibility, all-frame fidelity, or distribution
approval; subset/smoke and widget diagnostics are not ranking evidence.

This is an isolated adaptation of the production benchmark from checkpoint
6f17749, not a modification to the portable benchmark. The launcher builds
one AOT Windows x64 profile bundle, copies it into the new output directory,
then starts each trial as a separate owned process with exact CLI arguments.
GPU is explicitly enabled in the example runner for every mode. Default
trial timeout is warmup + measurement + 120 seconds; override with
`-TimeoutSeconds`. It verifies PID, arguments, exact exit/status, preflight
artifacts, duration and nonempty raw samples; hashes the entire installed
bundle and source, including the actual GPU bundle, AOT library and engine.

| Mode | Visible commit |
| --- | --- |
| baseline | Captured scroll source + normal child, no glass |
| explicit | Same captured pixels + production LiquidSurface |
| gpu | Same captured pixels + actual GPU-rendered LiquidGpuFrame |
| widget | Actual LiquidGpuSurface, current explicit fallback while GPU work is pending |

The three modes use real ListView scrolling with identical deterministic
offsets and pixel-snapped moving lens geometry. Small is 320×240 / 1 surface;
large 640×360 / 1; multi 640×360 / 4 nonoverlapping; retained 640×360 / 4
with a static captured background. The opt-in overlap and overlapRetained
cases use four moving, resizing, overlapping surfaces at 640×360; the
first captures scrolling content, the second retains the same background.
They deliberately sample the same independent explicit source in ordinary
stack order, not previous glass layers or cohesion. The source and geometry
commit together. A host window/DPR change invalidates a trial.
GPU uses one retained renderer/import per source, serial fresh target
rendering for each surface, then commits all outputs with that source.
No portable fallback is timed in GPU mode. A new frame is not committed
until all of its GPU outputs are available. Runtime explicit uses the
actual specialized shader path, without imposing an artificial GPU
submission wait on the runtime renderer. The previous committed scene
stays visible while the next background is captured/staged. The widget's
automatic asynchronous fallback policy is separately tested, not part of
this controlled committed-phase throughput workload.

The separate widget mode exercises the public widget rather than the
atomic expert renderer. It samples the number of actual mounted GPU image
widgets after each scene commit (validates physical image geometry), the
resolved policy tier, total surface slots and all-GPU observations. It
records convergence time after the last committed phase and requires
all GPU widgets to converge before preflight screenshots and at the end.
Auto is only accepted in this diagnostic mode, with the real opt-in
LiquidAdaptiveQuality scope observing framework frame timings during
warmup/measurement; preflights freeze the policy. Fixed quality bypasses
adaptive policy. A continuously changing source may legitimately remain
on current-source portable fallback. No GPU-only render duration or
throughput is reported for widget mode; it must not be included in a
matched renderer ranking. Its frame timing callback samples may also
include the final recovery/drain, not just the measured scene cycles.

The launcher automatically compares complete baseline/explicit/gpu cohorts
after each trial. It requires actual no-effect background and foreground
pixels and captured source RGBA to match byte-for-byte across the three processes, verifies active
effect and exterior preservation in each trial, then compares RGB over
the union of changed optical pixels (MAE <= 3, p95 <= 10, alpha max <= 1).
A failed comparison stops the batch; raw evidence is retained. This checks
phases 30 and 91, requiring a moving source to change and a retained
source to remain byte-exact. The launcher also validates consecutive
source revisions and phase metadata in every timed cycle. This is not
all-frame optical proof or upstream fidelity. Subset runs omit the
three-way gate and are diagnostic only.

Raw JSON records actual display DPR, phase count, frame build/raster/total
wall durations, capture stage and GPU import/render/wrap time, composition
UI time, cycle time and RSS. Startup includes per-process GPU setup or
portable precache, initial cold cycle and time through successful preflight.
These are startup proxies after the app's first framework frame, not OS
process-launch latency or hardware shader compilation counters. No timed
readback. Engine callbacks may include multiple UI frames per committed
phase; wall durations and completed phases/sec are not hardware GPU time
or actual presented FPS. No dedicated VRAM or presentation-drop claim.

For sustained comparisons use the default 5s warmup / 30s × 3 independent
trials, alternating order, one visible window at a time, same display,
quality and power state. Review the pixel gates and source/bundle hashes
before comparing performance. Smoke is not sustained evidence.

Focused acceptance commands (from the separate prepared native test
stage, with its explicit pinned SDK executables; not the benchmark stage):

```powershell
& "$sdk/bin/cache/dart-sdk/bin/dart.exe" tool/check_comparison_regression.dart
& "$sdk/bin/flutter.bat" test --no-pub integration_test/gpu_surface_pressure_test.dart -d windows --enable-flutter-gpu
```

The native pressure test performs 72 updates to two actual overlapping
widgets, changes image, position, size and DPR, checks obsolete image
rejection and retained pixels, then checks exact current GPU output
and overlapping composition. Deterministic controller samples exercise
auto downgrade/recovery and fixed quality bypass; these samples are not
hardware measurements. The profile widget workload uses real timings.

Lightweight guard verification (from the repository root, no SDK):

```powershell
python -B -m unittest discover -s pkg/liquidglass_ui_gpu/example/tool -p test_benchmark_custody.py
```

The synthetic guard tests cover marker, lock/source, unlisted code,
SDK stamp/byte drift, resolved closure, wrong GPU/cache roots and
external dependency byte drift. They are not native or optical evidence.
