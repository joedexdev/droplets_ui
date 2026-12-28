# Matched optional GPU versus portable explicit runtime

The `gpu` mode serially submits one render per lens. The `atlas` mode draws
the same lenses in one pass, usually with one uniform upload. The `multi` workload
changes source and lens geometry every cycle. The `stationary` workload
holds both fixed and requests the same image each cycle. Only the latter
enables atlas retention. `retained` keeps the source fixed while moving the
lenses. These three cases exercise different invalidation costs. A matched
optical comparison accepts either GPU mode as its third argument.

The changing `multi` case captures the live scrolled list every cycle
(`matched committed capture`). Two alternative source strategies keep the same
geometry, material and quality but change how that source is produced:

- `direct` captures a taller backing list once before measurement and crops a
  fresh viewport from it each cycle (`crop from retained background`). It
  requires integral physical-pixel scroll steps and does not scroll or capture
  the live list during measured cycles.
- `pipelined` still captures the live list each cycle, but jumps the list to
  the next cycle's offset behind the opaque current image during composition
  (`capture list prepared during previous composition`). The next capture then
  does not wait for a scroll frame; a cold or seek step still positions the
  list and waits for its frame.
- `zeroCopy` keeps the taller backing list from `direct` and uses per-lens
  `viewportClamp` (`retained backing with viewport clamp`) so each cycle crops
  and clamps the existing backing with `captureUs: 0` and no scroll/capture
  step. It uses the same matched source gates against `multi` as `direct` and
  `pipelined`, with zeroCopy source-gate output tolerance checks (`outputRgbMae
  <= 1.0`, `outputRgbP95 <= 1`, `outputAlphaMax == 0`).

`compare_source_strategies.dart` compares a completed fixed-quality Profile
`multi` report with a matching `direct` or `pipelined` report: same mode,
quality, DPR, material and scene, two ordered passing preflights at phases 30
and 91 with expected physical extents and increasing source revisions, and
byte-identical source, no-effect baseline and output RGBA sidecars at those
phases. Sidecars are resolved next to the supplied JSON paths and the source
sidecar must differ between phases. The gate covers only the two sampled
phases, not all-frame equivalence or performance.
`run_macos_benchmark.py` invokes it automatically for each baseline/mode trial
when `multi` and `direct`/`pipelined` are selected.
`check_source_strategies.dart` runs the comparator against synthetic matched
and mismatched fixtures without Flutter and covers policy, metadata, preflight,
stale-source, sidecar and material rejections.

`analyze_cycles.py` is an offline, fail-closed timing analyzer for already
extracted raw Profile report JSON. It validates completed Profile fixed-quality
non-widget reports, ordered preflight phases 30 and 91, moving-source freshness
and cycle structure, then prints per-stage p50/p95 cycle timings
(`scrollStageUs`, `captureUs`, `gpuRenderUs`, `compositionUiUs`, `cycleUs`),
raster frame timings, committed phases per second and one/two-display-period
budget exceedance counts (with `--jitter`, default 0.05). Per-stage percentiles
are not additive, and the tool does not verify pixels, optical gates, artifact
hashes or matched cohorts. Invalid reports exit nonzero with a JSON error.

