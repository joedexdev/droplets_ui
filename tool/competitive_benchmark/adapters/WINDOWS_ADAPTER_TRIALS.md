# Serial Windows adapter builds and trials on D:

Run only after the prime releases exclusive build and native execution access. This additive orchestrator uses the existing D: preparation script, adapter entry points and composite preflight comparator. It launches no browser, changes no library sources, and does not install dependencies or use online Pub resolution.

## Build phase

From repository root with existing Flutter SDK, Visual Studio, Python 3.14 and Pillow:

```powershell
python -B tool/competitive_benchmark/adapters/run_windows_adapters.py build --out D:/liquid-reference-pinned-54339a38/competitor-build-1 --flutter-root D:/liquid-reference-pinned-54339a38/sdk-3.50.0/flutter
```

The destination must be a new directory on fixed NTFS D: (at least 10 GiB free, no reparse-point ancestors). TEMP/TMP are on D: for children, and the existing Pub cache is reused. Flutter's SDK/cache metadata can still consume some C: space. The script selects baseline (both no-glass and stock sigma-8 blur), g1455, widgets and easy. It never prepares Renderer or Liquidum, whose pinned real optical routes do not support Windows. Renderer additionally lacks cached dependencies; the pinned barrel exports both `LiquidGlass` and `LiquidRoundedRectangle`, but no supported-platform scaffold build has been verified.

Each project is prepared with `prepare_windows_d.ps1`. The orchestrator disables Git line-ending conversion in its child process environment, verifies the pinned clone HEAD, exact selected Git tree membership, each archive member's original Git blob SHA-1, extracted file SHA-256, and the local path override. It refuses a generated Windows runner without CLI forwarding. The dependency is never replaced by a different pub.dev package/version. All source/build dirs and full frozen bundles are on D:.

A fresh project has no lock to enforce. It first runs `flutter pub get --offline`, retains the generated lock, then runs `flutter pub get --offline --enforce-lockfile` and requires byte-identical lock. The resolved config must contain exactly the locked package names plus the app, with the pinned dependency resolving to the extracted local archive. SDK packages must resolve inside the selected SDK; hosted packages must resolve to the exact versioned cache directory with a matching cached archive digest. Each external resolved package tree is SHA-256 inventoried before build and compared afterwards. This records installed source bytes; the hosted digest is Pub's cached archive evidence, not a new independent download of that archive.

Optional preapproved locks can be used for a fresh build:

```powershell
python -B tool/competitive_benchmark/adapters/run_windows_adapters.py build --out D:/liquid-reference-pinned-54339a38/competitor-build-2 --locks D:/liquid-reference-pinned-54339a38/competitor-build-1/evidence --flutter-root D:/liquid-reference-pinned-54339a38/sdk-3.50.0/flutter
```

This expects a `<project>/pubspec.lock` for each selected project and enforces it directly without first generating a replacement. `--projects baseline g1455` is an explicit smaller diagnostic build; default is all four projects. The first-time lock generation is not represented as an already pinned transitive resolution.

The runtime cache audit found Flutter-only g1455/widgets and easy's `meta ^1.9.0` satisfied by cached `meta 1.19.0` (with its digest present). No Pub solver/build was run during implementation. If offline Pub fails, inspect `evidence/<project>/pub-first.stderr.log` and stdout (or `pub-enforced` for a provided lock) for the exact missing package/version or checksum. Preserve the failed project and pin/archive evidence. Recover the missing exact hosted cache package/digest from a trusted previously resolved cache or, only in a separate authorized dependency-recovery session, populate the existing cache using the same prepared project and the requested lock. Do not remove the local path override or upgrade the SDK/package pins. After recovery create a new build root; pass `--locks` for a known complete lock set, or perform a new explicitly labeled first offline resolution. No online fallback is performed by this script. A fresh cache on D: without copying the existing packages is not an offline recovery.

For example, if the easy project has an approved lock but its hosted archive
is missing, the separately authorized online recovery command would be:

```powershell
$env:PUB_CACHE = Join-Path $env:LOCALAPPDATA 'Pub\Cache'
$env:TEMP = 'D:\liquid-reference-pinned-54339a38\competitor-build-1\temp'
$env:TMP = $env:TEMP
Set-Location D:/liquid-reference-pinned-54339a38/competitor-build-1/projects/easy/app
Get-Content pubspec_overrides.yaml
Get-Content ../dependency-evidence.json
Get-FileHash pubspec.lock -Algorithm SHA256
flutter pub get --enforce-lockfile
Get-FileHash pubspec.lock -Algorithm SHA256
```

