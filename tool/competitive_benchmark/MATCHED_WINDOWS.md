# Serialized matched Windows trials

`run_matched_windows.ps1` orchestrates the existing original hardware
runner, native Flutter profile counterpart, moving reference capture and
pixel comparator. Run it only after the prime's frozen benchmark finishes
and releases exclusive native build and execution access. Do not run this
alongside another build, browser benchmark, emulator, or performance test.
It does not install missing dependencies or intentionally fetch upstream objects;
Flutter builds with `--no-pub` and the pinned Git object must be local.
The optional isolated D: mode first resolves the copied lockfile offline.
Prerequisites are the already installed Flutter SDK and resolved packages,
Windows build toolchain, Node with WebSocket/fetch support, Python/Pillow
and Chrome.

From repository root, use the actual installed Chrome path and a fresh
output directory:

```powershell
powershell -NoProfile -File tool/competitive_benchmark/run_matched_windows.ps1 -Fixture edge-isolated-1x -Browser 'C:/Program Files/Google/Chrome/Application/chrome.exe' -OutputDirectory .dart_tool/competitive/matched-edge-1x-01
```

Use `-Fixture frost-isolated-1x` or `-Fixture edge-isolated-2x` in a
separate batch with a separate output directory. DPR2 requires the actual
native Flutter window to be on a display at DPR2; no simulated DPR or
window scaling is applied. Both native windows and browser contexts
must fit the viewport. Keep display, drivers, power, AC/battery state,
thermal conditions and competing workloads stable for the full batch.
Set `-FirstRuntime flutter` to invert the initial order for an independent
replication. The runner refuses non-isolated fixtures: upstream shadow,
other optical profiles and unsupported composition semantics cannot be
silently treated as matched work. The allowed fixtures explicitly have
one lens, phase zero and zero upstream shadow in the retained manifest.

## Actual compiled artifact custody

The script records the precise local source bytes (including dirty and
untracked benchmark/library files), package configuration/lock,
native runner source, reference manifest and selected source PNG. It
copies them to `input-snapshot/` and checks their hashes against the
live tree. It preserves the pinned upstream engine source in
`upstream-source.zip` from the locally available Git object, checks
the archived member against the retained source hash, and captures
the Git HEAD/status, SDK, external executable hashes, CPU, GPU driver,
OS and active power scheme.

## Optional isolated D: build and evidence

On the current host C: has very little free space. After exclusive
native access is released, use a fresh output directory on the fixed
NTFS D: volume:

```powershell
powershell -NoProfile -File tool/competitive_benchmark/run_matched_windows.ps1 -IsolatedD -Fixture edge-isolated-1x -Browser 'C:/Program Files/Google/Chrome/Application/chrome.exe' -OutputDirectory D:/liquid-reference-pinned-54339a38/matched-isolated-1
```

The switch is opt-in. Without it the existing shared-build mode and
repository output restrictions remain unchanged. With it, the runner
requires at least 10 GiB free on D:, rejects existing destinations and
reparse-point output ancestors, and creates three separate directories:

- The requested evidence directory, including the complete immutable
  profile bundle and all existing gate/trial evidence.
- Its sibling ending in `-stage`, containing the copied package, example
  and Windows build intermediates.
- Its sibling ending in `-temp`, used for TEMP/TMP during this invocation.

The sibling layout keeps mutable intermediate builds and transient
browser files out of the final evidence inventory. All three locations
are retained; the script does not delete or move the shared native build.
TEMP, TMP and PUB_CACHE are restored at exit.

The runner invokes the existing `tool/reference_capture/prepare_flutter_docs.py
--validation` to stage current authored source bytes, including dirty and
untracked files, both lockfiles, assets, shaders and the authored Windows
runner. It checks the staged identity's repository HEAD, upstream pin,
file count, every live/staged SHA-256, and exact initial staged file
membership. It retains the identity report and includes all staged
authored source inputs and the helper in the existing input snapshot.
Subsequent custody checks detect edited or added authored files in the
staged or live source.

Inside the staged example only, it executes
`flutter pub get --offline --enforce-lockfile`, followed by the existing
`flutter build windows --profile --no-pub --target lib/competitive_fixture_benchmark.dart`.
No online fallback, dependency override, lock refresh or cache repair is
allowed. The copied lock must remain byte-identical. The existing live
package configuration determines the SDK and Pub cache; the isolated
resolution must contain the identical package names, external root
directories, language versions and package URIs. Only the two local
package roots may relocate, and both must point into the staged tree.
The generated SDK/cache metadata must also agree. External resolved
package trees are inventoried with file SHA-256 before resolution and
rechecked after offline resolution and build; their source files are
not copied into the evidence directory. Missing cached packages or a
lock/config difference aborts the invocation.

The generated Windows plugin inputs must match the live ones. The
staged package configuration, native plugin registrants, generated CMake
configuration and plugin metadata (when present) are retained and
hash-checked. The existing browser, Node and Python executable custody
is extended to the selected Git, Flutter launcher, Dart runtime,
Flutter tool snapshot, profile engine/AOT compiler, shader compiler,
Visual Studio discovery, CMake, MSBuild and x64 MSVC compiler/linker/
archive tools. Actual configured CMake/compiler/linker/archive paths
are checked against those pre-build tool identities and retained with
the CMake configuration evidence. This records selected tool identities,
not every installed SDK header, executable or loaded DLL.

