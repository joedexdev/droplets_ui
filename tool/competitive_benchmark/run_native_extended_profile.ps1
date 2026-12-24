# Run ONLY after prime grants the serial native slot. Never builds in input snapshot.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Out,
    [string[]]$Scenarios=@('B11','B09','B02','B03','B04','B05','B06','B07','B08','B10'),
    [ValidateRange(3,20)][int]$Trials=3,
    [ValidateRange(5,120)][int]$Warmup=5,
    [ValidateRange(600,7200)][int]$TrialTimeoutSeconds=1800,
    [Parameter(Mandatory=$true)][string]$SourceIdentity,
    [Parameter(Mandatory=$true)][string]$FlutterRoot,
    [switch]$BuildOnly
)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
function Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Assert-NoReparsePath([string]$Path) {
    $cursor=[IO.Path]::GetFullPath($Path)
    while ($cursor) {
        if ((Test-Path -LiteralPath $cursor) -and
            ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Reparse point in source or evidence path: $cursor"
        }
        $parent=Split-Path -Parent $cursor
        if (!$parent -or $parent -eq $cursor) { break }
        $cursor=$parent
    }
}
Assert-NoReparsePath $SourceIdentity
$identityPath=(Resolve-Path -LiteralPath $SourceIdentity).Path
$sourceIdentityHash=Hash $identityPath
$source=Get-Content -Raw -LiteralPath $identityPath | ConvertFrom-Json
$digest=$source.sourceDigest
$pin='54339a38f2c8df4fd52243ece1e813cc4eeeaa86'
if ($digest -cnotmatch '^[0-9a-f]{64}$' -or $source.pin -cne $pin -or
    $source.mainHead -cnotmatch '^[0-9a-f]{40}$' -or
    $source.includesValidation -ne $true) { throw 'Require a pinned validation source snapshot' }
