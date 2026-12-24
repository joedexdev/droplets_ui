param(
  [Parameter(Mandatory = $true)][string]$OutputDirectory,
  [Parameter(Mandatory = $true)][string]$Browser,
  [ValidateSet('edge-isolated-1x','edge-isolated-2x','frost-isolated-1x')]
  [string]$Fixture = 'edge-isolated-1x',
  [ValidateSet('original','flutter')][string]$FirstRuntime = 'original',
  [ValidateSet('default','d3d11','gl','vulkan')][string]$Angle = 'default',
  [ValidateSet('static','animated')][string]$Motion = 'animated',
  [string]$ExpectedSourceIdentity,
  [string]$FlutterRoot,
  [string]$ReferenceRetained,
  [string]$ReferenceScroll,
  [switch]$Screen,
  [switch]$IsolatedD
)

# Execute only after the prime releases the shared native build/run lock.
# One fixture, retained/scroll animated cohorts or retained-only static;
# three independently launched pairs per cohort by default.
# An explicit short screen is diagnostic only. No timing ranking.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$example = Join-Path $root 'pkg/liquidglass_ui/example'
$buildExample = $example
$resolutionExample = $example
$resolutionInputHashes = @()
$resolutionIdentityHash = $null
$expectedFramework = 'fd84ba6db81a704a5cc59ea539c3ecc244c930b3'
$expectedEngine = '9cd60c2018612c4602571f959abc20236181c996'
$expectedDart = '3.14.4'
$stageHelper = Join-Path $root 'tool/reference_capture/prepare_flutter_docs.py'
$stageIdentity = $null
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
$cohorts = if ($Motion -ceq 'static') { @('retained') } else { @('retained','scroll') }
$expectedPhases = if ($Motion -ceq 'static') { '0' } else { '0,17,30,90' }
$quality = 'reference'
$pin = '54339a38f2c8df4fd52243ece1e813cc4eeeaa86'
$fragment = '481c4051eecc623b95cc6b5d89a220efed27587559e43257b416b92d4ab5c44a'
if ($env:OS -ne 'Windows_NT') { throw 'This runner requires Windows.' }
if (!($Fixture -cin @('edge-isolated-1x','edge-isolated-2x','frost-isolated-1x')) -or
    !($FirstRuntime -cin @('original','flutter')) -or
    !($Motion -cin @('static','animated'))) { throw 'Use exact case-sensitive option values.' }
