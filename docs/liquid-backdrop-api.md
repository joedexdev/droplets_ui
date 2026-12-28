# Scoped backdrop source API (SRC-01 / API-07)

The advanced library exposes a typed source descriptor and a bounded
`DropletBackdrop` adapter. Existing `DropletSurface`, `DropletScene` and
`DropletImageSource` call sites retain their behavior. The adapter
selects and feeds the existing optical renderer. It does not invent a new
capture mechanism or publish an internal scene image to application code.

## Local and caller-retained image

```dart
import 'package:droplets_ui/advanced.dart';

// The image owner supplies the actual content generation and image mapping.
DropletBackdrop(
  source: DropletBackdropSource.local(
    id: 'wallpaper',
    image: DropletImageSource(wallpaperImage),
    coverage: const Rect.fromLTWH(0, 0, 300, 200),
    contentGeneration: wallpaperGeneration,
  ),
  request: DropletBackdropRequest(
    sourceId: 'wallpaper',
    outputBounds: const Rect.fromLTWH(20, 30, 100, 48),
    inputBounds: const Rect.fromLTWH(10, 20, 120, 68),
    contentGeneration: wallpaperGeneration,
    quality: .reference,
  ),
  builder: (context, result, child) {
    // The supplied child includes the actual passive optical layer if the
    // request can be satisfied. It contains only foreground if rejected.
    return result.isAvailable
        ? child
        : Tooltip(message: result.availability.name, child: child);
  },
  child: content,
)
```

The caller's source coverage maps to the supplied `DropletImageSource.region`
in pixels. The adapter verifies that the requested input contains the output
and fits inside the coverage, then crops the output's region proportionally
to the actual image. `DropletSurface(renderer: .explicit, source: ...)`
consumes that mapping. The original image remains caller-owned, and the
ordinary surface clones and releases its own handle. Keep the caller's handle
alive while its descriptor is installed. A disposed handle is invalid caller
usage, not an independently detectable release-mode condition.

`DropletBackdropSource.retained` accepts a caller-owned snapshot and declared
content generation, optionally with a capture timestamp. A strict request
requires equality with the requested generation. The explicit
`allowPreviousGeneration` policy accepts exactly one preceding **content
generation**, never a guessed previous display frame or a future generation.
`allowUnverifiedRetained` with no requested generation accepts an unverified
retained snapshot. A local source always requires an equal declared generation.
These are owner-supplied values, not independently verified image contents or
a guarantee about wall-clock latency.

## Existing scene and implicit compositor

Use `DropletBackdropSource.scene(id: ...)` below a real `DropletScene`. The
adapter consumes the nearest scene's published retained frame and maps the
declared scene-local output/input rectangles using the published capture
plan's actual uniform raster scale. Flutter scales the source before
rounding its texture allocation outward; the extra fractional edge texel
is not a larger logical source. Both rectangles must map to nonempty
regions within that allocation. Caller-owned local/retained images still
use their explicitly declared coverage-to-region mapping.
The scene must already own and capture the background; no extra capture is
performed by the adapter. The caller must update the mapping when the surface
moves, and must explicitly invalidate the scene when its background changes.
The adapter listens to published capture replacements and preserves its
foreground subtree. This path intentionally uses the existing explicit image
renderer, not the ordinary scene render object's automatic transform mapping.

An untagged scene accepts only `allowUnverifiedRetained` with no requested
generation. To opt into numbered requests, supply both
`DropletScene(sourceId: 'wallpaper', contentGeneration: wallpaperGeneration, ...)`
and `DropletBackdropSource.scene(id: 'wallpaper')`, with a request for the same
source ID and latest declared generation.

Advance the nonnegative generation whenever the background pixels change.
Revisions must increase within the scene identity's lifetime. The adapter
compares the nearest scene identity, latest owner declaration, and published
capture's recorded generation and internal invalidation epoch. Requesting an
older number cannot relabel an old capture as current.
`allowPreviousGeneration` permits the already published capture of exactly one
preceding declared generation while the latest is pending. Greater gaps,
future revisions and untagged captures cannot satisfy a numbered request.
A bare `controller.invalidate()` withdraws numbered freshness until a higher
generation is declared. Geometry-only invalidation preserves the image.

