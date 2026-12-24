# Production surface benchmark (Windows profile)

The example entry point `lib/production_benchmark.dart` uses the public
LiquidSurface API and actual Flutter ListView layout/scrolling. No probe
shader is substituted for the package's generated surface shader.

From the example directory, build the AOT profile executable once and
smoke-test isolated application processes:

```powershell
./tool/run_production_benchmark.ps1 -Cases small -Modes baseline,explicit,live -Repetitions 1 -Seconds 2 -Warmup 1 -Quality reference -OutputDirectory smoke-results
```

For the full matrix or another quality tier, run:

```powershell
./tool/run_production_benchmark.ps1 -OutputDirectory full-results
./tool/run_production_benchmark.ps1 -Cases multi -Modes baseline,explicit,live -Quality efficient -OutputDirectory efficient-results
```

The script defaults to all six modes and four scenes, three independent
processes per pair, five seconds of warmup and 30 seconds of measurement.
It reverses mode order on alternating trials and writes unique result files
with hardware, SDK, power scheme and Git metadata. The launcher invokes
`flutter build windows --profile -t lib/production_benchmark.dart` only once
per batch and copies the complete installed x64 Profile bundle into
`profile-bundle/` inside the new output directory. Each trial directly launches
that owned executable, with its bundle directory as its working directory.
The timeout defaults to warmup + measurement + 120 seconds; override with
`-TimeoutSeconds` to allow for shader startup on slower devices. Only the
launched process is terminated on timeout or failure. The full experiment is
substantial. Use subsets when resources are limited; no smoke run qualifies
as a sustained performance result.

The generated Windows runner uses `CommandLineToArgvW` and
`set_dart_entrypoint_arguments`, excluding the executable name. Its CMake
installation supplies the engine DLL, AOT `data/app.so`, ICU data and
compiled assets for Profile. The app now parses `--bench-key=value` options
at runtime; these override the existing BENCH_* dart defines. Unknown,
repeated or empty options are rejected before the app starts.

For a single manual direct-executable check after the profile build, use
PowerShell from the example directory:

```powershell
$bundle = (Resolve-Path build/windows/x64/runner/Profile).Path
$result = Join-Path $PWD 'manual-profile.json'
$process = Start-Process -FilePath "$bundle/liquidglass_ui_example.exe" -WorkingDirectory $bundle -ArgumentList @('--bench-mode=explicit','--bench-case=small','--bench-quality=reference','--bench-seconds=2','--bench-warmup=1',('"--bench-output=' + $result + '"')) -PassThru
if (!$process.WaitForExit(123000)) { $process.Kill(); throw 'Benchmark timed out' }
$process.ExitCode
Get-Content -LiteralPath $result -Raw
```

Choose a new output file for each manual run. The script is preferred because
it validates the actual process exit code and report, including exact
arguments, PID, executable path, profile mode, configuration and completed
measurement data. The compile-time fallback remains available:

```powershell
flutter run -d windows --profile -t lib/production_benchmark.dart --dart-define=BENCH_MODE=explicit --dart-define=BENCH_CASE=small --dart-define=BENCH_QUALITY=reference --dart-define=BENCH_WARMUP=1 --dart-define=BENCH_SECONDS=2 --dart-define=BENCH_OUTPUT=production_explicit_smoke.json
```

Source inspection confirms argument forwarding and bundle installation.
Direct profile execution without the Flutter tool attached still requires
the coordinated runtime smoke to establish actual behavior.

## Workloads and comparison boundaries

| Mode | Source shown | Source to optical effect |
| --- | --- | --- |
| baseline | Committed captured scroll texture | No effect |
| explicit | Same committed captured scroll texture | Explicit image/region |
| live | Same committed captured scroll texture | Live compositor |
| directBaseline | Actual scrolling widget | No effect |
| directLive | Actual scrolling widget | Live compositor |
| scene | Actual scrolling widget | Asynchronous retained LiquidScene |

