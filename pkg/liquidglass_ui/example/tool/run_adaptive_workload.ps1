param(
  [Parameter(Mandatory = $true)][string]$ProfileBundle,
  [Parameter(Mandatory = $true)][string]$OutputDirectory,
  [ValidateSet('auto','high')][string]$FirstQuality = 'auto',
  [ValidateRange(90,3600)][int]$TimeoutSeconds = 240
)

# Run only a dedicated, previously built Windows Profile bundle. No build,
# rebuild, SDK invocation or mutation of the caller's bundle occurs here.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$source = (Resolve-Path -LiteralPath $ProfileBundle).Path.TrimEnd('\')
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$out = [IO.Path]::GetFullPath($out).TrimEnd('\')
if (Test-Path -LiteralPath $out) { throw "Use a new output directory: $out" }
if ($out.Equals($source, [StringComparison]::OrdinalIgnoreCase) -or
    $out.StartsWith($source + '\', [StringComparison]::OrdinalIgnoreCase)) {
  throw 'Output must be outside the input bundle.'
}
if (!(Test-Path -LiteralPath $source -PathType Container)) { throw 'Missing bundle directory.' }

function Write-Json($Value, [string]$Path) {
  ConvertTo-Json -InputObject $Value -Depth 12 | Set-Content -LiteralPath $Path -Encoding UTF8
}
function Get-Manifest([string]$Directory) {
  $root = Get-Item -LiteralPath $Directory -Force
  $items = @(Get-ChildItem -LiteralPath $Directory -Force -Recurse)
  if (($root.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
      @($items | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count) {
    throw "Reparse points are not supported in an immutable bundle: $Directory"
  }
  @($items | Where-Object { !$_.PSIsContainer } | Sort-Object FullName | ForEach-Object {
    [pscustomobject]@{
      Path = $_.FullName.Substring($Directory.Length + 1).Replace('\','/')
      Bytes = $_.Length
      SHA256 = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }
  })
}
function Assert-Manifest($Expected, $Actual, [string]$Label) {
  if ($Expected.Count -ne $Actual.Count) { throw "$Label file count changed." }
  for ($i = 0; $i -lt $Expected.Count; $i++) {
    if ($Expected[$i].Path -cne $Actual[$i].Path -or
        $Expected[$i].Bytes -ne $Actual[$i].Bytes -or
        $Expected[$i].SHA256 -cne $Actual[$i].SHA256) {
      throw "$Label changed: $($Expected[$i].Path)"
    }
  }
}
function Artifact([string]$Path) {
  $file = Get-Item -LiteralPath $Path
  if ($file.PSIsContainer) { throw "Expected a file: $Path" }
  [pscustomobject]@{
    Path = $file.FullName.Substring($out.Length + 1).Replace('\','/')
    Bytes = $file.Length
    SHA256 = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
  }
}

foreach ($required in @('liquidglass_ui_example.exe','flutter_windows.dll','data/app.so','data/icudtl.dat')) {
  if (!(Test-Path -LiteralPath (Join-Path $source $required) -PathType Leaf)) {
    throw "Missing Windows Profile artifact: $required"
  }
}
$sourceManifest = @(Get-Manifest $source)
if (!(Test-Path -LiteralPath (Join-Path $source 'data/flutter_assets/packages/liquidglass_ui/shaders') -PathType Container)) {
  throw 'Missing packaged liquidglass_ui shaders.'
}
New-Item -ItemType Directory -Path $out | Out-Null
$bundle = Join-Path $out 'profile-bundle'
$entries = @()
$status = 'failed'
$failure = $null
$finalManifestVerified = $false
$seconds = 30
$repetitions = 3
$first = $FirstQuality.ToLowerInvariant()
$other = if ($first -eq 'auto') { 'high' } else { 'auto' }
$exe = Join-Path $bundle 'liquidglass_ui_example.exe'
$config = [pscustomobject]@{
  Schema = 1
  Target = 'lib/adaptive_workload.dart'
  SourceBundle = $source
  Executable = $exe
  Repetitions = $repetitions
  SecondsPerStage = $seconds
  WarmupSeconds = 5
  FirstQuality = $first
  TimeoutSeconds = $TimeoutSeconds
  OpticalRankingEligible = $false
  BuildProvenance = 'caller-supplied dedicated Profile bundle; entrypoint checked by actual report contract'
}
try {
  Write-Json $config (Join-Path $out 'run-config.json')
  Write-Json $sourceManifest (Join-Path $out 'profile-bundle-hashes.json')
  Copy-Item -LiteralPath $source -Destination $bundle -Recurse -Force
  Assert-Manifest $sourceManifest @(Get-Manifest $bundle) 'Snapshot'
  for ($trial = 1; $trial -le $repetitions; $trial++) {
    # Odd pair count cannot make first-position counts exactly equal.
    # Alternate within the batch; reverse -FirstQuality for a second batch.
    $order = if ($trial % 2 -eq 1) { @($first,$other) } else { @($other,$first) }
    foreach ($quality in $order) {
      Assert-Manifest $sourceManifest @(Get-Manifest $bundle) 'Before trial'
      $name = "$quality-$trial.json"
      $path = Join-Path $out $name
      $entry = [pscustomobject]@{
        Trial = $trial; Quality = $quality; Report = $name
        Arguments = @($path,$quality,[string]$seconds)
        ProcessId = $null; ProcessExit = $null
        StartedUtc = $null; ExitedUtc = $null
        Status = 'launching'; Error = $null; Artifacts = @()
      }
      $entries += $entry
      Write-Json $entries (Join-Path $out 'index.json')
      $process = $null
      try {
        # The positional report path ends with .json, so quoting it is safe
        # even when the output directory contains spaces (Windows PS 5.1).
        $commandLine = ($entry.Arguments | ForEach-Object { '"' + $_ + '"' }) -join ' '
        $entry.StartedUtc = [DateTimeOffset]::UtcNow.ToString('o')
        Write-Host "Adaptive workload: $quality / pair $trial"
        $process = Start-Process -FilePath $exe -ArgumentList $commandLine -WorkingDirectory $bundle `
          -RedirectStandardOutput "$path.stdout.log" -RedirectStandardError "$path.stderr.log" -PassThru
        $null = $process.Handle
        $entry.ProcessId = $process.Id
        $timer = [Diagnostics.Stopwatch]::StartNew()
        while (!$process.WaitForExit(500)) {
          if ($timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
            $entry.Status = 'timeout'
            throw "Owned process timed out: $name"
          }
        }
        $entry.ExitedUtc = [DateTimeOffset]::UtcNow.ToString('o')
        $entry.ProcessExit = $process.ExitCode
        $report = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        if ($entry.ProcessExit -ne 0 -or $report.schema -ne 1 -or
            $report.profile -ne $true -or $report.status -cne 'completed' -or
            $report.pid -ne $entry.ProcessId -or $report.executable -ine $exe -or
            $report.quality -cne $quality -or $report.secondsPerStage -ne $seconds) {
          throw "Report does not match the owned adaptive Profile process: $name"
        }
        foreach ($stage in @('pressure','recovery')) {
          $cycles = @($report.cycles | Where-Object { $_.stage -ceq $stage })
          $frames = @($report.frameTimings | Where-Object { $_.callbackStage -ceq $stage })
          if (!$cycles.Count -or !$frames.Count -or
              $cycles[-1].elapsedUs -lt ($seconds * 1000000)) {
            throw "Missing or short $stage samples: $name"
          }
        }
        foreach ($suffix in @('fixed-before','initial','pressure','recovery','fixed-after')) {
          $png = "$path.$suffix.png"
          if (!(Test-Path -LiteralPath $png -PathType Leaf) -or (Get-Item -LiteralPath $png).Length -le 24) {
            throw "Missing capture: $png"
          }
        }
        $entry.Status = 'completed'
      } catch {
        if ($entry.Status -ne 'timeout') { $entry.Status = 'failed' }
        $entry.Error = $_.Exception.Message
        throw
      } finally {
        try {
          if ($null -ne $process) {
            try {
              if (!$process.HasExited) {
                $process.Kill()
                if (!$process.WaitForExit(5000)) { throw 'Owned process did not terminate.' }
              }
              $entry.ProcessExit = $process.ExitCode
              if (!$entry.ExitedUtc) { $entry.ExitedUtc = [DateTimeOffset]::UtcNow.ToString('o') }
            } finally { $process.Dispose() }
          }
        } finally {
          $entry.Artifacts = @(foreach ($file in @($path,"$path.stdout.log","$path.stderr.log",
              "$path.fixed-before.png","$path.initial.png","$path.pressure.png",
              "$path.recovery.png","$path.fixed-after.png")) {
            if (Test-Path -LiteralPath $file -PathType Leaf) { Artifact $file }
          })
          Write-Json $entries (Join-Path $out 'index.json')
        }
      }
      Assert-Manifest $sourceManifest @(Get-Manifest $bundle) 'After trial'
    }
  }
  Assert-Manifest $sourceManifest @(Get-Manifest $source) 'Input bundle at end'
  Assert-Manifest $sourceManifest @(Get-Manifest $bundle) 'Snapshot at end'
  $finalManifestVerified = $true
  $status = 'completed'
} catch {
  $failure = $_.Exception.Message
  throw
} finally {
  Write-Json ([pscustomobject]@{
    Status = $status; Trials = $entries.Count
    FinalManifestVerified = $finalManifestVerified; Error = $failure
  }) (Join-Path $out 'batch-status.json')
}
