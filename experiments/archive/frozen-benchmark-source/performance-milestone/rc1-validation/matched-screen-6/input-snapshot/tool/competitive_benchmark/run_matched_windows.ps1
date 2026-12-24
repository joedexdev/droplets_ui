param(
  [Parameter(Mandatory = $true)][string]$OutputDirectory,
  [Parameter(Mandatory = $true)][string]$Browser,
  [ValidateSet('edge-isolated-1x','edge-isolated-2x','frost-isolated-1x')]
  [string]$Fixture = 'edge-isolated-1x',
  [ValidateSet('original','flutter')][string]$FirstRuntime = 'original',
  [ValidateSet('default','d3d11','gl','vulkan')][string]$Angle = 'default',
  [switch]$Screen
)

# Execute only after the prime releases the shared native build/run lock.
# One fixture, both freshness cohorts, three pairs each by default.
# An explicit short screen is diagnostic only. No timing ranking.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$example = Join-Path $root 'pkg/liquid_ui/example'
$browserExe = (Resolve-Path -LiteralPath $Browser).Path
$nodeExe = (Get-Command node.exe -CommandType Application | Select-Object -First 1).Source
$pythonExe = (Get-Command python.exe -CommandType Application | Select-Object -First 1).Source
$out = if ([IO.Path]::IsPathRooted($OutputDirectory)) {
  [IO.Path]::GetFullPath($OutputDirectory)
} else {
  [IO.Path]::GetFullPath((Join-Path (Get-Location).Path $OutputDirectory))
}
$seconds = if ($Screen) { 5 } else { 30 }
$warmup = if ($Screen) { 2 } else { 5 }
$repetitions = if ($Screen) { 1 } else { 3 }
$quality = 'reference'
$pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86'
$fragment = '481c4051eecc623b95cc6b5d89a220efed27587559e43257b416b92d4ab5c44a'
if ($env:OS -ne 'Windows_NT') { throw 'This runner requires Windows.' }
if (!($Fixture -cin @('edge-isolated-1x','edge-isolated-2x','frost-isolated-1x')) -or
    !($FirstRuntime -cin @('original','flutter'))) { throw 'Use exact case-sensitive option values.' }
