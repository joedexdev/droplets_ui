# Optional GPU native stage and device readiness

This is an execution handoff, not a native test pass. The optional GPU path
remains experimental, explicit-source and native opt-in. The portable
package does not acquire a GPU dependency. No compilation, resolution,
native test, browser, publication or license decision was performed during
this change.

## 1. Prepare a separate writable source stage

The root staging helper `tool/reference_capture/stage_gpu_native.py` copies
the authored files of a chosen immutable baseline snapshot, plus the
tracked GPU/example/probe files and three root shader inputs matching an
explicit reviewed Git commit. It does not copy generated package configs,
build directories or a live runner. It creates the native-stage marker
last, after checking exact bytes against source and Git identities. It
refuses an existing output or a stage nested in recognized historical
evidence/SDK directories. The marker contains all staged authored hashes.

First review and commit the hardened `pkg/liquid_ui_gpu/example/tool/prepare_windows.ps1`
and choose the exact reviewed GPU/support Git commit. The former
`46a5aa0481417534aa6b4ad0eda440bd2e3dcc27` is **not** sufficient after the
script changes: the helper intentionally rejects uncommitted tracked
input changes and the old preparation script.

From the repository root, after the current exclusive SDK slot is free:

```powershell
$base = 'D:/liquid-reference-pinned-54339a38'
$snapshot = "$base/flutter-integrated-source-28"
$digest = '0859982376c671dbf46dae40ac4c6b6d642329f6dea32fb8b748c9ffd0e9b6c6'
$gpuHead = (git rev-parse HEAD).Trim() # only after reviewing/committing the hardened inputs
$stage = "$base/gpu-native-stage-1" # must not already exist
$sdk = "$base/sdk-3.50.0/flutter"
$cache = "$env:LOCALAPPDATA/Pub/Cache"
python -B tool/reference_capture/stage_gpu_native.py --snapshot $snapshot --source-digest $digest --gpu-head $gpuHead --out $stage
if ($LASTEXITCODE -ne 0) { throw 'Native staging failed' }
```

Source28 is an example of a retained identity, not a claim that its
integrated gate passed. Use the current reviewed immutable successor and
its exact source digest if different. This stage is intentionally separate
from the GPU dependency-custody runner's evidence and from every
historical source or native trial. Do not aim a build or runner preparation
at an archived dependency-custody stage.

## 2. Host prerequisites and exact source checks

Use Windows with the restored SDK's actual Git HEAD
`ab2912035e160d9cad6306df307576da6128ebdb`, engine
`371f77202a73e8dff57a8b3bff75bca55c090aee`, and Dart 3.14.0.
The SDK must already contain the Windows native engine, Flutter GPU cache
package, tools snapshot and Dart VM; the existing offline pub cache must
contain every exact locked archive. The host needs a working Visual Studio
C++ desktop toolchain, CMake, Windows SDK, available Windows desktop target
and actual supported GPU context. None is inferred from an SDK directory.
Do not silently precache/download missing artifacts during an offline run.

`prepare.dart` locates its candidate directory relative to its own
script URI, then goes up two levels to the workspace root. It expects
`pkg/liquid_ui/shaders/surface.frag` and
`pkg/liquid_ui/lib/src/foundation/liquid_surface.dart`; the generated GPU
fragment, vertex, binding and binary record live under the adjacent GPU
package. The root generator, by contrast, reads `shaders/optics.glsl`
from its **current working directory**, imports
`tool/frost_optimization/efficient_arithmetic.dart`, and checks generated
portable/example/probe shaders at repository-relative paths. Therefore
the stage helper preserves the `pkg/`, `experiments/`, `shaders/` and
`tool/` layout. The three root inputs are bound to the reviewed commit;
actual derivation against the selected frozen baseline must still pass.

Use absolute SDK executables and an explicit child PATH/cache, rather
than the host's upgraded shared Flutter. Use this in a dedicated terminal
for the isolated run:

```powershell
$ErrorActionPreference = 'Stop'
$repo = (Get-Location).Path # repository root, before changing into stage
$flutter = Join-Path $sdk 'bin/flutter.bat'
$dart = Join-Path $sdk 'bin/cache/dart-sdk/bin/dart.exe'
$env:FLUTTER_ROOT = $sdk
$env:PUB_CACHE = $cache
$env:PATH = "$sdk/bin;$sdk/bin/cache/dart-sdk/bin;$env:PATH"
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:CI = 'true'
$env:TEMP = "$stage/native-temp"
$env:TMP = $env:TEMP
$evidence = "$stage/native-evidence"
$markerSha = (Get-FileHash -LiteralPath "$stage/.gpu-native-stage.json" -Algorithm SHA256).Hash.ToLowerInvariant()
function Run-Logged([string]$Name, [string]$Exe, [string[]]$Arguments) {
  try {
    $ErrorActionPreference = 'Continue'
    & $Exe @Arguments 2>&1 | Tee-Object -FilePath "$evidence/$Name.log"
    $code = $LASTEXITCODE
  } finally { $ErrorActionPreference = 'Stop' }
  if ($code -ne 0) { throw "$Name failed: $code" }
}
python -B "$repo/tool/audit_release_inputs.py" sdk --out "$evidence/sdk-before.json"
if ($LASTEXITCODE -ne 0) { throw 'SDK preflight failed' }
Set-Location $stage
Run-Logged 'root-shaders-check' $dart @('tool/generate_shaders.dart','--check')
Set-Location "$stage/pkg/liquid_ui_gpu"
Run-Logged 'gpu-source-check' $dart @('tool/prepare.dart','--check')
Run-Logged 'gpu-custody-negative' $dart @('tool/check_custody_regression.dart')
```