Verify the override and archive commit/hash against the retained evidence,
and require the same approved lock digest before and after the command.
Use a separate recovery copy of the prepared app if the failed project's
evidence must remain immutable. If no lock has ever been generated, there
is nothing to enforce: a separately authorized first `flutter pub get`
would generate a new lock for review, not reproduce a preexisting lock.
Once the cache is complete, start a fresh offline build with the approved
lock set or a clearly labeled first offline resolution. No recovery
command was executed as part of this implementation.

Each app builds with `flutter build windows --profile --no-pub`; baseline additionally builds both explicit boolean defines and retains the first full bundle before the next build. The script verifies the resolved config/lock and source bytes, selected tool hashes, actual CMake/compiler/linker/archive paths, and entire copied Profile tree including exe, engine DLL, AOT data, ICU and assets. Generated native/config files, manifests, logs, source snapshot and tool identities are retained. This is selected executable custody, not an archive of every SDK/toolchain header or loaded DLL. Build failures are retained in `build-index.json`, with no quiet substitution. A timeout aborts the batch after bounded owned-root tree cleanup; inspect the process log before any retry.

## Trial phase

Provide actual completed original **moving phase** references for the same fixture, freshness and pinned capture source. For the existing retained 1x references:

```powershell
python -B tool/competitive_benchmark/adapters/run_windows_adapters.py trials --build D:/liquid-reference-pinned-54339a38/competitor-build-1 --out D:/liquid-reference-pinned-54339a38/competitor-trials-1 --fixture edge-isolated-1x --reference-retained reference/results/performance-milestone/rc1-validation/matched-screen-6/reference-retained --reference-scroll reference/results/performance-milestone/rc1-validation/matched-screen-6/reference-scroll
```

For 2x use actual 2x moving references and a real 2x native window. No DPR spoofing. Before any launch, reference source and composite dimensions/hash/byte counts, phase-zero identity, wrapped source, uniform material, moving center and driver/launcher/fixture digests are checked. Reference directories and selected pinned input PNGs are copied and hashed. The native runner checks actual DPR; the orchestrator verifies fixture and physical window identity, refresh, SDK, OS and shader-filter capability consistency.

Each built arm runs three independent fresh owned processes in **each** retained/scroll cohort (30 processes for all five arms), 30 seconds measurement after five seconds warmup, animated geometry. Optional `--seconds` and `--warmup` only allow 30–120 and 5–30 respectively. The order rotates and reverses across repetitions/cohorts and is recorded before measurement; no retries or selective success substitution. The script launches each visible native exe directly from the frozen bundle with the actual adapter CLI, verifies the reported PID/exe, profile and competitor commit, source/geometry sequence, duration, actual preflight PNGs and raw frame timing window. Timeout is duration + warmup + 150 seconds, then bounded taskkill of the still-owned PID tree and root fallback; if the root exits during a failure, orphaned descendants are not independently proven absent. A timeout aborts further execution rather than risking concurrent workloads. No global process-name kills. A partially built batch requires explicit `--allow-partial-build`; unavailable arms and failures are recorded and the resulting status remains partial.

The existing composite comparator runs offline after each trial. Its original masks and thresholds remain unchanged; the orchestrator also rechecks native reported RGB activity against actual source/composite pixels. Stock controls must exhibit expected no-glass identity or visible blur activity; g1455 optical counters are checked for reported real optical draws and absence of timed fallback increments. Widgets and easy cannot establish a nonfallback path with their currently exposed diagnostics; their raw data remains descriptive. Widgets scrolling capture has the documented source-only invalidation limitation. G1455's controlled atlas probes are reported evidence of controlled source states, not every timed optical draw. All native freshness samples and their classifications are retained. A failed composite quality gate is not grounds for throwing away a valid raw trial; process/identity/source failures are explicitly failed.

The complete raw reports, PNGs, comparison results, owned process logs, order, power-before/after and file manifests are in the trial root. Bundle and tool/source identities are checked throughout; external dependency files are rechecked before/after the batch. Preserve every failed report and raw artifact. Exit 0 means the selected descriptive batch completed; it does **not** mean a quality gate or cross-renderer ranking passed. Partial/failure exits are nonzero. No transparent optical layer is available, so silhouette and layer alpha gates remain unmeasured. `rankingAllowed` is always false. Framework cycles and engine frame timings do not establish equivalent GPU workload, presentation FPS or speedup. Keep thermal, power, display, AC/battery and competing workload conditions stable externally; the runner checks active power scheme but cannot certify thermal equivalence.

