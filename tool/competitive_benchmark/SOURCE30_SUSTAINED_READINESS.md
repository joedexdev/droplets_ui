# Sustained benchmark readiness — source30, 2026-12-09

Read-only audit and proposed execution sequence. **No trial/build was started
by this audit.** Source30 integrated validation passed; its catalog browser
matrix is not a completed release acceptance. Use this frozen source for
descriptive measurements only if prime selects it; if the final release is a
successor, replace the identity with the actual independently validated
successor and repeat custody checks. Do not copy acceptance labels forward.

## Retained inputs and actual host audit

- Upstream pin `54339a38f2c8df4fd52243ece1e813cc4eeeaa86`.
  Source30 digest `99e8f1fd327d124e9853cb74b468d5ccecfe64ed9c2665c91f5e68c2c0591e8d`.
  Source30 frozen validation includes competitive fixture, all three fixture
  transports and native extended workload driver.
- Actual retained validation `source30-integrated-release-1/validation.json`
  status passed. Its post-build dependency manifest records 42 packages,
  9,064 files, 749,225,360 bytes. All recorded roots/files currently exist;
  package_config, pubspec and lock SHA-256 still match. This lightweight audit
  did NOT rehash all 749 MB or certify the closure as currently unchanged.
  The execution-time runners must do their full rechecks.
- D: SDK Git HEAD `ab2912035e160d9cad6306df307576da6128ebdb`, engine version
  and both engine cache stamps `371f77202a73e8dff57a8b3bff75bca55c090aee`,
  Dart cache version 3.14.0 confirmed from files. Profile DLL/gen_snapshot,
  Windows x64 impellerc, web SDK directory with CanvasKit and Chrome exist.
  No SDK command invoked. Actual machine versions and toolchain configuration
  must still be checked by the exclusive-slot runners.
- Host: Windows 11 Pro 10.0.26300, Lenovo model 81LW, AMD Vega 8 driver
  31.0.21923.11000, 1366x768/60Hz. Registry AppliedDPI=96 is a hint, NOT native
  window DPR verification. Ultimate Performance power scheme observed.
  ~10.6 GB physical RAM total and ~1.3 GB free while matrix active; D:
  307,940,728,832 bytes free, C: 35,529,605,120 bytes free at inspection.
  Check memory/disk/display/power again after exclusive slot release.
  Do not change global scale, power plan or kill unrelated processes.
- Existing source-pinned phase-zero 1x/2x source/composite oracles and
  matched-screen-6 retained/scroll 1x moving reference manifests passed the
  adapter's actual `static_oracle` and `validate_reference` functions.
  Matched-screen-6 status completedPixelGates, four trials/two comparisons,
  timingRankingAllowed=false; short screen only. Screen-1/2/3 failed;
  screen-4 pixelGateFailed. No completed sustained B01/B13/adapter batch was
  found in the inspected D: root or rc1-validation directories.
- All six .research Git HEADs agree with pins: original as above; g1455
  9b0f62827c64618648b39772117969bafa7c51a1; widgets
  7f6370053d5562356c6a677e6ade81d54a2431ae; easy
  ba732aa38927a05c2a8604f843fa4bb54b87fb14; renderer
  9292da98aa1b07953cab098b725a988546f22414; liquidum
  a0541304526209c00b9a62a98cac5a29793bda14.
  Current no-lazy-fetch selected runtime tree object check found all 54
  unique g1455, 191 widgets and 93 easy blobs present. This is not an
  extracted archive/build verification; the build runner performs that
  additional custody check. meta 1.19.0 cache and archive digest
  exist. No complete approved competitor lock/build set observed; first
  offline resolution is required. No online fallback authorized here.

## Exclusive slot sequence

From repository root, one PowerShell session. Inspect every status and
retained error before proceeding; no overlap, no silent retry, fresh output
on failure. The following names were unused at audit; assert absence again.
Do not run these commands during an active catalog/build/SDK slot.

```powershell
$ErrorActionPreference='Stop'
$repo=(Get-Location).Path
$b='D:/liquid-reference-pinned-54339a38'
$id="$b/flutter-integrated-source-30/source-identity.json"
$sdk="$b/sdk-3.50.0/flutter"
$flutter="$sdk/bin/flutter.bat"
$chrome='C:/Program Files/Google/Chrome/Application/chrome.exe'
$ref="$repo/reference/results/performance-milestone/rc1-validation/matched-screen-6"
$env:PUB_CACHE="$env:LOCALAPPDATA/Pub/Cache"
function Check-Exit { if ($LASTEXITCODE -ne 0) { throw "Command failed: $LASTEXITCODE" } }
function New-Only($p) { if (Test-Path -LiteralPath $p) { throw "Output already exists: $p" } }
```