Before those SDK commands, verify the exact actual SDK HEAD and stamps and
retain the machine version; the existing root
`tool/audit_release_inputs.py sdk --out ...` can do this in the live root
with PATH already pointing to the chosen SDK. Recheck it with
`--before ... --out ...` after native work. The hardened preparation
script independently checks the same identity, stamps, actual machine
version, Dart executable version and monitored SDK hashes before runner
generation. Do not use `--source-only` or `--compile-gpu` in this
read-only derivation check. The latter recompiles the **probe** bundle,
even with `--check`. If production GPU derivation fails, keep the failed
stage and create a separately reviewed successor; actual regeneration
uses `dart tool/prepare.dart <absolute pinned impellerc.exe>` from the GPU
package, not the root probe generator. Regeneration changes the source
identity and is not permitted in this native acceptance stage.

## 3. Offline preparation and native test commands

```powershell
Set-Location "$stage/pkg/liquid_ui_gpu"
Run-Logged 'gpu-package-pub' $flutter @('pub','get','--offline','--enforce-lockfile')
Run-Logged 'gpu-package-analyze' $flutter @('analyze','--no-pub','lib','test','tool')
Run-Logged 'gpu-package-tests' $flutter @('test','--no-pub','--concurrency=1','--reporter','expanded')
Set-Location "$stage/pkg/liquid_ui_gpu/example"
& ./tool/prepare_windows.ps1 -StageRoot $stage -FlutterRoot $sdk -PubCache $cache
Run-Logged 'gpu-example-analyze' $flutter @('analyze','--no-pub')
Run-Logged 'gpu-devices' $flutter @('devices')
Run-Logged 'gpu-native-tests' $flutter @('test','--no-pub','integration_test','-d','windows','--enable-flutter-gpu','--reporter','expanded',"--dart-define=LIQUID_GPU_RESULT_DIR=$evidence/optics")
```

The preparation helper requires the fresh native marker, the staged
script path and a non-reparse D: root disjoint from SDK/cache. It invokes
only the absolute SDK launcher, checks the actual framework/engine/Dart
identity and file hashes, verifies every staged authored file (including
all locks) around commands, generates a fresh Windows-only template inside
the stage's temporary directory and copies only its Windows runner into
the staged example (never runs Flutter create over authored project files),
inserts the GPU opt-in at the exact reviewed template
anchor, resolves with `--offline --enforce-lockfile` and checks resolved
SDK/cache and local roots. A partial runner or any authored/lock drift
fails; no automatic reset or repair is done. The runner enables Flutter GPU
for all modes of that host; it does not force the optional widget path
for baseline rendering. Keep test logs and actual optical reports;
the nine-profile test accepts `LIQUID_GPU_RESULT_DIR`, while lifecycle
and pressure tests also produce assertions in the suite logs.

Retain the post-run stage marker and compare every listed file against
its recorded SHA-256 (including exact locks) and the independently
captured resolved-dependency inventories. Native build outputs are
additional bytes, not modifications to the archived input identity.
Run these checks even after a test failure, recording their exit codes
separately:

```powershell
python -B "$repo/tool/reference_capture/stage_gpu_native.py" --verify-stage $stage --marker-sha256 $markerSha
python -B "$repo/tool/audit_release_inputs.py" sdk --before "$evidence/sdk-before.json" --out "$evidence/sdk-after.json"
```

Do not claim full dependency custody from these commands alone; use the
separate `validate_gpu_dependency_custody.py` run for the exact resolved
file/notice inventory and a separate native before/after capture when
making native artifact claims.

## 4. Remaining platform, benchmark and CI work

- Windows: collect actual native output, capability failures, optical
  comparisons and lifecycle/pressure results against the chosen source;
  retain SDK/driver, physical adapter and artifact identity. A compilation
  or debug test is not a sustained performance result.
- Android/iOS/macOS/Linux: actual supported Flutter GPU backend, physical
  device/host and platform runner opt-in need separate proof. Do not assume
  Windows preparation applies to other platforms. The optional GPU path
  is not for web. An unsupported capability must remain a documented
  fallback/unsupported scope, not a claimed optical pass.
- The detached `example/tool/run_production_benchmark.ps1` now requires
  its own fresh, unprepared D: native stage, original marker hash, explicit
  pinned SDK and cache. It prepares the runner offline, builds Profile
  once with `--no-pub` and records pre/post authored/lock/SDK/resolved
  dependency, bundle and trial evidence. See the
  [benchmark-specific procedure](../pkg/liquid_ui_gpu/example/tool/PRODUCTION_BENCHMARK.md).
  Its actual execution remains pending. Do not reuse a native test or
  dependency-custody stage, or treat native/debug results as sustained
  performance. Subset and widget diagnostics never authorize ranking.
- The coordinated optional-gpu CI job now stages the exact reviewed Git
  checkout with `--checkout-baseline --gpu-head <actual checkout HEAD>`
  into a fresh D: stage. It uses the setup action's independently verified
  explicit SDK root (the SDK need not be on D: on hosted CI), explicit
  cache and locked cache provisioning. Provisioning uses explicit
  `precache --windows` and `pub get --enforce-lockfile` on hosted CI,
  then the package resolves offline and the hardened preparation performs
  its own offline enforced example resolution. There is no implicit online
  resolver in the preparation helper. The job retains the stage identity,
  logs and optical results and rechecks authored stage bytes/locks and SDK
  identity even after failure. D: must actually be available; lack of an
  isolated drive or SDK/cache is a failure, not a fallback to live sources.
  Other CI jobs are unchanged. The GPU probe job remains advisory. Actual
  external CI and physical platform acceptance are pending.

The stage helper is a staging mechanism, not a complete native validation
runner or legal review. No publication, signing or tagging is enabled.
