[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$StageRoot,
  [Parameter(Mandatory=$true)][string]$FlutterRoot,
  [Parameter(Mandatory=$true)][string]$PubCache
)

$ErrorActionPreference = 'Stop'

function Get-CheckedPath([string]$Path) {
  if ($Path -notmatch '^[A-Za-z]:[\\/]') { throw "Absolute local drive path required: $Path" }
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
  $prefix = $Parent.TrimEnd('\') + '\'
  return $Child.Equals($Parent, [StringComparison]::OrdinalIgnoreCase) -or
    $Child.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)
}

function Get-Sha([string]$Path) {
  return (Get-FileHash -LiteralPath (Get-CheckedPath $Path) -Algorithm SHA256).Hash.ToLowerInvariant()
}

$stage = Get-CheckedPath $StageRoot
$sdk = Get-CheckedPath $FlutterRoot
$cache = Get-CheckedPath $PubCache
if ([IO.Path]::GetPathRoot($stage) -ine 'D:\' -or $stage -ieq 'D:\' -or
    $sdk -ieq [IO.Path]::GetPathRoot($sdk)) {
  throw 'Explicit isolated D: stage and non-root pinned Flutter SDK required.'
}
foreach ($other in @($sdk, $cache)) {
  if ((Test-Within $stage $other) -or (Test-Within $other $stage)) {
    throw "Stage overlaps SDK/cache: $other"
  }
}
$markerPath = Get-CheckedPath (Join-Path $stage '.gpu-native-stage.json')
$marker = Get-Content -LiteralPath $markerPath -Raw | ConvertFrom-Json
if ($marker.schema -ne 1 -or $marker.purpose -cne 'optional-gpu-native-writable-stage' -or
    $marker.stageRoot -ine $stage) {
  throw 'Not an explicitly created writable GPU native stage.'
}
$example = Get-CheckedPath (Join-Path $stage 'pkg/droplets_ui_gpu/example')
if ((Get-CheckedPath (Join-Path $example 'tool/prepare_windows.ps1')) -ine
    (Get-CheckedPath $PSCommandPath)) {
  throw 'Invoke the staged preparation script, not a live or historical copy.'
}
$markerSha = Get-Sha $markerPath
$flutter = Get-CheckedPath (Join-Path $sdk 'bin/flutter.bat')
$dart = Get-CheckedPath (Join-Path $sdk 'bin/cache/dart-sdk/bin/dart.exe')
$framework = 'fd84ba6db81a704a5cc59ea539c3ecc244c930b3'
$engine = '9cd60c2018612c4602571f959abc20236181c996'
$stamps = [ordered]@{
  'bin/internal/engine.version' = $engine
  'bin/cache/engine.stamp' = $engine
  'bin/cache/engine-dart-sdk.stamp' = $engine
  'bin/cache/dart-sdk/version' = '3.14.4'
}
$sdkFiles = @('bin/flutter.bat', 'bin/cache/dart-sdk/bin/dart.exe',
  'bin/cache/flutter_tools.snapshot') + @($stamps.Keys)

function Get-SdkIdentity {
  $head = & git -C $sdk rev-parse HEAD
  if ($LASTEXITCODE -ne 0 -or ([string]$head).Trim() -cne $framework) {
    throw "Unexpected SDK framework HEAD: $head"
  }
  foreach ($name in $stamps.Keys) {
    $stamp = Get-Content -LiteralPath (Get-CheckedPath (Join-Path $sdk $name)) -Raw
    if ($stamp.Trim() -cne $stamps[$name]) { throw "Unexpected SDK stamp: $name" }
  }
  $hashes = [ordered]@{}
  foreach ($name in $sdkFiles) { $hashes[$name] = Get-Sha (Join-Path $sdk $name) }
  return (ConvertTo-Json -InputObject $hashes -Compress)
}