if (!(Test-Path -LiteralPath $browserExe -PathType Leaf)) { throw 'Chrome executable is missing.' }
if (Test-Path -LiteralPath $out) { throw "Use a new output directory: $out" }
# Keep evidence out of all inputs and normal shared build output.
$allowed = @((Join-Path $root '.dart_tool'), (Join-Path $root 'reference/results'))
if (!(@($allowed | Where-Object {
  $out.StartsWith($_ + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
}).Count)) { throw 'Output must be a new subdirectory of .dart_tool or reference/results.' }

function Write-Json($Value, [string]$Path) {
  ConvertTo-Json -InputObject $Value -Depth 50 | Set-Content -LiteralPath $Path -Encoding UTF8
}
function Read-Json([string]$Path) {
  # Windows PowerShell 5.1 emits JSON arrays as a single pipeline object.
  # Explicitly enumerate rows to match the in-memory manifest shape.
  $parsed = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
  if ($parsed -is [array]) {
    foreach ($row in $parsed) { $row }
  } else { $parsed }
}
function File-Hash([string]$Path) {
  (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
}
function Get-Manifest([string]$Base, [string[]]$Files) {
  @($Files | Sort-Object -Unique | ForEach-Object {
    $file = Get-Item -LiteralPath $_
    if ($file.PSIsContainer -or !$file.FullName.StartsWith(
        $Base + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
      throw "Invalid manifest member: $_"
    }
    [pscustomobject]@{
      Path = $file.FullName.Substring($Base.Length + 1)
      Bytes = $file.Length
      SHA256 = File-Hash $file.FullName
    }
  })
}
function Get-TreeManifest([string]$Directory) {
  Get-Manifest $Directory @((Get-ChildItem -LiteralPath $Directory -File -Recurse -Force).FullName)
}
function Assert-Same($Expected, $Actual, [string]$Label) {
  if ((ConvertTo-Json -InputObject @($Expected) -Compress -Depth 50) -cne
      (ConvertTo-Json -InputObject @($Actual) -Compress -Depth 50)) {
    throw "$Label changed."
  }
}
function Copy-VerifiedTree([string]$Source, [string]$Destination) {
  if (Test-Path -LiteralPath $Destination) { throw "Destination exists: $Destination" }
  $before = @(Get-TreeManifest $Source)
  if (!$before.Count) { throw "Empty source tree: $Source" }
  Copy-Item -LiteralPath $Source -Destination $Destination -Recurse -Force
  Assert-Same $before @(Get-TreeManifest $Destination) 'Copied tree'
  Assert-Same $before @(Get-TreeManifest $Source) 'Source tree during copy'
  $before
}
function Get-InputFiles {
  # Actual local benchmark source, portable library and shaders, native
  # runner, package resolution, driver and pinned reference inputs.
  @(
    (Get-Item -LiteralPath @(
      "$root/PRD.md", "$root/shaders/optics.glsl", "$root/tool/generate_shaders.dart",
      "$root/tool/reference_capture/driver.js", "$root/tool/reference_capture/fixtures.json",
      "$root/reference/captures/manifest.json", $sourcePng,
      "$root/pkg/liquid_ui/pubspec.yaml", "$example/pubspec.yaml", "$example/pubspec.lock",
      "$example/.dart_tool/package_config.json", "$example/windows/CMakeLists.txt",
      "$example/windows/flutter/CMakeLists.txt",
      "$example/windows/flutter/generated_plugins.cmake",
      "$example/windows/flutter/generated_plugin_registrant.cc",
      "$example/windows/flutter/generated_plugin_registrant.h"
    )).FullName
    (Get-ChildItem -LiteralPath @(
      "$root/pkg/liquid_ui/lib", "$root/pkg/liquid_ui/shaders", "$example/lib",
      "$example/shaders", "$example/windows/runner", $PSScriptRoot
    ) -File -Recurse -Force).FullName
  )
}
function Assert-Custody {
  Assert-Same $inputHashes @(Get-Manifest $root (Get-InputFiles)) 'Benchmark input source'
  Assert-Same $inputHashes @(Get-TreeManifest $snapshot) 'Retained input snapshot'
  Assert-Same $bundleHashes @(Get-TreeManifest $bundle) 'Frozen profile bundle'
  Assert-Same $toolHashes @(Get-ExternalToolHashes) 'External executable'
  if ((File-Hash "$out/upstream-source.zip") -cne $upstreamArchiveHash) {
    throw 'Retained upstream source archive changed.'
  }
}
function Get-ExternalToolHashes {
  @($browserExe, $nodeExe, $pythonExe | ForEach-Object {
    [pscustomobject]@{ Path = $_; Bytes = (Get-Item -LiteralPath $_).Length; SHA256 = File-Hash $_ }
  })
}
function Assert-Pin($Upstream) {
  foreach ($key in @('commit','sourceSha256','vertexSha256','fragmentSha256')) {
    if ($Upstream.$key -cne $retained.upstream.$key) { throw "Upstream pin mismatch: $key" }
  }
}
function Assert-PhaseSequence($Rows, [string]$Label) {
  if (@($Rows).Count -eq 0) { throw "No samples: $Label" }
  $expected = 0
  foreach ($row in $Rows) {
    if ($row.phase -ne $expected) { throw "Nonsequential phase: $Label" }
    $expected++
  }
}
function Invoke-Owned([string]$Exe, [string[]]$Arguments, [string]$Working,
    [string]$LogPrefix, [int]$TimeoutSeconds, [switch]$Visible) {
  # PS 5.1 Start-Process joins ArgumentList; all arguments end in a
  # non-backslash character. Reject quotes rather than synthesize escaping.
  foreach ($arg in $Arguments) {
    if ($arg.Contains('"') -or $arg.EndsWith('\')) { throw "Unsupported argument quoting: $arg" }
  }
  $commandLine = ($Arguments | ForEach-Object { '"' + $_ + '"' }) -join ' '
  $record = [ordered]@{
    executable = $Exe; arguments = $Arguments; workingDirectory = $Working
    startedUtc = [DateTime]::UtcNow.ToString('o'); timeoutSeconds = $TimeoutSeconds
    pid = $null; exitCode = $null; status = 'launching'; error = $null
  }
  $process = $null
  try {
    $launch = @{
      FilePath = $Exe; ArgumentList = $commandLine; WorkingDirectory = $Working
      RedirectStandardOutput = "$LogPrefix.stdout.log"
      RedirectStandardError = "$LogPrefix.stderr.log"; PassThru = $true
    }
    if (!$Visible) { $launch.WindowStyle = 'Hidden' }
    $process = Start-Process @launch
    $null = $process.Handle
    $record.pid = $process.Id
    if (!$process.WaitForExit($TimeoutSeconds * 1000)) {
      $record.status = 'timeout'
      throw "Owned process timeout: $LogPrefix"
    }
    $record.exitCode = $process.ExitCode
    $record.status = if ($record.exitCode -eq 0) { 'exited' } else { 'nonzeroExit' }
  } catch {
    $record.error = $_.Exception.Message
    if ($record.status -ne 'timeout') { $record.status = 'failed' }
    throw
  } finally {
    try {
      if ($null -ne $process) {
        if (!$process.HasExited) {
          # Only the process tree rooted at the PID we launched. The Node
          # runner normally performs its own Chrome cleanup before exiting.
          & taskkill.exe /PID $process.Id /T /F | Out-Null
          if (!$process.WaitForExit(5000)) { throw 'Owned process did not exit after timeout cleanup.' }
        }
        $record.exitCode = $process.ExitCode
      }
    } finally {
      if ($null -ne $process) { $process.Dispose() }
      $record.completedUtc = [DateTime]::UtcNow.ToString('o')
      Write-Json $record "$LogPrefix.process.json"
    }
  }
  [pscustomobject]$record
}
function Assert-Exit($Process, [string]$Label) {
  if ($Process.status -cne 'exited' -or $Process.exitCode -ne 0) {
    throw "$Label exited unsuccessfully; inspect process logs."
  }
}

$retainedPath = Join-Path $root 'reference/captures/manifest.json'
$retained = Read-Json $retainedPath
if ($retained.upstream.commit -cne $pin -or $retained.upstream.fragmentSha256 -cne $fragment) {
  throw 'Unexpected retained reference pin.'
}
$entry = @($retained.captures | Where-Object { $_.id -ceq $Fixture })
if ($entry.Count -ne 1 -or @($entry[0].layers).Count -ne 1 -or $entry[0].phase -ne 0 -or
    $entry[0].layers[0].values.uShadow -ne 0) { throw 'Fixture is not a shadow-free single phase-zero lens.' }
$entry = $entry[0]
$dpr = [int]$entry.dpr
if ($dpr -notin @(1,2) -or $entry.width -ne 320 * $dpr -or $entry.height -ne 224 * $dpr) {
  throw 'Unexpected reference viewport.'
}
$sourcePng = Join-Path (Split-Path -Parent $retainedPath) $entry.source.file
if ((File-Hash $sourcePng) -cne $entry.source.sha256 -or
    (File-Hash "$root/tool/reference_capture/driver.js") -cne $retained.driverSha256 -or
    (File-Hash "$root/tool/reference_capture/fixtures.json") -cne $retained.fixtureFileSha256) {
  throw 'Retained source PNG or reference driver/fixture bytes differ from the manifest.'
}

New-Item -ItemType Directory -Path $out | Out-Null
$status = [ordered]@{
  status = 'running'; fixture = $Fixture; pixelGatePassed = $false
  timingRankingAllowed = $false; error = $null
}
$index = @()
$gates = @()
$oldNoLazyFetch = $env:GIT_NO_LAZY_FETCH
$oldGitPrompt = $env:GIT_TERMINAL_PROMPT
$env:GIT_NO_LAZY_FETCH = '1'
$env:GIT_TERMINAL_PROMPT = '0'
try {
  $inputHashes = @(Get-Manifest $root (Get-InputFiles))
  $toolHashes = @(Get-ExternalToolHashes)
  Write-Json $inputHashes "$out/input-hashes.json"
  Write-Json $toolHashes "$out/external-tool-hashes.json"
  # Retain exact local bytes, including untracked/dirty measured source.
  $snapshot = Join-Path $out 'input-snapshot'
  New-Item -ItemType Directory -Path $snapshot | Out-Null
  foreach ($file in $inputHashes) {
    $dest = Join-Path $snapshot $file.Path
    New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $root $file.Path) -Destination $dest
  }
  Assert-Same $inputHashes @(Get-TreeManifest $snapshot) 'Input snapshot'
  # Local Git archive preserves exact pinned upstream source bytes. Override
  # Windows checkout line-ending conversion, then verify the archived hash.
  & git -C "$root/.research/original" -c core.autocrlf=false archive --format=zip "--output=$out/upstream-source.zip" $pin src/components/liquid-glass/engine.ts
  if ($LASTEXITCODE -ne 0) { throw 'Could not archive the locally available upstream source.' }
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $zip = [IO.Compression.ZipFile]::OpenRead("$out/upstream-source.zip")
  try {
    $member = $zip.GetEntry('src/components/liquid-glass/engine.ts')
    if ($null -eq $member) { throw 'Archived upstream source missing.' }
    $stream = $member.Open()
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
      $digest = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '').ToLowerInvariant()
      if ($digest -cne $retained.upstream.sourceSha256) { throw 'Archived upstream source hash mismatch.' }
    } finally { $sha.Dispose(); $stream.Dispose() }
  } finally { $zip.Dispose() }
  $upstreamArchiveHash = File-Hash "$out/upstream-source.zip"
  Write-Json ([ordered]@{ commit = $pin; sourceSha256 = $digest; archiveSha256 = $upstreamArchiveHash }) "$out/upstream-custody.json"
  & git -C $root rev-parse HEAD | Set-Content -LiteralPath "$out/git-head.txt"
  if ($LASTEXITCODE -ne 0) { throw 'Cannot record repository HEAD.' }
  & git -C $root status --short | Set-Content -LiteralPath "$out/git-status.txt"
  if ($LASTEXITCODE -ne 0) { throw 'Cannot record repository status.' }
  & flutter --version --machine | Set-Content -LiteralPath "$out/flutter-version.json" -Encoding UTF8
  if ($LASTEXITCODE -ne 0) { throw 'Cannot record Flutter SDK.' }
  & $nodeExe --version | Set-Content -LiteralPath "$out/node-version.txt"
  if ($LASTEXITCODE -ne 0) { throw 'Cannot record Node version.' }
  & $pythonExe --version | Set-Content -LiteralPath "$out/python-version.txt"
  if ($LASTEXITCODE -ne 0) { throw 'Cannot record Python version.' }
  Write-Json @(Get-CimInstance Win32_VideoController | Select-Object Name, DriverVersion, AdapterRAM, CurrentHorizontalResolution, CurrentVerticalResolution, CurrentRefreshRate) "$out/video.json"
  Write-Json @(Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors) "$out/cpu.json"
  Write-Json @(Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, TotalVisibleMemorySize) "$out/os.json"
  & powercfg.exe /getactivescheme | Set-Content -LiteralPath "$out/power-before.txt"
  if ($LASTEXITCODE -ne 0) { throw 'Cannot record active power scheme.' }
  $powerBefore = Get-Content -LiteralPath "$out/power-before.txt" -Raw
  Write-Json ([ordered]@{
    fixture = $Fixture; dpr = $dpr; quality = $quality
    seconds = $seconds; warmup = $warmup; repetitions = $repetitions
    screenOnly = [bool]$Screen; angle = $Angle
    freshness = @('retained','scroll'); firstRuntime = $FirstRuntime
    browser = $browserExe; buildTarget = 'lib/competitive_fixture_benchmark.dart'
    buildMode = 'profile'; queryEnabled = $false
    scope = 'Synthetic shadow-free explicit source; hardware original phase zero and software moving oracle. Not full app or identical timing semantics.'
  }) "$out/run-config.json"

  # Do not overwrite the preceding shared Profile bundle without preserving
  # all its bytes. The new measured copy is isolated from subsequent builds.
  $buildBundle = Join-Path $example 'build/windows/x64/runner/Profile'
  if (Test-Path -LiteralPath $buildBundle -PathType Container) {
    $priorHashes = @(Copy-VerifiedTree $buildBundle (Join-Path $out 'previous-profile-bundle'))
    Write-Json $priorHashes "$out/previous-profile-bundle-hashes.json"
  }
  Push-Location $example
  try {
    # Native stderr is useful build evidence on Windows PowerShell 5.1.
    $savedPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
      & flutter build windows --profile --no-pub --target lib/competitive_fixture_benchmark.dart 2>&1 |
        Tee-Object -FilePath "$out/build.log"
      $buildExit = $LASTEXITCODE
    } finally { $ErrorActionPreference = $savedPreference }
    if ($buildExit -ne 0) { throw "Flutter profile build failed: $buildExit" }
  } finally { Pop-Location }
  Assert-Same $inputHashes @(Get-Manifest $root (Get-InputFiles)) 'Build source'
  $bundle = Join-Path $out 'profile-bundle'
  $bundleHashes = @(Copy-VerifiedTree $buildBundle $bundle)
  Write-Json $bundleHashes "$out/profile-bundle-hashes.json"
  $flutterExe = Join-Path $bundle 'liquid_ui_example.exe'
  foreach ($required in @($flutterExe, "$bundle/flutter_windows.dll", "$bundle/data/app.so",
      "$bundle/data/icudtl.dat")) {
    if (!(Test-Path -LiteralPath $required -PathType Leaf) -or (Get-Item -LiteralPath $required).Length -le 0) {
      throw "Incomplete profile bundle: $required"
    }
  }
  if (!(@(Get-ChildItem -LiteralPath "$bundle/data/flutter_assets/packages/liquid_ui/shaders" -File -Filter '*.frag').Count)) {
    throw 'No installed package shader assets.'
  }
  Assert-Custody
  $manifestSnapshot = Join-Path $snapshot 'reference/captures/manifest.json'
  $referenceDirs = @{}
  foreach ($freshness in @('retained','scroll')) {
    $refDir = Join-Path $out "reference-$freshness"
    Assert-Custody
    $p = Invoke-Owned $nodeExe @("$PSScriptRoot/capture_fixture_phases.mjs",
      '--fixture', $Fixture, '--freshness', $freshness, '--browser', $browserExe,
      '--out', $refDir) $root "$out/reference-$freshness" 150
    Assert-Exit $p "Moving reference $freshness"
    $r = Read-Json "$refDir/manifest.json"
    Assert-Pin $r.upstream
    if ($r.status -cne 'completed' -or $r.fixture -cne $Fixture -or
        $r.freshness -cne $freshness -or ($r.phases -join ',') -cne '0,17,30,90' -or
        (@($r.captures | ForEach-Object { $_.motionPhase }) -join ',') -cne '0,17,30,90' -or
        $r.driverSha256 -cne $retained.driverSha256 -or
        $r.fixtureFileSha256 -cne $retained.fixtureFileSha256 -or
        $r.launcherSha256 -cne (File-Hash "$PSScriptRoot/capture_fixture_phases.mjs")) {
      throw 'Moving reference report mismatch.'
    }
    $referenceDirs[$freshness] = $refDir
    Write-Json @(Get-TreeManifest $refDir) "$out/reference-$freshness-hashes.json"
    Assert-Custody
  }

  $other = if ($FirstRuntime -ceq 'original') { 'flutter' } else { 'original' }
  $originalRenderer = $null
  $originalUserAgent = $null
  $flutterWindow = $null
  $flutterRefresh = $null
  $flutterSdk = $null
  for ($trial = 0; $trial -lt $repetitions; $trial++) {
    for ($cohort = 0; $cohort -lt 2; $cohort++) {
      $freshness = @('retained','scroll')[$cohort]
      $pair = "$freshness-$($trial + 1)"
      # Alternate both within a repetition and across successive trials.
      $order = if (($trial + $cohort) % 2 -eq 0) { @($FirstRuntime,$other) } else { @($other,$FirstRuntime) }
      $originalDir = Join-Path $out "$pair-original"
      $flutterDir = Join-Path $out "$pair-flutter"
      foreach ($runtime in $order) {
        Assert-Custody
        $log = Join-Path $out "$pair-$runtime"
        $row = [pscustomobject]@{
          pair = $pair; runtime = $runtime; freshness = $freshness
          repetition = $trial + 1; position = [array]::IndexOf($order, $runtime) + 1
          status = 'launching'; pid = $null; exitCode = $null; error = $null
          report = "$log/report.json"
        }
        $index += $row
        Write-Json $index "$out/index.json"
        try {
          if ($runtime -ceq 'original') {
            $p = Invoke-Owned $nodeExe @("$PSScriptRoot/run_original.mjs", '--hardware', '--angle', $Angle,
              '--fixture', $Fixture, '--freshness', $freshness, '--warmup', "$warmup",
              '--seconds', "$seconds", '--timeout', '155', '--browser', $browserExe,
              '--out', $originalDir) $root $log 175
          } else {
            $p = Invoke-Owned $flutterExe @("--fixture-manifest=$manifestSnapshot",
              "--fixture-output=$flutterDir", "--fixture-fixture=$Fixture",
              "--fixture-freshness=$freshness", "--fixture-quality=$quality",
              "--fixture-warmup=$warmup", "--fixture-seconds=$seconds") $bundle $log 155 -Visible
          }
          $row.pid = $p.pid
          $row.exitCode = $p.exitCode
          Assert-Exit $p "$pair $runtime"
          $r = Read-Json $row.report
          Assert-Pin $r.upstream
          if ($r.status -cne 'completed' -or !$r.completedUtc) { throw 'Incomplete runtime report.' }
          if ($runtime -ceq 'original') {
            $c = $r.configuration
            $q = $r.result
            if ($c.hardware -ne $true -or $c.queries -ne $false -or $c.angle -cne $Angle -or
                $c.fixture.id -cne $Fixture -or $c.freshness -cne $freshness -or
                $c.seconds -ne $seconds -or $c.warmup -ne $warmup -or
                $q.status -cne 'completed' -or $q.fixture -cne $Fixture -or
                $q.freshness -cne $freshness -or $q.dpr -ne $dpr -or
                $q.width -ne $entry.width -or $q.height -ne $entry.height -or
                $q.elapsedMs -lt 1000 * $seconds -or $q.measurementMs -ne 1000 * $seconds -or
                $q.warmupMs -ne 1000 * $warmup -or
                $q.environment.actualDevicePixelRatio -ne $dpr -or
                !$q.environment.renderer -or $q.environment.renderer -match 'swiftshader|software|llvmpipe|warp|basic render' -or
                $q.environment.timerQueryEnabled -ne $false -or
                $r.referenceDriverSha256 -cne $retained.driverSha256 -or
                $r.fixtureFileSha256 -cne $retained.fixtureFileSha256 -or
                $r.trialSha256 -cne (File-Hash "$PSScriptRoot/original_trial.js") -or
                $r.launcherSha256 -cne (File-Hash "$PSScriptRoot/run_original.mjs")) {
              throw 'Original report does not match the requested hardware trial.'
            }
            Assert-PhaseSequence $q.samples 'Original samples'
            foreach ($kind in @('source','composite','layer')) {
              $image = $q.preflight.$kind
              if ($image.file -cne "$kind.png" -or (File-Hash (Join-Path $originalDir $image.file)) -cne $image.sha256) {
                throw "Original preflight custody failed: $kind"
              }
            }
            if ($null -eq $originalRenderer) {
              $originalRenderer = $q.environment.renderer
              $originalUserAgent = $q.environment.userAgent
            } elseif ($originalRenderer -cne $q.environment.renderer -or $originalUserAgent -cne $q.environment.userAgent) {
              throw 'Original renderer/browser identity changed across trials.'
            }
          } else {
            if ($r.schema -ne 1 -or $r.profile -ne $true -or $r.pid -ne $p.pid -or
                $r.executable -ine $flutterExe -or $r.fixture -cne $Fixture -or
                $r.freshness -cne $freshness -or $r.quality -cne $quality -or
                $r.measurementSeconds -ne $seconds -or $r.warmupSeconds -ne $warmup -or
                $r.dpr -ne $dpr -or $r.width -ne $entry.width -or $r.height -ne $entry.height -or
                $r.elapsedUs -lt 1000000 * $seconds -or
                @($r.frameTimingWindowRows).Count -lt 1 -or $r.upstreamShadow -ne 0 -or
                (@($r.preflightPhases | ForEach-Object { $_.phase }) -join ',') -cne '0,17,30,90') {
              throw 'Flutter report does not match the owned profile trial.'
            }
            Assert-PhaseSequence $r.cycles 'Flutter cycles'
            foreach ($cycle in $r.cycles) {
              $shift = if ($freshness -ceq 'scroll') { ($cycle.phase * 2) % 320 } else { 0 }
              if ($cycle.wrapLogical -ne $shift) { throw 'Flutter source freshness sequence mismatch.' }
            }
            foreach ($pre in $r.preflightPhases) {
              if ($pre.passed -ne $true) { throw 'Flutter preflight failed.' }
              foreach ($kind in @('source','composite','layer')) {
                if (!(Test-Path -LiteralPath "$flutterDir/phase-$($pre.phase)-$kind.png" -PathType Leaf)) {
                  throw 'Missing actual Flutter preflight image.'
                }
              }
            }
            $window = $r.windowPhysical -join ','
            if ($null -eq $flutterWindow) {
              $flutterWindow = $window; $flutterRefresh = $r.refreshHz; $flutterSdk = $r.sdk
            } elseif ($flutterWindow -cne $window -or $flutterRefresh -ne $r.refreshHz -or $flutterSdk -cne $r.sdk) {
              throw 'Flutter display or runtime identity changed across trials.'
            }
          }
          Write-Json @(Get-TreeManifest $log) "$log.artifact-hashes.json"
          Assert-Custody
          $row.status = 'completed'
        } catch {
          $row.status = 'failed'; $row.error = $_.Exception.Message
          throw
        } finally { Write-Json $index "$out/index.json" }
      }
      # Compare all four Flutter phases against the pinned software oracle,
      # and the actual timed hardware original phase zero against that oracle.
      $refDir = $referenceDirs[$freshness]
      Assert-Same @(Read-Json "$out/reference-$freshness-hashes.json") @(Get-TreeManifest $refDir) 'Moving reference custody'
      foreach ($dir in @($originalDir,$flutterDir)) {
        Assert-Same @(Read-Json "$dir.artifact-hashes.json") @(Get-TreeManifest $dir) 'Timed trial custody'
      }
      $comparison = Join-Path $out "$pair-comparison.json"
      $p = Invoke-Owned $pythonExe @('-B', "$PSScriptRoot/compare_fixture_phases.py",
        '--flutter', $flutterDir, '--reference', $refDir, '--original', $originalDir,
        '--out', $comparison) $root "$out/$pair-comparison" 180
      if (!(Test-Path -LiteralPath $comparison -PathType Leaf)) { throw 'Comparator failed without a report.' }
      $gate = Read-Json $comparison
      if ($gate.fixture -cne $Fixture -or $gate.freshness -cne $freshness -or
          $gate.dpr -ne $dpr -or $gate.quality -cne $quality -or
          (@($gate.phases | ForEach-Object { $_.phase }) -join ',') -cne '0,17,30,90' -or
          $null -eq $gate.originalTimedPhaseZero -or $gate.originalTimedPhaseZero.hardwareRequested -ne $true) {
        throw 'Comparator output identity mismatch.'
      }
      $passed = $p.exitCode -eq 0 -and $gate.passed -eq $true -and
        $gate.originalTimedPhaseZero.passedPhaseZeroGate -eq $true -and
        @($gate.phases | Where-Object { $_.passedInteriorAndSilhouetteGate -ne $true }).Count -eq 0
      if (!$passed -and !($p.exitCode -eq 1 -and $gate.passed -eq $false)) {
        throw 'Comparator exit and gate report disagree.'
      }
      $gates += [pscustomobject]@{
        pair = $pair; order = $order; passed = $passed
        comparatorExit = $p.exitCode; report = $comparison; sha256 = File-Hash $comparison
        fullFrameEquivalent = $gate.fullFrameEquivalent
      }
      Write-Json $gates "$out/pixel-gates.json"
      Assert-Custody
      # A reported optical mismatch is retained, not retuned. Finish the
      # predetermined order to avoid selecting only successful pairs.
    }
  }
  Assert-Custody
  Assert-Same $inputHashes @(Get-TreeManifest $snapshot) 'Retained input snapshot'
  foreach ($freshness in @('retained','scroll')) {
    Assert-Same @(Read-Json "$out/reference-$freshness-hashes.json") @(Get-TreeManifest $referenceDirs[$freshness]) 'Retained moving reference'
  }
  foreach ($row in $index) {
    $dir = Split-Path -Parent $row.report
    Assert-Same @(Read-Json "$dir.artifact-hashes.json") @(Get-TreeManifest $dir) 'Retained timed artifacts'
  }
  foreach ($gate in $gates) {
    if ((File-Hash $gate.report) -cne $gate.sha256) { throw 'Retained comparison report changed.' }
  }
  & powercfg.exe /getactivescheme | Set-Content -LiteralPath "$out/power-after.txt"
  if ($LASTEXITCODE -ne 0 -or (Get-Content -LiteralPath "$out/power-after.txt" -Raw) -cne $powerBefore) {
    throw 'Active power scheme changed or could not be rechecked.'
  }
  if ($index.Count -ne 4 * $repetitions -or $gates.Count -ne 2 * $repetitions -or
      @($index | Where-Object { $_.runtime -ceq 'original' -and $_.position -eq 1 }).Count -ne $repetitions) {
    throw 'Incomplete or unbalanced matched batch.'
  }
  $status.pixelGatePassed = @($gates | Where-Object { !$_.passed }).Count -eq 0
  if (!$status.pixelGatePassed) {
    $status.status = 'pixelGateFailed'
    throw 'At least one optical comparator failed. Raw timings retained; no ranking.'
  }
  $status.status = 'completedPixelGates'
  # Even passing comparisons are necessary, not sufficient. No ratios,
  # winners, presentation FPS, or cross-runtime GPU-time ranking emitted.
} catch {
  if ($status.status -ne 'pixelGateFailed') { $status.status = 'failed' }
  $status.error = $_.Exception.Message
  throw
} finally {
  $status.trials = $index.Count
  $status.comparisons = $gates.Count
  $status.completedUtc = [DateTime]::UtcNow.ToString('o')
  try {
    Write-Json $status "$out/batch-status.json"
    # Final inventory includes logs, failed/partial artifacts and metadata;
    # the inventory cannot include its own hash.
    Write-Json @(Get-TreeManifest $out) "$out/evidence-hashes.json"
  } finally {
    $env:GIT_NO_LAZY_FETCH = $oldNoLazyFetch
    $env:GIT_TERMINAL_PROMPT = $oldGitPrompt
  }
}