`summarize_benchmarks.py` aggregates completed report JSONs into group medians
and descriptive speedup tables, including `multiToZeroCopyPhaseRate` (the
committed-phase rate of `zeroCopy` divided by the same mode's `multi` rate) and
`zeroCopy` source-gate tolerance validation. Its Python unit tests, including
the new `zeroCopy` tolerance cases, pass 29/29 with Python 3.13.

See the [archived GPU results](#wave-3-archived-results) and the [portable scene measurements](../../../../docs/scene-performance.md).
## macOS

Use a temporary copy of both packages so generated platform files stay out
of the checkout. Run from the repository root with Flutter 3.50.4 and
Xcode configured. The optical test also creates the app sandbox used by
the detached Profile process. To compare the three upstream fixtures, copy
the reference directory into that sandbox and supply its absolute path.

```sh
stage=$(mktemp -d)
mkdir "$stage/pkg"
rsync -a --exclude build --exclude .dart_tool pkg/droplets_ui pkg/droplets_ui_gpu "$stage/pkg/"
cd "$stage/pkg/droplets_ui_gpu/example"
flutter create --platforms=macos --project-name=droplets_ui_gpu_example --no-pub .
plutil -replace FLTEnableImpeller -bool YES macos/Runner/Info.plist
plutil -replace FLTEnableFlutterGPU -bool YES macos/Runner/Info.plist
flutter pub get
flutter test -d macos --no-pub integration_test/production_gpu_test.dart
flutter build macos --profile --no-pub -t lib/production_benchmark.dart
caffeinate -di python3 tool/run_macos_benchmark.py \
  build/macos/Build/Products/Profile/droplets_ui_gpu_example.app
```

Keep the application visible. The script requires the built shader bundle
to match the local bundle. It records raw process reports, two sets of
preflight images per process and a summary under the app's temporary
directory. Each case uses one no-effect baseline and rotates the order
of three rendering modes. A cycle lasting at least one second fails the
run so an occluded window cannot silently skew the sample. The defaults
are three trials of 30 seconds with five seconds of warmup. For a quick
screen use `--trials 1 --seconds 8 --warmup 2`.

`run_macos_benchmark.py` also clears saved application state before and after
each trial and writes `ApplePersistenceIgnoreState=YES` and
`NSQuitAlwaysKeepsWindows=NO` for the app bundle and container preference
domains. Together with the example runner's non-restorable configuration
(`isRestorable = false`, `applicationSupportsSecureRestorableState -> false`)
and the `droplets_ui_gpu/terminate` MethodChannel in
`lib/production_benchmark.dart` (`NSApplication.shared.terminate(nil)` with a
2 s `exit(0)` fallback), this removes the macOS "quit unexpectedly while
reopening windows" modal popup from benchmark runs. Each case still runs a
`multi` vs `direct`/`pipelined`/`zeroCopy` source-strategy comparison when
`multi` is selected.

### Wave 3 archived results

Wave 3 archived evidence is under
[`reference/results/gpu-atlas-2026-12-27/`](../../../../reference/results/gpu-atlas-2026-12-27/):
`mac-wave3-summary.json` (3-trial rotated macOS Metal, 50 reports, 20 groups),
`android-wave3-summary.json` (1-trial Android emulator GLES, 16 reports, 16
groups) and the updated `optical-results.json`.

- macOS Metal (Apple M5 MacBook Air, 60 Hz, DPR 2, reference, 2 s warmup, 8 s
  measurement, 3 rotated trials, 0 popups, 0 stalls, 30/30 production gates and
  20/20 source gates passed): `multi/gpu` `567 / 761 µs` (`11.73×` vs Wave 1
  `8,927 µs`) and `multi/atlas` `487 / 718 µs` (`8.90×` vs Wave 1 `6,390 µs`),
  `direct/atlas` `1,869 / 2,973 µs`, `zeroCopy/atlas` (`captureUs: 0`)
  `309 / 466 µs` (`19.16×` vs Wave 1 `multi/gpu` `8,927 µs`) with `60.014
  phases/s` vs `multi` `30.008` (`2.00×`), `retained/atlas` `345 / 529 µs` and
  `stationary/atlas` `5 / 7 µs` (`551×` vs Wave 1 `stationary/gpu` `3,859 µs`).
- Android Emulator (`Pixel_9_API_36`, software GLES, DPR 1.5, 60 Hz, 1 trial ×
  5 s, 2 s warmup, 8/8 production gates and 12/12 source gates passed):
  `multi/atlas` `1,699 / 6,708 µs` (`4.772 phases/s`), `zeroCopy/atlas`
  `291 / 2,702 µs` (`13.864 phases/s`, up from Wave 2 `9.05 phases/s`).

`gpuRenderUs` is application wall-clock time including source import, render or
reuse, and export, not hardware GPU time; per-stage percentiles are not
additive. The 50× goal is achieved for `stationary/atlas` (`5 / 7 µs` vs
`3,859 µs` = `551×`, a cache hit vs redundant redraw) and in the GPU stage for
`multi/gpu` (`761 µs` vs `8,927 µs` = `11.73×`) and `zeroCopy/atlas` (`466 µs`
vs `8,927 µs` at p95 = `19.16×`), while `zeroCopy` doubles sustained committed
phase throughput (`60.014` vs `30.008 phases/s` = `2.00×`) by eliminating
scroll/capture. Full-cycle 50× on changing frames remains open because
vsync-locked display cycles stay at `16.66 ms` (`zeroCopy`) / `33.33 ms`
(`multi`). In the 3-trial run
`direct/atlas` (`1,869 / 2,973 µs`) and `retained/atlas` (`345 / 529 µs`)
showed higher wall-clock jitter than Wave 2's 1-trial exploratory run, while
`stationary/atlas` dropped `38/53 → 5/7 µs` and `multi/atlas` dropped
`877/1,241 → 487/718 µs`. Portable rendering remains the default.

## Windows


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
Set-Location "$stage/pkg/droplets_ui_gpu/example"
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
baseline and explicit cohort with both optical phases for every requested GPU transport in every trial.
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
| explicit | Same captured pixels + production DropletSurface |
| gpu | Same captured pixels + actual GPU-rendered DropletGpuFrame |
| atlas | Same captured pixels + tiles from one GPU pass, with reuse only in stationary |
| widget | Actual DropletGpuSurface, current explicit fallback while GPU work is pending |

The workloads use real ListView scrolling with identical deterministic
offsets and pixel-snapped moving lens geometry, except `direct`, which crops
the retained backing capture of the same rows, and `zeroCopy`, which keeps
that backing and clamps the viewport without scrolling or capturing. Small is
320×240 / 1 surface; large 640×360 / 1; multi and pipelined are 640×360 / 4
nonoverlapping moving surfaces; direct is the same 640×360 / 4 scene with the
retained-background crop; zeroCopy is the same 640×360 / 4 retained backing
with viewport clamp; retained is 640×360 / 4 with a static captured background;
stationary is 640×360 / 4 with fixed source and lenses. The opt-in overlap and
overlapRetained cases use four moving, resizing, overlapping surfaces at
640×360; the first captures scrolling content, the second retains the same
background.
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
DropletAdaptiveQuality scope observing framework frame timings during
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

Offline source-strategy and cycle checks (from the example directory, with the
selected Dart and Python 3 launchers; no Flutter runtime is needed):

```sh
dart tool/check_source_strategies.dart
dart tool/compare_source_strategies.dart multi-explicit-1.json direct-explicit-1.json
python3 tool/analyze_cycles.py multi-explicit-1.json direct-explicit-1.json
```

`compare_source_strategies.dart` takes a `multi.json` path and either a
`direct.json` or `pipelined.json` path, with their RGBA sidecars beside them.
`analyze_cycles.py` takes one or more raw report JSON paths and an optional
`--jitter` fraction in `[0, 1)`. These checks do not replace native pixel
gates, custody or sustained-device evidence.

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
python -B -m unittest discover -s pkg/droplets_ui_gpu/example/tool -p test_benchmark_custody.py
```

The synthetic guard tests cover marker, lock/source, unlisted code,
SDK stamp/byte drift, resolved closure, wrong GPU/cache roots and
external dependency byte drift. They are not native or optical evidence.
`test_analyze_cycles.py` similarly covers the analyzer's validation and
display-period budget reporting with synthetic reports.
