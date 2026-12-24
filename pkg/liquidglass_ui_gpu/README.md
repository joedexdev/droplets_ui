# liquidglass_ui_gpu (experimental native opt-in)

Separate package for the explicit-source Flutter GPU transport. It depends on
`liquidglass_ui`; the portable package never depends on this package or imports
`flutter_gpu`. Native Flutter GPU availability must be explicitly enabled by
the host and proven at runtime. Do not import this optional package in web
targets. No production-default renderer or speed claim is implied.

```dart
import 'package:liquidglass_ui/liquidglass_ui.dart';
import 'package:liquidglass_ui_gpu/liquidglass_ui_gpu.dart';

LiquidGpuSurface(
  size: const Size(220, 120),
  source: LiquidImageSource(capturedImage, rect: sourcePixelRect),
  shape: const StadiumBorder(),
  material: LiquidMaterial.clear,
  quality: LiquidQuality.reference,
  child: const Center(child: Text('Continue')),
)
```

The host supplies an immutable compatible GPU-backed image (for example
from asynchronous `RepaintBoundary.toImage`), with a rectangle in image
pixels. Logical output size is constrained by the parent; no compositor
capture is performed. Supported geometry is positive integral physical
extent up to 4M pixels and circular rounded/stadium corners. Fractional
physical extents, custom shapes, high contrast, solid materials, missing
or invalid source, and the newer press-light profile use portable fallback.
With a valid explicit source it uses the portable explicit renderer;
missing/invalid sources use portable frosted fallback rather than silently
selecting a live optical filter or an enclosing scene.
The press-light shader extends the ABI to 53 floats; it is deliberately
not approximated by the 42-slot GPU adapter. Theme and adaptive quality
resolution follow the public portable APIs.

The widget retains its own source handle and coalesces changes into the
latest generation, with at most one submitted draw per widget. The
foreground stays in the same element slot. While a result is pending or
GPU initialization/import/render fails, it paints the current portable
surface rather than a stale GPU image. A GPU initialization failure latches
fallback for the current enable session even if the source has changed.
An obsolete source-specific import/render error does not block the latest
generation. A current failure latches until re-enable or remount;
`onGpuError` exposes it. An unresolved native submission timeout blocks
further GPU work for that widget instance, even if re-enabled: a timeout
is not a native cancellation or GPU fence.
Disposal during a draw invalidates the generation and closes the adapter
only after completion. GPU images remain independently retained by the
render object; neither published targets nor mutable buffers are reused.
This is a per-widget bound, not a global device memory budget. If source
content changes faster than GPU completion the portable path can remain
visible; no stale result is accepted merely to increase throughput.

For an application coordinating multiple surfaces atomically, the expert
API `LiquidGpuRenderer.load/setSource/render/close` and `LiquidGpuFrame`
allows one serialized renderer to stage outputs before committing them
together. Caller owns every returned image and supplies the exact shape,
region and geometry. Never close an in-flight renderer; await its bounded
submission first. Do not treat callback latency as a hardware fence.
The renderer's `supportsRequest` only checks eligibility; `load` probes
the actual GPU context and pipeline, and texture import can still fail.

## Shader custody and preparation

The optical code and 42 uniform values are mechanically derived from
the actual generated portable `surface.frag` and non-press `_bind`.
The same validated generator and native transport as
`experiments/production_gpu_candidate` are reused; only the transport,
asset namespace and widget lifecycle are different. The copied compiled
bundle has SHA-256
`75049E374CE56FB83DCD92FDE3CE38420B8A470C23C867CF5EF412CDF641CB80`;
the generated fragment has SHA-256
`A7D63C11D348E66D13E7F4FEF56E03694A9A677149E4474F56E633737A3E2728`.
Both matched the retained experiment files at the time of copying.
The earlier experiment's nine-profile native equivalence is prior evidence.
The separate package has now independently passed its own Windows native
suite; see the acceptance record below.

From this package directory:

```powershell
dart tool/prepare.dart --check
dart tool/check_custody_regression.dart
# If production sources change, regenerate the package bundle:
$compiler = Join-Path (Split-Path -Parent (Get-Command flutter).Source) 'cache/artifacts/engine/windows-x64/impellerc.exe'
dart tool/prepare.dart $compiler
flutter pub get
flutter analyze lib test tool
flutter test
```

The check verifies exact generated source derivation and the Git blob
hashes of the normalized fragment, vertex and binding plus the exact binary
bundle against `shaders/production.bundle.json`. This detects stale or
accidentally changed assets, not compiler authenticity. Failed compilation
invalidates the custody record; source-only changes cannot pass until the
bundle is regenerated with the pinned compiler. The initial record describes
the retained experiment binary, not a new compilation. The regression
uses isolated temporary copies, no Flutter or shader compiler. The package is non-published pending
acceptance. The validated full GPU shader is not a specialized GPU variant;
compare it with the actual current specialized portable runtime.

## Native acceptance and benchmark

Use the [isolated native readiness procedure](../../docs/optional-gpu-native-readiness.md)
to create a fresh D: stage from reviewed inputs and run the exact pinned
SDK commands. The Windows preparation helper now requires explicit
`-StageRoot`, `-FlutterRoot` and `-PubCache`; it must not be run on the
live or archived package. The detached benchmark has its own fresh,
unprepared native stage and explicit marker/SDK/cache contract; follow
the [benchmark procedure](example/tool/PRODUCTION_BENCHMARK.md).
No sustained performance or production-default claim follows from
staging or source custody alone.

The runner preparation generates only the example's Windows runner, if
absent, and enables GPU using the pinned SDK's
`DartProject::set_enable_flutter_gpu(true)`. All benchmark modes run the
same enabled runner and compiled AOT profile bundle; GPU trials fail if
actual GPU setup or rendering fails. The integration suite includes the
nine-profile comparison and a widget lifecycle/rapid-source-generation
test. The latter checks actual output pixels, immediate stale-frame
rejection, child state preservation, disable fallback and disposal during
pending work. Pure widget tests cover geometry, solid, press, contrast and
disabled fallback without requesting GPU.

For more detail see [benchmark methodology](example/tool/PRODUCTION_BENCHMARK.md).
On 2026-12-08, the pinned Windows SDK passed the package analyzer, all seven
unit/widget tests, source/binary custody regression, and both actual native
integration tests. All nine optical profiles matched the portable renderer
(maximum interior RGB MAE 0.000191, p95 zero, exterior maximum zero).
The native widget published the latest generation only, preserved foreground
state, retained a previous output byte-exactly and handled disable/disposal.
Raw optical evidence is in `reference/results/convergence/optional-gpu/`
at repository root. Detached Profile performance, unsupported real hardware,
and other operating systems remain acceptance gates. No speed claim follows
from the native debug comparisons.