### 1. B01 original vs our native, retained idle then animated

```powershell
New-Only "$b/source30-b01-static-1"
& tool/competitive_benchmark/run_matched_windows.ps1 -Browser $chrome -OutputDirectory "$b/source30-b01-static-1" -IsolatedD -ExpectedSourceIdentity $id -FlutterRoot $sdk -Fixture edge-isolated-1x -Motion static
# Inspect batch-status.json, dispersion.json, run-config.json and owned cleanup.
New-Only "$b/source30-b01-animated-1"
& tool/competitive_benchmark/run_matched_windows.ps1 -Browser $chrome -OutputDirectory "$b/source30-b01-animated-1" -IsolatedD -ExpectedSourceIdentity $id -FlutterRoot $sdk -Fixture edge-isolated-1x -Motion animated -ReferenceRetained "$ref/reference-retained" -ReferenceScroll "$ref/reference-scroll"
```

Static: 3 pairs/6 processes; animated: 6 pairs/12 processes. 30s measured,
5s warmup, alternating order. No -Screen. Inspect each status; continue only
after owned cleanup/custody is known. PixelGateFailed preserves descriptive
timings, not acceptance. Native/Chrome timings and RSS scopes differ.

### 2. B13 native, reusing exact B01 static diagnostic Profile bundle

```powershell
New-Only "$b/source30-b13-native-1x-1"
python -B tool/competitive_benchmark/run_b13_native_matrix.py --b01 "$b/source30-b01-static-1" --source-identity $id --fixture edge-isolated-1x --out "$b/source30-b13-native-1x-1" --seconds 30 --warmup 5 --verify-current-external
Check-Exit
```

12 processes (3 rounds x retained/scroll x optical/fallback). This requires
the actual B01 static diagnostic build witness plus full retained custody,
not merely a directory or an animated/screen bundle. Failed optical B01 can
only be descriptive if the native matrix's prerequisites still verify.
2x native is conditional on real native DPR 2 and fitting fixture; current
DPI hint is 1x, so do not spoof it. A separate B01 static 2x build must precede
the analogous B13 2x command; for animated 2x omit the existing 1x reference
arguments and let the pinned runner generate new 2x moving references.

### 3. Windows competitors and stock controls

```powershell
$cb="$b/source30-competitor-build-1"
New-Only $cb
python -B tool/competitive_benchmark/adapters/run_windows_adapters.py build --out $cb --flutter-root $sdk
Check-Exit
# Require completed build-index.json, not partialBuild for full available-arm cohort.
foreach ($mode in @('idle-retained','static-submission','animated')) {
  $out="$b/source30-competitor-$mode-1"
  New-Only $out
  $args2=@('trials','--build',$cb,'--out',$out,'--fixture','edge-isolated-1x','--motion',$mode,'--seconds','30','--warmup','5')
  if ($mode -eq 'animated') { $args2+=@('--reference-retained',"$ref/reference-retained",'--reference-scroll',"$ref/reference-scroll") }
  python -B tool/competitive_benchmark/adapters/run_windows_adapters.py @args2
  Check-Exit
}
```

Five available arms: stock-no-glass, stock-blur, g1455, widgets, easy.
15 idle + 15 stationary-submission + 30 animated processes. Never mix the
stationary submission cohort with idle. A new approved lock set is retained
by the first offline build; use it on fresh retries via --locks, not edits
to a failed build index. Renderer and Liquidum real optical routes are not
supported on Windows; neither is replaced with a fake glass arm. Widgets'
source-only invalidation defect and g1455 post-frame atlas age remain
non-equivalence restrictions. All competitor comparisons are composite-only
without transparent layer custody; no equivalent-quality ranking.

### 4. B02–B11 and B12 native extended profile

