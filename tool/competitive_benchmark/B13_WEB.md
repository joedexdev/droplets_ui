# B13 — isolated Flutter JS release fixture runner

Source-level increment. Run only after prime releases exclusive browser/build
access. Do not modify source6 or an existing frozen release. The benchmark
uses the current competitive_fixture_benchmark.dart entrypoint and its
conditional web transport, not the docs catalog or the original React site.

## Build custody and exact invocation

Stage current sources in a **new** D: directory using
tool/reference_capture/prepare_flutter_docs.py --validation. The staged
identity must include the benchmark and all three fixture transport files.
Resolve the existing lock offline with --enforce-lockfile; no upgrades,
dependency substitutions, or changes to the frozen source.

Future serial setup example, from the repository root:

~~~powershell
$root = (Get-Location).Path
$stage = 'D:/liquid-reference-pinned-54339a38/b13-source-1'
$evidence = 'D:/liquid-reference-pinned-54339a38/b13-build-evidence-1'
python -B tool/reference_capture/prepare_flutter_docs.py --out $stage --validation
New-Item -ItemType Directory -Path $evidence
$oldTemp = $env:TEMP
$oldTmp = $env:TMP
$env:TEMP = Join-Path $evidence 'temp'
New-Item -ItemType Directory -Path $env:TEMP
$env:TMP = $env:TEMP
$example = Join-Path $stage 'liquidglass_ui/example'
Push-Location $example
try {
  flutter --version --machine | Set-Content (Join-Path $evidence 'flutter-version.json') -Encoding UTF8
  if ($LASTEXITCODE -ne 0) { throw 'SDK identification failed' }
  flutter pub get --offline --enforce-lockfile
  if ($LASTEXITCODE -ne 0) { throw 'Offline lock-enforced pub failed' }
  python -B (Join-Path $root 'tool/competitive_benchmark/create_dependency_manifest.py') --package-config (Join-Path $example '.dart_tool/package_config.json') --pubspec (Join-Path $example 'pubspec.yaml') --lock (Join-Path $example 'pubspec.lock') --source-identity (Join-Path $stage 'source-identity.json') --out (Join-Path $evidence 'dependency-manifest.json')
  if ($LASTEXITCODE -ne 0) { throw 'Resolved dependency closure capture failed' }
  flutter build web --release --no-web-resources-cdn --no-pub --target lib/competitive_fixture_benchmark.dart --dart-define=LIQUID_PROFILE_DIAGNOSTICS=true --output build/b13-web 2>&1 |
    Tee-Object -FilePath (Join-Path $evidence 'build.log')
  if ($LASTEXITCODE -ne 0) { throw 'Web release build failed' }
} finally {
  Pop-Location
  $env:TEMP = $oldTemp
  $env:TMP = $oldTmp
}
$build = (Resolve-Path (Join-Path $example 'build/b13-web')).Path
$identity = Get-Content (Join-Path $stage 'source-identity.json') -Raw | ConvertFrom-Json
$files = [ordered]@{}
Get-ChildItem -LiteralPath $build -File -Recurse -Force | Sort-Object FullName | ForEach-Object {
  $name = $_.FullName.Substring($build.Length+1).Replace('\','/')
  $files[$name] = @{
    bytes = $_.Length
    sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $_.FullName).Hash.ToLowerInvariant()
  }
}
@{ build=$build; sourceDigest=$identity.sourceDigest; files=$files } |
  ConvertTo-Json -Depth 8 |
  Set-Content (Join-Path $evidence 'build-tree.json') -Encoding UTF8
~~~

Use a clean, dedicated staged build; do not reuse a previous docs release.
Keep the actual package configuration, resolved dependency manifest and
hashes, build command/log and SDK provenance alongside the source identity.
The helper hashes every resolved package file from package_config.json and
binds the package_config, pubspec and lock bytes to the frozen source identity.
It rejects non-local package roots, missing files and reparse points. The
browser launcher revalidates the complete resolved closure before and after
each trial, and copies the manifest into every run. Restore the caller's
TEMP/TMP afterwards as appropriate. No Wasm application
build or CDN engine resources: the local CanvasKit dart2js build config
and actual successfully loaded WASM resource hashes are mandatory.
The source and build-tree schemas match the existing snapshot validation
artifacts. The runner independently verifies the staged source digest,
each authored file, membership of staged source directories, both lock
hashes, full compiled build tree and SDK engine revision. The provided
build-tree sourceDigest is caller-supplied compiler custody; it is not
an independently reproduced compiler invocation. The runner does not
compile or resolve packages itself.

One independent hardware browser trial, from the repository root:

