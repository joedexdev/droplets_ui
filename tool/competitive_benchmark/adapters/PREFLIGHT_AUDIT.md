# Competitive adapter preflight audit (read-only, 2026-12-09)

## Scope and current state

This audit inspected the adapter manifests, pinned source APIs, local Pub cache, Flutter SDK, Windows build toolchain and target volumes. No `pub get`, dependency download, app creation, build, browser, or test was run. The reference-capture/native-validation freeze remains in force.

| Item | Observed state |
|---|---|
| OS | Windows 11 Pro, build 26300, 64-bit |
| Flutter | 3.50.0 stable, framework revision `ab2912035e160d9cad6306df307576da6128ebdb` |
| Dart | 3.14.0, windows_x64 |
| SDK checkout | `origin/stable` is 24 commits ahead; the SDK checkout has an existing modified `pubspec.lock`. Leave it untouched during this work. |
| Windows engine artifacts | `windows-x64`, `windows-x64-profile` and `windows-x64-release` caches are present in the Flutter SDK. |
| Pub cache | `PUB_CACHE` is unset; default is `/home/developer\AppData\Local\Pub\Cache`. |
| C: | 445,804,544 bytes free at audit time (about 425 MiB). |
| D: | Fixed NTFS, 320,400,834,560 bytes free (about 298 GiB). The proposed `D:\work\liquidglass-competitive-adapters-20261209` destination does not exist. |
| Visual Studio | Community 2022, 17.14.37906.3; Native Desktop workload present. |
| C++ toolchain | MSVC 14.44.35207; `cl.exe` and MSBuild are present. |
| Windows SDK | 10.0.26100.0 is installed. |
| CMake | Flutter's Visual Studio CMake is 3.31.6-msvc6. The Windows SDK code chooses the `Visual Studio 17 2022` generator and invokes CMake/MSBuild. Ninja is absent from PATH but is not required by this generator. |

Flutter's own Visual Studio detector first checks the IDE's NativeDesktop workload and the required VC x64/x86 and CMake components. Those components are present. The separate VCTools workload ID is the Build Tools workload alternative; its absence does not negate the installed Community IDE workload. The Flutter doctor result was not used as evidence in this frozen audit.

## Manifest and local cache audit

All five competitor clones still resolve to the exact commits recorded by the adapter manifests. The selected source archive paths for the three Windows candidates contain 54 (g1455), 191 (widgets), and 93 (easy) unique blobs, all present in the local Git object stores. The Pub Git cache contains no cached copies of these competitors, so the D preparation script uses the local pinned Git clones with a path override and `GIT_NO_LAZY_FETCH=1`.

| Adapter | Manifest constraints | Runtime dependencies used by the app | Local cache result |
|---|---|---|---|
| baseline | Dart >=3.13, Flutter >=3.47 | Flutter SDK only | Available |
| g1455 0.5.0 | Dart ^3.13, Flutter >=3.47 | Flutter SDK only | Available from the exact local source archive |
| liquid_glass_widgets 1.26.1 | Dart >=3.5 <4, Flutter >=3.41 | Flutter SDK only | Available from the exact local source archive |
| liquid_glass_easy 5.2.0 | Dart >=3.6.2 <4, Flutter >=3.3 | Flutter SDK + `meta ^1.9.0` | `meta 1.19.0` is cached and accepts Dart ^3.5 |
| liquid_glass_renderer 1.0.0-dev.3 | Dart >=3.13 <4, Flutter >=3.47 | `equatable`, `flutter_gpu` (SDK), `flutter_gpu_shaders`, `flutter_shaders`, `hooks`, `logging`, `meta`, `motor`, `vector_math` | `equatable 2.1.0`, `hooks 2.0.2`, `logging 1.3.0`, `meta 1.19.0`, and `vector_math 2.4.4` are cached. `flutter_gpu_shaders`, `flutter_shaders`, and `motor` are missing. Offline resolution is blocked. |
| liquidum 1.0.3 | Dart ^3.12.2, Flutter >=3.47 | Flutter SDK only | Available from the exact local source archive |

The g1455, widgets and easy package development dependencies do not become application runtime dependencies when those packages are consumed as path dependencies. For example, their `flutter_lints`, test, material_ui and leak-tracker dev dependencies are not part of these runner apps. The only extra runtime package for a Windows candidate is easy's `meta`, already cached. This makes offline resolution plausible for baseline/g1455/widgets/easy, but it has not been proven until a later `flutter pub get --offline` succeeds and produces a lockfile.

The manifests' Dart/Flutter minimums are all satisfied by Dart 3.14.0 / Flutter 3.50.0. The local SDK being behind its remote branch is not a reason to upgrade during the freeze.

## Actual Windows eligibility and freshness

