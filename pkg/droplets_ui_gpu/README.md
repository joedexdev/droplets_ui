# droplets_ui_gpu (experimental native opt-in)

Separate package for the explicit-source Flutter GPU transport. It depends on
`droplets_ui`; the portable package never depends on this package or imports
`flutter_gpu`. Native Flutter GPU availability must be explicitly enabled by
the host and proven at runtime. Do not import this optional package in web
targets. No production-default renderer or speed claim is implied.

```dart
import 'package:droplets_ui/droplets_ui.dart';
import 'package:droplets_ui_gpu/droplets_ui_gpu.dart';

DropletGpuSurface(
  size: const Size(220, 120),
  source: DropletImageSource(capturedImage, rect: sourcePixelRect),
  shape: const StadiumBorder(),
  material: DropletMaterial.clear,
  quality: DropletQuality.reference,
  child: const Center(child: Text('Continue')),
)
```

The host supplies an immutable GPU-backed image and a region in source pixels.
An asynchronous `RepaintBoundary.toImage` capture is one suitable source.
The renderer supports rounded and stadium lenses with circular corners and
integral physical extents up to four million pixels. It selects the same
explicit optical profile as the portable package, including edge press
lighting, tint, reflection and eligible prefiltered frost. Theme and adaptive
quality resolution follow the portable APIs. Solid materials, high contrast
and unsupported geometry use the widget's portable path.

Eligible frost runs through a single-shader two-pass separable GPU Gaussian
prefilter (`shaders/blur_prefilter.frag`) with zero-wait back-to-back
`CommandBuffer` submission (one `RenderPass` per `CommandBuffer` for Flutter
3.50.4 Metal/Vulkan safety) and a completion-gated `hostVisible` `DeviceBuffer`
uniform ring. Output surfaces are pooled, fully covered passes use
`LoadAction.dontCare`, and program switches call `clearBindings()`.
`viewportClamp` (per-lens in `renderBatch` or a named parameter on
`render`/`renderAtlas`) enables the GPU-only `pClamp`/`pViewport` uniform
extension with a neutral default. On GLES, call
`DropletGpuRenderer.resolveForReadback(image)` before `ui.Image.toByteData()` so
readback executes on the raster EGL context; zero-copy Canvas rendering remains
available on all backends.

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

## Rendering a group

`renderAtlas` draws up to 64 independently positioned lenses with one style,
one immutable source and one command submission. The returned tiles are in
input order. Each tile's rectangle uses physical pixels in the output image.
Place a `DropletGpuFrame(image: atlas.image, tile: atlas.tiles[i], ...)` at the
corresponding pixel-aligned widget position at its requested logical size.
The fidelity tests cover 1:1 device-pixel presentation. Rescaling a tile with
bilinear filtering can sample across its atlas boundary. Use a standalone
frame for a lens that needs arbitrary rescaling. Hold the image while its
tiles are mounted and dispose it after replacing them. Tiles are packed into a
single-row strip when that is optimal, otherwise into multi-row shelves
(`lib/src/atlas_layout.dart`); the chosen layout stays within 4096 pixels per
side and four million pixels total, including unused padding. The GPU's maximum
texture dimension also applies.

```dart
final renderer = await DropletGpuRenderer.load();
renderer.setSource(capturedImage);
final atlas = await renderer.renderAtlas(
  lenses: [
    (region: leftSourcePixels, size: leftLogicalSize),
    (region: rightSourcePixels, size: rightLogicalSize),
  ],
  dpr: devicePixelRatio,
  shape: const StadiumBorder(),
  material: DropletMaterial.frosted,
  quality: DropletQuality.reference,
  retain: true,
);
```

`renderBatch` is the heterogeneous form: it accepts `DropletGpuLensRequest`
entries with mixed shapes, materials, press states and qualities, renders them
in one pass, and returns tiles in request order. Requests are sorted by
`(program.name, blurId)` for submission while preserving request-order tiles:

```dart
final atlas = await renderer.renderBatch(
  lenses: [
    (
      region: leftSourcePixels,
      size: leftLogicalSize,
      shape: const StadiumBorder(),
      material: DropletMaterial.frosted,
      quality: DropletQuality.reference,
      direction: TextDirection.ltr,
      viewportClamp: null,
    ),
  ],
  dpr: devicePixelRatio,
  retain: true,
);
```

For multiple live `DropletGpuSurface` widgets sharing one source, an opt-in
`DropletGpuAtlasScope(source: source, child: ...)` shares the renderer, source,
blur cache and a coalesced `renderBatch` across descendants. Eligible members
join one atlas batch per frame and stay on portable fallback until that batch
is published. A scope batch failure calls `onGpuError` and keeps members on the
portable path until the scope is re-enabled or remounted.

Retention keeps the last completed atlas. Repeating its immutable inputs
returns an independently owned image handle. Replacing the source pixels,
changing any lens or style, disabling retention, or closing the renderer
releases the cache. A clone of the same source image can reuse it. The
foreground stays in Flutter and each lens samples the original background,
including where two lenses overlap. Await active renders before calling
`setSource` or `close`. A context, import or submission failure is observable
to callers of this expert API.

## Shader generation

The optional package compiles the portable explicit shader profiles into
one native bundle. The generator checks the ordered uniform slots and
packs 42 floats for ordinary optics or 53 for press lighting. Both GPU
projects derive their bindings from the same portable writes. The package
also derives the specialised fragment sources, checks their hashes and
records the compiled bundle identity in `shaders/production.bundle.json`.
Generated GPU shaders explicitly sample level zero on images with mipmaps,
preserving bilinear refraction when a decoded image is used as input.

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
bundle is regenerated with the pinned compiler. The current record covers the regenerated bundle and its explicit shader inputs. The regression
uses isolated temporary copies, no Flutter or shader compiler. The package is non-published pending
acceptance.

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
actual GPU setup or rendering fails. The integration suite includes atlas tile comparisons, 16 optical profiles, lifecycle coverage and a
source/quality pressure test. The latter checks actual output pixels, immediate stale-frame
rejection, child state preservation, disable fallback and disposal during
pending work. Widget tests cover eligibility, high contrast, fallback and disabled behavior.

## Native evidence

See the [benchmark instructions](example/tool/PRODUCTION_BENCHMARK.md),
[macOS trials](../../reference/results/gpu-atlas-2026-12-27/mac-wave3-summary.json),
[Android emulator trials](../../reference/results/gpu-atlas-2026-12-27/android-wave3-summary.json)
and [optical comparisons](../../reference/results/gpu-atlas-2026-12-27/optical-results.json).
The measurements cover the development renderer. Emulator timings cannot
predict phone performance. An unchanged atlas can avoid a draw entirely.