~~~powershell
node tool/competitive_benchmark/run_flutter_web_fixture.mjs --build $build --source-identity "$stage/source-identity.json" --build-tree "$evidence/build-tree.json" --flutter-version "$evidence/flutter-version.json" --dependency-manifest "$evidence/dependency-manifest.json" --browser 'C:/Program Files/Google/Chrome/Application/chrome.exe' --out D:/liquid-reference-pinned-54339a38/b13-optical-retained-r1 --arm optical --fixture edge-isolated-1x --freshness retained --seconds 30 --warmup 5 --hardware
~~~

Repeat with --arm fallback, --freshness scroll, and a different fresh output
for each independent repetition. At least three >=30s measured trials after
>=5s warmup in each arm/cohort; alternate arm/runtime order, retain failures,
and keep native/browser execution serial. --seconds accepts 30..120;
--warmup accepts 5..30. --timeout is the outer browser deadline in seconds
(default seconds + warmup + 180, max 600, must exceed both durations by >10).
--angle accepts default, d3d11, gl or vulkan for hardware mode. --software
explicitly selects SwiftShader as a separate diagnostic control, never a
substitute for a failed hardware arm. Exactly one of --hardware/--software
is required. Available fixtures are the actual benchmark's eight supported
single-layer phase-zero entries; default edge-isolated-1x. Use the same
pinned manifest, selected PNG, quality=reference, phase trajectory,
freshness and dimensions in the native counterpart. B13 uses the default
animated motion argument; B01 web separately supports retained idle (see
B01_WEB.md). The animated workload moves the lens by 16*sin(phase*pi/60)
and wraps the source 2 logical px per phase in scroll mode.

The browser requests an 800x600 CSS viewport and fixture DPR via CDP device
metrics, and the app and rAF boundaries must confirm the actual resulting
viewport/DPR. The DPR is browser emulation, not proof of a physically
matching mobile screen. Windows output must be fresh on D:, with at least
10 GiB free and no linked output ancestry. Each run creates one isolated
Chrome profile/port and loopback server; it retains that profile under the
run directory rather than deleting files outside the owned output.

## Scoped transport and isolation

The server listens on an ephemeral 127.0.0.1 port. It serves only the
immutable enumerated build files and the selected original manifest and
source PNG. The exact input manifest bytes are unchanged; the selected
source file is checked against its pinned SHA-256/byte count and decoded
dimensions. Other entries in that manifest are not served. Path traversal,
encoded traversal, alternate drive paths, unknown output names, duplicate
PNG writes, incorrect transfer token/Origin/Host, unexpected method and
oversized or noncanonical base64 transfers are rejected.

Chrome starts at about:blank. The **only** injected script is
Page.addScriptToEvaluateOnNewDocument defining the transport functions:

- liquidFixtureRead(path) returns Promise<string> of base64 for the two
  exact fixture-input paths.
- liquidFixtureWrite(name, base64) returns Promise<bool>, accepting only
  the twelve phase source/layer/composite PNGs, the two counterfactual PNGs,
  and report.json. Report writes are preserved as sequential immutable
  checkpoints and the latest app report.
- liquidFixtureEnvironment() returns a JSON string containing actual
  CDP browser identity, GPU renderer, verified local build metadata and
  actual browser viewport/DPR/user agent/visibility. These are
  environment/custody values, not app state or shader success markers.
- liquidFixtureMeasurementStart()/End() observe actual performance.now()
  wall boundaries and requestAnimationFrame timestamps. Samples are
  buffered in memory; the HTTP measurement transfer occurs after End.
- liquidFixtureFinish(code,message) transfers the actual completion
  status after any measurement transfer. No polling private app state,
  readiness simulation, injected fixture/animation values, DOM or shader
  patches, or manufactured success.

The navigation query is exactly fixture-manifest=/fixture-input/manifest.json,
fixture-output=owned-browser-output, fixture-cross-arm=optical|fallback,
fixture-fixture, fixture-freshness, fixture-quality=reference,
fixture-seconds and fixture-warmup. The same Dart transport parses it.

The server enumerates local paths, verifies served file hashes, supplies
same-origin CSP and no-store headers. CDP Fetch intercepts page HTTP(S)
requests; external page requests are blocked and fail the trial. The
isolated Chrome's proxy points at the same **deny-only** listener with
loopback bypass and host resolver restrictions; external HTTP proxy
requests and HTTPS CONNECT are rejected and logged, never forwarded.
Background Chrome proxy denials are recorded separately from page request
failures. Disable background networking/component updates, use fresh
profile, bypass service worker and disable CDP cache. These are
launcher/page controls, not an OS-wide firewall, nor proof that every
Chrome background socket is observable. No external resource is allowed
to supply benchmark bytes. If a font/engine resource attempts a CDN
request, preserve failure rather than falling back to an online build.

