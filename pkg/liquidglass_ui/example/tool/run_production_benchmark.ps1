param(
  [string[]]$Cases = @('small', 'large', 'multi', 'retained'),
  [string[]]$Modes = @('baseline', 'explicit', 'live', 'directBaseline', 'directLive', 'scene'),
  [int]$Repetitions = 3,
  [int]$Seconds = 30,
  [int]$Warmup = 5,
  [ValidateSet('efficient','balanced','high','reference','auto')][string]$Quality = 'reference',
  [int]$TimeoutSeconds = 0,
  [string]$OutputDirectory = 'production-benchmark-results',
  [string]$BeforeDirectory = '',
  [string[]]$CaseModes = @(),
  [switch]$Diagnostics,
  [string]$FrozenAfterDirectory = '',
  [switch]$ObserveResources
)

$ErrorActionPreference = 'Stop'
if ($Diagnostics -and $BeforeDirectory) {
  throw 'Diagnostic instrumentation is not eligible for paired rankings; run a separate diagnostic batch.'
}
if ($FrozenAfterDirectory -and $Diagnostics) {
  throw 'Frozen after bundle cannot be rebuilt with diagnostics.'
}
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
  if (@('small','large','multi','retained') -cnotcontains $name) { throw "Unknown case: $name" }
}
foreach ($name in $Modes) {
  if (@('baseline','explicit','live','directBaseline','directLive','scene') -cnotcontains $name) { throw "Unknown mode: $name" }
}
if ($CaseModes.Count) {
  $validPairs = @(foreach ($caseName in $Cases) { foreach ($mode in $Modes) { "${caseName}:$mode" } })
  foreach ($pair in $CaseModes) {
    if ($validPairs -cnotcontains $pair) { throw "Unknown case/mode pair: $pair" }
  }
  if (@($CaseModes | Sort-Object -Unique).Count -ne $CaseModes.Count) { throw 'Duplicate case/mode pairs.' }
}
$example = Split-Path -Parent $PSScriptRoot
$before = $null
if ($BeforeDirectory) {
  $before = (Resolve-Path -LiteralPath $BeforeDirectory -ErrorAction Stop).Path
}
if ([IO.Path]::IsPathRooted($OutputDirectory)) {
  $out = [IO.Path]::GetFullPath($OutputDirectory)
} else {
  $out = [IO.Path]::GetFullPath((Join-Path (Get-Location).Path $OutputDirectory))
}
if (Test-Path -LiteralPath $out) {
  throw "Output directory already exists; use a new directory: $out"
}
New-Item -ItemType Directory -Path $out | Out-Null

# Hash the actual inputs and output bundle, including the AOT app.so (the
# runner executable alone does not identify the Dart code).
function Get-HashManifest([string[]]$Files) {
  @($Files | Sort-Object -Unique | ForEach-Object {
    $file = Get-Item -LiteralPath $_
    [pscustomobject]@{
      Path = $file.FullName
      Bytes = $file.Length
      SHA256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
    }
  })
}
function Get-BundleManifest([string]$Directory) {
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
  # PowerShell 5.1 serializes deserialized arrays differently from freshly
  # constructed arrays. Compare the actual ordered manifest fields instead.
  if ($Before.Count -ne $After.Count) { throw "$Label file count changed." }
  for ($i = 0; $i -lt $Before.Count; $i++) {
    if ($Before[$i].Path -cne $After[$i].Path -or
        [long]$Before[$i].Bytes -ne [long]$After[$i].Bytes -or
        $Before[$i].SHA256 -cne $After[$i].SHA256) {
      throw "$Label changed at manifest entry $i ($($Before[$i].Path))."
    }
  }
}