The full staged Profile directory is copied into the existing
`profile-bundle/` destination and verified before trials. All original
reference capture, native report, optical comparator, ordering, duration,
power and evidence gates are unchanged. The optional existing
`-Screen` flag still means a diagnostic short screen only, not an
acceptance batch. For example, omit `-Screen` for the full three pairs
per freshness mode.

Isolated mode still needs a working local SDK/cache and x64 Visual
Studio C++ installation; SDK or tool metadata can still touch C:.
It does not relocate the SDK or globally change Flutter build settings.
The audited live package config currently resolves 42 packages (40
external, two local). Actual offline resolution, staging execution and
profile build have not yet been exercised for this new orchestration.
Do not treat syntax checks as execution acceptance.

The shared Windows Profile build directory may currently contain a
different benchmark. The script first copies and verifies that previous
bundle, if present, in `previous-profile-bundle/`. It then builds
`lib/competitive_fixture_benchmark.dart` once in profile mode with
`--no-pub`. This replaces the shared build directory; do not execute
against a live/shared measured input there. The measured binary is a
separate complete copy at `profile-bundle/`, with all files hashed,
including the executable, engine DLL, AOT `data/app.so`, ICU data and
installed shader assets. All Flutter trials launch that same exact
copy, never the mutable build directory. The native report must identify
the owned PID, executable, profile mode and requested fixture. The
script verifies the bundle, source, archived upstream bytes and tool
hashes between trials. These are integrity checks and retained copies,
not OS-enforced read-only filesystem protection. Do not alter them
during the batch.

External SDK/package installations and Chrome's complete runtime
dependency tree are not archived. The bundle hash identifies the
actual AOT/engine/assets, while SDK version, package configuration,
external executable hashes, browser user agent and reported renderer
provide environment evidence. Record any additional backend/loaded
DLL and thermal/power observations separately when needed; the native
app does not identify its active hardware renderer.

## Workload and execution order

One invocation measures both retained and scroll source freshness,
three fresh process pairs for each. Each runtime measures 30 seconds
after five seconds of configured warmup; neither preflights nor
startup are included in those measurement intervals. The runner
does not pass timer-query flags (no equivalent Flutter GPU query).
With the default initial runtime the pair order is:

| Repetition | Retained | Scroll |
| --- | --- | --- |
| 1 | original, Flutter | Flutter, original |
| 2 | Flutter, original | original, Flutter |
| 3 | original, Flutter | Flutter, original |

This provides three first positions for each runtime across the
six pairs, with the closest possible balance within each odd-sized
freshness cohort. Each original invocation is a fresh Node process
with the existing runner's owned disposable Chrome profile; each
Flutter invocation is a fresh visible process. Process exits are
awaited serially and bounded by timeouts, and only the owned process
tree may be terminated on timeout. All stdout/stderr and process
arguments, IDs and exit codes are retained. The original runner
already checks its hardware WebGL renderer and performs its browser
cleanup. The wrapper independently rejects software renderer strings,
unexpected DPR, source/provenance mismatches, wrong duration, missing
samples or inconsistent phase sequence. Flutter validates its actual
DPR and unchanged window size inside the app; the wrapper additionally
checks reported window size, refresh rate and SDK consistency between
trials. The active Windows power scheme is checked before and after.

The moving preflight is an **untimed software Chromium** capture of
the exact pinned reference driver for phases 0, 17, 30 and 90, once
per freshness mode. Every actual Flutter trial captures all four
phases before measurement. Every actual hardware original trial
captures phase zero before measurement. Existing
`compare_fixture_phases.py` compares all four Flutter phases and
the hardware original phase zero, including exact source pixels,
geometry, interior error/SSIM and silhouette. This does not establish
hardware original moving-phase parity; the current original CLI
does not capture that evidence. The moving-reference manifests and
all actual trial images/raw reports are hashed and retained.

## Results and interpretation

- `index.json`: ordered trial identities and completion status.
- `reference-retained/` and `reference-scroll/`: pinned software
  reference images and manifests.
- `retained-1-original/`, `retained-1-flutter/`, etc.: raw timed
  reports, actual preflight images and browser log (original).
- `*-comparison.json`: actual comparator result for each pair;
  `pixel-gates.json` indexes the six gates and their hashes.
- `batch-status.json`: batch status, counts and pixel-gate status.
  `timingRankingAllowed` is always false.
- `evidence-hashes.json`: final inventory of all retained files, including
  process logs, metadata and partial evidence, excluding the inventory itself.

All six optical gates must pass for `completedPixelGates`. A comparator
that returns a valid failing report is retained and the predetermined
remaining pairs are still measured; the final script exits unsuccessfully
with `pixelGateFailed`. A missing/malformed report, process failure,
identity mismatch or custody failure aborts rather than silently retrying
or selecting a successful subset. Raw partial evidence remains in the
new directory. Do not overwrite failed runs or weaken pixel gates.

Even if all six gates pass, the existing comparator explicitly reports
`fullFrameEquivalent: false` and notes that the measured runtimes have
different timing semantics. The runner therefore emits no winner,
speedup ratio, presentation FPS, or GPU timing ranking. Original rAF,
submission and source staging timings can be described individually;
Flutter committed-cycle and engine FrameTiming durations can likewise
be described individually. They must not be divided to claim comparable
GPU or presentation performance. A full-application, hardware moving
parity or equivalently defined timing claim requires additional evidence.
The isolated fixture results cannot establish those broader PRD gates.

This runner was prepared at source level while the frozen batch was
active. No native build, browser launch or timed trial was executed
as part of its implementation.