A tagged capture invalidated during its asynchronous request is discarded.
Configuration changes (identity, controller, view, size, ratio or budget) also
reject obsolete in-flight captures. Unready matching requests report
`unavailableScene`. Results expose `sceneCaptureGeneration`, a successful
publication sequence within the boundary lifetime, `sceneCaptureRequestedAt`,
the UTC wall-clock time immediately before requesting the image, and
`scenePublishedAt`, the UTC publication time. These are independent of
diagnostics and owner generation. They are neither display-frame counts nor
GPU completion timestamps; the system clock can adjust wall-clock times.

The scene does not reliably observe arbitrary descendant paint or external
content mutations. The owner declaration is a contract, not independent pixel
verification. Implicit scene surfaces retain their existing latency-tolerant
retained path.

Use `DropletBackdropSource.compositor(id: ...)` with output bounds beginning
at the local origin and no explicit input coverage or numbered generation
requirement. The adapter checks the actual engine shader-filter capability
and passes `renderer: .backdrop` with a null image to DropletSurface. The
existing live renderer resolves its transform at composition time. The source
result has no image pixel region, coverage, color space, or generation. The
adapter rejects extra input coverage requests because it cannot establish
exact compositor coverage. No readback or artificial texture exists.

## Result and failure semantics

The required builder receives the source-selection result and the actual
subtree to display. The result contains the descriptor identity and kind,
availability reason, engine compositor capability, actual view ID, requested
and selected quality, available coverage and mapped pixel region, image color
space, declared generation/time and ownership/freshness category as applicable.
It does not expose a transferable scene-image lease or native GPU handle.
Return the supplied subtree synchronously and preserve its layout constraints;
do not cache it as an image lease.

A rejected request keeps the same ordinary foreground without drawing a
substitute optical layer. Source ID/view mismatch, unsupported composition
ancestry, invalid bounds/mapping, insufficient coverage, stale/unavailable
content, unsupported compositor and size-constraint mismatch have distinct
typed reasons. Invalid output bounds leave layout to the parent. An available
source is only an eligible input binding; it does not certify successful
shader load, actual optical draw, exact GPU sample coverage or presentation.
The existing DropletSurface shader-load, unsupported-shape and high-contrast
fallbacks remain applicable. The foreground is independent of the passive
optical layer and is not clipped to its shape by the adapter.

## Scope and remaining gates

This is an actual bounded source-to-surface integration, not a full
PRD section 7.1 planner. It accepts axis-aligned mappings declared by the
caller for local/retained images, with fixed output sizes; arbitrary
transforms, scene/view ancestry transfer, automatic route/background capture,
precise sample footprint validation, cross-layer capture, atlas allocation,
and platform/external texture sampling remain unsupported. Tagged source IDs
match the nearest scene declaration, not a global registry. Untagged scene
IDs remain caller labels. Nonempty composition ancestry is rejected. A caller's
content-generation declaration is not evidence of presented-frame freshness.
The adapter does not autonomously switch sources; the caller selects a new
descriptor after an unavailable result. Actual optical output, renderer
fallback reason and measured freshness still require native acceptance
evidence; result availability cannot substitute for it.

Focused widget tests: `pkg/droplets_ui/test/api/liquid_backdrop_test.dart` and
`pkg/droplets_ui/test/api/liquid_scene_freshness_test.dart`.
They cover the actual renderer selection and mapped region, source ownership,
generation policy, foreground persistence, view/coverage/ancestry rejection,
implicit compositor capability and the real asynchronous retained scene.
The capture-plan test checks uniform mapping with rounded and one-texel
allocations; the native `example/integration_test/scene_test.dart` fixture
checks a real published marker image, explicit surface mapping, input/view
rejection, geometry reuse and budget-change replacement. This correction
is scoped to the explicit backdrop adapter; ordinary implicit scene
consumers retain their existing mapping and need separate validation.
Run them with the pinned Flutter SDK in the serial validation slot.
