# Matched synthetic explicit-source fixture (Flutter counterpart)

This is a **separate** native Flutter profile entry point, not a change to
the existing production benchmark. No Flutter build, browser launch, or
native timing run was executed during its implementation.

## Workload

`pkg/liquidglass_ui/example/lib/competitive_fixture_benchmark.dart` reads the
existing pinned `reference/captures/manifest.json` and PNG source. It checks
the upstream commit and fragment hash, decodes the retained source, and
compares its entire RGBA pixel buffer against an independent integer
implementation of the reference driver's source generator. It uses
`LiquidSurface(renderer: .explicit)`, the same material conversion as
`integration_test/profile_test.dart`, a 320×224 logical stage, no foreground,
and an actual fixed quality tier (default reference; no adaptive policy).

All eight phase-zero single-layer fixtures accepted by `run_original.mjs`
are supported. Only fixtures with DPR2 in the existing manifest may be
used for a 2x trial. The **actual native window DPR must match** the
fixture and its viewport must fit the entire stage without scaling.
Changing DPR or window dimensions during a trial fails it. A 2x snapshot
from a 1x window is not 2x performance evidence.

Each phase uses the original runner's geometry exactly:
centerX = originalCenterX + 16*sin(phase*pi/60), unchanged Y/half/radii;
retained source is one immutable image; scroll source is shifted left by
((phase*2)%320) logical pixels with wrap. The Flutter scroll path copies
raw rows then creates a fresh immutable image per phase; browser scroll
uses canvas drawImage plus upload/mipmap. Same pixels, different transport.
Do not interpret these source-stage timings as identical work.

Untimed preflight phases: 0, 17 (fractional position), 30 and 90.
For each, actual painted background, transparent optical layer and composite
PNG are recorded. The Flutter trial requires exact source RGBA, interior
optical activity, no exterior RGB/alpha changes, and opaque interior.
This prevents a missing shader from being counted as a fast result,
but does not alone establish parity. The separate pinned reference
capture and comparison below are required before interpreting timings.

## Run (prime only; serialize)

From repo root; existing Node/Pillow/Chrome only. The source-check command
does not launch Chrome. Use a new output directory for each trial.

```powershell
node tool/competitive_benchmark/capture_fixture_phases.mjs --fixture edge-isolated-1x --freshness scroll --check
node tool/competitive_benchmark/capture_fixture_phases.mjs --fixture edge-isolated-1x --freshness scroll --out .dart_tool/competitive/reference-scroll-1
node tool/competitive_benchmark/run_original.mjs --hardware --fixture edge-isolated-1x --freshness scroll --warmup 5 --seconds 30 --out .dart_tool/competitive/original-scroll-1
```

The new capture helper does not modify the retained reference directory or
original runner. It extracts the committed shaders, verifies source/driver/
fixture hashes against the retained manifest, and uses the unchanged
reference driver with phase-specific fixture center and source shift.
It uses one disposable software Chromium invocation with a bounded timeout
for untimed reference pixels only. This is not a hardware moving-phase
sample from the original timed trial. The original timed runner's existing
phase-zero capture is independently checked by the comparator.

Build from `pkg/liquidglass_ui/example`:

```powershell
flutter build windows --profile --no-pub --target lib/competitive_fixture_benchmark.dart
```

The normal Flutter Windows output directory is shared with other entry
points; preserve the production benchmark bundle elsewhere before this
build, and copy/hash the **complete** new runner bundle (including AOT
library/data, not just exe) to a dedicated ignored trial directory before
building another target. Do not overwrite retained benchmark artifacts.
Use the existing generated runner's CLI forwarding. Example from repository
root, after copying the new bundle:

```powershell
$root = (Get-Location).Path
$exe = '<absolute-path-to-copied-profile-runner.exe>'
& $exe "--fixture-manifest=$root/reference/captures/manifest.json" "--fixture-output=$root/.dart_tool/competitive/flutter-scroll-1" --fixture-fixture=edge-isolated-1x --fixture-freshness=scroll --fixture-quality=reference --fixture-warmup=5 --fixture-seconds=30
```

Wait for the owned runner to exit and require report status completed.
Use an external bounded owned-process timeout (warmup + measurement + at
least 120 s for startup/preflights); do not terminate unrelated processes.
For smoke runs use warmup 1, seconds 2 for both runtimes. For retained
workloads change freshness and output directories in all commands. For DPR2
use edge-isolated-2x (or edge-default-2x), actual display DPR2 and a new
trial. Do not fake native DPR via MediaQuery override. No engine hardware
renderer identity is claimed by the Flutter app itself; record the actual
SDK/engine/backend/device/driver/display/power state externally.

Then compare, from root:

```powershell
python -B tool/competitive_benchmark/compare_fixture_phases.py --flutter .dart_tool/competitive/flutter-scroll-1 --reference .dart_tool/competitive/reference-scroll-1 --original .dart_tool/competitive/original-scroll-1 --out .dart_tool/competitive/comparison-scroll-1.json
```

The comparator checks pinned commit/fragment, exact phase-zero uniform
manifest, physical dimensions, source offsets and geometry, PNG hashes
for pinned references, and source equality. On each phase it gates
interior MAE <=3, P95 <=10, outside max <=1, mask IoU >=.98,
interior RGB SSIM >=.98 (8x8 physical-pixel masked windows, sample-weighted), and >100
changed interior channels. It separately reports full-frame error,
layer alpha MAE and upstream exterior shadow. The optional original
timed-trial directory verifies configuration and phase-zero pixels against
the untimed reference. A failed pixel gate invalidates equivalent-quality
comparison; do not weaken thresholds after seeing results. If original
moving-phase hardware captures are required, extend its runner separately.

## Timing interpretation

Flutter raw cycles: source row copy, immutable image decode, source stage,
setState submission, wait to endOfFrame, committed-cycle wall time.
FrameTiming rows report build/raster/total engine durations, independently
of cycles; keep raw batches plus a vsync-timestamp-window subset. There
is no per-phase GPU timer. Warmup/preflight are excluded, no PNG/readback
during measurement, and bounded callback drain is outside elapsed time.
Report actual elapsed duration, committed phases/s, p50/p95/p99/max,
RSS start/end, and observed display information. A committed framework
frame is not proof of GPU completion or actual presentation. No FPS
inference from rAF or Flutter phase count. Browser timings retain their
own WebGL submission, composition submission, source stage, rAF and
optional disjoint-checked GPU query labels. Do not divide unlike metrics
to claim a speedup. Alternate order, repeat >=30s trials, record exact
bundle/source hashes and same hardware/power conditions, and retain raw
results.

## Limitations

Original shader draws the full target and includes exterior shadow for
some fixtures, while LiquidSurface clips to its shape and has no matching
shader shadow. Mipmap/sampling implementation and backend differ; optical
profiles are mapped using production APIs rather than claimed identical
GLSL, with actual parity gates. Prefer shadow-free edge-isolated and
frost-isolated fixtures for the narrowest matched optical workload;
nonzero-shadow cases are explicitly non-equivalent full-frame work even
when interior passes. The native app and browser both exclude the full
upstream application, DOM capture, foreground and multi-layer scenes.
No new native performance or quality data exists until prime executes
and validates both runtimes.