# Best-effort host telemetry, explicitly separate from frame timings. A
# missing or inaccessible Windows counter is unavailable, not zero. GPU
# instances are reported separately (summing engines is not GPU utilization).
function Get-ResourceObservation([double]$ElapsedSeconds) {
  $sample = [ordered]@{ Utc = [DateTime]::UtcNow.ToString('o'); ElapsedSeconds = $ElapsedSeconds; Counters = @(); Errors = @() }
  $queries = @('\Processor(_Total)\% Processor Time', '\Memory\Available MBytes', '\Memory\Committed Bytes', '\Memory\Commit Limit', '\Memory\Pages Input/sec', '\Memory\Pages Output/sec', '\Paging File(_Total)\% Usage', '\GPU Engine(*)\Utilization Percentage')
  $counterErrors = @()
  try {
    $values = (Get-Counter -Counter $queries -ErrorAction SilentlyContinue -ErrorVariable counterErrors).CounterSamples
    $sample.Counters = @($values | ForEach-Object { [pscustomobject]@{ Path = $_.Path; Value = if ([double]::IsNaN($_.CookedValue) -or [double]::IsInfinity($_.CookedValue)) { $null } else { $_.CookedValue }; Status = $_.Status } })
  } catch { $sample.Errors += $_.Exception.Message }
  $sample.Errors += @($counterErrors | ForEach-Object { $_.Exception.Message })
  $sample.CompletedUtc = [DateTime]::UtcNow.ToString('o')
  [pscustomobject]$sample
}

