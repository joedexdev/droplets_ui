# Isolated competitive Flutter adapter fixture

Source-only harness for the B01 single-surface and B13 native desktop subset of PRD §14. These apps are independent of the production package, its example, and the measured benchmark. No dependency resolution, compilation, or execution has been performed while the native acceptance suite is frozen. These are candidate entry points requiring actual smoke and profile verification before reporting performance.

| Adapter | Pinned package | Requested path | Comparison restriction |
|---|---|---|---|
| baseline | Flutter SDK | transparent Material host / stock clipped sigma-8 BackdropFilter | no glass / blur controls only |
| g1455 | 0.5.0, 9b0f62827c64618648b39772117969bafa7c51a1 | GlassHost full, GlassSurface clear, GlassTravel | structural post-frame proxy replay; automatic capture resolution |
| widgets | 1.26.1, 7f6370053d5562356c6a677e6ade81d54a2431ae | LightweightLiquidGlass standard with public backgroundKey | lightweight captured path, not premium; pinned capture invalidation omits source-only motion |
| easy | 5.2.0, ba732aa38927a05c2a8604f843fa4bb54b87fb14 | LiquidGlassView + LiquidGlassLens, synchronous Skia capture | actual desktop shader/fallback needs verification |
| renderer | 1.0.0-dev.3, 9292da98aa1b07953cab098b725a988546f22414 | mobile/macOS API scaffold only | Windows real optical route not supported |
| liquidum | 1.0.3, a0541304526209c00b9a62a98cac5a29793bda14 | mobile API scaffold only | Windows real optical route not supported |

The public APIs were inspected using Git objects at these exact commits with GIT_NO_LAZY_FETCH=1. The existing production counterpart remains at `pkg/liquidglass_ui/example/lib/competitive_fixture_benchmark.dart`. Reuse its separately frozen bundle for that engine. Do not compare a cheaper or stale optical result as equivalent quality.

Offline object inventory for the selected archive paths: g1455 54 unique blobs, widgets 191, easy 93; none missing at audit time. Installed Dart reported 3.14.0 stable (windows_x64). This establishes local runtime source availability and Dart floor compatibility, not transitive package resolution, Flutter build success, or native optical parity. All seven new Dart sources passed `dart format` parsing and the preparation script passed the PowerShell AST parser.

## Preparation, after exclusive build access is released

From repository root, create one fresh project per adapter in the ignored tree. The following is preparation only; the optional local pin extraction archives only the runtime package directories and license(s), checks the Git HEAD and records archive SHA-256. It must fail if a needed local object is missing. No source patching, lazy fetching, dependency resolution or build is performed by the preparation script.

```powershell
powershell -NoProfile -File tool/competitive_benchmark/adapters/prepare_windows.ps1 -Adapter g1455 -OutputDirectory .dart_tool/competitive/adapters/g1455 -LocalPinnedSource
```

Repeat for baseline, widgets and easy, with distinct output directories. If the local runtime package archive is incomplete, stop. The committed manifests instead support an exact Git ref when explicitly authorized to resolve dependencies over the network (omit -LocalPinnedSource in a fresh output directory). Verify the actual pubspec.lock resolved-ref or local path archive evidence. All manifests use a common SDK floor (Flutter 3.47/Dart 3.13), required by g1455/renderer. An incompatible installed SDK is a blocker, not a reason to change upstream constraints. Transitive dependencies may still need an authorized fetch; preserve each app's pubspec.lock, package_config, SDK version, source hashes and full profile bundle. Do not run generated default widget tests (the stock template's tests do not exercise these entry points).

Run serially after dependency resolution is authorized:

```powershell
Set-Location .dart_tool/competitive/adapters/g1455/app
flutter pub get
flutter build windows --profile --no-pub
```

Use the generated runner with CLI forwarding (verify main.cpp). Copy the **whole** profile runner bundle to a fresh immutable trial bundle directory before any next build; hash it. For the stock blur control build a distinct bundle using `flutter build windows --profile --no-pub --dart-define=COMPETITIVE_BLUR=true`. The no-glass bundle uses no define. Do not benchmark concurrently with other tests or native builds.

From the repository root (actual runner binary path after the bundle copy):

```powershell
$root=(Get-Location).Path
$exe='<absolute-path-to-immutable-profile-runner.exe>'
& $exe "--manifest=$root/reference/captures/manifest.json" "--output=$root/.dart_tool/competitive/trials/g1455-scroll-1" --fixture=edge-isolated-1x --freshness=scroll --motion=animated --warmup=1 --seconds=2
```