if ($Screen -and $Motion -ceq 'static') { throw 'Static B01 requires three 30s trials after 5s warmup; Screen is animated only.' }
if ($ExpectedSourceIdentity -and !$IsolatedD) { throw 'ExpectedSourceIdentity requires IsolatedD.' }
if ($FlutterRoot -and !$IsolatedD) { throw 'FlutterRoot requires IsolatedD.' }
if (($ReferenceRetained -or $ReferenceScroll) -and ($Motion -cne 'animated' -or !$ReferenceRetained -or !$ReferenceScroll)) {
  throw 'Reuse requires both retained and scroll animated oracle directories.'
}
if (!(Test-Path -LiteralPath $browserExe -PathType Leaf)) { throw 'Chrome executable is missing.' }
if (Test-Path -LiteralPath $out) { throw "Use a new output directory: $out" }
# Keep evidence out of all inputs and normal shared build output.
if ($IsolatedD) {
  $drive = [IO.DriveInfo]::new('D:\')
  if ([IO.Path]::GetPathRoot($out) -ine 'D:\' -or $out -ieq 'D:\' -or
      !$drive.IsReady -or $drive.DriveFormat -ne 'NTFS' -or
      $drive.AvailableFreeSpace -lt 10GB) {
    throw 'IsolatedD requires a new directory on fixed NTFS D: with at least 10 GiB free.'
  }
  if ($drive.DriveType -ne [IO.DriveType]::Fixed) { throw 'D: must be a fixed drive.' }
  $out = $out.TrimEnd([char[]]@('\','/'))
  if ($out.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'IsolatedD output must be outside the live repository.'
  }
  # Do not redirect large files through a junction/symlink back to C:.
  $parent = Split-Path -Parent $out
  while ($parent) {
    if ((Test-Path -LiteralPath $parent) -and
        ((Get-Item -LiteralPath $parent -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
      throw "IsolatedD output ancestor is a reparse point: $parent"
    }
    $next = Split-Path -Parent $parent
    if ($next -eq $parent) { break }
    $parent = $next
  }
  $stageDirectory = "$out-stage"
  $tempDirectory = "$out-temp"
  foreach ($directory in @($stageDirectory,$tempDirectory)) {
    if (Test-Path -LiteralPath $directory) { throw "Use a fresh sibling directory: $directory" }
  }
} else {
  $allowed = @((Join-Path $root '.dart_tool'), (Join-Path $root 'reference/results'))
  if (!(@($allowed | Where-Object {
    $out.StartsWith($_ + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
  }).Count)) { throw 'Output must be a new subdirectory of .dart_tool or reference/results.' }
}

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
      "$root/reference/captures/manifest.json", $sourcePng
    )).FullName
    if (!$ExpectedSourceIdentity) {
      (Get-Item -LiteralPath @(
        "$root/pkg/liquidglass_ui/pubspec.yaml", "$example/pubspec.yaml", "$example/pubspec.lock",
        "$example/windows/CMakeLists.txt", "$example/windows/flutter/CMakeLists.txt"
      )).FullName
      (Get-ChildItem -LiteralPath @(
        "$root/pkg/liquidglass_ui/lib", "$root/pkg/liquidglass_ui/shaders", "$example/lib",
        "$example/shaders", "$example/windows/runner"
      ) -File -Recurse -Force).FullName
    }
    if ($resolutionExample -ieq $example) {
      (Get-Item -LiteralPath @(
        "$example/.dart_tool/package_config.json",
        "$example/windows/flutter/generated_plugins.cmake",
        "$example/windows/flutter/generated_plugin_registrant.cc",
        "$example/windows/flutter/generated_plugin_registrant.h"
      )).FullName
    }
    if ($Motion -ceq 'static') { $staticReferenceImages }
    (Get-ChildItem -LiteralPath $PSScriptRoot -File -Recurse -Force).FullName
    if ($IsolatedD) {
      $stageHelper
      if (!$ExpectedSourceIdentity) {
        foreach ($entry in $stageIdentity.files.PSObject.Properties) {
          (Get-Item -LiteralPath (Join-Path "$root/pkg/liquidglass_ui" $entry.Name)).FullName
        }
      }
    }
  )
}
function Assert-StageSource {
  if ((File-Hash "$stageDirectory/source-identity.json") -cne $stageIdentityHash -or
      (File-Hash "$out/staged-source-identity.json") -cne $stageIdentityHash) {
    throw 'Staging identity report changed.'
  }
  foreach ($entry in $stageIdentity.files.PSObject.Properties) {
    $staged = Join-Path $stageIdentity.staged $entry.Name
    $live = Join-Path $stageIdentity.source $entry.Name
    if ((File-Hash $staged) -cne $entry.Value -or (File-Hash $live) -cne $entry.Value) {
      throw "Authored staged/live source changed: $($entry.Name)"
    }
  }
  # Match the staging helper's authored directory allowlist. Detect newly
  # introduced files as well as modifications to the original inventory.
  foreach ($base in @($stageIdentity.source,$stageIdentity.staged)) {
    $directories = @('lib','shaders','example/lib','example/assets','example/shaders',
      'example/web','test','example/test','example/integration_test','example/windows/runner','example/tool')
    foreach ($directory in $directories) {
      $dir = Join-Path $base $directory
      if (!(Test-Path -LiteralPath $dir -PathType Container)) { continue }
      foreach ($file in (Get-ChildItem -LiteralPath $dir -File -Recurse -Force)) {
        $name = $file.FullName.Substring($base.Length+1).Replace('\','/')
        if ($null -eq $stageIdentity.files.PSObject.Properties[$name]) {
          throw "Authored source added during isolated run: $name"
        }
      }
    }
  }
}
function Get-ResolvedPackages([string]$ConfigPath, [string]$App) {
  $config = Read-Json $ConfigPath
  if ($config.configVersion -ne 2 -or !$config.packages) { throw 'Invalid package configuration.' }
  $baseUri = [uri](Resolve-Path -LiteralPath $ConfigPath).Path
  $appRoot = (Resolve-Path -LiteralPath $App).Path
  $packageRoot = Split-Path -Parent $appRoot
  $seen = @{}
  @($config.packages | Sort-Object name | ForEach-Object {
    if ($seen.ContainsKey($_.name)) { throw "Duplicate resolved package: $($_.name)" }
    $seen[$_.name] = $true
    $uri = [uri]::new($baseUri, [string]$_.rootUri)
    if (!$uri.IsFile) { throw "Non-file resolved package: $($_.name)" }
    $actual = (Resolve-Path -LiteralPath $uri.LocalPath).Path.TrimEnd([char[]]@('\','/'))
    $identity = switch -CaseSensitive ($_.name) {
      'liquidglass_ui' {
        if ($actual -ine $packageRoot) { throw 'liquidglass_ui resolves outside its source tree.' }
        '<local-package>'
      }
      'liquidglass_ui_example' {
        if ($actual -ine $appRoot) { throw 'Example resolves outside its source tree.' }
        '<local-example>'
      }
      default { $actual }
    }
    [pscustomobject]@{
      Name = $_.name; Root = $identity; PackageUri = $_.packageUri
      LanguageVersion = $_.languageVersion
    }
  })
  if (!$seen.ContainsKey('liquidglass_ui') -or !$seen.ContainsKey('liquidglass_ui_example')) {
    throw 'Missing local package configuration entries.'
  }
}
function Get-DependencyFiles($Packages) {
  # All files in resolved external package directories, including arbitrary
  # declared assets and native/hook inputs. No package installs or copies.
  foreach ($package in $Packages) {
    if ($package.Root -in @('<local-package>','<local-example>')) { continue }
    $base = $package.Root
    foreach ($file in @(Get-TreeManifest $base)) {
      [pscustomobject]@{ Package = $package.Name; Root = $base; Path = $file.Path
        Bytes = $file.Bytes; SHA256 = $file.SHA256 }
    }
  }
}
function Assert-StagedResolution {
  Assert-Same $resolvedPackages @(Get-ResolvedPackages "$buildExample/.dart_tool/package_config.json" $buildExample) 'Staged package resolution'
  if ((File-Hash "$buildExample/pubspec.lock") -cne $stageIdentity.originalExampleLock) {
    throw 'Staged example lock changed.'
  }
  $resolved = Read-Json "$buildExample/.dart_tool/package_config.json"
  foreach ($key in @('generator','generatorVersion','flutterRoot','flutterVersion','pubCache')) {
    if ($resolved.$key -cne $livePackageConfig.$key) { throw "Staged package config metadata mismatch: $key" }
  }
}
function Assert-PinnedSdk {
  if (!$IsolatedD) { return }
  $revision = (& git -C $sdkRoot rev-parse HEAD | Out-String).Trim()
  if ($LASTEXITCODE -ne 0 -or $revision -cne $expectedFramework) { throw "Pinned SDK framework mismatch: $revision" }
  foreach ($entry in @(
    @{file='bin/internal/engine.version';value=$expectedEngine},
    @{file='bin/cache/engine.stamp';value=$expectedEngine},
    @{file='bin/cache/engine-dart-sdk.stamp';value=$expectedEngine},
    @{file='bin/cache/dart-sdk/version';value=$expectedDart}
  )) {
    if ((Get-Content -LiteralPath (Join-Path $sdkRoot $entry.file) -Raw).Trim() -cne $entry.value) {
      throw "Pinned SDK stamp mismatch: $($entry.file)"
    }
  }
}
function Assert-ResolutionSource {
  if (!$ExpectedSourceIdentity) { return }
  if ((File-Hash $ExpectedSourceIdentity) -cne $resolutionIdentityHash -or
      (File-Hash "$out/expected-source-identity.json") -cne $resolutionIdentityHash) {
    throw 'Expected source identity changed.'
  }
  foreach ($entry in $expected.files.PSObject.Properties) {
    if ((File-Hash (Join-Path $expected.staged $entry.Name)) -cne $entry.Value) {
      throw "Expected frozen source changed: $($entry.Name)"
    }
  }
  Assert-Same $resolutionInputHashes @(Get-Manifest $resolutionExample $resolutionInputFiles) 'Frozen resolution inputs'
  Assert-Same $resolutionInputHashes @(Get-TreeManifest "$out/reference-resolution-inputs") 'Retained frozen resolution inputs'
}
function Get-IsolatedNativeToolPaths {
  $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
  $vsRoot = $null
  foreach ($workload in @('Microsoft.VisualStudio.Workload.NativeDesktop','Microsoft.VisualStudio.Workload.VCTools')) {
    $candidate = @(& $vswhere -latest -products '*' -version 16 -requires $workload Microsoft.VisualStudio.Component.VC.Tools.x86.x64 Microsoft.VisualStudio.Component.VC.CMake.Project -property installationPath)
    if ($LASTEXITCODE -ne 0) { throw 'Visual Studio discovery failed.' }
    if ($candidate.Count -eq 1) { $vsRoot = $candidate[0]; break }
  }
  if (!$vsRoot) { throw 'No supported stable Visual Studio C++ toolchain discovered.' }
  $msvc = Get-ChildItem -LiteralPath "$vsRoot/VC/Tools/MSVC" -Directory |
    Sort-Object { [version]$_.Name } | Select-Object -Last 1
  if (!$msvc) { throw 'No MSVC tool directory discovered.' }
  @($vswhere,
    "$vsRoot/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin/cmake.exe",
    "$vsRoot/MSBuild/Current/Bin/MSBuild.exe",
    "$($msvc.FullName)/bin/Hostx64/x64/cl.exe",
    "$($msvc.FullName)/bin/Hostx64/x64/link.exe",
    "$($msvc.FullName)/bin/Hostx64/x64/lib.exe")
}
function Assert-NativeBuildTools {
  # Read the actual configured compiler and CMake identities after the build.
  $cmakeRoot = Join-Path $buildExample 'build/windows/x64'
  $cmakeCache = Join-Path $cmakeRoot 'CMakeCache.txt'
  $compilerFiles = @(Get-ChildItem -LiteralPath "$cmakeRoot/CMakeFiles" -Recurse -File -Filter 'CMakeCXXCompiler.cmake')
  if ($compilerFiles.Count -ne 1) { throw 'Expected one configured native C++ compiler.' }
  $cacheText = Get-Content -LiteralPath $cmakeCache -Raw
  $compilerText = Get-Content -LiteralPath $compilerFiles[0].FullName -Raw
  $configured = @()
  foreach ($pattern in @('(?m)^CMAKE_COMMAND:INTERNAL=([^\r\n]+)','(?m)^CMAKE_LINKER:FILEPATH=([^\r\n]+)')) {
    $match = [regex]::Match($cacheText,$pattern)
    if (!$match.Success) { throw 'Missing configured native tool identity.' }
    $configured += (Resolve-Path -LiteralPath $match.Groups[1].Value).Path
  }
  foreach ($pattern in @('(?m)^set\(CMAKE_CXX_COMPILER "([^"]+)"\)','(?m)^set\(CMAKE_AR "([^"]+)"\)')) {
    $match = [regex]::Match($compilerText,$pattern)
    if (!$match.Success) { throw 'Missing configured compiler/archive tool identity.' }
    $configured += (Resolve-Path -LiteralPath $match.Groups[1].Value).Path
  }
  foreach ($tool in $configured) {
    if ($tool -notin $isolatedToolPaths) { throw "Configured build tool differs from pre-build custody: $tool" }
  }
  Write-Json $configured "$out/configured-native-tools.json"
  Copy-Item -LiteralPath $cmakeCache -Destination "$out/staged-CMakeCache.txt"
  Copy-Item -LiteralPath $compilerFiles[0].FullName -Destination "$out/staged-CMakeCXXCompiler.cmake"
}
function Assert-Custody {
  Assert-Same $inputHashes @(Get-Manifest $root (Get-InputFiles)) 'Benchmark input source'
  Assert-Same $inputHashes @(Get-TreeManifest $snapshot) 'Retained input snapshot'
  Assert-Same $bundleHashes @(Get-TreeManifest $bundle) 'Frozen profile bundle'
  Assert-Same $toolHashes @(Get-ExternalToolHashes) 'External executable'
  if ($IsolatedD) {
    Assert-PinnedSdk
    Assert-ResolutionSource
    Assert-StageSource
    Assert-StagedResolution
    Assert-Same $stagedGeneratedHashes @(Get-Manifest $buildExample $stagedGeneratedFiles) 'Staged generated resolution/runner inputs'
    Assert-Same $stagedGeneratedHashes @(Get-TreeManifest "$out/staged-generated-inputs") 'Retained staged generated inputs'
  }
  if ((File-Hash "$out/upstream-source.zip") -cne $upstreamArchiveHash) {
    throw 'Retained upstream source archive changed.'
  }
}
function Get-ExternalToolHashes {
  $paths = @($browserExe, $nodeExe, $pythonExe)
  if ($IsolatedD) { $paths += $isolatedToolPaths }
  @($paths | ForEach-Object {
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
function Get-P95($Values) {
  $sorted = @($Values | ForEach-Object { [double]$_ } | Sort-Object)
  if (!$sorted.Count) { return $null }
  $sorted[[int][math]::Ceiling(0.95 * $sorted.Count) - 1]
}
function Get-Dispersion($Values) {
  $sorted = @($Values | Where-Object { $null -ne $_ } | ForEach-Object { [double]$_ } | Sort-Object)
  if (!$sorted.Count) { return [ordered]@{ count = 0; values = @() } }
  $mid = [int][math]::Floor($sorted.Count / 2)
  $median = if ($sorted.Count % 2) { $sorted[$mid] }
    else { ($sorted[$mid - 1] + $sorted[$mid]) / 2 }
  [ordered]@{
    count = $sorted.Count; values = @($sorted)
    min = $sorted[0]; median = $median; max = $sorted[-1]
    range = $sorted[-1] - $sorted[0]
  }
}
function Get-TrialDispersion {
  foreach ($freshness in $cohorts) {
    foreach ($runtime in @('original','flutter')) {
      $runs = @($index | Where-Object { $_.freshness -ceq $freshness -and $_.runtime -ceq $runtime })
      $observations = @(foreach ($row in $runs) {
        if ($row.status -cne 'completed') { continue }
        $r = Read-Json $row.report
        if ($runtime -ceq 'original') {
          $q = $r.result
          [pscustomobject]@{
            pair = $row.pair; elapsedMs = $q.elapsedMs
            samples = @($q.samples).Count
            submitP95Ms = Get-P95 @($q.samples | ForEach-Object { $_.cycleSubmitMs })
            rssDeltaBytes = if ($Motion -ceq 'static') { $q.processRssEndBytes - $q.processRssStartBytes } else { $null }
          }
        } else {
          [pscustomobject]@{
            pair = $row.pair; elapsedMs = $r.elapsedUs / 1000
            samples = @($r.cycles).Count; frameTimingRows = @($r.frameTimingWindowRows).Count
            commitP95Us = $r.summary.cycleWallUs.p95
            rasterP95Us = $r.summary.frameTiming_rasterUs.p95
            rssDeltaBytes = $r.processRssEndBytes - $r.processRssStartBytes
          }
        }
      })
      $metrics = [ordered]@{}
      $names = if ($runtime -ceq 'original') { @('elapsedMs','samples','submitP95Ms','rssDeltaBytes') }
        else { @('elapsedMs','samples','frameTimingRows','commitP95Us','rasterP95Us','rssDeltaBytes') }
      foreach ($name in $names) {
        $metrics[$name] = Get-Dispersion @($observations | ForEach-Object { $_.$name })
      }
      [pscustomobject]@{
        runtime = $runtime; freshness = $freshness; motion = $Motion
        plannedTrials = $repetitions; completedTrials = $observations.Count
        failedTrials = @($runs | Where-Object { $_.status -cne 'completed' })
        observations = $observations; dispersion = $metrics
        scope = if ($runtime -ceq 'original') { 'WebGL/canvas submit; static RSS is owned Chrome root process only.' }
          else { 'Flutter framework commit and engine FrameTiming; native process RSS.' }
      }
    }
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
$staticReferenceImages = @()
if ($Motion -ceq 'static') {
  foreach ($kind in @('layer','composite')) {
    $path = Join-Path (Split-Path -Parent $retainedPath) $entry.$kind.file
    if ((File-Hash $path) -cne $entry.$kind.sha256) { throw "Retained phase-zero $kind hash mismatch." }
    $staticReferenceImages += $path
  }
}
if ((File-Hash $sourcePng) -cne $entry.source.sha256 -or
    (File-Hash "$root/tool/reference_capture/driver.js") -cne $retained.driverSha256 -or
    (File-Hash "$root/tool/reference_capture/fixtures.json") -cne $retained.fixtureFileSha256) {
  throw 'Retained source PNG or reference driver/fixture bytes differ from the manifest.'
}

New-Item -ItemType Directory -Path $out | Out-Null
$status = [ordered]@{
  status = 'running'; fixture = $Fixture; motion = $Motion; pixelGatePassed = $false
  timingRankingAllowed = $false; error = $null
}
$index = @()
$gates = @()
$oldNoLazyFetch = $env:GIT_NO_LAZY_FETCH
$oldGitPrompt = $env:GIT_TERMINAL_PROMPT
$oldTemp = $env:TEMP
$oldTmp = $env:TMP
$oldPubCache = $env:PUB_CACHE
$env:GIT_NO_LAZY_FETCH = '1'
$env:GIT_TERMINAL_PROMPT = '0'
try {
  $flutterCommand = 'flutter'
  if ($IsolatedD) {
    New-Item -ItemType Directory -Path $tempDirectory | Out-Null
    $env:TEMP = $tempDirectory
    $env:TMP = $tempDirectory
    if ($ExpectedSourceIdentity) {
      $ExpectedSourceIdentity = (Resolve-Path -LiteralPath $ExpectedSourceIdentity).Path
      $resolutionIdentityHash = File-Hash $ExpectedSourceIdentity
      $expected = Read-Json $ExpectedSourceIdentity
      $frozenRoot = (Resolve-Path -LiteralPath $expected.staged).Path
      if ($expected.pin -cne $pin -or $expected.includesValidation -ne $true -or
          $expected.sourceCount -ne @($expected.files.PSObject.Properties).Count -or
          $frozenRoot -ine (Join-Path (Split-Path -Parent $ExpectedSourceIdentity) 'liquidglass_ui') -or
          [IO.Path]::GetPathRoot($frozenRoot) -ine 'D:\') {
        throw 'Expected an immutable validation snapshot on D:.'
      }
      $resolutionExample = Join-Path $frozenRoot 'example'
      $resolutionInputFiles = @(
        "$resolutionExample/.dart_tool/package_config.json",
        "$resolutionExample/windows/flutter/generated_plugins.cmake",
        "$resolutionExample/windows/flutter/generated_plugin_registrant.cc",
        "$resolutionExample/windows/flutter/generated_plugin_registrant.h"
      )
      $resolutionInputHashes = @(Get-Manifest $resolutionExample $resolutionInputFiles)
      foreach ($member in $resolutionInputHashes) {
        $dest = Join-Path "$out/reference-resolution-inputs" $member.Path
        New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $resolutionExample $member.Path) -Destination $dest
      }
      Copy-Item -LiteralPath $ExpectedSourceIdentity -Destination "$out/expected-source-identity.json"
      Assert-ResolutionSource
      Write-Json $resolutionInputHashes "$out/reference-resolution-input-hashes.json"
    }
    $livePackageConfig = Read-Json "$resolutionExample/.dart_tool/package_config.json"
    $resolvedPackages = @(Get-ResolvedPackages "$resolutionExample/.dart_tool/package_config.json" $resolutionExample)
    $sdkUri = [uri]$livePackageConfig.flutterRoot
    $cacheUri = [uri]$livePackageConfig.pubCache
    if (!$sdkUri.IsFile -or !$cacheUri.IsFile) { throw 'Live configuration lacks local SDK/Pub cache identity.' }
    $sdkRoot = (Resolve-Path -LiteralPath $sdkUri.LocalPath).Path
    $env:PUB_CACHE = (Resolve-Path -LiteralPath $cacheUri.LocalPath).Path
    if ($FlutterRoot -and (Resolve-Path -LiteralPath $FlutterRoot).Path -ine $sdkRoot) {
      throw 'Explicit FlutterRoot differs from the resolved SDK.'
    }
    $flutterCommand = (Resolve-Path -LiteralPath (Join-Path $sdkRoot 'bin/flutter.bat')).Path
    Assert-PinnedSdk
    $gitExe = (Get-Command git.exe -CommandType Application | Select-Object -First 1).Source
    $isolatedToolPaths = @(
      $gitExe, $flutterCommand,
      "$sdkRoot/bin/cache/dart-sdk/bin/dart.exe",
      "$sdkRoot/bin/cache/flutter_tools.snapshot",
      "$sdkRoot/bin/cache/artifacts/engine/windows-x64-profile/gen_snapshot.exe",
      "$sdkRoot/bin/cache/artifacts/engine/windows-x64-profile/flutter_windows.dll",
      "$sdkRoot/bin/cache/artifacts/engine/windows-x64/impellerc.exe"
    )
    $isolatedToolPaths += @(Get-IsolatedNativeToolPaths)
    $isolatedToolPaths = @($isolatedToolPaths | ForEach-Object { (Resolve-Path -LiteralPath $_).Path })
    $toolHashes = @(Get-ExternalToolHashes)
    $stageHelperHash = File-Hash $stageHelper
    $stageArgs=@('-B',$stageHelper,'--out',$stageDirectory,'--validation')
    if ($ExpectedSourceIdentity) { $stageArgs+=@('--from-identity',$ExpectedSourceIdentity) }
    $p = Invoke-Owned $pythonExe $stageArgs $root "$out/stage" 180
    Assert-Exit $p 'Exact source staging'
    if ((File-Hash $stageHelper) -cne $stageHelperHash) { throw 'Staging helper changed during execution.' }
    Assert-Same $toolHashes @(Get-ExternalToolHashes) 'Staging tools'
    $stageIdentity = Read-Json "$stageDirectory/source-identity.json"
    $stageIdentityHash = File-Hash "$stageDirectory/source-identity.json"
    if ($ExpectedSourceIdentity) {
      if ($expected.pin -cne $pin -or $expected.sourceDigest -cne $stageIdentity.sourceDigest -or
          $expected.sourceCount -ne $stageIdentity.sourceCount -or
          $stageIdentity.copiedFromIdentitySha256 -cne $resolutionIdentityHash) { throw 'Copied source differs from requested frozen source.' }
      foreach ($member in $expected.files.PSObject.Properties) {
        $actual = $stageIdentity.files.PSObject.Properties[$member.Name]
        if ($null -eq $actual -or $actual.Value -cne $member.Value) { throw "Frozen source member differs: $($member.Name)" }
      }
      Assert-ResolutionSource
    }
    $stagePackage = Join-Path $stageDirectory 'liquidglass_ui'
    $buildExample = Join-Path $stagePackage 'example'
    $expectedStageSource=if($ExpectedSourceIdentity){$frozenRoot}else{Split-Path -Parent $example}
    if ($stageIdentity.includesValidation -ne $true -or $stageIdentity.pin -cne $pin -or
        $stageIdentity.source -ine $expectedStageSource -or
        $stageIdentity.staged -ine $stagePackage -or
        $stageIdentity.sourceCount -ne @($stageIdentity.files.PSObject.Properties).Count -or
        $stageIdentity.originalExampleLock -cne (File-Hash "$resolutionExample/pubspec.lock")) {
      throw 'Stage source identity does not match the requested source/pin.'
    }
    $stageHead = (& $gitExe -C $root rev-parse HEAD)
    if ($LASTEXITCODE -ne 0 -or (!$ExpectedSourceIdentity -and $stageIdentity.mainHead -cne $stageHead) -or
        ($ExpectedSourceIdentity -and $stageIdentity.mainHead -cne $expected.mainHead)) { throw 'Staged repository HEAD mismatch.' }
    Copy-Item -LiteralPath "$stageDirectory/source-identity.json" -Destination "$out/staged-source-identity.json"
    Assert-StageSource
    $stagedInitial = @(Get-TreeManifest $stagePackage)
    if ($stagedInitial.Count -ne $stageIdentity.sourceCount) { throw 'Staged tree contains unexpected files.' }
    foreach ($file in $stagedInitial) {
      $name = $file.Path.Replace('\','/')
      $property = $stageIdentity.files.PSObject.Properties[$name]
      if ($null -eq $property -or $file.SHA256 -cne $property.Value) { throw "Unexpected staged file: $name" }
    }
    Write-Json $resolvedPackages "$out/resolved-package-roots.json"
    $dependencyHashes = @(Get-DependencyFiles $resolvedPackages)
    if (!$dependencyHashes.Count) { throw 'No external dependency input files found.' }
    Write-Json $dependencyHashes "$out/resolved-dependency-hashes.json"
  }
  $inputHashes = @(Get-Manifest $root (Get-InputFiles))
  if ($IsolatedD) {
    Assert-Same $toolHashes @(Get-ExternalToolHashes) 'Pre-build tools'
  } else { $toolHashes = @(Get-ExternalToolHashes) }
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
  & $flutterCommand --version --machine | Set-Content -LiteralPath "$out/flutter-version.json" -Encoding UTF8
  if ($LASTEXITCODE -ne 0) { throw 'Cannot record Flutter SDK.' }
  if ($IsolatedD) {
    $version = Read-Json "$out/flutter-version.json"
    if ($version.frameworkVersion -cne '3.50.4' -or $version.frameworkRevision -cne $expectedFramework -or
        $version.engineRevision -cne $expectedEngine -or $version.dartSdkVersion -cne $expectedDart -or
        $version.flutterRoot -ine $sdkRoot) { throw 'Machine version differs from pinned SDK.' }
    Assert-PinnedSdk
  }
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
    isolatedD = [bool]$IsolatedD; buildExample = $buildExample
    resolutionExample = $resolutionExample; flutterRoot = $sdkRoot
    stagedSourceDirectory = $stageDirectory; tempDirectory = $tempDirectory
    freshness = @($cohorts); firstRuntime = $FirstRuntime; motion = $Motion
    browser = $browserExe; buildTarget = 'lib/competitive_fixture_benchmark.dart'
    buildMode = 'profile'; queryEnabled = $false
    diagnosticsEnabled = ($Motion -ceq 'static')
    scope = if ($Motion -ceq 'static') { 'Phase-zero retained explicit source; measured idle work and distinct process RSS scopes.' }
      else { 'Synthetic shadow-free explicit source; hardware original phase zero and software moving oracle. Not full app or identical timing semantics.' }
  }) "$out/run-config.json"

  # Do not overwrite the preceding shared Profile bundle without preserving
  # all its bytes. The new measured copy is isolated from subsequent builds.
  $buildBundle = Join-Path $buildExample 'build/windows/x64/runner/Profile'
  if ($IsolatedD -and (Test-Path -LiteralPath $buildBundle)) {
    throw 'Unexpected previous staged build bundle.'
  }
  if (Test-Path -LiteralPath $buildBundle -PathType Container) {
    $priorHashes = @(Copy-VerifiedTree $buildBundle (Join-Path $out 'previous-profile-bundle'))
    Write-Json $priorHashes "$out/previous-profile-bundle-hashes.json"
  }
  Push-Location $buildExample
  try {
    # Native stderr is useful build evidence on Windows PowerShell 5.1.
    $savedPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
      if ($IsolatedD) {
        Assert-PinnedSdk
        # Never resolve the live project or relax a lock/repair the cache.
        & $flutterCommand pub get --offline --enforce-lockfile 2>&1 |
          Tee-Object -FilePath "$out/offline-pub.log"
        $pubExit = $LASTEXITCODE
        if ($pubExit -ne 0) { throw "Offline lock-enforced pub failed: $pubExit" }
        Assert-StageSource
        Assert-StagedResolution
        Assert-Same $dependencyHashes @(Get-DependencyFiles $resolvedPackages) 'Resolved dependencies after offline pub'
        Assert-Same $toolHashes @(Get-ExternalToolHashes) 'Build tools after offline pub'
        Assert-PinnedSdk
      }
      $buildArgs = @('build','windows','--profile','--no-pub','--target','lib/competitive_fixture_benchmark.dart')
      if ($Motion -ceq 'static') { $buildArgs += '--dart-define=LIQUID_PROFILE_DIAGNOSTICS=true' }
      & $flutterCommand @buildArgs 2>&1 |
        Tee-Object -FilePath "$out/build.log"
      $buildExit = $LASTEXITCODE
    } finally { $ErrorActionPreference = $savedPreference }
    if ($buildExit -ne 0) { throw "Flutter profile build failed: $buildExit" }
  } finally { Pop-Location }
  Assert-Same $inputHashes @(Get-Manifest $root (Get-InputFiles)) 'Build source'
  if ($IsolatedD) {
    Assert-PinnedSdk
    Assert-ResolutionSource
    Assert-StageSource
    Assert-StagedResolution
    Assert-Same $dependencyHashes @(Get-DependencyFiles $resolvedPackages) 'Resolved dependency bytes through build'
    Assert-Same $toolHashes @(Get-ExternalToolHashes) 'Build tools through build'
    Assert-NativeBuildTools
    $stagedGeneratedFiles = @(
      "$buildExample/.dart_tool/package_config.json",
      "$buildExample/windows/flutter/generated_plugins.cmake",
      "$buildExample/windows/flutter/generated_plugin_registrant.cc",
      "$buildExample/windows/flutter/generated_plugin_registrant.h",
      "$buildExample/windows/flutter/ephemeral/generated_config.cmake"
    )
    if (Test-Path -LiteralPath "$buildExample/.flutter-plugins-dependencies" -PathType Leaf) {
      $stagedGeneratedFiles += "$buildExample/.flutter-plugins-dependencies"
    }
    foreach ($name in @('generated_plugins.cmake','generated_plugin_registrant.cc','generated_plugin_registrant.h')) {
      if ((File-Hash "$buildExample/windows/flutter/$name") -cne (File-Hash "$resolutionExample/windows/flutter/$name")) {
        throw "Generated native plugin input differs from live resolution: $name"
      }
    }
    $stagedGeneratedHashes = @(Get-Manifest $buildExample $stagedGeneratedFiles)
    $generatedSnapshot = Join-Path $out 'staged-generated-inputs'
    foreach ($file in $stagedGeneratedHashes) {
      $dest = Join-Path $generatedSnapshot $file.Path
      New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force | Out-Null
      Copy-Item -LiteralPath (Join-Path $buildExample $file.Path) -Destination $dest
    }
    Assert-Same $stagedGeneratedHashes @(Get-TreeManifest $generatedSnapshot) 'Staged generated input snapshot'
    Write-Json $stagedGeneratedHashes "$out/staged-generated-input-hashes.json"
  }
  $bundle = Join-Path $out 'profile-bundle'
  $bundleHashes = @(Copy-VerifiedTree $buildBundle $bundle)
  Write-Json $bundleHashes "$out/profile-bundle-hashes.json"
  $flutterExe = Join-Path $bundle 'liquidglass_ui_example.exe'
  foreach ($required in @($flutterExe, "$bundle/flutter_windows.dll", "$bundle/data/app.so",
      "$bundle/data/icudtl.dat")) {
    if (!(Test-Path -LiteralPath $required -PathType Leaf) -or (Get-Item -LiteralPath $required).Length -le 0) {
      throw "Incomplete profile bundle: $required"
    }
  }
  if (!(@(Get-ChildItem -LiteralPath "$bundle/data/flutter_assets/packages/liquidglass_ui/shaders" -File -Filter '*.frag').Count)) {
    throw 'No installed package shader assets.'
  }
  Assert-Custody
  $manifestSnapshot = Join-Path $snapshot 'reference/captures/manifest.json'
  $referenceDirs = @{}
  foreach ($freshness in $cohorts) {
    $refDir = Join-Path $out "reference-$freshness"
    Assert-Custody
    if ($Motion -ceq 'static') {
      # Reuse exact retained phase-zero source/layer/composite bytes from
      # the verified input snapshot; no moving browser capture is necessary.
      New-Item -ItemType Directory -Path $refDir | Out-Null
      $cap = $entry.PSObject.Copy()
      $cap | Add-Member -NotePropertyName motionPhase -NotePropertyValue 0
      $cap | Add-Member -NotePropertyName sourceShiftLogical -NotePropertyValue 0
      foreach ($kind in @('source','layer','composite')) {
        $file = $cap.$kind.file
        Copy-Item -LiteralPath (Join-Path (Split-Path -Parent $manifestSnapshot) $file) -Destination (Join-Path $refDir $file)
        if ((File-Hash (Join-Path $refDir $file)) -cne $cap.$kind.sha256) {
          throw "Static phase-zero reference custody failed: $kind"
        }
      }
      Write-Json ([ordered]@{
        status = 'completed'; fixture = $Fixture; freshness = 'retained'
        motion = 'static'; phases = @(0); captures = @($cap)
        upstream = $retained.upstream; driverSha256 = $retained.driverSha256
        fixtureFileSha256 = $retained.fixtureFileSha256
        retainedManifestSha256 = File-Hash $manifestSnapshot
        environment = $retained.environment
        scope = 'Retained exact phase-zero reference, copied without pixel modification.'
      }) "$refDir/manifest.json"
    } elseif ($ReferenceRetained -and $ReferenceScroll) {
      $existing = if ($freshness -ceq 'retained') { $ReferenceRetained } else { $ReferenceScroll }
      $existing = (Resolve-Path -LiteralPath $existing).Path
      Copy-VerifiedTree $existing $refDir | Out-Null
    } else {
    $p = Invoke-Owned $nodeExe @("$PSScriptRoot/capture_fixture_phases.mjs",
      '--fixture', $Fixture, '--freshness', $freshness, '--browser', $browserExe,
      '--out', $refDir) $root "$out/reference-$freshness" 150
    Assert-Exit $p "Moving reference $freshness"
    }
    $r = Read-Json "$refDir/manifest.json"
    Assert-Pin $r.upstream
    if ($r.status -cne 'completed' -or $r.fixture -cne $Fixture -or
        $r.freshness -cne $freshness -or ($r.phases -join ',') -cne $expectedPhases -or
        (@($r.captures | ForEach-Object { $_.motionPhase }) -join ',') -cne $expectedPhases -or
        $r.driverSha256 -cne $retained.driverSha256 -or
        $r.fixtureFileSha256 -cne $retained.fixtureFileSha256 -or
        ($Motion -ceq 'animated' -and $r.launcherSha256 -cne (File-Hash "$PSScriptRoot/capture_fixture_phases.mjs")) -or
        ($Motion -ceq 'static' -and $r.retainedManifestSha256 -cne (File-Hash $manifestSnapshot))) {
      throw 'Moving reference report mismatch.'
    }
    foreach ($capture in $r.captures) {
      foreach ($kind in @('source','layer','composite')) {
        $artifact = $capture.$kind
        if (!$artifact.file -or [IO.Path]::GetFileName($artifact.file) -cne $artifact.file -or
            (File-Hash (Join-Path $refDir $artifact.file)) -cne $artifact.sha256) {
          throw "Oracle artifact identity mismatch: $freshness/$($capture.motionPhase)/$kind"
        }
      }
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
    for ($cohort = 0; $cohort -lt @($cohorts).Count; $cohort++) {
      $freshness = @($cohorts)[$cohort]
      $pair = "$freshness-$($trial + 1)"
      # Alternate both within a repetition and across successive trials.
      $order = if (($trial + $cohort) % 2 -eq 0) { @($FirstRuntime,$other) } else { @($other,$FirstRuntime) }
      $originalDir = Join-Path $out "$pair-original"
      $flutterDir = Join-Path $out "$pair-flutter"
      foreach ($runtime in $order) {
        Assert-Custody
        $log = Join-Path $out "$pair-$runtime"
        $row = [pscustomobject]@{
          pair = $pair; runtime = $runtime; freshness = $freshness; motion = $Motion
          repetition = $trial + 1; position = [array]::IndexOf($order, $runtime) + 1
          status = 'launching'; pid = $null; exitCode = $null; error = $null
          report = "$log/report.json"
        }
        $index += $row
        Write-Json $index "$out/index.json"
        try {
          if ($runtime -ceq 'original') {
            $p = Invoke-Owned $nodeExe @("$PSScriptRoot/run_original.mjs", '--hardware', '--angle', $Angle,
              '--fixture', $Fixture, '--freshness', $freshness, '--motion', $Motion, '--warmup', "$warmup",
              '--seconds', "$seconds", '--timeout', '155', '--browser', $browserExe,
              '--out', $originalDir) $root $log 175
          } else {
            $p = Invoke-Owned $flutterExe @("--fixture-manifest=$manifestSnapshot",
              "--fixture-output=$flutterDir", "--fixture-fixture=$Fixture",
              "--fixture-freshness=$freshness", "--fixture-quality=$quality",
              "--fixture-motion=$Motion",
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
                $c.fixture.id -cne $Fixture -or $c.freshness -cne $freshness -or $c.motion -cne $Motion -or
                $c.seconds -ne $seconds -or $c.warmup -ne $warmup -or
                $q.status -cne 'completed' -or $q.fixture -cne $Fixture -or
                $q.freshness -cne $freshness -or $q.motion -cne $Motion -or $q.dpr -ne $dpr -or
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
            if ($Motion -ceq 'static') {
              if (@($q.samples).Count -ne 0 -or $q.staticIdle.zeroWorkPassed -ne $true) {
                throw 'Original static workload performed unexpected work.'
              }
            } else { Assert-PhaseSequence $q.samples 'Original samples' }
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
                $r.freshness -cne $freshness -or $r.motion -cne $Motion -or $r.quality -cne $quality -or
                $r.measurementSeconds -ne $seconds -or $r.warmupSeconds -ne $warmup -or
                $r.dpr -ne $dpr -or $r.width -ne $entry.width -or $r.height -ne $entry.height -or
                $r.elapsedUs -lt 1000000 * $seconds -or
                ($Motion -ceq 'animated' -and @($r.frameTimingWindowRows).Count -lt 1) -or $r.upstreamShadow -ne 0 -or
                (@($r.preflightPhases | ForEach-Object { $_.phase }) -join ',') -cne $expectedPhases) {
              throw 'Flutter report does not match the owned profile trial.'
            }
            if ($Motion -ceq 'static') {
              if (@($r.cycles).Count -ne 0 -or $r.staticIdle.zeroWorkPassed -ne $true) {
                throw 'Flutter static workload performed unexpected work.'
              }
            } else { Assert-PhaseSequence $r.cycles 'Flutter cycles' }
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
        '--motion', $Motion, '--out', $comparison) $root "$out/$pair-comparison" 180
      if (!(Test-Path -LiteralPath $comparison -PathType Leaf)) { throw 'Comparator failed without a report.' }
      $gate = Read-Json $comparison
      if ($gate.fixture -cne $Fixture -or $gate.freshness -cne $freshness -or
          $gate.dpr -ne $dpr -or $gate.quality -cne $quality -or $gate.motion -cne $Motion -or
          (@($gate.phases | ForEach-Object { $_.phase }) -join ',') -cne $expectedPhases -or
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
  foreach ($freshness in $cohorts) {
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
  $expectedPairs = @($cohorts).Count * $repetitions
  $expectedOriginalFirst = if ($Motion -ceq 'animated') { $repetitions }
    elseif ($FirstRuntime -ceq 'original') { [math]::Ceiling($repetitions / 2) }
    else { [math]::Floor($repetitions / 2) }
  if ($index.Count -ne 2 * $expectedPairs -or $gates.Count -ne $expectedPairs -or
      @($index | Where-Object { $_.runtime -ceq 'original' -and $_.position -eq 1 }).Count -ne $expectedOriginalFirst) {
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
    Write-Json @(Get-TrialDispersion) "$out/dispersion.json"
    Write-Json $status "$out/batch-status.json"
    # Final inventory includes logs, failed/partial artifacts and metadata;
    # the inventory cannot include its own hash.
    Write-Json @(Get-TreeManifest $out) "$out/evidence-hashes.json"
  } finally {
    $env:GIT_NO_LAZY_FETCH = $oldNoLazyFetch
    $env:GIT_TERMINAL_PROMPT = $oldGitPrompt
    if ($IsolatedD) {
      $env:TEMP = $oldTemp
      $env:TMP = $oldTmp
      $env:PUB_CACHE = $oldPubCache
    }
  }
}