Push-Location $example
try {
  $sourceHashes = $null
  $sourceFiles = @()
  $frozenAfter = $null
  if ($FrozenAfterDirectory) {
    $frozenAfter = (Resolve-Path -LiteralPath $FrozenAfterDirectory).Path
    $frozenStatus = Get-Content -Raw -LiteralPath "$frozenAfter/batch-status.json" | ConvertFrom-Json
    $frozenConfig = Get-Content -Raw -LiteralPath "$frozenAfter/run-config.json" | ConvertFrom-Json
    if ($frozenStatus.Status -cne 'completed' -or $frozenConfig.BuildMode -cne 'profile' -or $frozenConfig.Diagnostics) {
      throw 'Frozen after batch must be completed, uninstrumented Profile output.'
    }
    foreach ($name in @('git-head.txt','git-status.txt','git-diff.txt','input-hashes.json','flutter-version.json')) {
      Copy-Item -LiteralPath "$frozenAfter/$name" -Destination "$out/$name"
    }
  } else {
  git rev-parse HEAD | Set-Content -LiteralPath "$out/git-head.txt"
  git status --short | Set-Content -LiteralPath "$out/git-status.txt"
  git diff --no-ext-diff | Set-Content -LiteralPath "$out/git-diff.txt"
  $sourceFiles = @(
    (Get-Item lib/production_benchmark.dart, pubspec.yaml, pubspec.lock, ../pubspec.yaml,
      ../../../shaders/optics.glsl, ../../../tool/generate_shaders.dart,
      tool/run_production_benchmark.ps1).FullName
    (Get-ChildItem lib, ../lib, ../shaders, shaders, windows/runner -File -Recurse).FullName
    (Get-Item windows/CMakeLists.txt, windows/flutter/CMakeLists.txt).FullName
  )
  $sourceHashes = Get-HashManifest $sourceFiles
  Write-Json $sourceHashes "$out/input-hashes.json"
  flutter --version --machine | Set-Content -LiteralPath "$out/flutter-version.json"
  if ($LASTEXITCODE -ne 0) { throw 'Could not capture Flutter SDK version.' }
  }
  Write-Json (Get-HashManifest @($PSCommandPath)) "$out/execution-runner-hash.json"
  Get-CimInstance Win32_VideoController |
    Select-Object Name, DriverVersion, AdapterRAM, CurrentRefreshRate, CurrentHorizontalResolution, CurrentVerticalResolution |
    ConvertTo-Json | Set-Content -LiteralPath "$out/video.json"
  Get-CimInstance Win32_Processor |
    Select-Object Name, NumberOfCores, NumberOfLogicalProcessors |
    ConvertTo-Json | Set-Content -LiteralPath "$out/cpu.json"
  powercfg /getactivescheme | Set-Content -LiteralPath "$out/power.txt"
  if ($ObserveResources) {
    Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 20 ProcessName, Id, WorkingSet64, CPU | ConvertTo-Json | Set-Content -LiteralPath "$out/processes-start.json"
    try {
      $thermal = @(Get-CimInstance -Namespace root/wmi -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction Stop | Select-Object InstanceName, CurrentTemperature)
      Write-Json ([pscustomobject]@{ Available = $thermal.Count -gt 0; Zones = $thermal; Unit = 'tenths kelvin; ACPI zone, not necessarily CPU/GPU die' }) "$out/thermal-start.json"
    } catch {
      Write-Json ([pscustomobject]@{ Available = $false; Error = $_.Exception.Message }) "$out/thermal-start.json"
    }
  }

  # Compile exactly once. Preserve the complete installed Profile bundle in
  # the result directory so future builds cannot replace trial binaries.
  $buildArgs = @()
  if ($frozenAfter) {
    $bundle = (Resolve-Path -LiteralPath "$frozenAfter/profile-bundle").Path
    $bundleHashes = Get-Content -Raw -LiteralPath "$frozenAfter/profile-bundle-hashes.json" | ConvertFrom-Json
    Assert-SameManifest $bundleHashes (Get-BundleManifest $bundle) 'Frozen after bundle'
  } else {
  $buildArgs = @('build','windows','--profile','-t','lib/production_benchmark.dart')
  if ($Diagnostics) { $buildArgs += '--dart-define=LIQUID_PROFILE_DIAGNOSTICS=true' }
  flutter @buildArgs |
    Tee-Object -FilePath "$out/build.log"
  if ($LASTEXITCODE -ne 0) { throw 'Profile build failed; see build.log.' }
  Assert-SameManifest $sourceHashes (Get-HashManifest $sourceFiles) 'Build source'
  $buildBundle = (Resolve-Path -LiteralPath 'build/windows/x64/runner/Profile').Path
  $bundle = Join-Path $out 'profile-bundle'
  Copy-Item -LiteralPath $buildBundle -Destination $bundle -Recurse
  $bundleHashes = Get-BundleManifest $bundle
  Assert-SameManifest (Get-BundleManifest $buildBundle) $bundleHashes 'Copied profile bundle'
  }
  $exe = Join-Path $bundle 'liquidglass_ui_example.exe'
  foreach ($required in @($exe, (Join-Path $bundle 'flutter_windows.dll'),
      (Join-Path $bundle 'data/app.so'), (Join-Path $bundle 'data/icudtl.dat'))) {
    if (!(Test-Path -LiteralPath $required -PathType Leaf)) { throw "Missing profile artifact: $required" }
  }
  $assetShaders = Join-Path $bundle 'data/flutter_assets/packages/liquidglass_ui/shaders'
  if (!(Test-Path -LiteralPath $assetShaders -PathType Container) -or
      !(Get-ChildItem -LiteralPath $assetShaders -File -Filter '*.frag')) {
    throw 'No compiled package shader assets found.'
  }
  Write-Json $bundleHashes "$out/profile-bundle-hashes.json"
  # Optional frozen, previously verified baseline. Never rebuild it from a
  # dirty checkout or modify its executable, shaders or historical reports.
  $beforeBundle = $null
  $beforeHashes = $null
  if ($before) {
    $beforeStatus = Get-Content -Raw -LiteralPath "$before/batch-status.json" | ConvertFrom-Json
    if ($beforeStatus.Status -cne 'completed') { throw 'Baseline batch was not completed.' }
    $beforeBundle = (Resolve-Path -LiteralPath "$before/profile-bundle").Path
    $beforeHashes = Get-Content -Raw -LiteralPath "$before/profile-bundle-hashes.json" | ConvertFrom-Json
    Assert-SameManifest $beforeHashes (Get-BundleManifest $beforeBundle) 'Frozen baseline bundle'
    foreach ($name in @('git-head.txt','git-status.txt','git-diff.txt','input-hashes.json','profile-bundle-hashes.json','flutter-version.json','run-config.json')) {
      Copy-Item -LiteralPath "$before/$name" -Destination "$out/before-$name"
    }
  }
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
    BeforeDirectory = $before
    CaseModes = $CaseModes
    Diagnostics = [bool]$Diagnostics
    FrozenAfterDirectory = $frozenAfter
    ObserveResources = [bool]$ObserveResources
    BuildArguments = $buildArgs
  }) "$out/run-config.json"
  $results = @()
  for ($caseIndex = 0; $caseIndex -lt $Cases.Count; $caseIndex++) {
    for ($trial = 0; $trial -lt $Repetitions; $trial++) {
      $order = [string[]]$Modes.Clone()
      if (($trial + $caseIndex) % 2 -eq 1) { [array]::Reverse($order) }
      # Reverse mode and version order on alternate repetitions. Each pair
      # starts fresh processes, with no cross-version shared engine state.
      [string[]]$versions = if ($before) { @('before','after') } else { @('after') }
      if (($trial + $caseIndex) % 2 -eq 1) { [array]::Reverse($versions) }
      foreach ($mode in $order) {
        if ($CaseModes.Count -and $CaseModes -cnotcontains "$($Cases[$caseIndex]):$mode") { continue }
        foreach ($version in $versions) {
        $caseName = $Cases[$caseIndex]
        $trialBundle = if ($version -eq 'before') { $beforeBundle } else { $bundle }
        $trialExe = Join-Path $trialBundle 'liquidglass_ui_example.exe'
        $suffix = if ($version -eq 'before') { '-before' } else { '' }
        $path = Join-Path $out "$caseName-$mode-$trial$suffix.json"
        Write-Host "Running $caseName / $mode / $version / trial $trial"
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
          Case = $caseName; Mode = $mode; Trial = $trial; Version = $version
          Quality = $Quality; Status = 'launching'; ProcessExit = $null
          ProcessId = $null; Path = $path; Arguments = $entryArgs
          Error = $null
        }
        $results += $entry
        $observations = @()
        try {
          if ($ObserveResources) { $observations += Get-ResourceObservation -ElapsedSeconds -1 }
          $process = Start-Process -FilePath $trialExe -ArgumentList $commandLine -WorkingDirectory $trialBundle `
            -RedirectStandardOutput "$path.stdout.log" -RedirectStandardError "$path.stderr.log" -PassThru
          # Retain the native process handle before it exits. Windows
          # PowerShell 5.1 can otherwise return a null ExitCode after waiting.
          $null = $process.Handle
          $entry.ProcessId = $process.Id
          $timer = [Diagnostics.Stopwatch]::StartNew()
          $nextObservation = 5.0
          while (!$process.WaitForExit(500)) {
            if ($timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
              $entry.Status = 'timeout'
              throw "Owned benchmark process exceeded ${TimeoutSeconds}s: $path"
            }
            if ($ObserveResources -and $timer.Elapsed.TotalSeconds -ge $nextObservation) {
              $observations += Get-ResourceObservation -ElapsedSeconds $timer.Elapsed.TotalSeconds
              $nextObservation = $timer.Elapsed.TotalSeconds + 5.0
            }
          }
          $entry.ProcessExit = $process.ExitCode
          if (!(Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "No benchmark report: $path (exit $($entry.ProcessExit))"
          }
          $report = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
          $expectedDiagnostics = [bool]$Diagnostics -and $version -eq 'after'
          if ([bool]$report.diagnosticsEnabled -ne $expectedDiagnostics) {
            throw "Unexpected diagnostic instrumentation: $path"
          }
          if ($report.schema -ne 1 -or $report.profile -ne $true -or
              $report.pid -ne $entry.ProcessId -or
              $report.resolvedExecutable -ine $trialExe -or $report.output -ine $path -or
              $report.mode -cne $mode -or $report.case -cne $caseName -or
              $report.quality -cne $Quality -or $report.measurementSeconds -ne $Seconds -or
              $report.warmupSeconds -ne $Warmup -or
              (ConvertTo-Json -InputObject @($report.entrypointArgs) -Compress) -cne
              (ConvertTo-Json -InputObject $entryArgs -Compress)) {
            throw "Report does not match the owned profile process and requested trial: $path"
          }
          if ($entry.ProcessExit -eq 2 -and $report.status -ceq 'unsupported-live-capability' -and
              @('live','directLive') -ccontains $mode -and $report.supportsLive -eq $false) {
            $entry.Status = 'unsupported-live-capability'
          } elseif ($entry.ProcessExit -eq 0 -and $report.status -ceq 'completed' -and
              $report.completedUtc -and $report.preflight.passed -eq $true -and
              $report.elapsedUs -ge ([long]$Seconds * 1000000) -and
              $null -ne $report.cycles -and @($report.cycles).Count -gt 0 -and
              $null -ne $report.frameTimings -and @($report.frameTimings).Count -gt 0 -and
              $null -ne $report.rss -and @($report.rss).Count -gt 0 -and
              $report.summary.cycleUs.count -eq @($report.cycles).Count -and
              $report.summary.totalUs.count -eq @($report.frameTimings).Count -and
              $report.summary.rssBytes.count -eq @($report.rss).Count -and
              (Test-Path -LiteralPath "$path.preflight.rgba" -PathType Leaf) -and
              (Test-Path -LiteralPath "$path.preflight.png" -PathType Leaf)) {
            $expectedBytes = [long]$report.preflight.width * [long]$report.preflight.height * 4
            if ($expectedBytes -le 0 -or (Get-Item -LiteralPath "$path.preflight.rgba").Length -ne $expectedBytes -or
                (Get-Item -LiteralPath "$path.preflight.png").Length -le 8) {
              throw "Invalid preflight artifacts: $path"
            }
            $expectedPhases = if ($caseName -eq 'retained') { @(30) } else { @(0, 30, 90) }
            $actualPhases = @($report.preflightPhases | ForEach-Object { $_.phase })
            if (($actualPhases -join ',') -cne ($expectedPhases -join ',')) {
              throw "Missing or out-of-order freshness preflight phases: $path"
            }
            foreach ($phase in @($report.preflightPhases)) {
              $suffix = if ($phase.phase -eq 30) { 'preflight' } else { "phase-$($phase.phase)" }
              $raw = "$path.$suffix.rgba"
              $png = "$path.$suffix.png"
              if ($phase.passed -ne $true -or $phase.width -ne $report.preflight.width -or
                  $phase.height -ne $report.preflight.height -or
                  !(Test-Path -LiteralPath $raw -PathType Leaf) -or
                  !(Test-Path -LiteralPath $png -PathType Leaf) -or
                  (Get-Item -LiteralPath $raw).Length -ne $expectedBytes -or
                  (Get-Item -LiteralPath $png).Length -le 8) {
                throw "Invalid phase $($phase.phase) preflight artifacts: $path"
              }
            }
            $entry.Status = 'completed'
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
          if ($ObserveResources) { Write-Json $observations "$path.resources.json" }
        }
        }
      }
    }
  }
  Assert-SameManifest $bundleHashes (Get-BundleManifest $bundle) 'Trial profile bundle'
  if ($before) { Assert-SameManifest $beforeHashes (Get-BundleManifest $beforeBundle) 'Trial baseline bundle' }
  if (!$frozenAfter) { Assert-SameManifest $sourceHashes (Get-HashManifest $sourceFiles) 'Benchmark source' }
  if ($before) {
    $pairs = @()
    foreach ($afterEntry in @($results | Where-Object Version -eq 'after')) {
      $old = @($results | Where-Object { $_.Version -eq 'before' -and $_.Case -eq $afterEntry.Case -and $_.Mode -eq $afterEntry.Mode -and $_.Trial -eq $afterEntry.Trial })
      if ($old.Count -ne 1) { throw 'Missing or duplicate paired trial.' }
      $a = Get-Content -LiteralPath $afterEntry.Path -Raw | ConvertFrom-Json
      $b = Get-Content -LiteralPath $old[0].Path -Raw | ConvertFrom-Json
      $matched = $a.status -eq 'completed' -and $b.status -eq 'completed'
      foreach ($field in @('display','scene','material','quality','case','mode')) {
        if ((ConvertTo-Json -InputObject $a.$field -Compress -Depth 8) -cne (ConvertTo-Json -InputObject $b.$field -Compress -Depth 8)) { $matched = $false }
      }
      $phasePairs = @()
      if ($matched) {
        foreach ($phase in @($a.preflightPhases)) {
          $suffix = if ($phase.phase -eq 30) { 'preflight' } else { "phase-$($phase.phase)" }
          $ah = (Get-FileHash -LiteralPath "$($afterEntry.Path).$suffix.rgba" -Algorithm SHA256).Hash
          $bh = (Get-FileHash -LiteralPath "$($old[0].Path).$suffix.rgba" -Algorithm SHA256).Hash
          $phasePairs += [pscustomobject]@{ Phase = $phase.phase; Before = $bh; After = $ah; Exact = $ah -ceq $bh }
        }
      }
      $pairs += [pscustomobject]@{
        Case = $afterEntry.Case; Mode = $afterEntry.Mode; Trial = $afterEntry.Trial
        MatchedConfiguration = $matched; Phases = $phasePairs
        ExactPixelGate = $matched -and $phasePairs.Count -gt 0 -and @($phasePairs | Where-Object { !$_.Exact }).Count -eq 0
        Note = 'Nonidentical pixels require separate equivalent-quality acceptance before ranking; exact preflights are not continuous freshness proof.'
      }
    }
    Write-Json $pairs "$out/paired-preflights.json"
  }
  Write-Json ([pscustomobject]@{ Status = 'completed'; Trials = $results.Count }) "$out/batch-status.json"
} catch {
  Write-Json ([pscustomobject]@{ Status = 'failed'; Error = $_.Exception.Message }) "$out/batch-status.json"
  throw
} finally {
  Pop-Location
}
