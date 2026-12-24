# B01 web: static retained idle and animated optical

Source-level implementation only. Run the following procedure after the
exclusive SDK/browser slot is released and the next source is frozen and
validated. Source30 predates web static support; its existing bundle is
ineligible. Use the exact benchmark release from the new frozen source,
not a catalog build or an existing build relabeled with a new source digest.

## Build and custody

Follow the isolated stage, offline lock-enforced resolution, pre/post
dependency manifest, machine SDK pin and local CanvasKit JS release build
procedure in SOURCE30_SUSTAINED_READINESS.md section 5, substituting the
actual successor identity and a fresh stage and evidence directory. Use
Flutter 3.50.0 framework ab2912035e160d9cad6306df307576da6128ebdb, engine
371f77202a73e8dff57a8b3bff75bca55c090aee, Dart 3.14.0; build the existing
competitive_fixture_benchmark.dart entrypoint with
LIQUID_PROFILE_DIAGNOSTICS=true, --release and --no-web-resources-cdn.
Retain the actual compiler invocation, log, full build tree, and resolution
closure. Reuse this same verified build for B13 animated and B01 web.

The B01 static option is supported only by the native legacy arm and the
web optical arm. It requires retained phase zero, a settled actual explicit
paint, three PNG captures, and all twelve instrumented paint/bind/capture/
phase-step work deltas equal to zero in both warmup and measurement.
The browser bridge records wall boundaries without requesting or cancelling
any rAF, and transfers an empty sample inventory. App engine FrameTiming
callbacks are passive, retained and attributed by the original timestamp
window; they are not a measure of display/GPU work. Static does not perform
the B13 moving phase-17 counterfactual. The B13 animated optical/fallback
paths keep all four phase artifacts, the two counterfactual PNGs, and the
original positive/zero measured explicit paint and rAF requirements.

## Serial execution

From the repo root, set these variables to the actual eligible successor
build and retained moving-reference inputs, then run this block once. For
1x, the source30 readiness audit identified the retained matched-screen-6
moving-reference directory; the comparator still checks all three
phase-zero images against the pinned manifest and every selected reference
source wrap, layer and composite hash. Use matching 2x references if
selecting the 2x fixture. The static comparator uses the pinned phase-zero
source, transparent layer and composite directly without another capture.

```powershell
$ErrorActionPreference='Stop'
$chrome='C:/Program Files/Google/Chrome/Application/chrome.exe'
$stage='D:/PATH-TO-NEW-FROZEN-BENCHMARK-STAGE'
$ev='D:/PATH-TO-NEW-BUILD-EVIDENCE'
$build="$stage/liquidglass_ui/example/build/b13-web"
$id="$stage/source-identity.json"
$tree="$ev/build-tree.json"
$version="$ev/flutter-version.json"
$deps="$ev/dependency-after.json"
$ref='reference/results/performance-milestone/rc1-validation/matched-screen-6'
$out='D:/NEW-B01-WEB-BATCH'
$fixture='edge-isolated-1x'
$tools='tool/competitive_benchmark'
if (Test-Path -LiteralPath $out) { throw 'Output exists' }
$v=Get-Content $version -Raw | ConvertFrom-Json
if ($v.frameworkRevision -cne 'ab2912035e160d9cad6306df307576da6128ebdb' -or
    $v.engineRevision -cne '371f77202a73e8dff57a8b3bff75bca55c090aee' -or
    $v.dartSdkVersion -cne '3.14.0') { throw 'SDK pin mismatch' }
$common=@('--build',$build,'--source-identity',$id,'--build-tree',$tree,
          '--flutter-version',$version,'--dependency-manifest',$deps,'--browser',$chrome,
          '--arm','optical','--fixture',$fixture,'--seconds','30','--warmup','5','--hardware')
node "$tools/run_flutter_web_fixture.mjs" @common --motion static --out "$out/check-only" --check
if ($LASTEXITCODE -ne 0) { throw 'Flutter input custody failed' }
node "$tools/run_original.mjs" --browser $chrome --fixture $fixture --hardware --motion static --check
if ($LASTEXITCODE -ne 0) { throw 'Original input check failed' }
New-Item -ItemType Directory -Path $out | Out-Null
$inputs=@($chrome,$id,$tree,$version,$deps,"$tools/run_flutter_web_fixture.mjs",
          "$tools/run_original.mjs","$tools/original_trial.js","$tools/compare_b01_web.py",
          "$tools/compare_fixture_phases.py","$tools/capture_fixture_phases.mjs",
          'reference/captures/manifest.json','tool/reference_capture/driver.js',
          'tool/reference_capture/fixtures.json',
          "$ref/reference-retained/manifest.json","$ref/reference-scroll/manifest.json")
$hashes=@{}
foreach ($p in $inputs) { $hashes[$p]=(Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash }
$hashes | ConvertTo-Json | Set-Content "$out/input-hashes.json" -Encoding UTF8
function Check-Custody {
  foreach ($p in $inputs) {
    if ((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -cne $hashes[$p]) {
      throw "Input changed: $p"
    }
  }
}
$cohorts=@(@{motion='static';freshness='retained'},
           @{motion='animated';freshness='retained'},
           @{motion='animated';freshness='scroll'})
foreach ($cohort in $cohorts) {
  $motion=$cohort.motion; $freshness=$cohort.freshness
  for ($round=1; $round -le 3; $round++) {
    $pair="$out/$motion-$freshness-r$round"
    New-Item -ItemType Directory -Path $pair | Out-Null
    $order=if ($round % 2 -eq 1) { @('original','flutter') } else { @('flutter','original') }
    $order | ConvertTo-Json | Set-Content "$pair/order.json" -Encoding UTF8
    foreach ($arm in $order) {
      Check-Custody
      if ($arm -eq 'original') {
        node "$tools/run_original.mjs" --browser $chrome --fixture $fixture --hardware --motion $motion --freshness $freshness --seconds 30 --warmup 5 --timeout 240 --out "$pair/original"
      } else {
        node "$tools/run_flutter_web_fixture.mjs" @common --motion $motion --freshness $freshness --timeout 240 --out "$pair/flutter"
      }
      $exit=$LASTEXITCODE
      @{arm=$arm;exitCode=$exit} | ConvertTo-Json -Compress | Add-Content "$pair/launch-status.ndjson" -Encoding UTF8
      if ($exit -ne 0) { throw "Trial failed: $pair/$arm; inspect owned cleanup" }
      Check-Custody
    }
    $compareArgs=@('--flutter',"$pair/flutter",'--original',"$pair/original",
                   '--source-identity',$id,'--build-tree',$tree,'--out',"$pair/comparison.json")
    if ($motion -eq 'animated') { $compareArgs+=@('--reference',"$ref/reference-$freshness") }
    python -B "$tools/compare_b01_web.py" @compareArgs
    $exit=$LASTEXITCODE
    Check-Custody
    $result=Get-Content "$pair/comparison.json" -Raw | ConvertFrom-Json
    if ($exit -ne 0 -and $result.status -ne 'pixelGateFailed') { throw "Comparison/custody failed: $pair" }
  }
}
```