| Adapter | Windows status from pinned source | Audit finding |
|---|---|---|
| baseline | Flutter stock Windows | No-glass and stock sigma-8 blur controls. |
| g1455 | Pure Flutter/shader package; no Windows platform allowlist or native plugin in its manifest | Windows is a candidate, not an upstream-declared/verified target. The adapter uses the public full tier, clear finish and travel region. Public diagnostics expose optical paint counts and the published atlas. The host captures after paint and publishes on a later frame; this one-frame structural lag must remain visible in freshness results. |
| liquid_glass_widgets | Pubspec platform metadata includes Windows; plugin metadata declares an iOS plugin only | The adapter uses the lightweight Skia shader path. Its `backgroundKey` capture is real, but the pinned ticker recaptures only when the image is absent or the boundary size/position changes, then suspends after three stable ticks. It does not notice source-pixel-only changes. The fixed lens over a scrolling source therefore retains a stale captured texture. The capture uses `pixelRatio: 1.0`, including for a 2x fixture. Retained-source trials can still be considered after first-capture pixel checks; scrolling-source timing is a freshness failure and must not be ranked as comparable. |
| liquid_glass_easy | README claims Windows desktop support; desktop shader assets are declared | The adapter explicitly forces the Skia capture path (`useImpellerBackdrop: false`), synchronous capture (`useSync: true`) and realtime capture only for the scrolling case. The pinned Skia path can capture the source during paint. It has no public captured-texture diagnostic, so use its PNG/freshness evidence and do not infer optical parity from activity alone. |
| liquid_glass_renderer | Pubspec platform metadata is macOS/iOS/Android/web; full glass requires Impeller + Flutter GPU; web uses fake glass | No Windows real-glass path. In addition, the current scaffold imports `LiquidGlass.withOwnLayer`, which the pinned package intentionally does not export; the renderer scaffold is not a runnable Windows adapter. Its three missing cached runtime packages also prevent offline resolution. |
| liquidum | Pubspec platform metadata is Android/iOS; README says other renderers (Skia/web) receive plain frost without refraction | No Windows refraction path. The mobile scaffold is outside this Windows run. |

The g1455 API probe reads its actual published atlas via `GlassProxyFrame.layout` and `AtlasSlot.toAtlas`, and its surface exposes `paintsWithOptics`. The widgets/easy adapters do not expose equivalent public capture snapshots. For them, composite pixels and the old/current templates are useful evidence, but a visible composite change alone cannot prove that the lens sampled current pixels or that a real refraction shader ran.

## D: build relocation

The existing `prepare_windows.ps1` deliberately rejects any output directory outside the repository's `.dart_tool`; it cannot be used to place the app on D:. Flutter 3.50's `getBuildDirectory()` reads the project-local `build-dir` setting, defaults to `build`, and rejects an absolute path. The Windows build help does not expose an absolute `--build-dir` option.

The reliable relocation is to put the entire generated app on D:. Its `.dart_tool`, CMake tree, intermediate objects and `build\windows\x64\runner\Profile` then remain on D:. Keep the installed Flutter SDK, Visual Studio and the existing Pub cache on C:. Do not point `PUB_CACHE` at a new empty D: cache; it would lose the cached `meta` package. Set `TEMP` and `TMP` to D: in the build shell. The SDK's Windows engine artifacts are already cached on C:, so no engine download is currently indicated. C: has only about 425 MiB free, so monitor it for SDK/tool metadata growth.

The new `prepare_windows_d.ps1` creates only a fresh app under D:, archives the exact local pinned package source, and writes a local path override. It runs `flutter create --no-pub` only; it never runs Pub resolution or a build. It refuses to overwrite an existing output directory.

## Serial commands after the freeze is explicitly released

Run one adapter at a time from the repository root:

```powershell
$sdk = 'D:/liquid-reference-pinned-54339a38/sdk-3.50.0/flutter'
powershell -NoProfile -File tool/competitive_benchmark/adapters/prepare_windows_d.ps1 -Adapter baseline -FlutterRoot $sdk
powershell -NoProfile -File tool/competitive_benchmark/adapters/prepare_windows_d.ps1 -Adapter g1455 -FlutterRoot $sdk
powershell -NoProfile -File tool/competitive_benchmark/adapters/prepare_windows_d.ps1 -Adapter widgets -FlutterRoot $sdk
powershell -NoProfile -File tool/competitive_benchmark/adapters/prepare_windows_d.ps1 -Adapter easy -FlutterRoot $sdk
```

Then, in the same PowerShell session, set the existing cache and D: temp locations:

