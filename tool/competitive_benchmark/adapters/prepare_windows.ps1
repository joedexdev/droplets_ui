# Creates new independent runner projects only. No pub get or build.
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)]
  [ValidateSet('baseline','g1455','widgets','easy')]
  [string]$Adapter,
  [Parameter(Mandatory=$true)]
  [string]$OutputDirectory,
  [switch]$LocalPinnedSource
)
$ErrorActionPreference='Stop'
$adapterRoot=$PSScriptRoot
$repoRoot=(Resolve-Path (Join-Path $adapterRoot '../../..')).Path
$outputRoot=[IO.Path]::GetFullPath($OutputDirectory)
if(Test-Path -LiteralPath $outputRoot){throw 'Use a new output directory.'}
$ignoredRoot=[IO.Path]::GetFullPath((Join-Path $repoRoot '.dart_tool'))
if(!$outputRoot.StartsWith($ignoredRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){
  throw 'Use a new directory inside repository .dart_tool.'
}
$spec=@{
  g1455=@{Package='g1455';Pin='9b0f62827c64618648b39772117969bafa7c51a1';Paths=@('pubspec.yaml','lib','LICENSE')}
  widgets=@{Package='liquid_glass_widgets';Pin='7f6370053d5562356c6a677e6ade81d54a2431ae';Paths=@('pubspec.yaml','lib','shaders','ios','LICENSE','THIRD_PARTY_NOTICES')}
  easy=@{Package='liquid_glass_easy';Pin='ba732aa38927a05c2a8604f843fa4bb54b87fb14';Paths=@('pubspec.yaml','lib','LICENSE')}
}
New-Item -ItemType Directory -Path $outputRoot | Out-Null
$app=Join-Path $outputRoot 'app'
& flutter create --no-pub --platforms=windows --project-name competitive_adapter $app
if($LASTEXITCODE -ne 0){throw 'flutter create failed'}
Copy-Item -LiteralPath (Join-Path $adapterRoot "$Adapter/pubspec.yaml") -Destination (Join-Path $app 'pubspec.yaml')
Copy-Item -LiteralPath (Join-Path $adapterRoot "$Adapter/main.dart") -Destination (Join-Path $app 'lib/main.dart')
Copy-Item -LiteralPath (Join-Path $adapterRoot 'common/fixture.dart') -Destination (Join-Path $app 'lib/fixture.dart')
if($LocalPinnedSource -and $Adapter -ne 'baseline'){
  $s=$spec[$Adapter]
  $clone=Join-Path $repoRoot ".research/$Adapter"
  $prior=$env:GIT_NO_LAZY_FETCH
  try{
    $env:GIT_NO_LAZY_FETCH='1'
    $actual=(& git -C $clone rev-parse HEAD).Trim()
    if($LASTEXITCODE -ne 0 -or $actual -ne $s.Pin){throw 'Local upstream pin mismatch'}
    $archive=Join-Path $outputRoot 'dependency-source.zip'
    & git -C $clone archive --format=zip "--output=$archive" $s.Pin -- @($s.Paths)
    if($LASTEXITCODE -ne 0){throw 'Pinned source archive incomplete; no lazy fetch allowed.'}
    $source=Join-Path $outputRoot 'dependency'
    Expand-Archive -LiteralPath $archive -DestinationPath $source
    # Relative path keeps the source and project relocatable together.
    @("dependency_overrides:","  $($s.Package):","    path: ../dependency") |
      Set-Content -LiteralPath (Join-Path $app 'pubspec_overrides.yaml') -Encoding ascii
    @{"commit"=$actual;"archiveSha256"=(Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash} |
      ConvertTo-Json | Set-Content -LiteralPath (Join-Path $outputRoot 'dependency-evidence.json') -Encoding ascii
  }finally{
    $env:GIT_NO_LAZY_FETCH=$prior
  }
}
Write-Output "Created $app. No dependency resolution or build was attempted."
