[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$Build,
    [Parameter(Mandatory=$true)][string]$SourceIdentity,
    [Parameter(Mandatory=$true)][string]$BuildTree,
    [Parameter(Mandatory=$true)][string]$FlutterVersion,
    [Parameter(Mandatory=$true)][string]$DependencyManifest,
    [Parameter(Mandatory=$true)][string]$Browser,
    [Parameter(Mandatory=$true)][string]$Out,
    [string[]]$Fixtures=@('edge-isolated-1x','edge-isolated-2x'),
    [ValidateRange(30,120)][int]$Seconds=30,
    [ValidateRange(5,30)][int]$Warmup=5,
    [ValidateRange(60,600)][int]$TimeoutSeconds=240,
    [ValidateRange(120,1800)][int]$TrialTimeoutSeconds=900
)

Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$runner=Join-Path $PSScriptRoot 'run_flutter_web_fixture.mjs'
$node=(Get-Command node.exe -ErrorAction Stop).Source

function Hash-File([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Read-Field([object]$Object,[string[]]$Path) {
    foreach ($name in $Path) {
        if ($null -eq $Object) { return $null }
        $property=$Object.PSObject.Properties[$name]
        if ($null -eq $property) { return $null }
        $Object=$property.Value
    }
    return $Object
}
function Write-Json([object]$Value,[string]$Path) {
    $json=$Value | ConvertTo-Json -Depth 80
    [IO.File]::WriteAllText($Path,$json,[Text.UTF8Encoding]::new($false))
}
function Quote-Arg([string]$Value) {
    return '"' + $Value.Replace('"','\"') + '"'
}
function Assert-NoReparseAncestors([string]$Path) {
    $cursor=[IO.Path]::GetFullPath($Path)
    while ($cursor) {
        if (Test-Path -LiteralPath $cursor) {
            $item=Get-Item -LiteralPath $cursor -Force
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Reparse point is not permitted in output ancestry: $cursor"
            }
        }
        $next=Split-Path -Parent $cursor
        if (-not $next -or $next -eq $cursor) { break }
        $cursor=$next
    }
}
function Get-TreeManifest([string]$Directory) {
    $items=@()
    if (Test-Path -LiteralPath $Directory -PathType Container) {
        foreach ($file in (Get-ChildItem -LiteralPath $Directory -File -Recurse | Sort-Object FullName)) {
            $relative=$file.FullName.Substring($Directory.Length).TrimStart('\','/')
            if ($relative.StartsWith('owned-chrome-profile\',[StringComparison]::OrdinalIgnoreCase)) { continue }
            $items+=,[ordered]@{path=$relative.Replace('\','/');bytes=$file.Length;sha256=(Hash-File $file.FullName)}
        }
    }
    $canonical=($items | ForEach-Object {'{0}{1}{2}{1}{3}' -f $_.path,[char]9,$_.bytes,$_.sha256}) -join [Environment]::NewLine
    $bytes=[Text.UTF8Encoding]::new($false).GetBytes($canonical)
    $sha=[Security.Cryptography.SHA256]::Create()
    try { $digest=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
    $total=($items | Measure-Object -Property bytes -Sum).Sum
    if ($null -eq $total) { $total=0 }
    return [ordered]@{files=$items;count=$items.Count;bytes=$total;sha256=$digest}
}
function Get-OwnedChrome([string]$Profile) {
    $needle=$Profile.TrimEnd('\','/')
    return @(Get-CimInstance Win32_Process -ErrorAction Stop | Where-Object {
        $_.Name -ieq 'chrome.exe' -and $_.CommandLine -and
        $_.CommandLine.IndexOf($needle,[StringComparison]::OrdinalIgnoreCase) -ge 0
    })
}
function Stop-OwnedChrome([string]$Profile) {
    $found=Get-OwnedChrome $Profile
    foreach ($process in $found) {
        & "$env:SystemRoot\System32\taskkill.exe" /PID $process.ProcessId /T /F 2>&1 | Out-Null
    }
    $until=[DateTime]::UtcNow.AddSeconds(8)
    do {
        Start-Sleep -Milliseconds 200
        $found=Get-OwnedChrome $Profile
    } while ($found.Count -gt 0 -and [DateTime]::UtcNow -lt $until)
    return $found
}
function Save-Matrix {
    $matrix.updatedUtc=[DateTime]::UtcNow.ToString('o')
    Write-Json $matrix (Join-Path $out 'matrix.json')
}

$out=[IO.Path]::GetFullPath($Out)
if (-not $out.StartsWith('D:\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Use a new isolated D: output directory'
}
if (Test-Path -LiteralPath $out) { throw 'Output directory already exists; preserve previous evidence' }
Assert-NoReparseAncestors (Split-Path -Parent $out)
foreach ($path in @($Build,$SourceIdentity,$BuildTree,$FlutterVersion,$DependencyManifest,$Browser,$runner,$node)) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf) -and
        -not (($path -eq $Build) -and (Test-Path -LiteralPath $path -PathType Container))) {
        throw "Required input is missing: $path"
    }
}
if (-not (Test-Path -LiteralPath $Build -PathType Container)) { throw 'Build must be a directory' }
if (-not (Test-Path -LiteralPath $Browser -PathType Leaf)) { throw 'Browser executable is missing' }
foreach ($path in @($Build,$SourceIdentity,$BuildTree,$FlutterVersion,$DependencyManifest)) {
    if (-not ([IO.Path]::GetFullPath($path)).StartsWith('D:\',[StringComparison]::OrdinalIgnoreCase)) {
        throw "Frozen source/build evidence must be on D:: $path"
    }
}
if ($Fixtures.Count -eq 0 -or @($Fixtures | Where-Object {$_ -notin @('edge-isolated-1x','edge-isolated-2x')}).Count -gt 0) {
    throw 'Fixtures must be edge-isolated-1x and/or edge-isolated-2x'
}

$identity=Get-Content -LiteralPath $SourceIdentity -Raw -Encoding UTF8 | ConvertFrom-Json
$buildManifest=Get-Content -LiteralPath $BuildTree -Raw -Encoding UTF8 | ConvertFrom-Json
$flutterVersion=Get-Content -LiteralPath $FlutterVersion -Raw -Encoding UTF8 | ConvertFrom-Json
$dependency=Get-Content -LiteralPath $DependencyManifest -Raw -Encoding UTF8 | ConvertFrom-Json
if ($identity.pin -ne '54339a38f2c8df4fd52243ece1e813cc4eeeaa86' -or
    $buildManifest.sourceDigest -ne $identity.sourceDigest -or
    $dependency.pin -ne $identity.pin -or $dependency.sourceDigest -ne $identity.sourceDigest) {
    throw 'Source pin/build-tree/dependency manifest digest mismatch'
}
if ($TimeoutSeconds -lt ($Seconds+$Warmup+60)) { throw 'Browser timeout must exceed measured duration, warmup and setup allowance' }
if ($identity.staged -and $out.StartsWith(([string]$identity.staged).TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Output overlaps immutable staged source'
}
if ($out.StartsWith($Build.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Output overlaps immutable web build'
}

$drive=Get-PSDrive D
if ($drive.Free -lt 10GB) { throw 'Require at least 10 GiB free on D:' }
if ((Get-PSDrive C).Free -lt 100MB) { throw 'C: is too low for safe browser execution; preserve remaining space' }

$originalTemp=$env:TEMP
$originalTmp=$env:TMP
New-Item -ItemType Directory -Path $out | Out-Null
$runs=Join-Path $out 'runs'
$logs=Join-Path $out 'logs'
$temp=Join-Path $out 'temp'
New-Item -ItemType Directory -Path $runs,$logs,$temp | Out-Null
$env:TEMP=$temp
$env:TMP=$temp

$matrix=[ordered]@{
    schema=1
    status='preflight'
    startedUtc=[DateTime]::UtcNow.ToString('o')
    completedUtc=$null
    updatedUtc=[DateTime]::UtcNow.ToString('o')
    upstreamPin=$identity.pin
    sourceDigest=$identity.sourceDigest
    sourceIdentitySha256=(Hash-File $SourceIdentity)
    buildTreeSha256=(Hash-File $BuildTree)
    flutterVersionSha256=(Hash-File $FlutterVersion)
    dependencyManifestSha256=(Hash-File $DependencyManifest)
    resolvedDependencies=[ordered]@{packages=$dependency.packageCount;files=$dependency.fileCount;bytes=$dependency.bytes;sha256=$dependency.resolvedPackagesSha256}
    build=$Build
    browser=$Browser
    node=$node
    nodeVersion=(& $node --version)
    nodeSha256=(Hash-File $node)
    chromeVersion=(Get-Item -LiteralPath $Browser).VersionInfo.FileVersion
    browserSha256=(Hash-File $Browser)
    runnerSha256=(Hash-File $runner)
    fixtures=$Fixtures
    seconds=$Seconds
    warmupSeconds=$Warmup
    timeoutSeconds=$TimeoutSeconds
    rankingAllowed=$false
    scope='B13 desktop/web local-source descriptive matrix; optical and forced fallback arms are not equivalent-quality ranking candidates.'
    preflight=@()
    runs=@()
    summary=$null
    error=$null
}
Write-Json $matrix (Join-Path $out 'matrix.json')

try {
    foreach ($fixture in $Fixtures) {
        $probe=Join-Path $runs "preflight-$fixture-not-created"
        $preOut=Join-Path $logs "preflight-$fixture.stdout.txt"
        $preErr=Join-Path $logs "preflight-$fixture.stderr.txt"
        $preArgs=@($runner,'--build',$Build,'--source-identity',$SourceIdentity,
            '--build-tree',$BuildTree,'--flutter-version',$FlutterVersion,
            '--dependency-manifest',$DependencyManifest,
            '--browser',$Browser,'--out',$probe,'--arm','optical',
            '--freshness','retained','--fixture',$fixture,
            '--seconds',"$Seconds",'--warmup',"$Warmup",'--timeout',"$TimeoutSeconds",
            '--hardware','--check')
        $previousPreference=$ErrorActionPreference
        try {
            $ErrorActionPreference='Continue'
            & $node @preArgs 1> $preOut 2> $preErr
            $preExit=$LASTEXITCODE
        } finally { $ErrorActionPreference=$previousPreference }
        $preflight=[ordered]@{fixture=$fixture;exitCode=$preExit;stdout=$preOut;
            stdoutSha256=(Hash-File $preOut);stderr=$preErr;stderrSha256=(Hash-File $preErr)}
        $matrix.preflight+=,$preflight
        Save-Matrix
        if ($preExit -ne 0) { throw "B13 input preflight failed for $fixture; see $preOut and $preErr" }
    }
    $matrix.status='running'
    Save-Matrix

    $order=0
    $abort=$false
    for ($round=1;$round -le 3 -and -not $abort;$round++) {
        if (($round % 2) -eq 1) { $cohorts=@('retained','scroll');$arms=@('optical','fallback') }
        else { $cohorts=@('scroll','retained');$arms=@('fallback','optical') }
        foreach ($fixture in $Fixtures) {
            foreach ($freshness in $cohorts) {
                foreach ($arm in $arms) {
                    $order++
                    $tag=('{0}-round{1}-{2}-{3}' -f $fixture,$round,$freshness,$arm)
                    $run=Join-Path $runs $tag
                    $stdout=Join-Path $logs "$tag.stdout.txt"
                    $stderr=Join-Path $logs "$tag.stderr.txt"
                    $profile=Join-Path $run 'owned-chrome-profile'
                    $arguments=@((Quote-Arg $runner),'--build',(Quote-Arg $Build),
                        '--source-identity',(Quote-Arg $SourceIdentity),
                        '--build-tree',(Quote-Arg $BuildTree),
                        '--flutter-version',(Quote-Arg $FlutterVersion),
                        '--dependency-manifest',(Quote-Arg $DependencyManifest),
                        '--browser',(Quote-Arg $Browser),'--out',(Quote-Arg $run),
                        '--arm',$arm,'--freshness',$freshness,'--fixture',$fixture,
                        '--seconds',"$Seconds",'--warmup',"$Warmup",'--timeout',"$TimeoutSeconds",'--hardware')
                    $started=[DateTime]::UtcNow
                    $process=$null
                    $timedOut=$false
                    $exitCode=$null
                    $launchError=$null
                    try {
                        $process=Start-Process -FilePath $node -WorkingDirectory $repo -ArgumentList ($arguments -join ' ') -PassThru -WindowStyle Hidden -RedirectStandardOutput $stdout -RedirectStandardError $stderr
                        if (-not $process.WaitForExit($TrialTimeoutSeconds*1000)) {
                            $timedOut=$true
                            & "$env:SystemRoot\System32\taskkill.exe" /PID $process.Id /T /F 2>&1 | Out-Null
                            $process.WaitForExit(10000) | Out-Null
                        }
                        $process.Refresh()
                        if ($process.HasExited) { $exitCode=$process.ExitCode }
                    } catch { $launchError=$_.Exception.Message }
                    $nodeStillAlive=$false
                    if ($process) {
                        $process.Refresh()
                        $nodeStillAlive=(-not $process.HasExited)
                        if ($nodeStillAlive -and -not $launchError) {
                            $launchError='Owned Node root did not exit after bounded termination'
                        }
                    }

                    $launcherPath=Join-Path $run 'launcher-report.json'
                    $appReportPath=Join-Path $run 'artifacts\report.json'
                    $launcher=$null
                    $appReport=$null
                    if (Test-Path -LiteralPath $launcherPath) {
                        try { $launcher=Get-Content -LiteralPath $launcherPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
                    }
                    if (Test-Path -LiteralPath $appReportPath) {
                        try { $appReport=Get-Content -LiteralPath $appReportPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
                    }
                    $orphanedBefore=@()
                    $orphanedAfter=@()
                    if (Test-Path -LiteralPath $profile -PathType Container) {
                        $orphanedBefore=@(Get-OwnedChrome $profile)
                        if ($orphanedBefore.Count -gt 0) {
                            $orphanedAfter=@(Stop-OwnedChrome $profile)
                        }
                    }
                    $tree=Get-TreeManifest $run
                    # Missing or malformed reports are evidence of a failed trial, not
                    # a reason for strict-mode property access to lose its checkpoint.
                    $launcherStatus=Read-Field $launcher @('status')
                    $appStatus=Read-Field $appReport @('status')
                    $actualDependencyHash=Read-Field $launcher @('dependencyManifestSha256')
                    $failure=Read-Field $launcher @('failure')
                    $failedAt=Read-Field $launcher @('failedAt')
                    $invariantFailures=@(Read-Field $launcher @('invariantFailures') | Where-Object {$null -ne $_})
                    $fatalInvariant=($null -eq $launcher -or $invariantFailures.Count -gt 0 -or
                        $null -ne (Read-Field $launcher @('cleanupFailure')) -or
                        ($null -ne $actualDependencyHash -and $actualDependencyHash -ne $matrix.dependencyManifestSha256) -or
                        ($null -ne $failure -and $failure -match 'Frozen web bundle changed|Tool/input changed|Retained fixture bytes changed|Artifact changed after validation|Report checkpoint changed|source identity|dependency.*changed|transport|fixture-input transfers|Artifact inventory mismatch|Browser/network/transfer error') -or
                        ($null -ne $failedAt -and $failedAt -match 'transport|custody') -or
                        @(Read-Field $launcher @('blockedExternal') | Where-Object {$null -ne $_}).Count -gt 0)
                    $success=(!$timedOut -and $null -eq $launchError -and $null -ne $launcher -and
                        $null -ne $appReport -and $exitCode -eq 0 -and
                        $launcherStatus -ceq 'completedDescriptive' -and (Read-Field $launcher @('rankingAllowed')) -eq $false -and
                        (Read-Field $launcher @('configuration','arm')) -ceq $arm -and (Read-Field $launcher @('configuration','freshness')) -ceq $freshness -and
                        (Read-Field $launcher @('configuration','fixture')) -ceq $fixture -and
                        (Read-Field $launcher @('configuration','quality')) -ceq 'reference' -and
                        (Read-Field $launcher @('configuration','seconds')) -eq $Seconds -and (Read-Field $launcher @('configuration','warmup')) -eq $Warmup -and
                        $actualDependencyHash -ceq (Hash-File $DependencyManifest) -and
                        (Read-Field $launcher @('resolvedDependencies','resolvedPackagesSha256')) -ceq $dependency.resolvedPackagesSha256 -and
                        (Read-Field $launcher @('profileRetained')) -ieq $profile -and
                        $appStatus -ceq 'completed' -and (Read-Field $appReport @('rankingAllowed')) -eq $false -and
                        (Read-Field $appReport @('crossArm')) -ceq $arm -and (Read-Field $appReport @('freshness')) -ceq $freshness -and
                        (Read-Field $appReport @('fixture')) -ceq $fixture -and (Read-Field $appReport @('quality')) -ceq 'reference' -and
                        (Read-Field $appReport @('diagnosticsEnabled')) -eq $true -and
                        (Read-Field $appReport @('measurementSeconds')) -ge $Seconds -and (Read-Field $appReport @('elapsedUs')) -ge ($Seconds*1000000) -and
                        -not $fatalInvariant -and
                        $orphanedBefore.Count -eq 0 -and $orphanedAfter.Count -eq 0 -and -not $nodeStillAlive)
                    $nodePid=$null
                    if ($process) { $nodePid=$process.Id }
                    $profileFiles=@()
                    if (Test-Path -LiteralPath $profile -PathType Container) {
                        $profileFiles=@(Get-ChildItem -LiteralPath $profile -File -Recurse -ErrorAction SilentlyContinue)
                    }
                    $profileBytes=($profileFiles | Measure-Object -Property Length -Sum).Sum
                    if ($null -eq $profileBytes) { $profileBytes=0 }
                    $result=[ordered]@{
                        order=$order;round=$round;fixture=$fixture;freshness=$freshness;arm=$arm
                        startedUtc=$started.ToString('o');completedUtc=[DateTime]::UtcNow.ToString('o')
                        durationSeconds=([DateTime]::UtcNow-$started).TotalSeconds
                        nodePid=$nodePid;nodeStillAlive=$nodeStillAlive;exitCode=$exitCode;timedOut=$timedOut;launchError=$launchError
                        launcherStatus=$launcherStatus;appStatus=$appStatus;failedAt=$failedAt;failure=$failure;fatalInvariant=$fatalInvariant;invariantFailures=$invariantFailures
                        rankingAllowed=$false;completedDescriptive=$success
                        launcherReportSha256=(Hash-File $launcherPath)
                        appReportSha256=(Hash-File $appReportPath)
                        dependencyManifestSha256=$actualDependencyHash
                        stdout=$stdout;stdoutSha256=(Hash-File $stdout)
                        stderr=$stderr;stderrSha256=(Hash-File $stderr)
                        profile=$profile;profileRetained=(Test-Path -LiteralPath $profile -PathType Container)
                        profileFileCount=$profileFiles.Count;profileBytes=$profileBytes
                        orphanedOwnedChromePidsBefore=@($orphanedBefore | ForEach-Object {$_.ProcessId})
                        remainingOwnedChromePids=@($orphanedAfter | ForEach-Object {$_.ProcessId})
                        artifactManifest=$tree
                    }
                    $matrix.runs=@($matrix.runs)+@($result)
                    Save-Matrix
                    if ($orphanedBefore.Count -gt 0 -or $orphanedAfter.Count -gt 0 -or $nodeStillAlive) {
                        $abort=$true
                        $matrix.status='failed-cleanup'
                        Save-Matrix
                        break
                    }
                    if ($fatalInvariant) {
                        $abort=$true
                        $matrix.status='failed-invariant'
                        Save-Matrix
                        break
                    }
                }
                if ($abort) { break }
            }
            if ($abort) { break }
        }
    }
    $completed=@($matrix.runs | Where-Object {$_.completedDescriptive})
    $failed=@($matrix.runs | Where-Object {-not $_.completedDescriptive})
    $matrix.summary=[ordered]@{
        expectedRuns=3*$Fixtures.Count*2*2
        actualRuns=$matrix.runs.Count
        completedRuns=$completed.Count
        failedRuns=$failed.Count
        completedByArmFreshnessFixture=@(
            foreach ($fixture in $Fixtures) {
                foreach ($freshness in @('retained','scroll')) {
                    foreach ($arm in @('optical','fallback')) {
                        [ordered]@{fixture=$fixture;freshness=$freshness;arm=$arm;
                            completed=@($completed | Where-Object {$_.fixture -eq $fixture -and $_.freshness -eq $freshness -and $_.arm -eq $arm}).Count}
                    }
                }
            }
        )
        equivalentQualityRankingAllowed=$false
        note='Fallback is an explicit non-equivalent baseline. This matrix is descriptive; it never ranks fallback against the optical arm.'
    }
    if ($matrix.status -notin @('failed-cleanup','failed-invariant')) {
        if ($matrix.runs.Count -eq $matrix.summary.expectedRuns -and $failed.Count -eq 0) {
            $matrix.status='completed-descriptive'
        } else {
            $matrix.status='partial'
        }
    }
    $matrix.completedUtc=[DateTime]::UtcNow.ToString('o')
    Save-Matrix
    if ($matrix.status -ne 'completed-descriptive') { exit 1 }
} catch {
    if ($matrix.status -eq 'preflight') { $matrix.status='failed-preflight' }
    elseif ($matrix.status -eq 'running') { $matrix.status='failed-orchestrator' }
    $matrix.error=$_.Exception.Message
    $matrix.completedUtc=[DateTime]::UtcNow.ToString('o')
    try { Save-Matrix } catch {}
    throw
}
finally {
    $env:TEMP=$originalTemp
    $env:TMP=$originalTmp
}

Write-Output ("B13 matrix {0}: {1}" -f $matrix.status,(Join-Path $out 'matrix.json'))
