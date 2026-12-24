# Matched Windows profile experiment

This separate entry point preserves the original integration probe. It compares
runtime shaders and Flutter GPU using the same generated six-float optics ABI,
source image, scene phase, physical dimensions, sampling configuration from the
earlier Windows correctness checkpoint, and final RawImage composition.

Run from this directory after regenerating the shader bundle for the current
shared optical source. Keep the application visible and unobscured, plugged in,
with a stable power mode and no competing builds or benchmarks.

```powershell
flutter run -d windows --profile --enable-flutter-gpu -t lib/windows_benchmark.dart --dart-define=BENCH_CASE=small-retained --dart-define=BENCH_WARMUP_SECONDS=1 --dart-define=BENCH_TRIAL_SECONDS=2 --dart-define=BENCH_REPETITIONS=1 --dart-define=BENCH_OUTPUT=windows_benchmark_smoke.json
```

The command above is a smoke run only. For the full protocol:

```powershell
flutter run -d windows --profile --enable-flutter-gpu -t lib/windows_benchmark.dart --dart-define=BENCH_OUTPUT=windows_benchmark_full.json
```

Use an absolute BENCH_OUTPUT path if the launch working directory is uncertain.
The application prints its resolved path on completion and exits automatically.
The JSON is written after preflight and each completed trial, and records any
failure. Do not treat an incomplete or failed JSON report as a successful run.

Default protocol: five seconds of warmup, at least 30 seconds of measured
workload, three trials per adapter and case, alternating adapter order.
Each scenario can also be selected separately with BENCH_CASE:

| Case | Logical extent | Texture extent | Capture | Lenses |
| --- | --- | --- | --- | --- |
| small-retained | 320×180 | 320×180 | retained | 1 |
| medium-retained | 640×360 | 640×360 | retained | 1 |
| medium-scroll | 640×360 | 640×360 | fresh scrolling | 1 |
| dpr2-scroll-overlap | 320×180 | 640×360 | fresh scrolling | 3 |
| large-dpr2-overlap | 480×270 | 960×540 | fresh scrolling | 3 |

All cases animate lens positions with the same repeating sequence of phases.
The three-lens cases perform three sequential, overlapping full-texture optical
passes, not a batched geometry implementation. The source DPR controls synthetic
capture dimensions and refraction scale; the actual window DPR and refresh rate
are independently recorded. Neither the synthetic scrolling scene nor the
serialized rendering loop substitutes for a full interactive production scene.

Each case first records cold adapter setup and the first cycle with a fresh
source. Only the initial scenario has first-use engine caches; subsequent
scenarios can benefit from those caches. Asset loading is recorded separately.
Before warm measurement, compare both outputs at two deterministic phases:
MAE ≤ 3 and p95 RGB error ≤ 10 over pixels changed from the original source by
either renderer. This is a matched-adapter diagnostic, not upstream parity.
An empty changed region or failed threshold stops the run.

Warm trials retain the runtime fragment shaders or the native pipeline and
vertex buffer. Each pass creates fresh outputs; reusing a target still referenced
by the compositor would be unsafe. Retained-source trials capture once before
warmup; fresh-source trials record and rasterize the scrolling background each
cycle. No pixel readback occurs inside the measured loop.

The JSON includes every cycle, engine FrameTiming sample, process RSS sample,
per-trial quantiles and CPU consumption when GetProcessTimes is available:

- Capture wall time includes picture recording and the toImage future.
- Rendering wall time includes every optical pass. Flutter GPU waits for
  command submission completion and wraps the output as an image. Runtime
  shader waits for the picture.toImage future. These do not imply the same GPU
  completion fence. Neither is hardware GPU execution time.
- Composition wall time includes setState through endOfFrame; it ends at UI
  frame completion, not display presentation. The complete cycle is a
  serialized throughput/latency proxy; it is not presentation FPS.
- Engine UI build, raster, vsync overhead and total durations are Flutter
  FrameTiming wall durations, collected in a trial callback window after a
  drain period. Sample count can differ from cycle count.
- Over-budget samples and estimated skipped nominal refresh intervals are
  scheduling diagnostics, not observed hardware dropped frames. GPU timestamps,
  presentation telemetry and GPU VRAM usage require external instrumentation.
- Windows GetProcessTimes measures aggregate process user and kernel CPU time
  over the measured interval; it is not per-thread or GPU time. RSS is whole
  process resident memory, including engine allocations and measurement overhead.

Record the exact Git revision, dirty diff, Flutter engine version, physical
hardware and driver, power mode, window state, and any external profiling tools
alongside the raw JSON. For independent cold process samples, restart the app
with separate output paths and selected cases. Preserve individual trials and
their ordering; compare like-for-like case pairs rather than averaging unlike
resolutions or capture policies.

No benchmark results are asserted by this source alone. The prime agent owns
coordinated Flutter profile builds and execution.
