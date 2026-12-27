# Choosing a scene source

These APIs are in the GitHub preview. The [live Gallery](https://droplets.makerr.site/)
uses the portable renderer and ships WebAssembly with a JavaScript fallback.
The pub.dev runtime at 0.1.0-dev.2 and source installer at 0.1.0-dev.3
predate this preview. For the new APIs, use a local path dependency on
`pkg/droplets_ui` in a checkout of this repository.

| Background and lenses | Choose | Why |
| --- | --- | --- |
| Immutable image you own | `LiquidImageSource` | Share the image handle so matching frost can reuse its blur. |
| Decorative animation | `LiquidScene.painted` | Supply a `CustomPainter` with a repaint listenable. The wallpaper and lenses share the same frame. |
| Static widget background | `LiquidScene` | Retain the full image as lenses move. Invalidate the controller when the source changes. |
| Small glass controls over changing widgets | `LiquidScene(regionalCapture: true, …)` | Capture only the region the lenses can sample. |
| Live lenses that stay separate throughout the animation | `LiquidGroup.disjoint` | Share backdrop input where the compositor supports it. Use a regular group when lenses can overlap. |

## A localized overlay

```dart
LiquidScene(
  controller: sceneController,
  background: animatedContent,
  regionalCapture: true,
  child: Align(
    alignment: Alignment.bottomCenter,
    child: LiquidButton(onPressed: onPlay, child: const Text('Play')),
  ),
)
```

Call `sceneController.invalidate()` when the source pixels change and dispose
the controller with its owner. The scene expands the capture around the sampling
area, aligns all four edges to a 16-pixel grid and uses 64-pixel buckets to
reduce recapture during small movements. If the bucket exceeds 75% of the
source, the runtime tries a tighter aligned crop. Large regions, unsupported
transforms and consumers requiring the full frame fall back to full capture.

A separate control for adaptive rendering is `LiquidQualityController(shedEffectsFirst: true)`.
It reduces reflection, press lighting and frost sampling under sustained
pressure. Explicit quality choices stay fixed.

## What the device tests measured

On 27 December 2026 the development renderer ran on a Xiaomi M2007J22G
(Android 15, Mali-G57, Vulkan, 60 Hz) with Flutter 3.50.4. The
[eight-lens fixture](../pkg/droplets_ui/example/lib/portable_scene_benchmark.dart)
used five rotated trials per mode, one second of warmup and three seconds
of measurement. Median raster p95 was 19.55 ms for independent live
lenses, 4.33 ms for disjoint live lenses and 2.84 ms for a painted scene at
2.75 DPR. [Android frame timings](../reference/results/portable-scene-2026-12-27/android-profile.json)

The [regional fixture](../pkg/droplets_ui/example/lib/regional_capture_benchmark.dart)
ran 48 rotated trials per device. For localized moving glass over animated
content, the 64-pixel setting used 19.3% of the original capture area
and reduced Android raster p95 from 4.08 to 3.09 ms. On a static source,
moving the lenses caused 16 recaptures versus zero with full retention.
[Android trials](../reference/results/regional-capture-2026-12-27/android-profile.json)
and [macOS trials](../reference/results/regional-capture-2026-12-27/mac-profile.json)
include the other cases.

The default opt-in bucket matched full capture in the three scene checks
at DPR 1, 1.25 and 2 on both Android Vulkan and Apple M5 Metal. Some other
Metal cases differed by one channel level inside the lens.
[Pixel comparisons](../reference/results/regional-capture-2026-12-27/pixel-gates.json)

These short native trials characterize specific fixtures. They do not measure
browser throughput, energy consumption or sustained thermal behavior. The
[optional GPU package](../pkg/droplets_ui_gpu/README.md) is a separate native
experiment. It batches lenses and can reuse an unchanged atlas.
