# B13 serial browser trial matrix

run_b13_matrix.ps1 is the serial acceptance wrapper for the isolated
run_flutter_web_fixture.mjs runner. It does not build Flutter, change source,
or start a browser during preflight. It first runs the launcher's --check
once per selected pinned fixture, then executes independent hardware Chrome
processes serially.

## Scope and order

Defaults:

- Fixtures: edge-isolated-1x and edge-isolated-2x.
- Arms: real optical and explicitly forced fallback.
- Source cohorts: immutable retained source and actual decoded/replaced
  scrolling source.
- Three independent rounds per fixture/arm/cohort.
- Each run: 5 seconds minimum warmup followed by 30 measured seconds.
- Total: 24 independent Chrome runs, serial, with alternating order:
  - Round 1: retained then scroll; optical then fallback.
  - Round 2: scroll then retained; fallback then optical.
  - Round 3: retained then scroll; optical then fallback.

-Seconds and -Warmup may be increased within the launcher bounds. The
matrix never permits less than 30 measured seconds or 5 seconds warmup.
The two DPR fixtures are separate workloads; browser emulation is not physical
mobile-device evidence.

## Invocation

Use a new isolated D: output and the exact same frozen build/source identity
for all 24 trials. The source snapshot and release build must already have
passed offline lock enforcement and the B13 launcher's source/build preflight.
See B13_WEB.md for the exact staged build and build-tree.json creation.

~~~powershell
$r = 'D:\liquid-reference-pinned-54339a38'
$stage = "$r\b13-source-1\liquidglass_ui"
$evidence = "$r\b13-build-evidence-1"
$build = "$stage\example\build\b13-web"
$dependencies = "$evidence\dependency-manifest.json"
$browser = 'C:\Program Files\Google\Chrome\Application\chrome.exe'
powershell -NoProfile -File tool/competitive_benchmark/run_b13_matrix.ps1 -Build $build -SourceIdentity "$r\b13-source-1\source-identity.json" -BuildTree "$evidence\build-tree.json" -FlutterVersion "$evidence\flutter-version.json" -DependencyManifest $dependencies -Browser $browser -Out "$r\b13-matrix-1"
~~~

The command requires at least 10 GiB free on D:, at least 100 MiB free on C:,
and a fresh output path with no reparse-point ancestors. Build and all
benchmark output remain on D:. TEMP/TMP are scoped to the new output and
restored on exit. Each browser run receives its own fresh profile under its
own run directory; profiles are retained as evidence.

## Evidence and failure handling

matrix.json is checkpointed after preflight and after every trial. It records
the exact source digest, source/build/SDK/Node/Chrome hashes, trial order,
arm, freshness, fixture/DPR, start/end, launcher/app report hashes, stdout and
stderr hashes, and a sorted SHA-256 manifest of the raw run files. The Chrome
profile is retained and its file count/bytes are recorded separately; profile
cache files are not expanded into the matrix JSON.

The wrapper independently verifies that each completed run:

- exited successfully and the launcher status is completedDescriptive;
- reports rankingAllowed=false in both launcher and app reports;
- uses the requested optical/fallback arm, freshness cohort, fixture,
  reference quality, and measured duration;
- completed the instrumented release and real PNG/counterfactual validations;
- retained its owned profile and left no Chrome process whose command line
  contains that exact profile path.

A failed but cleaned-up trial is retained and the remaining independent arms
continue only when no custody/transport invariant is violated. Missing or
malformed launcher reports, recorded transport/network-isolation/custody
failures, and changed dependency identities stop the batch with
`failed-invariant` after checkpointing the partial trial. Missing app reports
are recorded without dereferencing absent properties. If the Node root or an
owned Chrome process requires unexpected cleanup, the matrix records
`failed-cleanup` and stops; it never kills Chrome by process name. It does not
delete prior output or profiles.

## Interpretation limits

This is a descriptive B13 JS-release workload, not a Flutter native raster
benchmark and not an equivalent-quality performance ranking. The forced
fallback arm is intentionally non-equivalent. rankingAllowed remains false
for every run and for the matrix, regardless of pass count.

Browser performance.now()/rAF intervals, Dart cycle/submission time, engine
FrameTiming, GPU execution, and display presentation are distinct scopes.
The runner records actual CDP GPU renderer identity and local CanvasKit
resource hashes but does not measure per-draw GPU execution, presentation
deadlines, energy, thermals, or physical display refresh. The retained Chrome
profile does not prove cold OS/driver caches. See B13_WEB.md for transport,
source-pixel, counterfactual, and renderer limitations.

No B13 matrix has been executed by adding this wrapper. Syntax/preflight checks
are not runtime acceptance.