Assert-NoReparsePath $source.staged
$sourceRoot=(Resolve-Path -LiteralPath $source.staged).Path
$driverRelative='example/lib/native_extended_profile.dart'
foreach ($required in @($driverRelative,'lib/src/foundation/liquid_scene.dart',
    'lib/src/foundation/liquid_surface.dart','lib/src/foundation/liquid_diagnostics.dart',
    'lib/diagnostics.dart','pubspec.yaml','pubspec.lock','example/pubspec.yaml',
    'example/pubspec.lock','example/windows/runner/main.cpp')) {
    if ($null -eq $source.files.PSObject.Properties[$required]) {
        throw "Frozen validation snapshot lacks required driver/source/lock member: $required"
    }
}
if ($source.originalExampleLock -cne $source.files.PSObject.Properties['example/pubspec.lock'].Value) {
    throw 'Frozen example lock identity does not match its authored member'
}
$sourceMode='verified-snapshot'
$driver=Join-Path $sourceRoot $driverRelative
$out=[IO.Path]::GetFullPath($Out)
Assert-NoReparsePath $FlutterRoot
$sdk=(Resolve-Path -LiteralPath $FlutterRoot).Path.TrimEnd('\')
if ([IO.Path]::GetPathRoot($sdk) -ine 'D:\' -or $sdk -ieq 'D:' -or
    $out.StartsWith($sdk+'\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Require an isolated D: SDK, with evidence outside that SDK'
}
$flutter=Join-Path $sdk 'bin/flutter.bat'
$dart=Join-Path $sdk 'bin/cache/dart-sdk/bin/dart.exe'
$framework='fd84ba6db81a704a5cc59ea539c3ecc244c930b3'
$engine='9cd60c2018612c4602571f959abc20236181c996'
$sdkFiles=@('bin/flutter.bat','bin/cache/dart-sdk/bin/dart.exe',
    'bin/cache/flutter_tools.snapshot','bin/internal/engine.version',
    'bin/cache/engine.stamp','bin/cache/engine-dart-sdk.stamp','bin/cache/dart-sdk/version')
$sdkHashes=[ordered]@{}
foreach ($member in $sdkFiles) {
    $path=Join-Path $sdk $member
    Assert-NoReparsePath $path
    $sdkHashes[$member]=Hash $path
}
function Assert-Sdk {
    $revision=(& git -C $sdk rev-parse HEAD | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or $revision -cne $framework) { throw "Pinned Flutter HEAD mismatch: $revision" }
    foreach ($item in @(@{file='bin/internal/engine.version';value=$engine},
                       @{file='bin/cache/engine.stamp';value=$engine},
                       @{file='bin/cache/engine-dart-sdk.stamp';value=$engine},
                       @{file='bin/cache/dart-sdk/version';value='3.14.4'})) {
        if ((Get-Content -LiteralPath (Join-Path $sdk $item.file) -Raw).Trim() -cne $item.value) {
            throw "Pinned SDK stamp mismatch: $($item.file)"
        }
    }
    foreach ($member in $sdkFiles) {
        $path=Join-Path $sdk $member
        Assert-NoReparsePath $path
        if ((Hash $path) -cne $sdkHashes[$member]) { throw "SDK bytes changed: $member" }
    }
}
Assert-Sdk
if (-not $out.StartsWith('D:\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Use a fresh D: output directory' }
if ($out.StartsWith((Split-Path -Parent $sourceRoot)+'\',[StringComparison]::OrdinalIgnoreCase) -or
    $out.StartsWith($repo+'\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Keep evidence outside the immutable source snapshot and live repository'
}
if (Test-Path -LiteralPath $out) { throw 'Output already exists' }
$ancestor=Split-Path -Parent $out
while ($ancestor) {
    if (Test-Path -LiteralPath $ancestor) {
        if ((Get-Item -LiteralPath $ancestor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "D: output ancestor is a reparse point: $ancestor"
        }
    }
    $next=Split-Path -Parent $ancestor
    if ($next -eq $ancestor) { break }
    $ancestor=$next
}
foreach ($scenario in $Scenarios) {
    if ($scenario -cnotin @('B02','B03','B04','B05','B06','B07','B08','B09','B10','B11','B12')) { throw "Unsupported scenario $scenario" }
}
if ($Scenarios.Count -eq 0 -or @($Scenarios | Select-Object -Unique).Count -ne $Scenarios.Count) { throw 'Missing or repeated scenario' }
if ((Get-PSDrive D).Free -lt 20GB) { throw 'Require 20 GiB free for isolated build and traces' }
function WriteJson($Value,[string]$Path) { $Value | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $Path -Encoding UTF8 }
$files=@($source.files.PSObject.Properties)
if ($files.Count -ne $source.sourceCount -or $files.Count -le 0) { throw 'Unexpected source file count' }
$python=(Get-Command python -ErrorAction Stop).Source
# Same canonical digest algorithm as prepare_flutter_docs.py. Verify the
# entire inventory before any copy, and reject unsafe relative members.
$identityCheck=@'
import hashlib,json,re,sys
from pathlib import PurePosixPath
with open(sys.argv[1],encoding="utf-8-sig") as stream:
    s=json.load(stream)
f=s["files"]
assert len(f)==s["sourceCount"]
assert len({p.casefold() for p in f})==len(f)
assert all(p and PurePosixPath(p).as_posix()==p and not PurePosixPath(p).is_absolute()
           and ".." not in PurePosixPath(p).parts and ":" not in p and "\\" not in p
           and re.fullmatch("[0-9a-f]{64}",h) for p,h in f.items())
assert hashlib.sha256(json.dumps(f,sort_keys=True,separators=(",",":")).encode()).hexdigest()==s["sourceDigest"]
'@
$identityCheck | & $python -B - $identityPath
if ($LASTEXITCODE -ne 0) { throw 'Source snapshot digest or paths invalid' }
function VerifySource([string]$Root) {
    foreach ($entry in $files) {
        $member=Join-Path $Root $entry.Name
        Assert-NoReparsePath $member
        if ((Hash $member) -cne $entry.Value) { throw "Source identity mismatch: $Root/$($entry.Name)" }
    }
    # Match prepare_flutter_docs.py's validation inventory.
    foreach ($dir in @('lib','shaders','example/lib','example/assets','example/shaders',
        'example/web','test','example/test','example/integration_test','example/windows/runner','example/tool')) {
        $base=Join-Path $Root $dir
        if (!(Test-Path -LiteralPath $base -PathType Container)) { continue }
        foreach ($file in Get-ChildItem -LiteralPath $base -File -Recurse -Force) {
            $relative=$file.FullName.Substring($Root.Length+1).Replace('\','/')
            if ($null -eq $source.files.PSObject.Properties[$relative]) {
                throw "Unmanifested authored source: $relative"
            }
        }
    }
}
VerifySource $sourceRoot
if ((Hash $identityPath) -cne $sourceIdentityHash) { throw 'Input identity changed during preflight' }
$driverHash=Hash $driver
$null=New-Item -ItemType Directory -Path $out
$stage=Join-Path $out 'stage/liquidglass_ui'
$temp=Join-Path $out 'temp'
$null=New-Item -ItemType Directory -Path $stage,$temp
$retainedIdentity=Join-Path $out 'source-identity.json'
Copy-Item -LiteralPath $identityPath -Destination $retainedIdentity
Copy-Item -LiteralPath $PSCommandPath -Destination (Join-Path $out 'runner.ps1')
foreach ($entry in $files) {
    $target=Join-Path $stage $entry.Name
    $null=New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target)
    Copy-Item -LiteralPath (Join-Path $sourceRoot $entry.Name) -Destination $target
}
$stagedDriver=Join-Path $stage $driverRelative
VerifySource $stage
if ((Hash $stagedDriver) -ne $driverHash) { throw 'Driver copy changed' }
$example=Join-Path $stage 'example'
$stagedIdentity=Join-Path $out 'staged-source-identity.json'
$stageMetadata=Get-Content -Raw -LiteralPath $identityPath | ConvertFrom-Json
$stageMetadata.staged=$stage
WriteJson $stageMetadata $stagedIdentity
$stagedIdentityHash=Hash $stagedIdentity
$dependencyHelper=Join-Path $PSScriptRoot 'create_dependency_manifest.py'
$dependencyHelperHash=Hash $dependencyHelper
$dependencyManifest=Join-Path $out 'dependency-manifest.json'
$postManifest=Join-Path $out 'dependency-after-build.json'
$transitionPath=Join-Path $out 'dependency-after-build-transition.json'
$postManifestHash=$null
$transitionHash=$null
$config=Join-Path $example '.dart_tool/package_config.json'
$pubspec=Join-Path $example 'pubspec.yaml'
$lock=Join-Path $example 'pubspec.lock'
function VerifyDependencies {
    Assert-Sdk
    if ((Hash $dependencyHelper) -cne $dependencyHelperHash -or
        (Hash $dependencyManifest) -cne $dependencyManifestHash -or
        (Hash $stagedIdentity) -cne $stagedIdentityHash) { throw 'Dependency or staged identity manifest changed' }
    if ($postManifestHash -and ((Hash $postManifest) -cne $postManifestHash -or
        (Hash $transitionPath) -cne $transitionHash)) { throw 'Post-build dependency evidence changed' }
    # Before the build transition, generated local inputs may change. After
    # verification of that transition, compare the actual post-build closure,
    # including its known generated local bytes, to the frozen post manifest.
    $activeManifest=if ($postManifestHash) { $postManifest } else { $dependencyManifest }
    $includeLocal=if ($postManifestHash) { 'yes' } else { 'no' }
    $verify=@'
import sys,json
from pathlib import Path
sys.path.insert(0,sys.argv[1])
from create_dependency_manifest import package_files,sha256_file
with open(sys.argv[2],encoding="utf-8-sig") as stream:
    d=json.load(stream)
assert all(sha256_file(Path(d[p+"Path"]))==d[p+"Sha256"] for p in ("packageConfig","pubspec","lock"))
assert all(package_files(Path(p["rootPath"]))==p["files"] for p in d["packages"]
           if sys.argv[3]=="yes" or p["name"] not in ("liquidglass_ui","liquidglass_ui_example"))
'@
    $verify | & $python -B - $PSScriptRoot $activeManifest $includeLocal
    if ($LASTEXITCODE -ne 0) { throw 'Resolved package dependency bytes/configuration changed' }
    VerifySource $stage
    VerifySource $sourceRoot
    if ((Hash $identityPath) -cne $sourceIdentityHash -or
        (Hash $retainedIdentity) -cne $sourceIdentityHash) { throw 'Source identity changed' }
    if ((Hash $stagedDriver) -cne $driverHash) { throw 'Staged driver changed' }
}
function Check-SdkVersion([string]$Phase) {
    Assert-Sdk
    $versionName=if ($Phase -eq 'before') { 'flutter-version.json' } else { "flutter-version-$Phase.json" }
    $dartName=if ($Phase -eq 'before') { 'dart-version.log' } else { "dart-version-$Phase.log" }
    $versionPath=Join-Path $out $versionName
    $dartPath=Join-Path $out $dartName
    $oldPath=$env:PATH; $oldRoot=$env:FLUTTER_ROOT
    $savedTemp=$env:TEMP; $savedTmp=$env:TMP
    $preference=$ErrorActionPreference
    try {
        $env:PATH="$sdk\bin;$oldPath"; $env:FLUTTER_ROOT=$sdk
        $env:TEMP=$temp; $env:TMP=$temp
        $ErrorActionPreference='Continue'
        & $flutter --version --machine 2>&1 | Out-File -LiteralPath $versionPath -Encoding UTF8
        $flutterExit=$LASTEXITCODE
        & $dart --version 2>&1 | Out-File -LiteralPath $dartPath -Encoding UTF8
        $dartExit=$LASTEXITCODE
    } finally {
        $ErrorActionPreference=$preference
        $env:PATH=$oldPath; $env:FLUTTER_ROOT=$oldRoot
        $env:TEMP=$savedTemp; $env:TMP=$savedTmp
    }
    WriteJson ([ordered]@{phase=$Phase; flutterExit=$flutterExit; dartExit=$dartExit
        flutterVersionSha256=(Hash $versionPath); dartVersionSha256=(Hash $dartPath); sdkRoot=$sdk
        sdkFileHashes=$sdkHashes}) (Join-Path $out "sdk-$Phase-evidence.json")
    if ($flutterExit -ne 0 -or $dartExit -ne 0) { throw 'Actual SDK version command failed' }
    $actual=Get-Content -LiteralPath $versionPath -Raw | ConvertFrom-Json
    if ($actual.frameworkVersion -cne '3.50.4' -or $actual.dartSdkVersion -cne '3.14.4' -or
        $actual.frameworkRevision -cne $framework -or $actual.engineRevision -cne $engine -or
        !$actual.flutterRoot -or [IO.Path]::GetFullPath($actual.flutterRoot).TrimEnd('\') -ine $sdk) {
        throw 'Actual Flutter SDK, engine, Dart or root differs from pin'
    }
    if ((Get-Content -LiteralPath $dartPath -Raw) -notmatch 'Dart SDK version:\s+3\.14\.4\s+\(') {
        throw 'Actual Dart executable version differs'
    }
    Assert-Sdk
    return $actual
}
$oldTemp=$env:TEMP; $oldTmp=$env:TMP; $oldPath=$env:PATH; $oldRoot=$env:FLUTTER_ROOT
try {
    $env:TEMP=$temp; $env:TMP=$temp; $env:PATH="$sdk\bin;$oldPath"; $env:FLUTTER_ROOT=$sdk
    Push-Location $example
    try {
        $version=Check-SdkVersion 'before'
        & $flutter pub get --offline --enforce-lockfile 2>&1 | Tee-Object -FilePath (Join-Path $out 'pub.log')
        if ($LASTEXITCODE -ne 0) { throw 'Offline locked pub failed' }
        VerifySource $stage
        & $python -B $dependencyHelper --package-config $config --pubspec $pubspec --lock $lock --source-identity $stagedIdentity --out $dependencyManifest
        if ($LASTEXITCODE -ne 0) { throw 'Dependency manifest capture failed' }
        $dependencyManifestHash=Hash $dependencyManifest
        $dependencies=Get-Content -Raw -LiteralPath $dependencyManifest | ConvertFrom-Json
        if ($dependencies.sourceDigest -cne $digest -or $dependencies.pin -cne $pin -or
            $dependencies.lockSha256 -cne $source.originalExampleLock) { throw 'Dependency manifest identity mismatch' }
        foreach ($local in @('liquidglass_ui','liquidglass_ui_example')) {
            $resolved=@($dependencies.packages | Where-Object name -CEQ $local)
            $expected=if ($local -ceq 'liquidglass_ui') { $stage } else { $example }
            if ($resolved.Count -ne 1 -or $resolved[0].rootPath -ine $expected) {
                throw "Resolved local package is outside the isolated stage: $local"
            }
        }
        foreach ($sdkPackage in @('flutter','flutter_test','flutter_web_plugins','integration_test','flutter_driver','sky_engine')) {
            $resolved=@($dependencies.packages | Where-Object name -CEQ $sdkPackage)
            $relative=if ($sdkPackage -eq 'sky_engine') { 'bin/cache/pkg/sky_engine' } else { "packages/$sdkPackage" }
            $expected=Join-Path $sdk $relative
            if ($sdkPackage -in @('flutter','sky_engine') -and $resolved.Count -ne 1) {
                throw "Missing SDK package: $sdkPackage"
            }
            if ($resolved.Count -gt 0 -and ($resolved.Count -ne 1 -or $resolved[0].rootPath -ine $expected)) {
                throw "Resolved SDK package is outside the pinned SDK: $sdkPackage"
            }
        }
        VerifyDependencies
        & $flutter build windows --profile --no-pub --target lib/native_extended_profile.dart --dart-define=LIQUID_PROFILE_DIAGNOSTICS=true 2>&1 | Tee-Object -FilePath (Join-Path $out 'build.log')
        if ($LASTEXITCODE -ne 0) { throw 'Native profile build failed' }
        VerifySource $stage
        if ((Hash $stagedDriver) -ne $driverHash) { throw 'Driver changed during build' }
        VerifyDependencies
        & $python -B $dependencyHelper --package-config $config --pubspec $pubspec --lock $lock --source-identity $stagedIdentity --out $postManifest --verify-build-from $dependencyManifest
        if ($LASTEXITCODE -ne 0) { throw 'Post-build closure verification failed' }
        $postManifestHash=Hash $postManifest
        $transitionHash=Hash $transitionPath
        VerifyDependencies
        $versionAfterBuild=Check-SdkVersion 'after-build'
        VerifyDependencies
    } finally { Pop-Location }
} finally { $env:TEMP=$oldTemp; $env:TMP=$oldTmp; $env:PATH=$oldPath; $env:FLUTTER_ROOT=$oldRoot }
VerifySource $sourceRoot
if ((Hash $identityPath) -ne $sourceIdentityHash -or (Hash $retainedIdentity) -cne $sourceIdentityHash) { throw 'Source identity changed' }
Copy-Item -LiteralPath (Join-Path $example '.dart_tool/package_config.json') -Destination (Join-Path $out 'package_config.json')
Copy-Item -LiteralPath (Join-Path $example 'pubspec.lock') -Destination (Join-Path $out 'pubspec.lock')
$built=Join-Path $example 'build/windows/x64/runner/Profile'
$bundle=Join-Path $out 'bundle'
Copy-Item -LiteralPath $built -Destination $bundle -Recurse
$exe=Join-Path $bundle 'liquidglass_ui_example.exe'
foreach ($required in @($exe,(Join-Path $bundle 'flutter_windows.dll'),(Join-Path $bundle 'data/app.so'))) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) { throw "Missing profile artifact $required" }
}
function FileManifest([string]$Root) {
    @(Get-ChildItem -LiteralPath $Root -File -Recurse | Sort-Object FullName | ForEach-Object {
        [ordered]@{ path=$_.FullName.Substring($Root.Length+1).Replace('\','/'); bytes=$_.Length; sha256=(Hash $_.FullName) }
    })
}
$bundleManifest=Join-Path $out 'bundle-manifest.json'
$frozen=FileManifest $bundle
WriteJson $frozen $bundleManifest
$bundleManifestHash=Hash $bundleManifest
function VerifyBundle {
    $actual=FileManifest $bundle
    if ((Hash $bundleManifest) -cne $bundleManifestHash -or
        ($actual | ConvertTo-Json -Depth 6 -Compress) -cne ($frozen | ConvertTo-Json -Depth 6 -Compress)) { throw 'Frozen bundle changed' }
}
$hostIdentityPath=Join-Path $out 'host-identity.json'
WriteJson ([ordered]@{
    sourceMode=$sourceMode; sourceDigest=$digest; pin=$pin; sourceIdentitySha256=$sourceIdentityHash
    driverSha256=$driverHash; bundleManifestSha256=(Hash $bundleManifest)
    stagedSourceIdentitySha256=$stagedIdentityHash; dependencyManifestSha256=$dependencyManifestHash
    dependencyAfterBuildSha256=$postManifestHash; dependencyTransitionSha256=$transitionHash
    resolvedPackagesSha256=$dependencies.resolvedPackagesSha256; dependencyHelperSha256=$dependencyHelperHash
    flutterVersion=$version; flutterVersionAfterBuild=$versionAfterBuild; flutterRoot=$sdk
    flutterCommand=$flutter; flutterLauncherSha256=(Hash $flutter); dartExecutable=$dart; dartExecutableSha256=(Hash $dart)
    sdkFileHashes=$sdkHashes; sdkBeforeEvidenceSha256=(Hash (Join-Path $out 'sdk-before-evidence.json'))
    sdkAfterBuildEvidenceSha256=(Hash (Join-Path $out 'sdk-after-build-evidence.json'))
    packageConfigSha256=(Hash (Join-Path $out 'package_config.json')); pubspecLockSha256=(Hash (Join-Path $out 'pubspec.lock'))
    runnerSha256=(Hash (Join-Path $out 'runner.ps1')); buildLogSha256=(Hash (Join-Path $out 'build.log'))
    buildMode='profile'; diagnostics=true
    cpu=@(Get-CimInstance Win32_Processor | Select-Object Name,NumberOfCores,NumberOfLogicalProcessors)
    os=Get-CimInstance Win32_OperatingSystem | Select-Object Caption,Version,BuildNumber
    reportedAdapters=@(Get-CimInstance Win32_VideoController | Select-Object Name,DriverVersion,AdapterRAM)
    powerScheme=(& powercfg /getactivescheme | Out-String)
    hostIdentityUtc=[DateTime]::UtcNow.ToString('o')
    limitations='Reported adapters, not actual backend; no presentation, GPU timing or energy measurement. Source snapshot plus driver and actual resolved dependency bytes verified; not all external SDK bytes.'
}) $hostIdentityPath
$hostIdentityHash=Hash $hostIdentityPath
if ($BuildOnly) { Write-Host "Built isolated profile bundle at $bundle"; return }

function Test-FrameTimingWindow([string]$Run,[string]$ReportPath) {
    # Independently reconstruct the timestamp window from the actual trace.
    $verifyFrames=@'
import json,math,sys
from pathlib import Path
try:
    r=json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
    w=r["frameTimingWindow"]; s=r["frameSummary"]
    after,through=w["afterUs"],w["throughUs"]
    assert type(after) is int and type(through) is int and through>after
    rows=[json.loads(line) for line in Path(sys.argv[2]).read_text(encoding="utf-8-sig").splitlines()]
    assert all(all(type(x[k]) is int and x[k]>=0 for k in ("vsyncUs","buildUs","rasterUs","totalUs")) for x in rows)
    selected=[x for x in rows if after<x["vsyncUs"]<=through]
    assert selected and len(selected)==w["selectedFrames"]
    assert len(rows)==s["rawFrames"]
    assert sum(x["vsyncUs"]<=after for x in rows)==w["excludedBeforeOrAtStart"]
    assert sum(x["vsyncUs"]>through for x in rows)==w["excludedAfterEnd"]
    assert sum(x["callbackWindow"]=="drain" for x in rows)==s["drainFrames"]
    for metric,key in (("build","buildUs"),("raster","rasterUs"),("totalSpan","totalUs")):
        values=sorted(x[key] for x in selected)
        stats=s[metric]
        assert stats["count"]==len(values) and stats["maxUs"]==values[-1]
        for name,p in (("p50Us",.5),("p95Us",.95),("p99Us",.99)):
            assert stats[name]==values[math.ceil(len(values)*p)-1]
except Exception as exc:
    print("FrameTiming window verification failed:",repr(exc))
    sys.exit(1)
'@
    $verification=$verifyFrames | & $python -B - $ReportPath (Join-Path $Run 'frames.ndjson')
    $ok=$LASTEXITCODE -eq 0
    if (!$ok) { Write-Warning ($verification | Out-String) }
    return $ok
}

$runs=Join-Path $out 'runs'
$logs=Join-Path $out 'logs'
$null=New-Item -ItemType Directory -Path $runs,$logs
$cases=@(foreach ($scenario in $Scenarios) {
    if ($scenario -eq 'B06') { foreach ($n in @(2,4,5)) { [pscustomobject]@{Scenario=$scenario; Shapes=$n} } }
    elseif ($scenario -eq 'B02') {
        foreach ($n in @(10,50,100)) { foreach ($density in @('distributed','dense')) {
            [pscustomobject]@{Scenario=$scenario; Shapes=$n; Density=$density}
        } }
    }
    elseif ($scenario -eq 'B04') {
        foreach ($speed in @('slow','fast')) { [pscustomobject]@{Scenario=$scenario; Shapes=$null; Speed=$speed} }
    }
    else { [pscustomobject]@{Scenario=$scenario; Shapes=$null} }
})
for ($trial=1; $trial -le $Trials; $trial++) {
    # Alternate order; B12 only on explicit request (three 30-min runs).
    $order=@($cases)
    if ($trial % 2 -eq 0) { [array]::Reverse($order) }
    foreach ($case in $order) {
        VerifyBundle
        VerifyDependencies
        if ((Hash $hostIdentityPath) -cne $hostIdentityHash) { throw 'Host identity changed' }
        $scenario=$case.Scenario
        $tag="$scenario-trial$trial"
        if ($null -ne $case.Shapes) { $tag="$scenario-$($case.Shapes)shapes-trial$trial" }
        if ($case.Density) { $tag="$scenario-$($case.Shapes)shapes-$($case.Density)-trial$trial" }
        if ($case.Speed) { $tag="$scenario-$($case.Speed)-trial$trial" }
        $run=Join-Path $runs $tag
        $stdout=Join-Path $logs "$tag.stdout.txt"
        $stderr=Join-Path $logs "$tag.stderr.txt"
        $seconds=30
        $trialWarmup=$Warmup
        if ($scenario -eq 'B12') { $seconds=1800 }
        if ($scenario -eq 'B10') { $seconds=0; $trialWarmup=0 }
        $timeout=[Math]::Max($TrialTimeoutSeconds,$seconds+$trialWarmup+180)
        $expectedArguments=@("--scenario=$scenario","--trial=$trial","--seconds=$seconds","--warmup=$trialWarmup",
            "--out=$run","--identity=$hostIdentityPath")
        if ($null -ne $case.Shapes) { $expectedArguments+="--shapes=$($case.Shapes)" }
        if ($case.Density) { $expectedArguments+="--density=$($case.Density)" }
        if ($case.Speed) { $expectedArguments+="--speed=$($case.Speed)" }
        # Start-Process joins its argument list. Quote each complete token;
        # the Dart report must reproduce the unquoted argv exactly.
        $arguments=@($expectedArguments | ForEach-Object { '"' + $_ + '"' })
        $started=[DateTime]::UtcNow
        $process=Start-Process -FilePath $exe -WorkingDirectory $bundle -ArgumentList $arguments -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
        $timedOut=$false
        try {
            if (-not $process.WaitForExit($timeout*1000)) {
                $timedOut=$true
                $process.Kill()
                $null=$process.WaitForExit(10000)
            }
        } finally {
            if (-not $process.HasExited) { $process.Kill(); $null=$process.WaitForExit(10000) }
        }
        $reportPath=Join-Path $run 'report.json'
        $report=$null
        if (Test-Path -LiteralPath $reportPath) {
            try { $report=Get-Content -Raw -LiteralPath $reportPath | ConvertFrom-Json } catch { Write-Warning 'Partial report not parseable' }
        }
        $minimumUs=$seconds*1000000
        $durationOk=$null -ne $report.elapsedUs -and [double]$report.elapsedUs -ge $minimumUs -and
            $null -ne $report.actualWarmupUs -and [double]$report.actualWarmupUs -ge ($trialWarmup*1000000)
        $cycleOk=$scenario -ne 'B11' -or $report.completedMeasuredCycles -eq 100
        $framesOk=$null -ne $report.frameSummary -and
            $report.frameSummary.build.count -gt 0 -and $report.frameSummary.raster.count -gt 0
        if ($scenario -eq 'B10') {
            $durationOk=$report.elapsedUs -gt 0 -and $report.actualWarmupUs -eq 0
            $cycleOk=$report.coldFirstUse.precacheCalls -eq 0 -and
                $report.coldFirstUse.firstInteractionCallbacks -eq 1 -and
                $report.coldFirstUse.mountToOpticalReadyObservedUs -gt 0
        }
        if ($framesOk) { $framesOk=Test-FrameTimingWindow $run $reportPath }
        $caseOk=($scenario -ne 'B02' -or ($report.configuration.shapes -eq $case.Shapes -and
            $report.configuration.density -ceq $case.Density -and $report.independentSamples -gt 0)) -and
            ($scenario -ne 'B06' -or $report.configuration.shapes -eq $case.Shapes) -and
            ($scenario -ne 'B04' -or ($report.configuration.speed -ceq $case.Speed -and $report.scrollingSamples -gt 0)) -and
            ($scenario -ne 'B03' -or ($report.movingFullSource.samples -gt 1 -and
                $report.movingFullSource.initialCaptureCount -eq $report.movingFullSource.finalCaptureCount))
        $copiedIdentity=Join-Path $run 'host-identity.json'
        $identityOk=(Test-Path -LiteralPath $copiedIdentity -PathType Leaf) -and
            (Hash $copiedIdentity) -ceq $hostIdentityHash -and (Hash $hostIdentityPath) -ceq $hostIdentityHash
        $argvOk=$null -ne $report.args -and $report.args -is [array] -and
            $report.args.Count -eq $expectedArguments.Count
        if ($argvOk) {
            for ($i=0; $i -lt $expectedArguments.Count; $i++) {
                if ($report.args[$i] -isnot [string] -or $report.args[$i] -cne $expectedArguments[$i]) {
                    $argvOk=$false
                    break
                }
            }
        }
        $exeOk=$false
        if ($report.exe -is [string] -and [IO.Path]::IsPathRooted($report.exe)) {
            try { $exeOk=[IO.Path]::GetFullPath($report.exe) -ieq [IO.Path]::GetFullPath($exe) }
            catch { $exeOk=$false }
        }
        $configurationOk=$report.schemaVersion -eq 1 -and
            $report.implementation -ceq 'liquidglass_ui-native-extended-profile' -and
            $report.profile -eq $true -and $report.diagnosticsEnabled -eq $true -and
            $report.configuration.quality -ceq 'reference' -and
            $report.configuration.trial -eq $trial -and
            $report.configuration.requestedSeconds -eq $seconds -and
            $report.configuration.warmupSeconds -eq $trialWarmup
        $success=(!$timedOut -and $process.HasExited -and $process.ExitCode -eq 0 -and
            $report.status -eq 'completed-measurement' -and $report.scenario -eq $scenario -and
            $durationOk -and $cycleOk -and $framesOk -and $caseOk -and $identityOk -and
            $argvOk -and $exeOk -and $configurationOk -and $report.pid -eq $process.Id)
        $exitCode=$null
        if ($process.HasExited) { $exitCode=$process.ExitCode }
        $artifacts=@()
        if (Test-Path -LiteralPath $run) { $artifacts=FileManifest $run }
        WriteJson ([ordered]@{scenario=$scenario;shapes=$case.Shapes;density=$case.Density;speed=$case.Speed;trial=$trial;pid=$process.Id
            startedUtc=$started.ToString('o');endedUtc=[DateTime]::UtcNow.ToString('o');timedOut=$timedOut
            exitCode=$exitCode;completedMeasurement=$success;durationOk=$durationOk;caseOk=$caseOk;identityOk=$identityOk
            argvOk=$argvOk;exeOk=$exeOk;configurationOk=$configurationOk;framesOk=$framesOk
            expectedArguments=$expectedArguments;reportedExecutable=$report.exe
            completedMeasuredCycles=$report.completedMeasuredCycles
            frameSamples=@{build=$report.frameSummary.build.count;raster=$report.frameSummary.raster.count}
            stdout=$stdout;stdoutSha256=(Hash $stdout);stderr=$stderr;stderrSha256=(Hash $stderr)
            artifacts=$artifacts}) "$run.host-result.json"
        VerifyBundle
        VerifyDependencies
        if (-not $success) { throw "Profile trial failed or incomplete: $tag; evidence retained" }
    }
}
VerifySource $sourceRoot
VerifySource $stage
VerifyDependencies
$versionAfterTrials=Check-SdkVersion 'after-trials'
VerifyDependencies
VerifyBundle
if ((Hash $hostIdentityPath) -cne $hostIdentityHash) { throw 'Host identity changed' }
WriteJson ([ordered]@{status='completed-measurements'; sourceDigest=$digest; hostIdentitySha256=$hostIdentityHash
    sdkAfterTrialsEvidenceSha256=(Hash (Join-Path $out 'sdk-after-trials-evidence.json'))
    flutterVersionAfterTrials=$versionAfterTrials
    limitation='Measurement completion only; not PRD acceptance.'}) (Join-Path $out 'batch-completion.json')
Write-Host "All requested native measurements completed: $out (not PRD acceptance)"