A GUI executable might detach from the shell; use Start-Process -PassThru with an owned PID and bounded timeout in an orchestrator. Require a completed report and zero process exit code. Use actual window DPR 1 or 2 (edge-isolated-2x), with room for the 320×224 logical stage. No DPR spoofing. Static mode keeps lens geometry at phase zero; animated uses the exact 16*sin(phase*pi/60) center translation, 220×120 shape, corner radius 59.5. Retained mode holds the source; scroll shifts it left by (phase*2)%320 logical pixels with wrap. Actual input image decoded and entire source pixels checked against the pinned integer driver. Source PNGs are also checked in untimed captures at phases 0, 17, 30, 90. Externally verify the retained manifest and source PNG SHA-256 and bundle custody. No foreground. Fixture shape and pixels match; optical material mapping is intentionally package-native, not a claim of equivalent shader parameters.

The common scene uses a retained ui.Image plus integer wrapped canvas draw rather than making new CPU pixel copies. This describes the same visible source pixels, not the same source-stage cost as the existing explicit-source production counterpart. Do not derive a renderer ranking from these differences.

## Freshness and timing evidence

Reports contain adapter config, pin, actual window/DPR/refresh metadata, engine shader-filter support, exact source and composite preflight PNGs, interior RGB activity, raw phase cycles, raw FrameTiming callback rows and a selected timestamp-window subset, p50/p95/p99/max, RSS start/end. Shader activity in g1455 is checked using public RenderGlassSurface paint counters. For the other packages, pixel activity alone cannot establish a nonfallback shader; an active tint or blur also changes pixels. Inspect the native route and use optical-specific pixel comparison before treating as real refraction. No readback during timing. Framework cycle timestamps/engine frame metrics are not GPU execution duration or presentation FPS. Static mode deliberately submits frames; idle-quiescence is a separate scenario.

The separate untimed fixed-lens freshness probe compares a phase 0→17 (34px) source step to settled old/new composite templates and retains eight actual readback images and framework timestamps. The readback index is **not exact display frame age**; readback itself can advance framework frames. A transparent overlay can contain the current live source even when its captured refraction is stale; composite discrimination alone cannot prove capture freshness. No such claim is made. For g1455 the real published atlas is cloned and mapped using AtlasSlot.toAtlas, scored against independently generated old/new source pixels, and the generation and source phase observed at its synchronous post-frame publication are retained with raw cycle rows. Its pre-step publication tag supports estimated age in submitted source phases, with actual sampled atlas evidence at the two controlled source states. No GPU presentation age claim.

g1455 source evidence: lib/src/surface/glass_host.dart documents one-frame structural lag, uses post-frame _capture(), and publishes the resulting frame synchronously. GlassProxyHandle.generation/snapshots and RenderGlassSurface.paintsWithOptics are public diagnostics. lib/src/proxy/proxy_atlas.dart exposes slot source/rect/pixelRatio/toAtlas. A held unchanged source does not imply stale content. A held changed source does.

widgets source evidence: lib/widgets/shared/lightweight_liquid_glass.dart has a public backgroundKey and actual capture; its needsCapture expression checks only missing background image, lens size and lens position. Stable geometry self-suspends the ticker after a few unchanged frames, so scroll under a fixed lens can be stale despite a live blur beneath it. The harness does not force private invalidation or replace the key each frame. Report that case as non-equivalent. lib/widgets/shared/adaptive_glass.dart routes Skia/Web to lightweight; premium depends on Impeller and does not provide equivalent Windows rendering.

easy source evidence: lib/src/widgets/liquid_glass_view.dart documents synchronous full-view capture at paint time (`!_useImpeller && useSync && !regionCapture`), with retained image when realTimeCapture is disabled. This harness explicitly chooses the Skia capture path, uses realTimeCapture for scroll only and a stable retained source otherwise. The pinned pubspec declares desktop shader assets; real Windows execution and optical activity beyond blur/tint still require verification.

## Unsupported platform scaffolds

Renderer manifest at packages/liquid_glass_renderer/pubspec.yaml declares macOS/iOS/Android/web and states real glass needs Impeller + Flutter GPU; web compiles fake glass. README documents --enable-impeller and --enable-flutter-gpu. The scaffold uses public LiquidGlass.withOwnLayer with a LiquidRoundedRectangle and refuses Windows or absent shader-filter support. A supported-device runner still needs GPU flag, native CLI/output plumbing, real path evidence, and dependency/asset closure. It is deliberately excluded from prepare_windows.ps1.

Liquidum manifest declares only Android/iOS, Flutter >=3.47, with README requiring Impeller. Its public Glass and GlassBackdrop constructors are used in the scaffold, guarded to Android/iOS + shader-filter support. It is excluded from Windows preparation. Neither unsupported package is silently replaced with a stock blur and ranked as real glass.

## Remaining acceptance

Run three independent ≥30 s trials per supported mode after ≥5 s warmup, alternate order and retain all trials and evidence. Match actual hardware, display/refresh, power, thermal and SDK state. Review actual phase PNGs against existing pinned reference captures and each other; fail or label non-equivalent where source freshness, refraction, geometry, or quality differ. No quality-equivalent ranking is authorized by this harness. The existing comparator expects an explicit layer PNG and does not consume these composite-only reports unmodified. B02–B12, web and physical mobile are outside this source-only subset. No measured results are included.
