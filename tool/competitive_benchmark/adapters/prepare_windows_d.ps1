# Prepare an isolated Windows runner on D:. Never resolves packages or builds.
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)]
  [ValidateSet('baseline','g1455','widgets','easy')]
  [string]$Adapter,
  [string]$OutputDirectory,
  [Parameter(Mandatory=$true)]
  [string]$FlutterRoot
)
$ErrorActionPreference='Stop'
$sdk=(Resolve-Path -LiteralPath $FlutterRoot).Path
if([IO.Path]::GetPathRoot($sdk) -ine 'D:\'){throw 'Explicit pinned SDK must be on D:'}
$flutter=Join-Path $sdk 'bin/flutter.bat'
$revision=(& git -C $sdk rev-parse HEAD).Trim()
if($LASTEXITCODE -ne 0 -or $revision -ne 'fd84ba6db81a704a5cc59ea539c3ecc244c930b3'){throw 'Flutter framework pin mismatch'}
if((Get-Content -Raw -LiteralPath (Join-Path $sdk 'bin/internal/engine.version')).Trim() -ne '9cd60c2018612c4602571f959abc20236181c996' -or
   (Get-Content -Raw -LiteralPath (Join-Path $sdk 'bin/cache/engine.stamp')).Trim() -ne '9cd60c2018612c4602571f959abc20236181c996' -or
   (Get-Content -Raw -LiteralPath (Join-Path $sdk 'bin/cache/engine-dart-sdk.stamp')).Trim() -ne '9cd60c2018612c4602571f959abc20236181c996' -or
   (Get-Content -Raw -LiteralPath (Join-Path $sdk 'bin/cache/dart-sdk/version')).Trim() -ne '3.14.4'){throw 'Flutter engine or Dart pin mismatch'}
$adapterRoot=$PSScriptRoot
$repoRoot=(Resolve-Path (Join-Path $adapterRoot '../../..')).Path
if([string]::IsNullOrWhiteSpace($OutputDirectory)){
  $OutputDirectory="D:\work\liquidglass-competitive-adapters-20261209\$Adapter"
}
$outputRoot=[IO.Path]::GetFullPath($OutputDirectory)
if([IO.Path]::GetPathRoot($outputRoot) -ine 'D:\'){
  throw "OutputDirectory must be on D: so Flutter build artifacts stay off the nearly-full C: drive."
}
if(Test-Path -LiteralPath $outputRoot){throw "Output directory already exists; choose a fresh path: $outputRoot"}
$drive=[IO.DriveInfo]::new('D:\')
if(!$drive.IsReady -or $drive.DriveFormat -ne 'NTFS' -or $drive.AvailableFreeSpace -lt 10GB){
  throw 'D: must be ready, NTFS, and have at least 10 GB free.'
}
$spec=@{
  g1455=@{Package='g1455';Pin='9b0f62827c64618648b39772117969bafa7c51a1';Paths=@('pubspec.yaml','lib','LICENSE')}
  widgets=@{Package='liquid_glass_widgets';Pin='7f6370053d5562356c6a677e6ade81d54a2431ae';Paths=@('pubspec.yaml','lib','shaders','ios','LICENSE','THIRD_PARTY_NOTICES')}
  easy=@{Package='liquid_glass_easy';Pin='ba732aa38927a05c2a8604f843fa4bb54b87fb14';Paths=@('pubspec.yaml','lib','LICENSE')}
}
New-Item -ItemType Directory -Path $outputRoot | Out-Null
$tempRoot=Join-Path $outputRoot 'temp'
New-Item -ItemType Directory -Path $tempRoot | Out-Null
$app=Join-Path $outputRoot 'app'
$oldTemp=$env:TEMP
$oldTmp=$env:TMP
$oldLazy=$env:GIT_NO_LAZY_FETCH
try{
  $env:TEMP=$tempRoot
  $env:TMP=$tempRoot
  & $flutter create --no-pub --empty --platforms=windows --project-name competitive_adapter $app
  if($LASTEXITCODE -ne 0){throw 'flutter create failed'}
  Copy-Item -LiteralPath (Join-Path $adapterRoot "$Adapter/pubspec.yaml") -Destination (Join-Path $app 'pubspec.yaml')
  Copy-Item -LiteralPath (Join-Path $adapterRoot "$Adapter/main.dart") -Destination (Join-Path $app 'lib/main.dart')
  Copy-Item -LiteralPath (Join-Path $adapterRoot 'common/fixture.dart') -Destination (Join-Path $app 'lib/fixture.dart')
  if($Adapter -ne 'baseline'){
    $s=$spec[$Adapter]
    $clone=Join-Path $repoRoot ".research/$Adapter"
    $env:GIT_NO_LAZY_FETCH='1'
    $actual=(& git -C $clone rev-parse HEAD).Trim()
    if($LASTEXITCODE -ne 0 -or $actual -ne $s.Pin){throw "Local source pin mismatch for $Adapter"}
    $archive=Join-Path $outputRoot 'dependency-source.zip'
    $archiveArgs=@('archive','--format=zip',"--output=$archive",$s.Pin,'--') + $s.Paths
    & git -C $clone @archiveArgs
    if($LASTEXITCODE -ne 0){throw "Could not archive pinned $Adapter source without fetching."}
    $dependency=Join-Path $outputRoot 'dependency'
    Expand-Archive -LiteralPath $archive -DestinationPath $dependency
    @(
      'dependency_overrides:',
      "  $($s.Package):",
      '    path: ../dependency'
    ) | Set-Content -LiteralPath (Join-Path $app 'pubspec_overrides.yaml') -Encoding ascii
    @{
      package=$s.Package
      commit=$actual
      archiveSha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash
    } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $outputRoot 'dependency-evidence.json') -Encoding ascii
  }
  if(!(Test-Path (Join-Path $app 'windows\CMakeLists.txt'))){throw 'Windows runner project was not generated'}
  $pubCache=if([string]::IsNullOrWhiteSpace($env:PUB_CACHE)){Join-Path $env:LOCALAPPDATA 'Pub\Cache'}else{$env:PUB_CACHE}
  Write-Output "Prepared $app on D:. No pub get, dependency fetch, or build was run."
  Write-Output "PUB_CACHE was not changed: $pubCache"
}finally{
  if($null -eq $oldTemp){Remove-Item Env:TEMP -ErrorAction SilentlyContinue}else{$env:TEMP=$oldTemp}
  if($null -eq $oldTmp){Remove-Item Env:TMP -ErrorAction SilentlyContinue}else{$env:TMP=$oldTmp}
  if($null -eq $oldLazy){Remove-Item Env:GIT_NO_LAZY_FETCH -ErrorAction SilentlyContinue}else{$env:GIT_NO_LAZY_FETCH=$oldLazy}
}