function Assert-StageInputs {
  if ((Get-Sha $markerPath) -cne $markerSha) { throw 'Native stage marker changed.' }
  foreach ($item in $marker.files.PSObject.Properties) {
    $relative = $item.Name
    # The baseline includes iOS icons with @2x and @3x scale suffixes.
    if ($relative -notmatch '^[A-Za-z0-9_. @/-]+$' -or
        $relative.StartsWith('/') -or ($relative.Split('/') -contains '..')) {
      throw "Unsafe stage manifest path: $relative"
    }
    $path = Get-CheckedPath (Join-Path $stage $relative)
    if (!(Test-Within $path $stage) -or (Get-Sha $path) -cne $item.Value) {
      throw "Authored stage input changed: $relative"
    }
  }
  foreach ($name in @('pkg/droplets_ui/pubspec.lock', 'pkg/droplets_ui_gpu/pubspec.lock',
      'pkg/droplets_ui_gpu/example/pubspec.lock')) {
    if (!$marker.files.PSObject.Properties[$name]) { throw "Missing frozen lock identity: $name" }
  }
}

function Assert-Sdk {
  if ((Get-SdkIdentity) -cne $sdkBefore) { throw 'Selected SDK bytes changed.' }
}

function Invoke-PinnedFlutter([string[]]$Arguments) {
  Assert-Sdk
  Assert-StageInputs
  try {
    & $flutter @Arguments
    $code = $LASTEXITCODE
  } finally {
    Assert-Sdk
    Assert-StageInputs
  }
  if ($code -ne 0) { throw "Pinned Flutter command failed ($code): $Arguments" }
}

function Assert-Resolution {
  $configPath = Get-CheckedPath (Join-Path $example '.dart_tool/package_config.json')
  $config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
  if ($config.configVersion -ne 2 -or $config.flutterVersion -cne '3.50.4' -or
      $config.generatorVersion -cne '3.14.4' -or
      (Get-CheckedPath ([Uri]$config.flutterRoot).LocalPath) -ine $sdk -or
      (Get-CheckedPath ([Uri]$config.pubCache).LocalPath) -ine $cache) {
    throw 'Resolved package configuration does not use the selected SDK/cache.'
  }
  $roots = [ordered]@{
    flutter = 'packages/flutter'
    flutter_driver = 'packages/flutter_driver'
    flutter_gpu = 'bin/cache/pkg/flutter_gpu'
    flutter_test = 'packages/flutter_test'
    fuchsia_remote_debug_protocol = 'packages/fuchsia_remote_debug_protocol'
    integration_test = 'packages/integration_test'
    sky_engine = 'bin/cache/pkg/sky_engine'
  }
  # Older snapshots pulled in flutter_localizations through droplets_ui.
  if (Select-String -LiteralPath (Join-Path $example 'pubspec.lock') -CaseSensitive -Quiet -Pattern '^  flutter_localizations:$') {
    $roots['flutter_localizations'] = 'packages/flutter_localizations'
  }
  $expected = [ordered]@{}
  foreach ($name in $roots.Keys) { $expected[$name] = Join-Path $sdk $roots[$name] }
  $expected['droplets_ui'] = Join-Path $stage 'pkg/droplets_ui'
  $expected['droplets_ui_gpu'] = Join-Path $stage 'pkg/droplets_ui_gpu'
  $expected['droplets_ui_gpu_example'] = $example
  foreach ($name in $expected.Keys) {
    $entries = @($config.packages | Where-Object { $_.name -ceq $name })
    if ($entries.Count -ne 1) { throw "Missing/duplicate resolved package: $name" }
    $entry = $entries[0]
    $uri = [Uri]::new([Uri]$configPath, [string]$entry.rootUri)
    if (!$uri.IsFile -or $entry.packageUri -cne 'lib/' -or
        (Get-CheckedPath $uri.LocalPath) -ine (Get-CheckedPath $expected[$name])) {
      throw "Wrong actual package root: $name"
    }
  }
}