```powershell
New-Only "$b/source30-extended-profile-1"
& tool/competitive_benchmark/run_native_extended_profile.ps1 -Out "$b/source30-extended-profile-1" -SourceIdentity $id -FlutterRoot $sdk -Scenarios @('B10','B11','B09','B02','B03','B04','B05','B06','B07','B08') -Trials 3 -Warmup 5
# Separate bounded long-run slot; B12 rebuilds in a new stage.
New-Only "$b/source30-b12-1"
& tool/competitive_benchmark/run_native_extended_profile.ps1 -Out "$b/source30-b12-1" -SourceIdentity $id -FlutterRoot $sdk -Scenarios @('B12') -Trials 3 -Warmup 5 -TrialTimeoutSeconds 2400
```

18 short/cold/lifecycle cases x 3 = 54 processes; cold B10 is zero warmup
and measures first-use milestones; B11 requires actual 100 cycles. B12:
three independent >=1800s measurements, at least 90 minutes measured wall
time alone. Bounded timeout is per process, not a promise of completion.
See scenario limitations below. If long-run hardware conditions or
energy/thermal instrumentation are absent, preserve that limitation.

### 5. B13 browser release, fresh exact source copy (not docs build)

```powershell
$stage="$b/source30-b13-web-source-1"
$ev="$b/source30-b13-web-build-1"
New-Only $stage
New-Only $ev
python -B tool/reference_capture/prepare_flutter_docs.py --out $stage --validation --from-identity $id
Check-Exit
New-Item -ItemType Directory -Path $ev | Out-Null
$oldTemp=$env:TEMP; $oldTmp=$env:TMP
$env:TEMP="$ev/temp"; $env:TMP=$env:TEMP
New-Item -ItemType Directory -Path $env:TEMP | Out-Null
$example="$stage/liquidglass_ui/example"
$stagedId="$stage/source-identity.json"
$lockHash=(Get-FileHash "$example/pubspec.lock" -Algorithm SHA256).Hash
Push-Location $example
try {
  & $flutter --version --machine | Set-Content "$ev/flutter-version.json" -Encoding UTF8
  Check-Exit
  $v=Get-Content "$ev/flutter-version.json" -Raw | ConvertFrom-Json
  if ($v.frameworkRevision -cne 'ab2912035e160d9cad6306df307576da6128ebdb' -or $v.engineRevision -cne '371f77202a73e8dff57a8b3bff75bca55c090aee' -or $v.dartSdkVersion -cne '3.14.0') { throw 'SDK pin mismatch' }
  & $flutter pub get --offline --enforce-lockfile
  Check-Exit
  if ((Get-FileHash pubspec.lock -Algorithm SHA256).Hash -cne $lockHash) { throw 'Lock changed' }
  $depArgs=@('--package-config',"$example/.dart_tool/package_config.json",'--pubspec',"$example/pubspec.yaml",'--lock',"$example/pubspec.lock",'--source-identity',$stagedId)
  python -B "$repo/tool/competitive_benchmark/create_dependency_manifest.py" @depArgs --out "$ev/dependency-before.json"
  Check-Exit
  & $flutter build web --release --no-web-resources-cdn --no-pub --target lib/competitive_fixture_benchmark.dart --dart-define=LIQUID_PROFILE_DIAGNOSTICS=true --output build/b13-web 2>&1 | Tee-Object "$ev/build.log"
  Check-Exit
  if ((Get-FileHash pubspec.lock -Algorithm SHA256).Hash -cne $lockHash) { throw 'Lock changed after build' }
  python -B "$repo/tool/competitive_benchmark/create_dependency_manifest.py" @depArgs --out "$ev/dependency-manifest.json" --verify-build-from "$ev/dependency-before.json"
  Check-Exit
} finally {
  Pop-Location
  $env:TEMP=$oldTemp; $env:TMP=$oldTmp
}
$build=(Resolve-Path "$example/build/b13-web").Path
$sid=Get-Content $stagedId -Raw | ConvertFrom-Json
$files=[ordered]@{}
Get-ChildItem -LiteralPath $build -File -Recurse -Force | Sort-Object FullName | ForEach-Object {
  $name=$_.FullName.Substring($build.Length+1).Replace('\','/')
  $files[$name]=@{bytes=$_.Length;sha256=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
}
@{build=$build;sourceDigest=$sid.sourceDigest;files=$files} | ConvertTo-Json -Depth 8 | Set-Content "$ev/build-tree.json" -Encoding UTF8
New-Only "$b/source30-b13-web-matrix-1"
& tool/competitive_benchmark/run_b13_matrix.ps1 -Build $build -SourceIdentity $stagedId -BuildTree "$ev/build-tree.json" -FlutterVersion "$ev/flutter-version.json" -DependencyManifest "$ev/dependency-manifest.json" -Browser $chrome -Out "$b/source30-b13-web-matrix-1" -Seconds 30 -Warmup 5
```