The first three modes share the capture stage and only publish a new source
after the real scroll boundary is captured. While capture is underway, the
previous committed background and lens position stay visible. All three modes
pay that staging cost. This gives equivalent source freshness at committed
phases but is not the lowest-overhead use of a live filter. Compare
directBaseline/directLive separately to quantify the live compositor without
explicit staging. Do not mix the async scene results into a strict
freshness-matched performance ranking: its captures can lag or coalesce.
Scene telemetry records capture counts, last duration, and the isolated
preflight time to the next successful publication; that is a lag proxy, not
proof of exact age of every captured phase.

The scene choices are small (320×240, one surface), large (640×360, one),
multi (640×360, four), retained (640×360, four, static background).
Lens positions move in all cases; the other cases scroll the ListView via
deterministic triangular offsets. Surfaces do not overlap so background
semantics match. All modes use the same foreground labels, geometry and
production material and the same selected quality tier (reference by default).
Actual host DPR and physical window
dimensions are recorded. Ensure the scene fits unscaled and the window
remains visible on the same display. The harness serializes phases at
endOfFrame; it does not simulate arbitrary user input or measure hardware
presentation FPS.

## Results

Each process writes a JSON report, preflight RGBA and a PNG before timing.
Moving workloads preflight phases 0, 30 and 90; static retained workloads
preserve phase 30. The launcher verifies all expected raw/PNG files and
the comparator checks the worst error over matching phase lists.
It requires active optical pixels (or unchanged pixels for baseline) and
unchanged exterior pixels. The app exits 0 after flushing a complete report,
1 on failure and 2 for unsupported live-filter capability. The script
records unsupported cases only when exit 2, capability false, live mode and
report status agree. Completed runs require exit 0, passing preflight, a
full measurement interval, nonempty cycle/frame/RSS samples and expected
preflight artifacts. Any mismatch or timeout fails the batch.

The output also contains `input-hashes.json` (benchmark, package Dart and
shader sources, manifests, runner sources and reproduction script),
`profile-bundle-hashes.json` (SHA-256 and size of every actual compiled bundle
file, including executable, AOT library, engine DLL and all shader assets),
`run-config.json`, `index.json` and `batch-status.json`. Source hashes are
checked before/after the build and at batch completion; the copied bundle
is compared with the installed build and checked again after trials. Each
trial also has separate stdout/stderr logs. Retain the batch status and
hash manifests alongside the raw reports; a failed or interrupted batch
is not a complete matrix.

Compare matched preflight captures before drawing any performance conclusions:

```powershell
dart tool/compare_production_benchmark.dart smoke-results/small-baseline-0.json smoke-results/small-explicit-0.json smoke-results/small-live-0.json
```

The comparator rejects mismatched or incomplete reports and checks MAE ≤ 3
and p95 RGB error ≤ 10 over the changed region of either optical output.
If it fails, the raw timing results remain diagnostic only. It does not
replace upstream reference comparisons or prove quality across all timed phases.

`-Quality auto` opts optical modes into the real `LiquidAdaptiveQuality`
scope. Preflight uses the initial high tier; warmup and measured phases
observe real Flutter frame timings with a refresh-derived budget and
efficient floor. Reports include policy parameters, actual tier changes
and measured-cycle tier counts. No transitions are manufactured if the
workload does not exert pressure. Adaptive trials are diagnostic and the
fixed-tier comparison tool rejects them; they are not equivalent-quality
speed rankings. To exercise pressure and recovery, compare sustained
workloads on the same device and inspect the transitions; absence of a
transition is not evidence of policy failure or success under pressure.

Raw samples include stage/capture/commit wall times, Flutter UI/raster/total
frame timings, completed phases per second, and process RSS. UI endOfFrame
is not display presentation; callback-window engine timing samples can
differ in count from committed phases. GPU execution time, CPU thread time,
actual presented/dropped frames and dedicated VRAM require independent
instrumentation. The app does no pixel readback during timing.

The initial cold cycle includes first source capture but may precede shader
load; it is a startup proxy, not a shader compilation metric. Per-mode
preflight and warmup happen before timed sampling. Keep raw reports, logs and
preflight images; compare trials with equivalent material and device state.
