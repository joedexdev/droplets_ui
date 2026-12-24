param(
  [Parameter(Mandatory=$true)][string]$Snapshot,
  [Parameter(Mandatory=$true)][string]$OutputDirectory,
  [ValidateSet('focused','candidate','portable','integrated','integrated-release','release','native-release-resume','props-only','diagnostics-only','successor-release','b13-build','merge-sweep-focused')][string]$Mode = 'integrated',
  [string]$PriorValidation,
  [string]$PriorNativeValidation,
  [string]$BeforeDependencyManifest,
  [string]$BeforeDependencySha256,
  [string]$FlutterRoot,
  [switch]$CoreCoverage
)

# Only launch with exclusive build/test/browser access. Never refresh the
# source or lock to repair a failed run; stage a new snapshot instead.
$ErrorActionPreference = 'Stop'
if ($CoreCoverage -and $Mode -notin @('integrated','integrated-release')) {
  throw 'CoreCoverage requires a fresh integrated package test run.'
}
$expectedFramework='fd84ba6db81a704a5cc59ea539c3ecc244c930b3'
$expectedEngine='9cd60c2018612c4602571f959abc20236181c996'
$expectedDart='3.14.4'
if (!$FlutterRoot) {
  $FlutterRoot=Split-Path -Parent (Split-Path -Parent (Get-Command flutter.bat -ErrorAction Stop).Source)
}
$sdk=(Resolve-Path -LiteralPath $FlutterRoot).Path.TrimEnd('\')
$flutter=Join-Path $sdk 'bin/flutter.bat'
if (!(Test-Path -LiteralPath $flutter -PathType Leaf)) { throw 'Expected a Windows Flutter SDK root.' }
function Assert-Sdk {
  $revision=(& git -C $sdk rev-parse HEAD | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $revision -cne $expectedFramework) { throw "Pinned Flutter framework changed: $revision" }
  foreach ($item in @(@{file='bin/internal/engine.version';value=$expectedEngine},
                       @{file='bin/cache/engine.stamp';value=$expectedEngine},
                       @{file='bin/cache/engine-dart-sdk.stamp';value=$expectedEngine},
                       @{file='bin/cache/dart-sdk/version';value=$expectedDart})) {
    $actual=(Get-Content -LiteralPath (Join-Path $sdk $item.file) -Raw).Trim()
    if ($actual -cne $item.value) { throw "Pinned SDK identity mismatch: $($item.file): $actual" }
  }
}
Assert-Sdk
$snapshotPath = (Resolve-Path -LiteralPath $Snapshot).Path.TrimEnd('\')
$out = [IO.Path]::GetFullPath($OutputDirectory).TrimEnd('\')
if ([IO.Path]::GetPathRoot($snapshotPath) -ine 'D:\' -or
    [IO.Path]::GetPathRoot($out) -ine 'D:\' -or
    $out -ieq 'D:\' -or (Test-Path -LiteralPath $out)) {
  throw 'Use an existing isolated D: snapshot and a new D: evidence directory.'
}
if ($out.StartsWith($snapshotPath + '\', [StringComparison]::OrdinalIgnoreCase)) {
  throw 'Keep evidence outside the snapshot tree.'
}
foreach ($path in @($snapshotPath, (Split-Path -Parent $out))) {
  while ($path) {
    if ((Test-Path -LiteralPath $path) -and
        ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
      throw "Reparse-point ancestor: $path"
    }
    $next = Split-Path -Parent $path
    if ($next -eq $path) { break }
    $path = $next
  }
}
$identityPath = Join-Path $snapshotPath 'source-identity.json'
$identity = Get-Content -LiteralPath $identityPath -Raw | ConvertFrom-Json
$package = Join-Path $snapshotPath 'liquidglass_ui'
$example = Join-Path $package 'example'
if ($identity.pin -ne '54339a38f2c8df4fd52243ece1e813cc4eeeaa86' -or
    $identity.staged -ine $package -or !$identity.includesValidation) {
  throw 'Unexpected pin, staged path, or missing validation sources.'
}
function Assert-Identity {
  $count = 0
  foreach ($entry in $identity.files.PSObject.Properties) {
    $file = [IO.Path]::GetFullPath((Join-Path $package $entry.Name))
    if (!$file.StartsWith($package + '\', [StringComparison]::OrdinalIgnoreCase) -or
        !(Test-Path -LiteralPath $file -PathType Leaf) -or
        (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ine $entry.Value) {
      throw "Snapshot identity changed: $($entry.Name)"
    }
    $count++
  }
  if ($count -ne $identity.sourceCount) { throw 'Snapshot file count mismatch.' }
}
Assert-Identity
$priorHash=$null
$priorNativeHash=$null
$sourceDelta=$null
if ($Mode -eq 'successor-release') {
  if (!$PriorValidation -or !$PriorNativeValidation) { throw 'Successor release requires prior portable and native validation evidence.' }
  $PriorValidation=(Resolve-Path -LiteralPath $PriorValidation).Path
  $PriorNativeValidation=(Resolve-Path -LiteralPath $PriorNativeValidation).Path
  $prior=Get-Content -LiteralPath $PriorValidation -Raw | ConvertFrom-Json
  $priorNative=Get-Content -LiteralPath $PriorNativeValidation -Raw | ConvertFrom-Json
  $old=Get-Content -LiteralPath (Join-Path $prior.snapshot 'source-identity.json') -Raw | ConvertFrom-Json
  if ($old.pin -cne $identity.pin -or $prior.pin -cne $old.pin -or $priorNative.pin -cne $old.pin -or $prior.sourceDigest -cne $old.sourceDigest -or $priorNative.sourceDigest -cne $old.sourceDigest -or $priorNative.snapshot -ine $prior.snapshot) { throw 'Prior source identity mismatch.' }
  foreach ($entry in $old.files.PSObject.Properties) {
    if ((Get-FileHash -LiteralPath (Join-Path $old.staged $entry.Name) -Algorithm SHA256).Hash -ine $entry.Value) { throw "Prior source changed: $($entry.Name)" }
  }
  foreach ($name in @('flutter-version','package-pub','example-pub','package-analyze','example-analyze','package-tests','example-tests')) {
    $steps=@($prior.steps | Where-Object name -CEQ $name)
    $expected=if ($name -eq 'example-tests') {1}else{0}
    if ($steps.Count -ne 1 -or $steps[0].exitCode -ne $expected -or (Get-FileHash -LiteralPath $steps[0].log -Algorithm SHA256).Hash -ine $steps[0].sha256) { throw "Missing verified prior prerequisite: $name" }
  }
  $native=@($priorNative.steps | Where-Object name -CEQ 'native-suite')
  if ($native.Count -ne 1 -or $native[0].exitCode -ne 1 -or (Get-FileHash -LiteralPath $native[0].log -Algorithm SHA256).Hash -ine $native[0].sha256) { throw 'Missing prior failed native run.' }
  $allowed=@('example/test/button_props_detail_test.dart','example/integration_test/dropdown_group_transfer_test.dart','example/tool/browser_release_smoke.mjs')
  $changed=@()
  foreach ($entry in $identity.files.PSObject.Properties) {
    $before=$old.files.PSObject.Properties[$entry.Name]
    if (!$before) { throw "Unexpected new authored source: $($entry.Name)" }
    if ($before.Value -cne $entry.Value) {
      if ($entry.Name -cnotin $allowed) { throw "Not a test/runner-only successor: $($entry.Name)" }
      $changed+=@{file=$entry.Name;before=$before.Value;after=$entry.Value}
    }
  }
  if ($old.sourceCount -ne $identity.sourceCount -or $changed.Count -ne $allowed.Count) { throw 'Successor must contain exactly the three audited test/runner changes.' }
  $sourceDelta=@{from=$old.sourceDigest;to=$identity.sourceDigest;changed=$changed;productionAndOtherValidationBytesIdentical=$true}
  $priorHash=(Get-FileHash -LiteralPath $PriorValidation -Algorithm SHA256).Hash.ToLowerInvariant()
  $priorNativeHash=(Get-FileHash -LiteralPath $PriorNativeValidation -Algorithm SHA256).Hash.ToLowerInvariant()
}
if ($Mode -in @('native-release-resume','diagnostics-only')) {
  if (!$PriorValidation) { throw 'Resume requires prior source-bound validation JSON.' }
  $PriorValidation=(Resolve-Path -LiteralPath $PriorValidation).Path
  $prior=Get-Content -LiteralPath $PriorValidation -Raw | ConvertFrom-Json
  if ($prior.snapshot -ine $snapshotPath -or $prior.sourceDigest -cne $identity.sourceDigest -or $prior.pin -cne $identity.pin) {
    throw 'Resume source mismatch.'
  }
  foreach ($name in @('flutter-version','package-pub','example-pub','package-analyze','example-analyze','package-tests')) {
    $steps=@($prior.steps | Where-Object name -CEQ $name)
    if ($steps.Count -ne 1 -or $steps[0].exitCode -ne 0 -or (Get-FileHash -LiteralPath $steps[0].log -Algorithm SHA256).Hash -ine $steps[0].sha256) {
      throw "Missing passing source-bound prerequisite: $name"
    }
  }
  $resumeNames=if ($Mode -eq 'diagnostics-only') {@('native-scene-generation')}else{@('native-suite','native-scene-generation','docs-release')}
  if (@($prior.steps | Where-Object { $_.name -in $resumeNames -and $_.exitCode -eq 0 }).Count) {
    throw 'Resume must not repeat a successful native or release gate.'
  }
  $priorHash=(Get-FileHash -LiteralPath $PriorValidation -Algorithm SHA256).Hash.ToLowerInvariant()
}
if ($Mode -eq 'diagnostics-only') {
  if (!$BeforeDependencyManifest -or $BeforeDependencySha256 -cnotmatch '^[0-9a-f]{64}$') { throw 'Diagnostics continuation requires the original pre-build dependency manifest and its retained SHA-256.' }
  $BeforeDependencyManifest=(Resolve-Path -LiteralPath $BeforeDependencyManifest).Path
  if ((Get-FileHash -LiteralPath $BeforeDependencyManifest -Algorithm SHA256).Hash -ine $BeforeDependencySha256) { throw 'Pre-build dependency evidence hash mismatch.' }
  $before=Get-Content -LiteralPath $BeforeDependencyManifest -Raw | ConvertFrom-Json
  if ($before.sourceDigest -cne $identity.sourceDigest -or $before.pin -cne $identity.pin) { throw 'Pre-build dependency source identity mismatch.' }
}
New-Item -ItemType Directory -Path $out | Out-Null
Copy-Item -LiteralPath $identityPath -Destination (Join-Path $out 'source-identity.json')
$temp = Join-Path $out 'temp'
New-Item -ItemType Directory -Path $temp | Out-Null
$originalTemp=$env:TEMP
$originalTmp=$env:TMP
$env:TEMP = $temp
$env:TMP = $temp
$report = [ordered]@{
  status='running'; mode=$Mode; snapshot=$snapshotPath;
  sdk=@{root=$sdk; executable=$flutter; frameworkRevision=$expectedFramework; engineRevision=$expectedEngine; dartSdkVersion=$expectedDart};
  sourceDigest=$identity.sourceDigest; pin=$identity.pin;
  startedUtc=[DateTime]::UtcNow.ToString('o'); steps=@(); error=$null; dependencyCustody=$null
  priorValidation=$PriorValidation; priorValidationSha256=$priorHash;
  priorNativeValidation=$PriorNativeValidation; priorNativeValidationSha256=$priorNativeHash; sourceDelta=$sourceDelta;
  beforeDependencyManifest=$BeforeDependencyManifest; beforeDependencySha256=$BeforeDependencySha256
}
function Checkpoint {
  $report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $out 'validation.json') -Encoding UTF8
}
function Run-Step([string]$Name,[string]$Directory,[string[]]$Arguments,[string]$Executable='flutter') {
  Assert-Sdk
  if ($Executable -eq 'flutter') { $Executable=$flutter }
  $log = Join-Path $out "$Name.log"
  $entry = [ordered]@{name=$Name; directory=$Directory; executable=$Executable; arguments=$Arguments;
    startedUtc=[DateTime]::UtcNow.ToString('o'); exitCode=$null; log=$log; sha256=$null}
  $report.steps += $entry
  Checkpoint
  Write-Host "[validation] $Name"
  Push-Location $Directory
  try {
    # Native stderr is evidence, not a PowerShell terminating error.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & $Executable @Arguments 2>&1 | Tee-Object -FilePath $log | Out-Host; $code=$LASTEXITCODE }
    finally { $ErrorActionPreference=$previous }
  } finally { Pop-Location }
  $entry.exitCode=$code
  $entry.finishedUtc=[DateTime]::UtcNow.ToString('o')
  $entry.sha256=(Get-FileHash -LiteralPath $log -Algorithm SHA256).Hash.ToLowerInvariant()
  Checkpoint
  Assert-Identity
  Assert-Sdk
  if ($code -ne 0) { throw "$Name failed (exit $code). See $log" }
  if ($Name -eq 'flutter-version') {
    $version=Get-Content -LiteralPath $log -Raw | ConvertFrom-Json
    if ($version.frameworkRevision -cne $expectedFramework -or $version.engineRevision -cne $expectedEngine -or
        $version.dartSdkVersion -cne $expectedDart -or $version.frameworkVersion -cne '3.50.4' -or
        $version.flutterRoot -ine $sdk) { throw 'Flutter machine version does not match the pinned SDK.' }
  }
}
function Capture-Dependencies([string]$Name,[string]$Before='') {
  $helper=(Resolve-Path (Join-Path $PSScriptRoot '../competitive_benchmark/create_dependency_manifest.py')).Path
  $destination=Join-Path $out "$Name.json"
  $argv=@('-B',$helper,'--package-config',"$example/.dart_tool/package_config.json",'--pubspec',"$example/pubspec.yaml",'--lock',"$example/pubspec.lock",'--source-identity',$identityPath,'--out',$destination)
  if ($Before) { $argv+=@('--verify-build-from',$Before) }
  Run-Step $Name $example $argv 'python'
}
function Build-Web([string]$Name,[string]$Target,[string]$BuildRelative,[string]$TreeName,[string[]]$Defines=@()) {
  if (Test-Path -LiteralPath (Join-Path $example $BuildRelative)) { throw 'Release output already exists; preserve it.' }
  $argv=@('build','web','--release','--no-web-resources-cdn','--no-pub','--target',$Target,'--output',$BuildRelative)+$Defines
  Run-Step $Name $example $argv
  $build=(Resolve-Path (Join-Path $example $BuildRelative)).Path
  $members=[ordered]@{}
  Get-ChildItem -LiteralPath $build -File -Recurse -Force | Sort-Object FullName | ForEach-Object {
    $name=$_.FullName.Substring($build.Length+1).Replace('\','/')
    $members[$name]=@{bytes=$_.Length;sha256=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
  }
  if (!$members.Contains('assets/NOTICE.md') -and $identity.files.PSObject.Properties['example/NOTICE.md']) {
    throw 'Bundled example notice missing from release.'
  }
  if ($identity.files.PSObject.Properties['example/NOTICE.md'] -and $members['assets/NOTICE.md'].sha256 -cne $identity.files.PSObject.Properties['example/NOTICE.md'].Value) {
    throw 'Bundled example notice differs from authored bytes.'
  }
  @{build=$build;sourceDigest=$identity.sourceDigest;files=$members} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $out $TreeName) -Encoding UTF8
}
function Build-Docs {
  Build-Web 'docs-release' 'lib/docs_main.dart' 'build/docs-web' 'docs-build-tree.json'
}
try {
  if ($Mode -notin @('native-release-resume','diagnostics-only')) {
    Run-Step 'flutter-version' $package @('--version','--machine')
    Run-Step 'package-pub' $package @('pub','get','--offline','--enforce-lockfile')
    Run-Step 'example-pub' $example @('pub','get','--offline','--enforce-lockfile')
  }
  if ($Mode -eq 'b13-build') {
    Capture-Dependencies 'dependency-before-build'
    Build-Web 'b13-release' 'lib/competitive_fixture_benchmark.dart' 'build/b13-web' 'build-tree.json' @('--dart-define=LIQUID_PROFILE_DIAGNOSTICS=true')
    Capture-Dependencies 'dependency-after-build' (Join-Path $out 'dependency-before-build.json')
    $report.dependencyCustody=@{beforeSha256=(Get-FileHash (Join-Path $out 'dependency-before-build.json')).Hash.ToLowerInvariant();afterSha256=(Get-FileHash (Join-Path $out 'dependency-after-build.json')).Hash.ToLowerInvariant();transitionSha256=(Get-FileHash (Join-Path $out 'dependency-after-build-transition.json')).Hash.ToLowerInvariant()}
  } elseif ($Mode -eq 'successor-release') {
    Run-Step 'example-analyze' $example @('analyze','--no-pub')
    $failed=@()
    try { Run-Step 'button-props-focused' $example @('test','test/button_props_detail_test.dart','--no-pub','--reporter','expanded') } catch {
      if ($_.Exception.Message -notlike 'button-props-focused failed (exit *)*') { throw }
      $failed+= $_.Exception.Message
    }
    Capture-Dependencies 'dependency-before-native'
    try { Run-Step 'dropdown-group-focused' $example @('test','integration_test/dropdown_group_transfer_test.dart','-d','windows','--no-pub','--reporter','expanded',"--dart-define=LIQUID_RESULT_DIR=$out/native-images") } catch {
      if ($_.Exception.Message -notlike 'dropdown-group-focused failed (exit *)*') { throw }
      $failed+= $_.Exception.Message
    }
    # A failed independent interaction fixture must not hide a fresh release
    # or mutate prior passing tests. Its exact failure remains in this report.
    Build-Docs
    Capture-Dependencies 'dependency-after-build' (Join-Path $out 'dependency-before-native.json')
    $report.dependencyCustody=@{beforeSha256=(Get-FileHash (Join-Path $out 'dependency-before-native.json')).Hash.ToLowerInvariant();afterSha256=(Get-FileHash (Join-Path $out 'dependency-after-build.json')).Hash.ToLowerInvariant();transitionSha256=(Get-FileHash (Join-Path $out 'dependency-after-build-transition.json')).Hash.ToLowerInvariant()}
    if ($failed.Count) { throw ($failed -join '; ') }
  } elseif ($Mode -eq 'diagnostics-only') {
    Run-Step 'native-scene-generation' $example @('test','integration_test/scene_generation_diagnostics_test.dart','-d','windows','--no-pub','--reporter','expanded','--dart-define=LIQUID_PROFILE_DIAGNOSTICS=true')
    Capture-Dependencies 'dependency-after-build' $BeforeDependencyManifest
    $report.dependencyCustody=@{beforeSha256=$BeforeDependencySha256;afterSha256=(Get-FileHash (Join-Path $out 'dependency-after-build.json')).Hash.ToLowerInvariant();transitionSha256=(Get-FileHash (Join-Path $out 'dependency-after-build-transition.json')).Hash.ToLowerInvariant()}
  } elseif ($Mode -eq 'props-only') {
    Run-Step 'button-props-focused' $example @('test','test/button_props_detail_test.dart','--no-pub','--reporter','expanded')
  } elseif ($Mode -eq 'merge-sweep-focused') {
    Run-Step 'package-analyze' $package @('analyze','--no-pub')
    Run-Step 'example-analyze' $example @('analyze','--no-pub')
    Run-Step 'merge-sweep-portable' $package @('test','test/liquid_group_auto_merge_test.dart','test/api/sweep_optical_transition_test.dart','--no-pub','--reporter','expanded')
    Capture-Dependencies 'dependency-before-native'
    Run-Step 'merge-sweep-native' $example @('test','integration_test/reference_controls_native_suite_test.dart','-d','windows','--no-pub','--reporter','expanded','--name','ordinary retained Row|prepared optical Sweep',
      '--dart-define=LIQUID_CHECKBOX_CAP_NATIVE=true','--dart-define=LIQUID_REFERENCE_TRACK_NATIVE=true','--dart-define=LIQUID_SLIDE_MEMBRANE_NATIVE=true',"--dart-define=LIQUID_RESULT_DIR=$out/native-images")
    Capture-Dependencies 'dependency-after-build' (Join-Path $out 'dependency-before-native.json')
    $report.dependencyCustody=@{beforeSha256=(Get-FileHash (Join-Path $out 'dependency-before-native.json')).Hash.ToLowerInvariant();afterSha256=(Get-FileHash (Join-Path $out 'dependency-after-build.json')).Hash.ToLowerInvariant();transitionSha256=(Get-FileHash (Join-Path $out 'dependency-after-build-transition.json')).Hash.ToLowerInvariant()}
  } elseif ($Mode -eq 'focused') {
    Run-Step 'shadow-native' $example @('test','integration_test/button_shadow_native_test.dart','-d','windows','--no-pub','--reporter','expanded')
    Run-Step 'catalog-focused' $example @('test','test/catalog_reference_article_test.dart','--no-pub','--reporter','expanded')
  } elseif ($Mode -eq 'portable') {
    $failures=@()
    foreach ($spec in @(@{name='package-analyze';dir=$package;argv=@('analyze','--no-pub')},
                        @{name='example-analyze';dir=$example;argv=@('analyze','--no-pub')},
                        @{name='package-tests';dir=$package;argv=@('test','--no-pub','--reporter','expanded')},
                        @{name='example-tests';dir=$example;argv=@('test','--no-pub','--reporter','expanded')})) {
      try { Run-Step $spec.name $spec.dir $spec.argv }
      catch {
        if ($_.Exception.Message -notlike "$($spec.name) failed (exit *)*") { throw }
        $failures+=$_.Exception.Message
      }
    }
    Capture-Dependencies 'dependency-portable'
    if ($failures.Count) { throw ($failures -join '; ') }
  } elseif ($Mode -eq 'candidate') {
    Run-Step 'package-analyze' $package @('analyze','--no-pub')
    Run-Step 'example-analyze' $example @('analyze','--no-pub')
    Run-Step 'date-reel-focused' $package @('test','test/liquid_date_reel_test.dart','test/liquid_date_reel_drum_test.dart','test/liquid_date_reel_intrinsic_layout_test.dart','--no-pub','--reporter','expanded')
    Run-Step 'public-consumer-focused' $package @('test','test/api/public_consumer_contract_test.dart','--no-pub','--reporter','expanded')
    Run-Step 'catalog-candidate' $example @('test','test/button_props_detail_test.dart','test/catalog_expanded_composition_test.dart','test/card_basic_bleed_test.dart','test/all_catalog_variants_test.dart','test/catalog_reference_article_test.dart','--no-pub','--reporter','expanded')
  } elseif ($Mode -in @('integrated','integrated-release','native-release-resume')) {
    $gateFailures=@()
    if ($Mode -ne 'native-release-resume') {
      Run-Step 'package-analyze' $package @('analyze','--no-pub')
      Run-Step 'example-analyze' $example @('analyze','--no-pub')
      if ($CoreCoverage) {
        $lcov=Join-Path $out 'package-coverage.lcov'
        $coverageReport=Join-Path $out 'core-coverage.json'
        $coverageHelper=(Resolve-Path (Join-Path $PSScriptRoot '../check_core_coverage.py')).Path
        $testFailure=$null
        try {
          Run-Step 'package-tests' $package @('test','--no-pub','--reporter','expanded','--coverage',"--coverage-path=$lcov")
        } catch {
          if ($_.Exception.Message -notmatch '^package-tests failed \(exit \d+\)\.') { throw }
          $testFailure=$_.Exception.Message
        }
        $testOutcome=if ($testFailure) {'failure'}else{'success'}
        try {
          Run-Step 'core-coverage' $package @('-B',$coverageHelper,'--package',$package,'--lcov',$lcov,'--out',$coverageReport,'--test-outcome',$testOutcome) 'python'
        } catch {
          if ($_.Exception.Message -notmatch '^core-coverage failed \(exit \d+\)\.') { throw }
          $gateFailures+=$_.Exception.Message
        }
        if ($testFailure) { throw $testFailure }
      } else {
        Run-Step 'package-tests' $package @('test','--no-pub','--reporter','expanded')
      }
      Run-Step 'example-tests' $example @('test','--no-pub','--reporter','expanded')
    }
    Capture-Dependencies 'dependency-before-native'
    # A test failure is retained, but must not prevent independent diagnostic,
    # release and custody evidence. Identity/SDK failures still abort.
    try {
      Run-Step 'native-suite' $example @('test','integration_test/reference_controls_native_suite_test.dart','-d','windows','--no-pub','--reporter','expanded',
        '--dart-define=LIQUID_CHECKBOX_CAP_NATIVE=true','--dart-define=LIQUID_REFERENCE_TRACK_NATIVE=true',
        '--dart-define=LIQUID_SLIDE_MEMBRANE_NATIVE=true',"--dart-define=LIQUID_RESULT_DIR=$out/native-images")
    } catch {
      if ($_.Exception.Message -notmatch '^native-suite failed \(exit \d+\)\.') { throw }
      $gateFailures+=$_.Exception.Message
    }
    if (Test-Path -LiteralPath (Join-Path $example 'integration_test/scene_generation_diagnostics_test.dart')) {
      try {
        Run-Step 'native-scene-generation' $example @('test','integration_test/scene_generation_diagnostics_test.dart','-d','windows','--no-pub','--reporter','expanded','--dart-define=LIQUID_PROFILE_DIAGNOSTICS=true')
      } catch {
        if ($_.Exception.Message -notmatch '^native-scene-generation failed \(exit \d+\)\.') { throw }
        $gateFailures+=$_.Exception.Message
      }
    }
    if ($Mode -in @('integrated-release','native-release-resume')) { Build-Docs }
    Capture-Dependencies 'dependency-after-build' (Join-Path $out 'dependency-before-native.json')
    $report.dependencyCustody=@{beforeSha256=(Get-FileHash (Join-Path $out 'dependency-before-native.json')).Hash.ToLowerInvariant();afterSha256=(Get-FileHash (Join-Path $out 'dependency-after-build.json')).Hash.ToLowerInvariant();transitionSha256=(Get-FileHash (Join-Path $out 'dependency-after-build-transition.json')).Hash.ToLowerInvariant()}
    if ($gateFailures.Count -gt 0) { throw ($gateFailures -join '; ') }
  } else {
    Build-Docs
  }
  $report.status=if ($Mode -in @('native-release-resume','diagnostics-only','successor-release','merge-sweep-focused')) {'passed-independent-gates'}else{'passed'}
} catch {
  $report.status='failed'; $report.error=$_.Exception.Message
  Write-Error -Message $report.error -ErrorAction Continue
} finally {
  $report.finishedUtc=[DateTime]::UtcNow.ToString('o')
  Checkpoint
  $env:TEMP=$originalTemp
  $env:TMP=$originalTmp
}
if ($report.status -notin @('passed','passed-independent-gates')) { exit 1 }
