# Run only in the prime's exclusive SDK slot. Never write to the input snapshot.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$SourceIdentity,
    [Parameter(Mandatory=$true)][string]$Out,
    [Parameter(Mandatory=$true)][string]$FlutterRoot
)
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$out=[IO.Path]::GetFullPath($Out)
$identity=[IO.Path]::GetFullPath($SourceIdentity)
function Hash([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function WriteJson($Value,[string]$Path) {
    [IO.File]::WriteAllText($Path,($Value | ConvertTo-Json -Depth 30),[Text.UTF8Encoding]::new($false))
}
function AssertPlainPath([string]$Path) {
    $cursor=[IO.Path]::GetFullPath($Path)
    while ($cursor) {
        if ((Test-Path -LiteralPath $cursor) -and
            ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Reparse point: $cursor"
        }
        $parent=Split-Path -Parent $cursor
        if (!$parent -or $parent -eq $cursor) { break }
        $cursor=$parent
    }
}
AssertPlainPath $identity
AssertPlainPath $out
if (!$out.StartsWith('D:\',[StringComparison]::OrdinalIgnoreCase) -or
    $out -ieq 'D:\' -or (Test-Path -LiteralPath $out)) { throw 'Use a fresh D: evidence directory' }
$inputHash=Hash $identity
$source=Get-Content -LiteralPath $identity -Raw | ConvertFrom-Json
if ((Hash $identity) -cne $inputHash) { throw 'Input identity changed during read' }
$sourceRoot=[IO.Path]::GetFullPath($source.staged)
AssertPlainPath $sourceRoot
if ($out.StartsWith((Split-Path -Parent $sourceRoot)+'\',[StringComparison]::OrdinalIgnoreCase) -or
    $out.StartsWith($repo+'\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Output must be outside the input snapshot and live repository'
}
if ((Get-PSDrive D).Free -lt 5GB) { throw 'Require 5 GiB free on D:' }
$python=(Get-Command python.exe -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
AssertPlainPath $FlutterRoot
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
    $file=Join-Path $sdk $member
    AssertPlainPath $file
    $sdkHashes[$member]=Hash $file
}
$null=New-Item -ItemType Directory -Path $out
$stage=Join-Path $out 'stage'
$tool=Join-Path $stage 'tool/api_snapshot'
$target=Join-Path $stage 'pkg/droplets_ui'
$temp=Join-Path $out 'temp'
$docs=Join-Path $stage 'docs'
$null=New-Item -ItemType Directory -Path $tool,$target,$temp,$docs
$baseline=Join-Path $docs 'public-api-snapshot.json'
$liveBaseline=Join-Path $repo 'docs/public-api-snapshot.json'
$helper=Join-Path $repo 'tool/competitive_benchmark/create_dependency_manifest.py'
$helperHash=Hash $helper
$stagedHelper=Join-Path $out 'create_dependency_manifest.py'
$report=[ordered]@{
    schemaVersion=1; status='failed'; sourceIdentity=$identity; sourceIdentitySha256=$inputHash
    sourceDigest=$source.sourceDigest; sourceCount=$source.sourceCount; sourceRoot=$sourceRoot
    stagedPackage=$target; stagedTool=$tool; startedUtc=[DateTime]::UtcNow.ToString('o')
    runnerSha256=(Hash $PSCommandPath); dependencyHelperSha256=$helperHash
    python=$python; pythonSha256=(Hash $python); flutterRoot=$sdk; flutterLauncher=$flutter; flutterLauncherSha256=(Hash $flutter)
    dartExecutable=$dart; dartExecutableSha256=(Hash $dart); sdkFileHashes=$sdkHashes
    commands=@(); baselinePath=$baseline
    liveBaselineBefore=if (Test-Path -LiteralPath $liveBaseline -PathType Leaf) { Hash $liveBaseline } else { $null }
    limitation='Checks the generated baseline against a second actual resolution of the same source. It does not approve a new baseline, compare against historical API compatibility, or hash every SDK/system binary.'
}
function SaveReport { WriteJson $report (Join-Path $out 'report.json') }
function RunStep([string]$Name,[string]$Command,[string[]]$Arguments,[string]$Directory) {
    $log=Join-Path $out "$Name.log"
    $started=[DateTime]::UtcNow.ToString('o')
    $code=$null
    Push-Location $Directory
    $oldPreference=$ErrorActionPreference
    try {
        # Windows PowerShell 5.1 wraps stderr as ErrorRecord. Retain it without
        # aborting ahead of the actual native process exit status.
        $ErrorActionPreference='Continue'
        & $Command @Arguments 2>&1 | Out-File -LiteralPath $log -Encoding UTF8
        $code=$LASTEXITCODE
    } finally {
        $ErrorActionPreference=$oldPreference
        Pop-Location
        $report.commands+=,[ordered]@{name=$Name; command=$Command; arguments=$Arguments; directory=$Directory
            startedUtc=$started; endedUtc=[DateTime]::UtcNow.ToString('o'); exitCode=$code
            log=$log; logSha256=if (Test-Path -LiteralPath $log) { Hash $log } else { $null }}
        SaveReport
    }
    if ($code -ne 0 -or $null -eq $code) { throw "$Name failed (exit $code); inspect $log" }
}
function AssertSdk([string]$Phase) {
    # Use the same HEAD/cache stamps as the integrated snapshot validator.
    # Verify them before invoking Flutter so an incorrect SDK cannot bootstrap.
    RunStep "sdk-head-$Phase" 'git' @('-C',$sdk,'rev-parse','HEAD') $stage
    if ((Get-Content -LiteralPath (Join-Path $out "sdk-head-$Phase.log") -Raw).Trim() -cne $framework) {
        throw 'Pinned framework HEAD mismatch'
    }
    foreach ($item in @(@{file='bin/internal/engine.version';value=$engine},
                       @{file='bin/cache/engine.stamp';value=$engine},
                       @{file='bin/cache/engine-dart-sdk.stamp';value=$engine},
                       @{file='bin/cache/dart-sdk/version';value='3.14.4'})) {
        if ((Get-Content -LiteralPath (Join-Path $sdk $item.file) -Raw).Trim() -cne $item.value) {
            throw "Pinned SDK stamp mismatch: $($item.file)"
        }
    }
    foreach ($member in $sdkFiles) {
        $file=Join-Path $sdk $member
        AssertPlainPath $file
        if ((Hash $file) -cne $sdkHashes[$member]) { throw "SDK bytes changed: $member" }
    }
}
function CheckSdkVersion([string]$Phase) {
    AssertSdk "$Phase-pre"
    $flutterStep=if ($Phase -eq 'before') { 'flutter-version' } else { "flutter-version-$Phase" }
    $dartStep=if ($Phase -eq 'before') { 'dart-version' } else { "dart-version-$Phase" }
    RunStep $flutterStep $flutter @('--version','--machine') $stage
    $actual=Get-Content -LiteralPath (Join-Path $out "$flutterStep.log") -Raw | ConvertFrom-Json
    if ($actual.frameworkVersion -cne '3.50.4' -or $actual.dartSdkVersion -cne '3.14.4' -or
        $actual.frameworkRevision -cne $framework -or $actual.engineRevision -cne $engine -or
        !$actual.flutterRoot -or [IO.Path]::GetFullPath($actual.flutterRoot).TrimEnd('\') -ine $sdk) {
        throw 'Actual Flutter SDK, engine, Dart or root differs from pin'
    }
    RunStep $dartStep $dart @('--version') $stage
    if ((Get-Content -LiteralPath (Join-Path $out "$dartStep.log") -Raw) -notmatch 'Dart SDK version:\s+3\.14\.4\s+\(') {
        throw 'Actual Dart executable version differs'
    }
    AssertSdk "$Phase-post"
    return $actual
}

# Reuse the benchmark byte-inventory primitive, but not its example-specific
# manifest schema. This Python script is retained beside the evidence.
$audit=Join-Path $out 'audit.py'
@'
import hashlib,json,re,shutil,sys
from pathlib import Path,PurePosixPath

mode,helper,identity,stage,repo,out=sys.argv[1:7]
sys.path.insert(0,str(Path(helper).parent))
from create_dependency_manifest import checked_path,package_files,local_uri_path,sha256_file

identity,stage,repo,out=map(Path,(identity,stage,repo,out))
source=json.loads(identity.read_text(encoding="utf-8-sig"))
files=source["files"]
target=stage/"pkg/droplets_ui"
tool=stage/"tool/api_snapshot"
live=repo/"tool/api_snapshot"
original=checked_path(Path(source["staged"]))
assert source["pin"]=="54339a38f2c8df4fd52243ece1e813cc4eeeaa86"
assert source["includesValidation"] is True
assert re.fullmatch("[0-9a-f]{40}",source["mainHead"])
assert len(files)==source["sourceCount"]==len({p.casefold() for p in files})
assert hashlib.sha256(json.dumps(files,sort_keys=True,separators=(",",":")).encode()).hexdigest()==source["sourceDigest"]
assert source["originalExampleLock"]==files["example/pubspec.lock"]
assert all("lib/"+p in files for p in ("advanced.dart","diagnostics.dart","droplets_ui.dart","widgets.dart"))
assert all(p in files for p in ("pubspec.yaml","pubspec.lock"))
for name,digest in files.items():
    p=PurePosixPath(name)
    assert name and p.as_posix()==name and not p.is_absolute() and ".." not in p.parts and ":" not in name and "\\" not in name
    assert re.fullmatch("[0-9a-f]{64}",digest)
    src=checked_path(original/name)
    assert src.is_file() and sha256_file(src)==digest, name
    dst=checked_path(target/name)
    if mode=="stage":
        dst.parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(src,dst)
    assert dst.is_file() and sha256_file(dst)==digest, name
for root in (original,target):
    for folder in ("lib","shaders","example/lib","example/assets","example/shaders","example/web",
                   "test","example/test","example/integration_test","example/windows/runner","example/tool"):
        for path in (root/folder).rglob("*"):
            checked_path(path)
            if path.is_file():
                assert path.relative_to(root).as_posix() in files, path
names=["pubspec.yaml","snapshot.dart","snapshot_test.dart"]
if (live/"pubspec.lock").exists(): names.append("pubspec.lock")
tools={name:sha256_file(checked_path(live/name)) for name in names}
tool_manifest=out/"authored-tool.json"
if mode=="stage":
    for name,digest in tools.items():
        shutil.copy2(live/name,tool/name)
    tool_manifest.write_text(json.dumps(tools,indent=2)+"\n",encoding="utf-8")
else:
    assert json.loads(tool_manifest.read_text(encoding="utf-8"))==tools
for name,digest in tools.items():
    assert sha256_file(checked_path(tool/name))==digest,name

if mode in ("before","after"):
    sdk=checked_path(Path(sys.argv[7]))
    def inventory(root,local_name):
        config=checked_path(root/".dart_tool/package_config.json")
        lock=checked_path(root/"pubspec.lock")
        spec=checked_path(root/"pubspec.yaml")
        obj=json.loads(config.read_text(encoding="utf-8-sig"))
        rows=[]
        seen=set()
        for package in sorted(obj["packages"],key=lambda x:x["name"]):
            name=package["name"]
            assert name not in seen
            seen.add(name)
            location=local_uri_path(package["rootUri"],config.parent)
            if name==local_name: assert location==root
            if name in ("flutter","flutter_test","flutter_web_plugins","flutter_localizations","integration_test","flutter_driver"):
                assert location==sdk/"packages"/name
            if name=="sky_engine": assert location==sdk/"bin/cache/pkg/sky_engine"
            package_spec=location/"pubspec.yaml"
            version=None
            if package_spec.is_file():
                match=re.search(r"(?m)^version:\s*['\"]?([^\s'\"]+)",package_spec.read_text(encoding="utf-8"))
                if match: version=match.group(1)
            rows.append({"name":name,"rootPath":str(location),"packageUri":package.get("packageUri"),
                         "languageVersion":package.get("languageVersion"),"actualPubspecVersion":version,
                         "files":package_files(location)})
        assert local_name in seen
        if local_name=="droplets_ui_api_snapshot":
            versions={p["name"]:p["actualPubspecVersion"] for p in rows}
            for name,expected in (("analyzer","14.8.0"),("path","1.9.1")):
                assert versions.get(name)==expected,(name,versions.get(name))
                # Verify actual resolved package version against the lock stanza.
                stanza=re.search(r"(?ms)^  "+name+r":\s*\n(.*?)(?=^  \S|^\S|\Z)",lock.read_text(encoding="utf-8"))
                assert stanza and re.search(r"(?m)^    version:\s*['\"]?"+re.escape(expected)+r"['\"]?\s*$",stanza.group(1)),name
        else:
            assert {"flutter","sky_engine"}.issubset(seen)
        return {"configSha256":sha256_file(config),"lockSha256":sha256_file(lock),
                "pubspecSha256":sha256_file(spec),"packages":rows}
    closure={"tool":inventory(tool,"droplets_ui_api_snapshot"),"target":inventory(target,"droplets_ui")}
    path=out/("dependency-"+mode+".json")
    path.write_text(json.dumps(closure,indent=2)+"\n",encoding="utf-8")
    if mode=="after":
        assert closure==json.loads((out/"dependency-before.json").read_text(encoding="utf-8")), "Resolved dependency bytes changed"
print("Verified",mode,source["sourceDigest"],len(files),"authored source files")
'@ | Set-Content -LiteralPath $audit -Encoding UTF8
# Python on Windows accepts a UTF-8 BOM on a script file.
function AuditStep([string]$Mode,[string]$Sdk='') {
    if ((Hash $helper) -cne $helperHash -or (Hash $stagedHelper) -cne $helperHash -or
        (Hash $identity) -cne $inputHash -or (Hash (Join-Path $out 'source-identity.json')) -cne $inputHash -or
        (Hash $audit) -cne $report.auditSha256) { throw 'Audit inputs changed' }
    $argsForAudit=@($audit,$Mode,$stagedHelper,$identity,$stage,$repo,$out)
    if ($Sdk) { $argsForAudit+=$Sdk }
    RunStep "audit-$Mode" $python (@('-B')+$argsForAudit) $stage
}

$oldTemp=$env:TEMP; $oldTmp=$env:TMP; $oldPath=$env:PATH; $oldFlutterRoot=$env:FLUTTER_ROOT
$staged=$false; $failure=$null
try {
    $env:TEMP=$temp; $env:TMP=$temp; $env:PATH="$sdk\bin;$oldPath"; $env:FLUTTER_ROOT=$sdk
    Copy-Item -LiteralPath $identity -Destination (Join-Path $out 'source-identity.json')
    Copy-Item -LiteralPath $PSCommandPath -Destination (Join-Path $out 'runner.ps1')
    Copy-Item -LiteralPath $helper -Destination $stagedHelper
    $report.auditSha256=Hash $audit
    AuditStep 'stage'
    $staged=$true
    $report.sdk=CheckSdkVersion 'before'
    $toolLock=Join-Path $tool 'pubspec.lock'
    $report.initialToolLockPresent=Test-Path -LiteralPath $toolLock -PathType Leaf
    if (!$report.initialToolLockPresent) {
        RunStep 'tool-initial-offline-resolve' $dart @('pub','get','--offline') $tool
    }
    $toolLockHash=Hash $toolLock
    RunStep 'tool-enforced-lock-resolve' $dart @('pub','get','--offline','--enforce-lockfile') $tool
    if ((Hash $toolLock) -cne $toolLockHash) { throw 'Tool lock changed on enforced resolution' }
    RunStep 'target-enforced-lock-resolve' $flutter @('pub','get','--offline','--enforce-lockfile') $target
    $toolConfig=Join-Path $tool '.dart_tool/package_config.json'
    $targetConfig=Join-Path $target '.dart_tool/package_config.json'
    $report.toolLockSha256=Hash $toolLock
    $report.toolConfigSha256=Hash $toolConfig
    $report.targetLockSha256=Hash (Join-Path $target 'pubspec.lock')
    $report.targetConfigSha256=Hash $targetConfig
    AuditStep 'before' $sdk
    $report.dependencyBeforeSha256=Hash (Join-Path $out 'dependency-before.json')
    $packageArg="--packages=$toolConfig"
    RunStep 'fixture-test' $dart @($packageArg,(Join-Path $tool 'snapshot_test.dart'),$temp) $stage
    if ((Get-Content -LiteralPath (Join-Path $out 'fixture-test.log') -Raw) -notmatch 'API snapshot fixture passed\.') {
        throw 'Fixture success witness missing'
    }
    if (Test-Path -LiteralPath $baseline) { throw 'Unexpected preexisting baseline in fresh stage' }
    RunStep 'snapshot-write' $dart @($packageArg,(Join-Path $tool 'snapshot.dart'),'--write','--package-root',$target) $stage
    $report.baselineSha256=Hash $baseline
    $snapshot=Get-Content -LiteralPath $baseline -Raw | ConvertFrom-Json
    if ($snapshot.schemaVersion -ne 1 -or $snapshot.dartSdk -cne '3.14.4' -or $snapshot.analyzer -cne '14.8.0') {
        throw 'Generated snapshot identity mismatch'
    }
    $names=@($snapshot.libraries.PSObject.Properties.Name)
    foreach ($name in @('advanced.dart','diagnostics.dart','droplets_ui.dart','widgets.dart')) {
        $entry=$snapshot.libraries.PSObject.Properties["package:droplets_ui/$name"]
        if (!$entry -or @($entry.Value.PSObject.Properties).Count -eq 0) { throw "Missing API declarations: $name" }
    }
    if ($names.Count -ne 4) { throw 'Unexpected API entrypoint inventory' }
    RunStep 'snapshot-check' $dart @($packageArg,(Join-Path $tool 'snapshot.dart'),'--check','--package-root',$target) $stage
    if ((Get-Content -LiteralPath (Join-Path $out 'snapshot-check.log') -Raw) -notmatch 'Public API snapshot matches\.') {
        throw 'Snapshot check success witness missing'
    }
    if ((Hash $baseline) -cne $report.baselineSha256) { throw 'Check modified generated baseline' }
    $report.sdkAfter=CheckSdkVersion 'after'
    AuditStep 'after' $sdk
    $report.dependencyAfterSha256=Hash (Join-Path $out 'dependency-after.json')
    if ((Hash $dart) -cne $report.dartExecutableSha256 -or (Hash $flutter) -cne $report.flutterLauncherSha256) {
        throw 'SDK executable or launcher changed'
    }
    $report.status='passed'
} catch {
    $failure=$_.Exception.Message
    $report.error=$failure
} finally {
    try {
        if ($staged) { AuditStep 'final-source' }
        $report.liveBaselineAfter=if (Test-Path -LiteralPath $liveBaseline -PathType Leaf) { Hash $liveBaseline } else { $null }
        if ($report.liveBaselineBefore -cne $report.liveBaselineAfter) { throw 'Live baseline changed' }
        if ((Hash $identity) -cne $inputHash -or (Hash $PSCommandPath) -cne $report.runnerSha256 -or
            (Hash (Join-Path $out 'runner.ps1')) -cne $report.runnerSha256 -or
            (Hash $audit) -cne $report.auditSha256) { throw 'Input identity, runner or audit changed' }
        $report.authoredToolManifestSha256=if (Test-Path -LiteralPath (Join-Path $out 'authored-tool.json')) { Hash (Join-Path $out 'authored-tool.json') } else { $null }
    } catch {
        $report.status='failed'
        $report.finalCustodyError=$_.Exception.Message
        if (!$failure) { $failure=$_.Exception.Message }
    }
    $env:TEMP=$oldTemp; $env:TMP=$oldTmp; $env:PATH=$oldPath; $env:FLUTTER_ROOT=$oldFlutterRoot
    $report.finishedUtc=[DateTime]::UtcNow.ToString('o')
    SaveReport
}
if ($report.status -ne 'passed') { throw "API snapshot validation failed: $failure (see $out/report.json)" }
Write-Host "API snapshot fixture/write/check completed: $baseline (review required; live baseline untouched)"