$oldPath = $env:PATH
$oldRoot = $env:FLUTTER_ROOT
$oldCache = $env:PUB_CACHE
$oldAnalytics = $env:FLUTTER_SUPPRESS_ANALYTICS
$oldCI = $env:CI
$oldTemp = $env:TEMP
$oldTmp = $env:TMP
Push-Location $example
try {
  $env:PATH = (Join-Path $sdk 'bin') + ';' +
    (Join-Path $sdk 'bin/cache/dart-sdk/bin') + ';' + $oldPath
  $env:FLUTTER_ROOT = $sdk
  $env:PUB_CACHE = $cache
  $env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
  $env:CI = 'true'
  $env:TEMP = Get-CheckedPath (Join-Path $stage 'native-temp')
  $env:TMP = $env:TEMP
  Assert-StageInputs
  $sdkBefore = Get-SdkIdentity
  $versionText = & $flutter --version --machine | Out-String
  if ($LASTEXITCODE -ne 0) { throw 'Pinned Flutter machine version failed.' }
  $version = $versionText | ConvertFrom-Json
  if ($version.frameworkVersion -cne '3.50.4' -or $version.dartSdkVersion -cne '3.14.4' -or
      $version.frameworkRevision -cne $framework -or $version.engineRevision -cne $engine -or
      (Get-CheckedPath $version.flutterRoot) -ine $sdk) {
    throw 'Actual Flutter machine identity differs from selected pin.'
  }
  # dart --version normally writes stderr; Windows PowerShell 5.1 can turn
  # redirected native stderr into a terminating error under Stop.
  try {
    $ErrorActionPreference = 'Continue'
    $dartVersion = (& $dart --version 2>&1 | Out-String)
    $dartExit = $LASTEXITCODE
  } finally { $ErrorActionPreference = 'Stop' }
  if ($dartExit -ne 0 -or $dartVersion -notmatch 'Dart SDK version:\s+3\.14\.4\s+\(') {
    throw "Actual Dart executable version differs from pin: $dartVersion"
  }
  Assert-Sdk
  Assert-StageInputs
  $windows = Join-Path $example 'windows'
  $main = Join-Path $windows 'runner/main.cpp'
  if (!(Test-Path -LiteralPath $main -PathType Leaf)) {
    if (Test-Path -LiteralPath $windows) { throw 'Partial Windows runner; use a fresh native stage.' }
    # Generate a separate template inside the writable stage, then take
    # only its Windows runner. Flutter create must never rewrite the
    # authored example pubspec, README or other tracked input files.
    $template = Join-Path $env:TEMP 'gpu-windows-runner-template'
    if (Test-Path -LiteralPath $template) { throw 'Template output exists; use a fresh native stage.' }
    Invoke-PinnedFlutter @('create', '--platforms=windows', '--project-name',
      'droplets_ui_gpu_example', '--empty', '--no-pub', $template)
    $templateWindows = Get-CheckedPath (Join-Path $template 'windows')
    if (!(Test-Within $templateWindows $stage) -or
        !(Test-Path -LiteralPath (Join-Path $templateWindows 'runner/main.cpp') -PathType Leaf)) {
      throw 'Generated Windows template missing or outside native stage.'
    }
    foreach ($entry in (Get-ChildItem -LiteralPath $templateWindows -Force -Recurse)) {
      if (($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Generated template contains a reparse point: $($entry.FullName)"
      }
    }
    Copy-Item -LiteralPath $templateWindows -Destination $windows -Recurse
  }
  $path = Get-CheckedPath $main
  if (!(Test-Within $path $example)) { throw 'Generated runner escaped stage.' }
  $source = [IO.File]::ReadAllText($path)
  $anchor = 'flutter::DartProject project(L"data");'
  $enable = 'project.set_enable_flutter_gpu(true);'
  if ([regex]::Matches($source, [regex]::Escape($anchor)).Count -ne 1 -or
      !$source.Contains('project.set_dart_entrypoint_arguments(')) {
    throw 'Unexpected runner shape; inspect pinned SDK template.'
  }
  if (!$source.Contains($enable)) {
    [IO.File]::WriteAllText($path, $source.Replace($anchor, $anchor + "`r`n  " + $enable))
  }
  if ([regex]::Matches([IO.File]::ReadAllText($path), [regex]::Escape($enable)).Count -ne 1) {
    throw 'GPU enable marker missing or ambiguous.'
  }
  Invoke-PinnedFlutter @('pub', 'get', '--offline', '--enforce-lockfile')
  Assert-Resolution
  Assert-StageInputs
  Assert-Sdk
  Write-Host 'Opt-in isolated runner prepared; tracked source and lock bytes unchanged.'
} finally {
  $env:PATH = $oldPath
  $env:FLUTTER_ROOT = $oldRoot
  $env:PUB_CACHE = $oldCache
  $env:FLUTTER_SUPPRESS_ANALYTICS = $oldAnalytics
  $env:CI = $oldCI
  $env:TEMP = $oldTemp
  $env:TMP = $oldTmp
  Pop-Location
}
