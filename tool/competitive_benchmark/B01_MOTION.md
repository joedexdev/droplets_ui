# B01: retained static and animated single surface

The existing pinned single-surface benchmark has two explicit motion modes.
The default is `animated`: the same 16 logical pixel sinusoidal trajectory,
phase sequence, retained or horizontally wrapped source, and four untimed
reference phases (0, 17, 30, 90). The static mode uses retained phase zero
only; combining static motion with scrolling freshness is rejected. B13's
browser release/optical/fallback arms remain animated.

Run the matched Windows driver from the repository root, **only once the
prime releases the serial workload lock**, with the installed Chrome path
and a new evidence directory:

```powershell
powershell -NoProfile -File tool/competitive_benchmark/run_matched_windows.ps1 -Browser 'C:\Program Files\Google\Chrome\Application\chrome.exe' -OutputDirectory 'D:\liquid-b01-static-new' -IsolatedD -Fixture edge-isolated-1x -Motion static
powershell -NoProfile -File tool/competitive_benchmark/run_matched_windows.ps1 -Browser 'C:\Program Files\Google\Chrome\Application\chrome.exe' -OutputDirectory 'D:\liquid-b01-animated-new' -IsolatedD -Fixture edge-isolated-1x -Motion animated
```

The static batch has three independent retained-source pairs, each with at
least five seconds of warmup and thirty seconds of measurement. Original/
Flutter launch order alternates O/F, F/O, O/F (or its reverse using
`-FirstRuntime flutter`). Animated runs retain both freshness cohorts and
three pairs per cohort. The static batch enables
`LIQUID_PROFILE_DIAGNOSTICS=true` in its native profile build; animated builds
retain their prior diagnostic policy. The animated-only short `-Screen`
option cannot stand in for static B01 acceptance.

For a current accepted frozen source, use its actual resolved example package
configuration and native plugin inputs rather than the live project's
possibly stale SDK configuration. For example, after source-22 validation:

```powershell
$b = 'D:/liquid-reference-pinned-54339a38'
& tool/competitive_benchmark/run_matched_windows.ps1 `
  -Browser 'C:\Program Files\Google\Chrome\Application\chrome.exe' `
  -OutputDirectory "$b/source22-b01-static-1" -IsolatedD `
  -ExpectedSourceIdentity "$b/flutter-integrated-source-22/source-identity.json" `
  -FlutterRoot "$b/sdk-3.50.0/flutter" -Fixture edge-isolated-1x -Motion static
```

Substitute the actual final validated snapshot if a successor is needed.
With `-ExpectedSourceIdentity` the runner copies the exact authored frozen
members into a fresh build stage, without reading live package sources or
copying generated build products. A different live successor may therefore
be developed without changing the measured identity. The runner checks the frozen
resolution inputs, retains their exact copies separately, and selects the
resolved SDK launcher directly. An explicit FlutterRoot must match those
resolved roots. Isolated runs check the pinned framework, engine and Dart
stamps and live machine version; the upgraded shared SDK is not changed.

The static software reference is copied from the existing retained
phase-zero manifest (source, transparent optical layer, composite), with
all three original SHA-256 hashes checked. No moving reference capture
is launched. Each measured runtime performs its own phase-zero render
and artifact capture before the timed windows. All previous optical
thresholds remain in force, including exact source pixels, interior error,
silhouette, SSIM, and outside identity.

The native static executable accepts `--fixture-motion=static` alongside
the existing `--fixture-manifest=...`, `--fixture-output=...`,
`--fixture-fixture=edge-isolated-1x`, `--fixture-freshness=retained`,
`--fixture-quality=reference`, `--fixture-warmup=5` and
`--fixture-seconds=30` options. The build must be native profile with
diagnostics enabled. The original standalone command accepts
`--motion static --freshness retained` in the existing
`node tool/competitive_benchmark/run_original.mjs --hardware` command.
The comparator accepts `--motion static` (or infers motion from the
Flutter report); a mismatch is an error. Prior reports without a motion
field are animated.

Static Flutter evidence includes actual elapsed microseconds, native
process RSS at measurement start/end, actual paint callbacks on the
stage/source/layer repaint boundaries, explicit shader paint and bind
counters, scene capture counters, and direct artifact capture and phase
step counts. Warmup and measured work deltas are separately required to
be zero. The preflight must show three artifact captures and actual
explicit optical paint. FrameTiming callback rows and their timestamp
window subset are retained; an empty idle window is valid. The timer-only
warmup also includes the existing 1.5 second callback settling delay.

Static original evidence includes actual elapsed milliseconds, a single
real WebGL draw and two composite draws before idle, three preflight
captures, and separately checked zero render/draw/capture/rAF request
deltas in both idle windows. No rAF is requested merely to observe idle,
so rAF rows and GPU timer samples are empty by design. The launcher samples
the owned Chrome root process working set/RSS via the host near observed
measurement start and end markers. The sample timestamps, PID, bytes and
any errors are recorded; missing RSS fails the static trial. This host
observation is not precisely synchronized or the sum of browser,
renderer, and GPU process memory, and the native Flutter RSS is not
equivalent in scope.

Both runners retain raw reports, images, hashes, trial identities and
failures. The matched driver also writes per-runtime, per-freshness
`dispersion.json` with individual trial observations, count, median, range,
minimum and maximum; empty timing distributions remain empty. Optical
gate failures preserve the planned trial sequence. A fatal process,
identity, or custody failure aborts the batch with retained partial
evidence rather than claiming acceptance.

Lightweight contract and CLI validation, without a browser or engine:

```powershell
python -B -m unittest discover -s tool/competitive_benchmark -p test_b01_motion.py -v
node tool/competitive_benchmark/run_original.mjs --hardware --check --motion static
node tool/competitive_benchmark/run_original.mjs --hardware --check --motion animated --freshness scroll
```

These tests exercise schema checks, default/invalid CLI modes, and the
exact pinned composed shader script syntax. They do not establish measured
idle behavior, optical correctness, GPU execution, presentation pacing,
energy, or device acceptance. The native build, actual static hardware
trials, and measured pixel gates remain required.
