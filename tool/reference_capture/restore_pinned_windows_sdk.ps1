# Restore a separate verified SDK. Never upgrade, downgrade or edit the shared SDK.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Root)
$ErrorActionPreference='Stop'
$rootPath=[IO.Path]::GetFullPath($Root).TrimEnd('\')
if ([IO.Path]::GetPathRoot($rootPath) -ine 'D:\' -or $rootPath -ieq 'D:') {
  throw 'Use an isolated SDK directory on D:.'
}
for ($p=$rootPath; $p; $p=Split-Path -Parent $p) {
  if ((Test-Path -LiteralPath $p) -and ((Get-Item -LiteralPath $p -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "Reparse-point ancestor: $p"
  }
  if ((Split-Path -Parent $p) -eq $p) { break }
}
if ((Get-PSDrive D).Free -lt 12GB) { throw 'Require at least 12 GiB free on D: for archive and SDK.' }
$framework='fd84ba6db81a704a5cc59ea539c3ecc244c930b3'
$engine='9cd60c2018612c4602571f959abc20236181c996'
$expectedSha='e0a7cffff696d6ecb906d4d67b1366a2b35889927f833c47aa994266693bece2'
$archivePath='stable/windows/flutter_windows_3.50.4-stable.zip'
$baseUrl='https://storage.googleapis.com/flutter_infra_release/releases'
$archiveBytes=1874685287L
$manifestPath=Join-Path $rootPath 'releases_windows.json'
$zip=Join-Path $rootPath 'flutter_windows_3.50.4-stable.zip'
$sdk=Join-Path $rootPath 'flutter'
$versionPath=Join-Path $rootPath 'verified-version.json'
if (!(Test-Path -LiteralPath $rootPath)) { New-Item -ItemType Directory -Path $rootPath | Out-Null }
if (!(Test-Path -LiteralPath $manifestPath)) {
  & curl.exe --fail --silent --show-error --location --max-time 60 "$baseUrl/releases_windows.json" -o $manifestPath
  if ($LASTEXITCODE) { throw 'Release registry retrieval failed.' }
}
$manifest=Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
$release=@($manifest.releases | Where-Object {$_.hash -ceq $framework})
if ($release.Count -ne 1 -or $manifest.base_url -cne $baseUrl -or
    $release[0].archive -cne $archivePath -or $release[0].sha256 -cne $expectedSha -or
    $release[0].version -cne '3.50.4' -or $release[0].dart_sdk_version -cne '3.14.4' -or
    $release[0].dart_sdk_arch -cne 'x64' -or $release[0].channel -cne 'stable') {
  throw 'Registry entry does not match the pinned SDK.'
}
$length=if (Test-Path -LiteralPath $zip) { (Get-Item -LiteralPath $zip).Length } else { 0 }
if ($length -gt $archiveBytes) { throw 'Archive is unexpectedly large; preserve it for diagnosis.' }
if ($length -lt $archiveBytes) {
  if (Test-Path -LiteralPath $sdk) { throw 'Partial archive with existing SDK directory; use a fresh isolated root.' }
  & curl.exe --fail --location --retry 2 --connect-timeout 20 --max-time 1800 --continue-at - --progress-bar "$baseUrl/$archivePath" -o $zip
  if ($LASTEXITCODE) { throw 'Archive retrieval incomplete; retain partial archive for explicit resume.' }
}
if ((Get-Item -LiteralPath $zip).Length -ne $archiveBytes -or
    (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ine $expectedSha) {
  throw 'Archive length or SHA-256 mismatch; do not extract.'
}
if (!(Test-Path -LiteralPath $sdk)) {
  & tar.exe -xf $zip -C $rootPath
  if ($LASTEXITCODE) { throw 'Extraction failed; preserve the partial SDK, use a new root if required.' }
}
# Existing extracted SDKs are not silently repaired. The archive checksum
# authenticates the archive, not every byte of a previously modified SDK.
$revision=(& git -C $sdk rev-parse HEAD | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $revision -cne $framework) { throw 'Extracted framework revision mismatch.' }
foreach ($item in @(@{file='bin/internal/engine.version';value=$engine},
                    @{file='bin/cache/engine.stamp';value=$engine},
                    @{file='bin/cache/engine-dart-sdk.stamp';value=$engine},
                    @{file='bin/cache/dart-sdk/version';value='3.14.4'})) {
  if ((Get-Content -LiteralPath (Join-Path $sdk $item.file) -Raw).Trim() -cne $item.value) {
    throw "Extracted SDK stamp mismatch: $($item.file)"
  }
}
$oldTemp=$env:TEMP; $oldTmp=$env:TMP; $oldPath=$env:PATH
$temp=Join-Path $rootPath 'temp'
if (!(Test-Path -LiteralPath $temp)) { New-Item -ItemType Directory -Path $temp | Out-Null }
try {
  $env:TEMP=$temp; $env:TMP=$temp; $env:PATH="$sdk\bin;$oldPath"
  $machine=(& "$sdk\bin\flutter.bat" --version --machine | Out-String)
  if ($LASTEXITCODE) { throw 'Flutter machine version failed.' }
  $version=$machine | ConvertFrom-Json
  if ($version.frameworkRevision -cne $framework -or $version.engineRevision -cne $engine -or
      $version.frameworkVersion -cne '3.50.4' -or $version.dartSdkVersion -cne '3.14.4' -or
      $version.flutterRoot -ine $sdk) { throw 'Actual Flutter version differs from the archive pin.' }
  $report=[ordered]@{archive=$zip;archiveSha256=$expectedSha;archiveBytes=$archiveBytes;
    registrySha256=(Get-FileHash -LiteralPath $manifestPath -Algorithm SHA256).Hash.ToLowerInvariant();
    sdk=$sdk;version=$version;verifiedUtc=[DateTime]::UtcNow.ToString('o');
    scope='Official archive SHA-256 and actual extracted SDK identities; not a complete SDK-file inventory.'}
  if (Test-Path -LiteralPath $versionPath) { throw 'Version evidence already exists; preserve it.' }
  $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $versionPath -Encoding UTF8
  $report | ConvertTo-Json -Depth 8
} finally { $env:TEMP=$oldTemp; $env:TMP=$oldTmp; $env:PATH=$oldPath }