Verify SDK Git/stamps again before and after build and after matrix using the
same files audited above. Do not proceed on a changed SDK or dependency
transition. The wrapper's preflight and each run check actual build/dependency
bytes and local JS/CanvasKit engine identity. 24 serial Chrome trials:
1x/2x browser emulation x 3 rounds x optical/fallback x retained/scroll.
Browser DPR 2 is not physical mobile or native DPR 2. The fallback arm is
deliberately non-equivalent. The prior docs web build is the wrong target.

## Scenario eligibility and remaining evidence

| PRD | Available bounded current-host cohort | Still missing / unsupported |
|---|---|---|
| B01 | Steps 1/3; explicit timer-only idle, animated, separate stationary submission | All five competitors' equivalent optical/freshness and GPU baseline; physical mobile |
| B02 | 10/50/100 independent surfaces, dense/distributed | Matched competitor groups; composed overlap/true GPU incremental cost |
| B03 | Full retained source, moving lens/capture reuse | Regional reserve and out-of-reserve recapture production integration |
| B04 | Actual slow/fast ListView and controlled pixel markers/capture generation | Displayed source age and presentation latency; exact achieved speed, mobile |
| B05 | Hit-tested drag/interrupt/reversal | Physical input-to-visible response and independent paint isolation |
| B06 | 2/4/5 circles, actual cohesion shader and separated/merged witnesses | >5 unsupported, full optical pixel agreement and competitor groups |
| B07 | Overlap plus nested independent source | Ordered composed-glass sampling/pass/copy GPU measurements |
| B08 | Actual Flutter dynamic background | External video/texture path, continuous current-frame evidence |
| B09 | Mixed real native 48-card UI interactions | Matched competitor/production app workloads |
| B10 | Fresh process, first use | Cold OS/driver cache or GPU pipeline/compile time proof |
| B11 | 100 mount/resize/unmount, image group lifetime | Actual rotation/background/resume, GPU allocation lifetime |
| B12 | 3 x 1800s mixed workload/RSS/counters | Independent thermal, power, energy, GPU frequency and matched comparison |
| B13 | Steps 2/5, same source/geometry, optical/fallback | Actual backend/pass GPU/presentation metrics, native DPR2 and other OS/device coverage |

PRD 14.3 requires physical older/midrange Android and supported iPhone for
P0 mobile; modern Android Vulkan and 120Hz capable device for P1, plus GPU
diversity. adb executable exists, but no physical device availability,
OS/backend, pairing, signing or Mac/Xcode access verified by this audit.
Do not infer device presence from adb installation or a prior phone model.
Renderer and Liquidum require supported mobile/macOS routes, appropriate
Impeller/GPU flags and actual runner/CLI/dependency/optical verification;
Windows cannot provide those missing competitor results. User/device access
and dedicated platform provisioning are needed. Physical devices and trace
tools (Perfetto/AGI/Metal Instruments where appropriate) are required for
GPU work, presentation deadlines, input latency, thermal/energy and PRD
refresh-specific budgets. Host FrameTiming/rAF are different scopes, not GPU
or missed display frames. No measured equivalent-quality ranking exists.

Optional GPU package is a separate experimental benchmark, not a substitute
for portable B01–B13. Existing source30 GPU native stage is not a fresh
unprepared benchmark stage. Its own runner requires a reviewed committed
GPU head, exact source digest and a NEW stage via stage_gpu_native.py;
follow pkg/liquidglass_ui_gpu/example/tool/PRODUCTION_BENCHMARK.md after selecting
that immutable commit. Never reuse the native validation stage. Even a
matched two-phase optical cohort does not establish production or ranking
eligibility.

All commands above remain unexecuted. All six PowerShell command blocks
passed AST parsing, and all 12 proposed fresh D: output names were absent
at the final readiness check. Collect actual trial logs/status,
raw frames/events, PNG gates, full bundle/source/dependency manifests,
dispersion, device identity and unsupported reasons. Stop on process
cleanup/custody failure; preserve failed trials rather than retune thresholds
or select the best run. Do not equate completed measurement with PRD pass.