```powershell
$base = 'D:\work\liquidglass-competitive-adapters-20261209'
$env:PUB_CACHE = Join-Path $env:LOCALAPPDATA 'Pub\Cache'
$env:TEMP = Join-Path $base '_temp'
New-Item -ItemType Directory -Force -Path $env:TEMP | Out-Null
$env:TMP = $env:TEMP
New-Item -ItemType Directory -Force -Path (Join-Path $base 'bundles') | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $base 'trials') | Out-Null
```

For each app, in serial order, run offline resolution first. Stop if it fails; do not silently switch to online resolution.

```powershell
Set-Location "$base\g1455\app"
flutter pub get --offline
flutter build windows --profile --no-pub
$profile = Join-Path (Get-Location) 'build\windows\x64\runner\Profile'
$bundle = Join-Path $base 'bundles\g1455'
if (Test-Path $bundle) { throw 'Bundle already exists' }
Copy-Item -LiteralPath $profile -Destination $bundle -Recurse
Get-ChildItem $bundle -Recurse -File | Get-FileHash -Algorithm SHA256 |
  Export-Csv (Join-Path $base 'bundles\g1455.sha256.csv') -NoTypeInformation
```

Repeat the same sequence for `widgets` and `easy`, changing the app and bundle names. For baseline, build the no-glass version and copy its entire Profile folder to `bundles\baseline-no-glass`; then rebuild with `--dart-define=COMPETITIVE_BLUR=true` and copy the new Profile folder to `bundles\baseline-blur` before moving on. Each immutable bundle must include the executable, `data` directory and adjacent Flutter DLLs. The expected executable is `competitive_adapter.exe` inside the copied Profile folder.

For a 1x display use `edge-isolated-1x`; for a 2x display use `edge-isolated-2x`. The app checks the actual `View.devicePixelRatio` and physical window size and fails if the real DPR is not exactly 1 or 2. Do not spoof DPR. A monitor running 125%/150% Windows scaling is not compatible with these two fixtures; choose an actual 100% or 200% display scale. The window must contain at least the 320x224 logical stage.

Example serial run (repeat with unique output directories for each adapter and replicate):

```powershell
$manifest = '/home/developer\Desktop\liquidglass_ui\reference\captures\manifest.json'
$exe = Join-Path $base 'bundles\g1455\competitive_adapter.exe'
$output = Join-Path $base 'trials\g1455-scroll-1'
$args = @(
  "--manifest=$manifest",
  "--output=$output",
  '--fixture=edge-isolated-1x',
  '--freshness=scroll',
  '--motion=animated',
  '--warmup=5',
  '--seconds=30'
)
$p = Start-Process -FilePath $exe -ArgumentList $args -PassThru
if (-not $p.WaitForExit(180000)) {
  Stop-Process -Id $p.Id
  throw 'Benchmark runner exceeded its 180-second bound.'
}
$p.Refresh()
if ($p.ExitCode -ne 0) { throw "Runner failed with exit code $($p.ExitCode)" }
Get-Content (Join-Path $output 'report.json')
```

Use the same manifest, fixture, freshness, motion, warmup and duration for each candidate. Run three repetitions serially and alternate adapter order. Also run `--freshness=retained` with the same motion to measure the held-source case. The scroll case shifts the source by two logical pixels per phase; the lens follows the pinned 16-pixel sine motion. The preflight records exact source and composite PNGs at phases 0, 17, 30 and 90. The separate freshness probe always makes a phase 0 to 17 (34-pixel) source step and retains eight readbacks, even in a retained timed run.

Read `report.json` and inspect every `phase-*-source.png`, `phase-*-composite.png`, and `freshness-sample-*.png`. Source pixels are compared byte-for-byte with the pinned source driver. Composite `interiorRgbMaeFromSource` is only a visible-activity check; it is not a refraction or quality-equivalence score. For g1455, inspect the actual atlas scores, optical paint counter and publication-phase age estimate. For widgets, expect the scroll case to expose stale source capture and exclude that timing from a current-source comparison. For easy, inspect the PNGs carefully because its captured texture is private to the package. The common composite-only output does not directly satisfy the existing comparator's explicit layer-PNG input.

## Actual remaining gates

1. The native/reference freeze must be released before any app creation, dependency resolution or build.
2. A real Windows run must confirm actual DPR is 1 or 2. Current per-monitor runtime DPR was not established in this audit.
3. `flutter pub get --offline` and `flutter build windows --profile --no-pub` must succeed independently for baseline/g1455/widgets/easy. Cache evidence predicts resolution for these four, but does not prove it.
4. g1455 and easy need native pixel/freshness review. Widgets scroll is already known stale by source inspection and is not a valid current-source comparison.
5. Renderer and Liquidum are excluded from the Windows comparison: their pinned platform/renderer requirements do not provide Windows refraction. Renderer additionally lacks offline runtime packages and its current scaffold references an unexported API.
6. No measured performance ranking or quality-equivalence claim exists yet.