## B01 idle-retained cohort (timer-only observation)

Using a build produced by this exact version of the orchestrator, run a
separate fresh output root:

```powershell
python -B tool/competitive_benchmark/adapters/run_windows_adapters.py trials --build D:/liquid-reference-pinned-54339a38/competitor-build-1 --out D:/liquid-reference-pinned-54339a38/competitor-idle-retained-1 --fixture edge-isolated-1x --motion idle-retained
```

This schedules 15 fresh processes (three repetitions for each of the five
arms), with rotated and alternating arm order, the same >=30s measurement
and >=5s warmup, power checks, dependency and binary custody, timeout and
failure retention. The default `--motion animated` remains the existing
30-run retained/scroll protocol and requires both moving reference paths.
Idle-retained mode (the current legacy spelling `static` is also
accepted) requires neither moving reference path: its exact
unchanged source and phase-zero composite come from the pinned capture
manifest. All four actual preflight sample PNG pairs (0/17/30/90) are
independently compared against that same verified phase-zero geometry and
pixels; the sample number does not indicate lens movement. The original
metric thresholds, exterior/alpha/source gates and untimed actual
fixed-lens source-step probe are retained. Static scroll is not offered:
there is no exact pinned fixed-geometry moving-source oracle for it.

The common native fixture restores phase zero after the actual untimed
source-step probe, settles the scene and captures real source/composite PNGs.
It checks the restored source and actual expected optical activity (or
identity for the no-glass control) before starting the warmup timer; the
host later independently checks that endpoint's PNG and reported activity.
Static warmup and measurement then use wall-clock timers, without driver
`setState`, forced frame requests, `endOfFrame`, or pixel readbacks. Passive
stage/source paint probes, stage build count, driver submission counters,
last framework vsync and actual engine timing callback rows are retained.
A monotonic clock records the warmup, measurement and callback drain
boundaries, and each callback batch records arrival time and its contiguous
raw row range. Callback delivery time is not a frame presentation time.
Current and process-lifetime peak RSS are sampled at both measured
boundaries. CPU and GPU time remain null because these are not observed.
Autonomous competitor activity
is not suppressed: it remains in the recorded frame timing and counters.
The host requires zero driver submissions and fixed retained phase zero,
checks actual elapsed warmup and measurement times, and accepts empty
engine timing rows only when the framework vsync timestamp did not advance.
The additional readback counter must not advance in either window.
It independently verifies the before/after source and composite PNGs after
the timing callback drain, including exact source equality and the original
composite metrics. `idleObservedInProbes` is limited to unchanged observed
measurement counters, empty timing window, unchanged exposed diagnostics
and equal endpoint composite bytes. A nonempty callback batch arriving
after measurement starts (including a delayed warmup batch during drain)
prevents a silence claim even when its rows precede the measured vsync
window. It is not proof of no independently
retained descendant paints, no GPU activity, or display presentation.
Changing-content freshness is not applicable during this retained window;
the separate untimed source-step probe remains descriptive. No ranking.

### Separate stationary-submission workload

`--motion static-submission` runs three retained phase-zero repetitions per
arm using the same pinned phase-zero oracle and optical preflight gates,
but explicitly submits framework frames during warmup and measurement.
The source pixels and lens geometry remain fixed; driver phase indices
advance. Nonempty cycles and frame timing rows are mandatory. This
preserves the older stationary-submission workload under an unambiguous
name, `stationaryExplicitFrameSubmission`. The idle cohort's workload is
`retainedTimerOnlyNoDriverSubmission`; stationary submissions never count
as idle or claim idle endpoint evidence. The animated retained/scroll
protocol remains unchanged. Historical reports with the old ambiguous
static spelling and no timer-only evidence cannot establish idle.

The build index binds the orchestrator's own bytes. A build prepared with
an earlier version cannot be reused under this changed script by editing
its index; build with the current runner into a fresh root (using the
approved prior lock set if available), or use the earlier matching runner
for its original animated trials.

## Lightweight validation

```powershell
python -B tool/competitive_benchmark/adapters/test_run_windows_adapters.py
```

These tests check the separate schedules, real local lock schema and retained reference input verification, both pinned phase-zero DPR oracles, static repeated phase-zero and endpoint pixel checks with real reference PNGs used as synthetic controls, and synthetic owned-report rejection cases (including driver/readback activity, missing observed frame timing, callback custody and resource/clock inconsistencies). The static comparator control mocks only the separate freshness-probe result, not the phase-zero PNG comparison. They are not native measurements. Neither build nor trial commands were executed during implementation.