The sequence contains three retained idle pairs, three retained animated
pairs and three scrolling animated pairs; each runtime runs alone, with
alternating launch order in each cohort. It retains raw trial outputs, pair
order, exit status and independent pixel comparisons. Pixel failure is
retained and the planned sequence continues; a process, cleanup, identity
or custody failure stops the batch for inspection. Do not restart into the
same output. Check the owned profile/processes if cleanup is uncertain.
No global browser cleanup or renderer substitution. The existing
launchers cannot certify descendant absence if the root exits first.

The pair comparator requires the same actual reported renderer string and
user agent, hardware request, ANGLE selection, fixture, DPR, motion,
freshness and requested durations. It checks actual original shader source,
vertex and fragment hashes and current tools, the exact launcher source
and build-tree hashes, and successful local CanvasKit resource evidence.
If the two browser APIs report different renderer strings, the pair fails
closed; no automatic normalization or inference of equivalence.
It reuses the existing pixel metric/masks and thresholds, including source
equality, interior MAE <=3, p95 <=10, outside identity <=1, silhouette IoU
>=.98, SSIM >=.98 and activity >100 changed interior channels. Original
hardware is independently compared at phase zero using its original
full-frame gate. It does not establish moving original hardware parity.

No comparative speedup/ranking: original WebGL submission and Flutter
framework committed cycles are different timing scopes. Both static
measurement sample inventories are empty by design; no invented FPS,
GPU times, or frame timing distributions. Original host-observed Chrome
root RSS is retained, while Flutter browser RSS is null; these cannot be
compared as application memory. The browser work counters cover the
instrumented fixture; they do not certify engine/compositor or OS-wide idle.
Do not infer acceptance from these source changes, a --check result or a
single pair. All nine comparisons and all eighteen actual trials must be
present for the planned cohort, and results remain descriptive.

## Offline validation

```powershell
node --check tool/competitive_benchmark/run_flutter_web_fixture.mjs
node tool/competitive_benchmark/run_flutter_web_fixture.mjs --self-check
python -B -m unittest discover -s tool/competitive_benchmark -p test_b01_web.py -v
```

These validate contract rejection cases and the actual serialized bridge
against synthetic globals where requesting/cancelling rAF is forbidden.
They do not launch a server, browser, SDK, or establish actual hardware idle.
