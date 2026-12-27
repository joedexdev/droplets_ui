param(
  [Parameter(Mandatory=$true)][string]$StageRoot,
  [Parameter(Mandatory=$true)][string]$MarkerSha256,
  [Parameter(Mandatory=$true)][string]$FlutterRoot,
  [Parameter(Mandatory=$true)][string]$PubCache,
  [string[]]$Cases = @('small', 'large', 'multi', 'retained'),
  [string[]]$Modes = @('baseline', 'explicit', 'gpu'),
  [int]$Repetitions = 3,
  [int]$Seconds = 30,
  [int]$Warmup = 5,
  [ValidateSet('efficient','balanced','high','reference','auto')][string]$Quality = 'reference',
  [int]$TimeoutSeconds = 0,
  [string]$OutputDirectory = 'production-benchmark-results'
)

$ErrorActionPreference = 'Stop'
if ($Repetitions -lt 1 -or $Seconds -lt 1 -or $Warmup -lt 0 -or
    $TimeoutSeconds -lt 0 -or $Seconds -gt 86400 -or $Warmup -gt 86400) {
  throw 'Invalid repetitions or durations.'
}
if ($TimeoutSeconds -eq 0) { $TimeoutSeconds = $Seconds + $Warmup + 120 }
if ($TimeoutSeconds -le ($Seconds + $Warmup) -or $TimeoutSeconds -gt 172920) {
  throw 'Trial timeout must exceed warmup plus measurement, and be at most 172920 seconds.'
}
if (@('efficient','balanced','high','reference','auto') -cnotcontains $Quality) {
  throw 'Quality names are case-sensitive.'
}
if (!$Cases.Count -or !$Modes.Count -or
    @($Cases | Sort-Object -Unique).Count -ne $Cases.Count -or
    @($Modes | Sort-Object -Unique).Count -ne $Modes.Count) {
  throw 'Provide unique, nonempty cases and modes.'
}
foreach ($name in $Cases) {
  if (@('small','large','multi','direct','pipelined','retained','overlap','overlapRetained','stationary') -cnotcontains $name) { throw "Unknown case: $name" }
}
foreach ($name in $Modes) {
  if (@('baseline','explicit','gpu','atlas','widget') -cnotcontains $name) { throw "Unknown mode: $name" }
}
if ($Quality -ceq 'auto' -and ($Modes.Count -ne 1 -or $Modes[0] -cne 'widget')) {
  throw 'Auto quality is only supported in the diagnostic widget cohort.'
}
function Get-CheckedPath([string]$Path) {
  if ($Path -notmatch '^[A-Za-z]:[\\/]') { throw "Absolute local path required: $Path" }
  $item = Get-Item -LiteralPath ([IO.Path]::GetFullPath($Path)) -Force
  $full = $item.FullName
  while ($null -ne $item) {
    if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
      throw "Reparse path forbidden: $($item.FullName)"
    }
    $parent = Split-Path -Parent $item.FullName
    if (!$parent -or $parent -eq $item.FullName) { break }
    $item = Get-Item -LiteralPath $parent -Force
  }
  return $full
}
function Test-Within([string]$Child, [string]$Parent) {
  return $Child.Equals($Parent,[StringComparison]::OrdinalIgnoreCase) -or
    $Child.StartsWith($Parent.TrimEnd('\') + '\',[StringComparison]::OrdinalIgnoreCase)
}
$stage = Get-CheckedPath $StageRoot
$sdk = Get-CheckedPath $FlutterRoot
$cache = Get-CheckedPath $PubCache
if ([IO.Path]::GetPathRoot($stage) -ine 'D:\' -or $stage -ieq 'D:\' -or
    $sdk -ieq [IO.Path]::GetPathRoot($sdk) -or $MarkerSha256 -cnotmatch '^[a-f0-9]{64}$') {
  throw 'Require isolated D: native stage, original lowercase marker SHA-256 and explicit SDK.'
}
foreach ($other in @($sdk,$cache)) {
  if ((Test-Within $stage $other) -or (Test-Within $other $stage)) { throw 'Stage overlaps SDK/cache.' }
}
$example = Get-CheckedPath (Join-Path $stage 'pkg/droplets_ui_gpu/example')
if ((Get-CheckedPath (Join-Path $example 'tool/run_production_benchmark.ps1')) -ine
    (Get-CheckedPath $PSCommandPath)) { throw 'Invoke the staged benchmark script.' }
$markerPath = Get-CheckedPath (Join-Path $stage '.gpu-native-stage.json')
if ((Get-FileHash -LiteralPath $markerPath).Hash.ToLowerInvariant() -cne $MarkerSha256) {
  throw 'Original native stage marker hash differs.'
}
$marker = Get-Content -LiteralPath $markerPath -Raw | ConvertFrom-Json
if ($marker.schema -ne 1 -or $marker.purpose -cne 'optional-gpu-native-writable-stage' -or
    $marker.stageRoot -ine $stage -or $marker.distributionApproved -ne $false) {
  throw 'Not a reviewed writable native stage.'
}
foreach ($path in @('windows','build','.dart_tool')) {
  if (Test-Path -LiteralPath (Join-Path $example $path)) {
    throw "Benchmark requires a fresh, unprepared native stage: $path exists."
  }
}
$evidence = Get-CheckedPath (Join-Path $stage 'native-evidence')
if ($OutputDirectory -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]*$') {
  throw 'OutputDirectory must be a fresh single directory name under native-evidence.'
}
$out = Join-Path $evidence $OutputDirectory
if (Test-Path -LiteralPath $out) {
  throw "Output directory already exists; use a new directory: $out"
}
New-Item -ItemType Directory -Path $out | Out-Null
$flutter = Get-CheckedPath (Join-Path $sdk 'bin/flutter.bat')
$dart = Get-CheckedPath (Join-Path $sdk 'bin/cache/dart-sdk/bin/dart.exe')
$python = Get-CheckedPath (Get-Command python -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$custody = Get-CheckedPath (Join-Path $example 'tool/benchmark_custody.py')
$custodyRel = 'pkg/droplets_ui_gpu/example/tool/benchmark_custody.py'
if ((Get-FileHash -LiteralPath $custody).Hash.ToLowerInvariant() -cne $marker.files.PSObject.Properties[$custodyRel].Value) {
  throw 'Custody helper differs from reviewed marker.'
}

# Hash the actual inputs and output bundle, including the AOT app.so (the
# runner executable alone does not identify the Dart code).
function Get-HashManifest([string[]]$Files) {
  @($Files | Sort-Object -Unique | ForEach-Object {
    $file = Get-Item -LiteralPath (Get-CheckedPath $_)
    [pscustomobject]@{
      Path = $file.FullName
      Bytes = $file.Length
      SHA256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
    }
  })
}
function Get-BundleManifest([string]$Directory) {
  $Directory = Get-CheckedPath $Directory
  foreach ($entry in (Get-ChildItem -LiteralPath $Directory -Force -Recurse)) {
    if (($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
      throw "Bundle reparse path: $($entry.FullName)"
    }
  }
  @((Get-ChildItem -LiteralPath $Directory -File -Recurse | Sort-Object FullName) |
    ForEach-Object {
      [pscustomobject]@{
        Path = $_.FullName.Substring($Directory.Length + 1)
        Bytes = $_.Length
        SHA256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
      }
    })
}
function Write-Json($Value, [string]$Path) {
  ConvertTo-Json -InputObject $Value -Depth 8 | Set-Content -LiteralPath $Path -Encoding UTF8
}
function Assert-SameManifest($Before, $After, [string]$Label) {
  if ((ConvertTo-Json -InputObject $Before -Compress -Depth 5) -cne
      (ConvertTo-Json -InputObject $After -Compress -Depth 5)) {
    throw "$Label changed during the benchmark."
  }
}

function Invoke-Custody([string]$Phase, [string]$Name, [string]$Before = '') {
  if ((Get-FileHash -LiteralPath (Get-CheckedPath $custody)).Hash.ToLowerInvariant() -cne
      $marker.files.PSObject.Properties[$custodyRel].Value) {
    throw 'Reviewed custody helper changed.'
  }
  $arguments = @('-B',$custody,'--stage',$stage,'--marker-sha256',$MarkerSha256,
    '--sdk',$sdk,'--cache',$cache,'--phase',$Phase,'--out',"$out/$Name.json")
  if ($Before) { $arguments += @('--before',"$out/$Before.json") }
  & $python @arguments
  if ($LASTEXITCODE -ne 0) { throw "Benchmark custody check failed: $Name" }
}
function Invoke-Logged([string]$Name,[string]$Exe,[string[]]$Arguments) {
  try {
    $ErrorActionPreference = 'Continue'
    & $Exe @Arguments 2>&1 | Tee-Object -FilePath "$out/$Name.log"
    $code = $LASTEXITCODE
  } finally { $ErrorActionPreference = 'Stop' }
  if ($code -ne 0) { throw "$Name failed ($code)" }
}
function Assert-MachineVersion([string]$Name) {
  $text = & $flutter --version --machine | Out-String
  if ($LASTEXITCODE -ne 0) { throw 'Flutter machine version failed.' }
  $text | Set-Content -LiteralPath "$out/$Name.json" -Encoding UTF8
  $version = $text | ConvertFrom-Json
  if ($version.frameworkVersion -cne '3.50.4' -or $version.dartSdkVersion -cne '3.14.4' -or
      $version.frameworkRevision -cne 'fd84ba6db81a704a5cc59ea539c3ecc244c930b3' -or
      $version.engineRevision -cne '9cd60c2018612c4602571f959abc20236181c996' -or
      (Get-CheckedPath $version.flutterRoot) -ine $sdk) { throw 'Unexpected SDK machine version.' }
  try {
    $ErrorActionPreference = 'Continue'
    $vm = & $dart --version 2>&1 | Out-String
    $code = $LASTEXITCODE
  } finally { $ErrorActionPreference = 'Stop' }
  $vm | Set-Content -LiteralPath "$out/$Name-dart.log" -Encoding UTF8
  if ($code -ne 0 -or $vm -notmatch 'Dart SDK version:\s+3\.14\.4\s+\(') {
    throw 'Unexpected actual Dart VM version.'
  }
}
$oldEnvironment = @{}
foreach ($name in @('PATH','FLUTTER_ROOT','PUB_CACHE','TEMP','TMP','CI','FLUTTER_SUPPRESS_ANALYTICS')) {
  $oldEnvironment[$name] = [Environment]::GetEnvironmentVariable($name,'Process')
}
$results = @()
$pixelGates = @()
$trialArtifacts = @()
$inputsCaptured = $false
$resolvedCaptured = $false
$bundleCaptured = $false
$status = 'failed'
$failure = $null
$custodyFailure = $null
$transportsToCompare = @($Modes | Where-Object { $_ -cin @('gpu','atlas') -and $Modes -ccontains 'baseline' -and $Modes -ccontains 'explicit' })
Push-Location $example
try {
  $env:PATH = "$sdk/bin;$sdk/bin/cache/dart-sdk/bin;$env:PATH"
  $env:FLUTTER_ROOT = $sdk
  $env:PUB_CACHE = $cache
  $env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
  $env:CI = 'true'
  $env:TEMP = Get-CheckedPath (Join-Path $stage 'native-temp')
  $env:TMP = $env:TEMP
  Copy-Item -LiteralPath $markerPath -Destination "$out/stage-identity.json"
  Invoke-Custody 'inputs' 'inputs-before'
  $inputsCaptured = $true
  Assert-MachineVersion 'flutter-version-before'
  Push-Location $stage
  try {
    Invoke-Logged 'root-shaders-check' $dart @('tool/generate_shaders.dart','--check')
  } finally { Pop-Location }
  Invoke-Logged 'gpu-source-check' $dart @('../tool/prepare.dart','--check')
  Invoke-Logged 'comparison-regression' $dart @('tool/check_comparison_regression.dart')
  & ./tool/prepare_windows.ps1 -StageRoot $stage -FlutterRoot $sdk -PubCache $cache
  $runner = Get-Content -LiteralPath windows/runner/main.cpp -Raw
  if (!$runner.Contains('project.set_enable_flutter_gpu(true);')) {
    throw 'Run tool/prepare_windows.ps1 before building the detached GPU benchmark.'
  }
  $sourceFiles = @(
    (Get-Item lib/production_benchmark.dart, pubspec.yaml, pubspec.lock, ../pubspec.yaml, ../../droplets_ui/pubspec.yaml,
      ../../../shaders/optics.glsl, ../../../tool/generate_shaders.dart,
      ../tool/prepare.dart, tool/prepare_windows.ps1, tool/compare_production_benchmark.dart, tool/run_production_benchmark.ps1).FullName
    (Get-ChildItem ../lib, ../shaders, ../../droplets_ui/lib, ../../droplets_ui/shaders, windows/runner -File -Recurse).FullName
    (Get-Item windows/CMakeLists.txt, windows/flutter/CMakeLists.txt).FullName
  )
  $sourceHashes = Get-HashManifest $sourceFiles
  Write-Json $sourceHashes "$out/input-hashes.json"
  Invoke-Custody 'inputs' 'inputs-prebuild' 'inputs-before'
  Invoke-Custody 'resolved' 'resolved-before'
  $resolvedCaptured = $true
  Get-CimInstance Win32_VideoController |
    Select-Object Name, DriverVersion, AdapterRAM |
    ConvertTo-Json | Set-Content -LiteralPath "$out/video.json"
  Get-CimInstance Win32_Processor |
    Select-Object Name, NumberOfCores, NumberOfLogicalProcessors |
    ConvertTo-Json | Set-Content -LiteralPath "$out/cpu.json"
  powercfg /getactivescheme | Set-Content -LiteralPath "$out/power.txt"

  # Compile exactly once. Preserve the complete installed Profile bundle in
  # the result directory so future builds cannot replace trial binaries.
  if (Test-Path -LiteralPath 'build/windows/x64/runner/Profile') { throw 'Stale Profile bundle exists.' }
  Invoke-Logged 'build' $flutter @('build','windows','--profile','--no-pub','-t','lib/production_benchmark.dart')
  Invoke-Custody 'resolved' 'resolved-postbuild' 'resolved-before'
  Assert-SameManifest $sourceHashes (Get-HashManifest $sourceFiles) 'Build source'
  $buildBundle = (Resolve-Path -LiteralPath 'build/windows/x64/runner/Profile').Path
  $bundle = Join-Path $out 'profile-bundle'
  $builtHashes = Get-BundleManifest $buildBundle
  Copy-Item -LiteralPath $buildBundle -Destination $bundle -Recurse
  $exe = Join-Path $bundle 'droplets_ui_gpu_example.exe'
  foreach ($required in @($exe, (Join-Path $bundle 'flutter_windows.dll'),
      (Join-Path $bundle 'data/app.so'), (Join-Path $bundle 'data/icudtl.dat'))) {
    if (!(Test-Path -LiteralPath $required -PathType Leaf)) { throw "Missing profile artifact: $required" }
  }
  $assetShaders = Join-Path $bundle 'data/flutter_assets/packages/droplets_ui/shaders'
  if (!(Test-Path -LiteralPath $assetShaders -PathType Container) -or
      !(Get-ChildItem -LiteralPath $assetShaders -File -Filter '*.frag')) {
    throw 'No compiled package shader assets found.'
  }
  $gpuBundle = Join-Path $bundle 'data/flutter_assets/packages/droplets_ui_gpu/shaders/production.shaderbundle'
  if (!(Test-Path -LiteralPath $gpuBundle -PathType Leaf) -or
      (Get-FileHash -LiteralPath $gpuBundle).Hash -ne
      (Get-FileHash -LiteralPath ../shaders/production.shaderbundle).Hash) {
    throw 'Installed GPU bundle is missing or differs from the source asset.'
  }
  $bundleHashes = Get-BundleManifest $bundle
  Assert-SameManifest $builtHashes $bundleHashes 'Copied profile bundle'
  Assert-SameManifest $builtHashes (Get-BundleManifest $buildBundle) 'Original profile bundle after copy'
  $bundleCaptured = $true
  Write-Json $bundleHashes "$out/profile-bundle-hashes.json"
  Write-Json ([pscustomobject]@{
    Executable = $exe
    BuildTarget = 'lib/production_benchmark.dart'
    BuildMode = 'profile'
    Architecture = 'windows-x64'
    TimeoutSeconds = $TimeoutSeconds
    Quality = $Quality
    Cases = $Cases
    Modes = $Modes
    Repetitions = $Repetitions
    Seconds = $Seconds
    Warmup = $Warmup
    StageMarkerSha256 = $MarkerSha256
    SourceDigest = $marker.sourceDigest
    GpuHead = $marker.gpuHead
    FlutterRoot = $sdk
    PubCache = $cache
    Experimental = $true
    CompleteOpticalCohortRequested = ($transportsToCompare.Count -gt 0)
    RankingAuthorized = $false
  }) "$out/run-config.json"
  for ($caseIndex = 0; $caseIndex -lt $Cases.Count; $caseIndex++) {
    for ($trial = 0; $trial -lt $Repetitions; $trial++) {
      $order = [string[]]$Modes.Clone()
      if (($trial + $caseIndex) % 2 -eq 1) { [array]::Reverse($order) }
      foreach ($mode in $order) {
        $caseName = $Cases[$caseIndex]
        $path = Join-Path $out "$caseName-$mode-$trial.json"
        Assert-SameManifest $bundleHashes (Get-BundleManifest $bundle) 'Pre-trial profile bundle'
        Write-Host "Running $caseName / $mode / trial $trial"
        $entryArgs = @("--bench-mode=$mode", "--bench-case=$caseName",
          "--bench-seconds=$Seconds", "--bench-warmup=$Warmup",
          "--bench-quality=$Quality", "--bench-output=$path")
        # Start-Process joins ArgumentList on Windows PowerShell 5.1.
        # Explicitly quote the output argument, which can contain spaces.
        # The validated options contain no quotes; Windows file paths cannot
        # contain quotes and this path ends in .json rather than a backslash.
        $commandLine = ($entryArgs | ForEach-Object { '"' + $_ + '"' }) -join ' '
        $process = $null
        $entry = [pscustomobject]@{
          Case = $caseName; Mode = $mode; Trial = $trial
          Quality = $Quality; Status = 'launching'; ProcessExit = $null
          ProcessId = $null; Path = $path; Arguments = $entryArgs
          Error = $null
          Artifacts = @()
        }
        $results += $entry
        try {
          $process = Start-Process -FilePath $exe -ArgumentList $commandLine -WorkingDirectory $bundle `
            -RedirectStandardOutput "$path.stdout.log" -RedirectStandardError "$path.stderr.log" -PassThru
          # Retain the native process handle before it exits. Windows
          # PowerShell 5.1 can otherwise return a null ExitCode after waiting.
          $null = $process.Handle
          $entry.ProcessId = $process.Id
          $timer = [Diagnostics.Stopwatch]::StartNew()
          while (!$process.WaitForExit(500)) {
            if ($timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
              $entry.Status = 'timeout'
              throw "Owned benchmark process exceeded ${TimeoutSeconds}s: $path"
            }
          }
          $entry.ProcessExit = $process.ExitCode
          if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "No benchmark report: $path (exit $($entry.ProcessExit))"
          }
          $report = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
          if ($report.schema -ne 1 -or $report.profile -ne $true -or
              $report.pid -ne $entry.ProcessId -or
              $report.resolvedExecutable -ine $exe -or $report.output -ine $path -or
              $report.mode -cne $mode -or $report.case -cne $caseName -or
              $report.quality -cne $Quality -or $report.measurementSeconds -ne $Seconds -or
              $report.warmupSeconds -ne $Warmup -or
              (ConvertTo-Json -InputObject @($report.entrypointArgs) -Compress) -cne
              (ConvertTo-Json -InputObject $entryArgs -Compress)) {
            throw "Report does not match the owned profile process and requested trial: $path"
          }
          if ($entry.ProcessExit -eq 0 -and $report.status -ceq 'completed' -and
              $report.completedUtc -and $report.preflight.passed -eq $true -and
              $report.elapsedUs -ge ([long]$Seconds * 1000000) -and
              $null -ne $report.cycles -and @($report.cycles).Count -gt 0 -and
              $null -ne $report.frameTimings -and @($report.frameTimings).Count -gt 0 -and
              $null -ne $report.rss -and @($report.rss).Count -gt 0 -and
              $report.summary.cycleUs.count -eq @($report.cycles).Count -and
              $report.summary.totalUs.count -eq @($report.frameTimings).Count -and
              $report.summary.rssBytes.count -eq @($report.rss).Count -and
              (Test-Path -LiteralPath "$path.preflight.rgba" -PathType Leaf) -and
              (Test-Path -LiteralPath "$path.preflight-baseline.rgba" -PathType Leaf) -and
              (Test-Path -LiteralPath "$path.preflight.png" -PathType Leaf)) {
            if (@($report.preflights).Count -ne 2 -or $report.preflights[0].phase -ne 30 -or $report.preflights[1].phase -ne 91) {
              throw "Missing two preflight phases: $path"
            }
            foreach ($preflight in $report.preflights) {
              $prefix = if ($preflight.phase -eq 30) { "$path.preflight" } else { "$path.preflight-$($preflight.phase)" }
              $expectedBytes = [long]$preflight.width * [long]$preflight.height * 4
              $sourceBytes = [long]$preflight.sourceWidth * [long]$preflight.sourceHeight * 4
              if ($preflight.passed -ne $true -or $expectedBytes -le 0 -or $sourceBytes -le 0 -or
                  (Get-Item -LiteralPath "$prefix.rgba").Length -ne $expectedBytes -or
                  (Get-Item -LiteralPath "$prefix-baseline.rgba").Length -ne $expectedBytes -or
                  (Get-Item -LiteralPath "$prefix-source.rgba").Length -ne $sourceBytes -or
                  (Get-Item -LiteralPath "$prefix.png").Length -le 8) {
                throw "Invalid preflight artifacts: $prefix"
              }
              if ($mode -ceq 'widget' -and $preflight.gpuVisibleSurfaces -ne $report.scene.surfaces) {
                throw 'Widget preflight did not converge to GPU images.'
              }
            }
            $previousRevision = $null
            $expectedPhase = 0
            foreach ($cycle in $report.cycles) {
              $sourcePhase = if ($report.scene.scrolling) { $cycle.phase } else { 0 }
              if ($cycle.phase -ne $expectedPhase -or $cycle.sourcePhase -ne $sourcePhase -or
                  $cycle.sourceRevision -lt 1) {
                throw 'Reported source freshness is inconsistent with the phase.'
              }
              if ($null -ne $previousRevision) {
                $expectedRevision = $previousRevision + [int][bool]$report.scene.scrolling
                if ($cycle.sourceRevision -ne $expectedRevision) { throw 'Unexpected source revision sequence.' }
              }
              $previousRevision = $cycle.sourceRevision
              $expectedPhase++
            }
            $entry.Status = 'completed'
            if ($mode -cin @('gpu','atlas') -and ($null -eq $report.gpuSetupUs -or
                $report.summary.gpuRenderUs.count -ne @($report.cycles).Count -or
                $report.summary.gpuRenderUs.max -le 0)) {
              throw 'GPU trial lacks real GPU render samples.'
            }
            if ($mode -ceq 'widget') {
              $diagnostic = $report.widgetDiagnostic
              $slots = @($report.cycles).Count * $report.scene.surfaces
              if ($null -eq $diagnostic -or $diagnostic.sampledTotalSurfaceSlots -ne $slots -or
                  $diagnostic.sampledGpuSurfaceSlots -lt 0 -or $diagnostic.sampledGpuSurfaceSlots -gt $slots -or
                  $diagnostic.recoveryGpuSurfaces -ne $report.scene.surfaces -or
                  $null -ne $report.summary.gpuRenderUs) {
                throw 'Invalid widget diagnostic report.'
              }
            }
            $files = @($path)
            foreach ($phase in @(30,91)) {
              $prefix = if ($phase -eq 30) { "$path.preflight" } else { "$path.preflight-$phase" }
              $files += @("$prefix.rgba","$prefix-baseline.rgba","$prefix-source.rgba","$prefix.png")
            }
            $entry.Artifacts = @(Get-HashManifest $files)
            $trialArtifacts += $entry.Artifacts
          } else {
            throw "Benchmark exit/report mismatch or incomplete data: $path (exit $($entry.ProcessExit))"
          }
        } catch {
          if ($entry.Status -ne 'timeout') { $entry.Status = 'failed' }
          $entry.Error = $_.Exception.Message
          throw
        } finally {
          if ($null -ne $process) {
            try {
              if (!$process.HasExited) {
                # Terminate only the Process object returned by our own launch.
                $process.Kill()
                if (!$process.WaitForExit(5000)) { throw 'Owned process did not exit after termination.' }
              }
              $entry.ProcessExit = $process.ExitCode
            } finally {
              $process.Dispose()
            }
          }
          Write-Json $results "$out/index.json"
        }
      }
      foreach ($transport in $transportsToCompare) {
        $caseName = $Cases[$caseIndex]
        $gatePath = if ($transport -ceq 'gpu') { "$out/$caseName-pixel-gate-$trial.json" } else { "$out/$caseName-$transport-pixel-gate-$trial.json" }
        $cohortArtifacts = @($results | Where-Object { $_.Case -ceq $caseName -and $_.Trial -eq $trial -and $_.Mode -cin @('baseline','explicit',$transport) } | ForEach-Object { $_.Artifacts })
        Assert-SameManifest @($cohortArtifacts | Sort-Object Path) @(Get-HashManifest @($cohortArtifacts.Path)) 'Pre-comparison trial evidence'
        & $dart tool/compare_production_benchmark.dart "$out/$caseName-baseline-$trial.json" "$out/$caseName-explicit-$trial.json" "$out/$caseName-$transport-$trial.json" |
          Tee-Object -FilePath $gatePath
        if ($LASTEXITCODE -ne 0) { throw "Matched pixel equivalence failed for $caseName trial $trial." }
        $gate = Get-Content -LiteralPath $gatePath -Raw | ConvertFrom-Json
        if ($gate.passed -ne $true -or $gate.transport -cne $transport -or $gate.case -cne $caseName -or $gate.quality -cne $Quality -or
            @($gate.phases).Count -ne 2 -or $gate.phases[0].phase -ne 30 -or $gate.phases[1].phase -ne 91 -or
            @($gate.phases | Where-Object { $_.passed -ne $true }).Count -ne 0) {
          throw 'Invalid matched optical gate output.'
        }
        $pixelGates += @(Get-HashManifest @($gatePath))
      }
    }
  }
  $status = 'completed'
} catch {
  $failure = $_.Exception.Message
} finally {
  try {
    if ($inputsCaptured) {
      Invoke-Custody 'inputs' 'inputs-after' 'inputs-before'
      Assert-MachineVersion 'flutter-version-after'
      Invoke-Custody 'inputs' 'inputs-final' 'inputs-before'
    }
    if ($resolvedCaptured) { Invoke-Custody 'resolved' 'resolved-after' 'resolved-before' }
    if ($bundleCaptured) {
      Assert-SameManifest $bundleHashes (Get-BundleManifest $bundle) 'Trial profile bundle'
      Assert-SameManifest $bundleHashes (Get-BundleManifest $buildBundle) 'Built profile bundle'
      Assert-SameManifest $sourceHashes (Get-HashManifest $sourceFiles) 'Benchmark source'
    }
    if ($trialArtifacts.Count) {
      Assert-SameManifest @($trialArtifacts | Sort-Object Path) @(Get-HashManifest @($trialArtifacts.Path)) 'Retained trial evidence'
    }
    if ($pixelGates.Count) {
      Assert-SameManifest @($pixelGates | Sort-Object Path) @(Get-HashManifest @($pixelGates.Path)) 'Retained pixel gates'
    }
  } catch {
    $custodyFailure = $_.Exception.Message
    $status = 'failed'
  } finally {
    foreach ($name in $oldEnvironment.Keys) {
      [Environment]::SetEnvironmentVariable($name,$oldEnvironment[$name],'Process')
    }
    Pop-Location
  }
  $matched = $status -ceq 'completed' -and ($transportsToCompare.Count -gt 0) -and
    $pixelGates.Count -eq ($Cases.Count * $Repetitions * $transportsToCompare.Count)
  $sustained = $matched -and $Repetitions -ge 3 -and $Seconds -ge 30 -and $Warmup -ge 5
  # Preserve all logs and partial trial artifacts, including failed reports.
  # The copied Profile payload has its own complete manifest.
  try {
    $evidenceFiles = @(Get-ChildItem -LiteralPath $out -File -Force | ForEach-Object { $_.FullName })
    Write-Json @(Get-HashManifest $evidenceFiles) "$out/evidence-hashes.json"
  } catch {
    $custodyFailure = "Evidence inventory: $($_.Exception.Message); $custodyFailure"
    $status = 'failed'
    $matched = $false
    $sustained = $false
  }
  Write-Json ([pscustomobject]@{
    Status = $status; Error = $failure; CustodyError = $custodyFailure
    Trials = $results.Count; MatchedTwoPhaseOptics = $matched
    SustainedMatchedInputsForReview = $sustained; RankingAuthorized = $false
    Experimental = $true; DistributionApproved = $false
  }) "$out/batch-status.json"
}
if ($status -cne 'completed') { throw "Benchmark failed: $failure; custody: $custodyFailure" }