The outer deadline covers browser setup and workload. At completion or
failure, close only the owned browser through its own CDP endpoint, then
if necessary use bounded taskkill /PID <owned root> /T /F on Windows,
and a bounded root kill fallback. Record actual CDP process inventories
before/after, root PID, command flags and cleanup result; never global
Chrome process-name kills. If the root exits first, absence of remaining
descendants is not independently certified. Do not launch another trial
after a cleanup failure until the owned profile/processes are inspected.

## Output and acceptance scope

Each run keeps:

- fixture-input/ exact manifest and selected source PNG, source-identity,
  build-tree and Flutter machine-version copies;
- artifacts/ with actual report.json, phase PNGs and refraction
  counterfactual PNGs; report-checkpoints/ with every report revision;
- browser-raf-raw.json, finish.json, events.ndjson and Chrome stdout/stderr
  logs (when emitted), plus launcher-report.json with intermediate
  checkpoints, selected input/tool hashes, actual Chrome version,
  CDP GPU/system identity and successfully served CanvasKit resource hashes;
- actual owned Chrome profile, even on failure.

The final app report must be completed, web release, non-profile,
diagnostics enabled, correct cross arm, pinned fixture entry, DPR,
freshness, source policy, duration and ordered real cycles. The runner
requires every phase's exact source pixels and existing activity/alpha/
exterior gate; independently decodes actual PNG bytes, compares source
to the exact wrapped pinned PNG and verifies the raw app metrics for
opaque composite/source RGB and layer alpha. Actual counterfactual
straight-alpha PNG interior differences are checked independently; these
are not asserted byte-identical to premultiplied raw layer RGB. Optical
arm requires positive preflight and timed explicitPaint counters and
nonzero refraction counterfactual (>100 changed interior channels,
max delta >10). Forced fallback requires zero explicitPaint and
counterfactual max delta <=1. No invented layer PNG is accepted. A
PNG encoding unsupported by the independent RGB/RGBA8 non-interlaced
decoder fails explicitly; no conversion or relaxation of the gate.

The actual Chrome renderer comes from SystemInfo.getInfo, not the
requested flag. Hardware mode rejects recognized software renderers;
software mode requires a recognized software renderer. Require successful
same-origin main.dart.js and local CanvasKit WASM responses whose bytes
match the engine bootstrap's declared WASM hashes. This verifies
configured and loaded engine path plus reported GPU identity, not a
hardware counter proving where every optical operation ran. The current
SDK/tool/Node/Chrome executable hashes and full frozen build tree are
recorded and rechecked; the versioned Chrome DLL is hashed if present.
No claim of complete OS/driver/DLL transitive custody.

There are three intentionally separate timing scopes:

1. Dart source-copy/decode/stage/submission and committed-cycle wall time,
   with actual phase sequence and duration.
2. Flutter engine FrameTiming callbacks and exact engine-vsync timestamp
   subset when available. Empty web engine timing is valid but explicitly
   unavailable, never replaced by browser rAF.
3. Browser wall measurement boundaries and rAF timestamps/observed wall
   time, with interval p50/p95/p99/max. Validate at least the requested
   duration (2ms clock-precision tolerance), matching viewport/visibility,
   actual Dart elapsed wall time and monotonic rAF sample ordering.

rAF is not actual display presentation, GPU execution, raster time,
deadline miss rate, or 1:1 with committed Dart cycles. RSS is unavailable
on browser. The diagnostic-instrumented JS release and native profile
have different timing scopes; forced fallback is not equivalent quality.
This runner does not establish upstream optical parity, continuous
sampled-source age, hardware first-input latency, energy/thermal
equivalence, or cross-runtime ranking. rankingAllowed remains false
regardless of completed optical/fallback evidence. Use the existing
independent phase comparator where appropriate; do not redefine its
full optical gates. Preserve all raw data, include device/power/thermal
and native toolchain custody externally, and report unavailable metrics
as null.

Exit 0 means completedDescriptive, not quality acceptance. Nonzero means
input validation, app, transport, network, renderer, timing, pixel or
cleanup failure; prelaunch input errors go to stderr, launched failures
retain partial evidence. No retries or renderer substitution.

## Lightweight validation

~~~powershell
node --check tool/competitive_benchmark/run_flutter_web_fixture.mjs
node tool/competitive_benchmark/run_flutter_web_fixture.mjs --self-check
~~~

The latter checks route/output allowlists, base64, bridge syntax, all eight
actual pinned source PNG hashes/decodes/inverse wraps and synthetic timing
contract rejection cases. It launches no server, browser, Flutter or Dart.
Add --check to a full invocation to verify staged source/build/engine and
pinned input custody without creating output or starting Chrome. A real
B13 JS release and browser run remain pending the exclusive serial slot.
