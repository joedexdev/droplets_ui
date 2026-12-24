# Production full-source allocation planning

Source increment for PRD RND-03 / RES-01 / RES-02 / DIA-01. Implementation
and focused tests are authored; runtime validation and comparative performance
measurements must be performed in the exclusive validation slot.

`LiquidScene` still captures only its own explicitly scoped background
repaint boundary. Every descendant scene consumer shares the same retained
full-source image; the existing foreground isolation, shader coordinate
mapping, image cloning and disposal contracts are unchanged.

The internal `SceneFullCapturePlan` is now the actual allocation plan
used before `RenderRepaintBoundary.toImage`. It caches the logical size,
requested capture ratio and caller's `maxPixels`. Stable configuration
reuses the plan on a content recapture; geometry-only invalidation continues
to reuse the retained image without any capture. A changed size, DPR or
budget selects a new plan. No demand registration or renderer API is added.

The previous area-only calculation could exceed a one-texel budget even
before rasterization: a 1×4 logical scene, requested ratio 3 and
`maxPixels=1` produced a ratio of 0.5, requesting a 1×2 image after ceiling.
The production planner checks actual outward-rounded dimensions, preserves
the established uniform ratio when valid and reduces it via a bounded search
when the allocation would exceed the limit. A conservative 8192-pixel axis
limit bounds narrow, oversized scene allocations independently of area.
This is a software policy, not a detected device texture capability.
The pinned Flutter implementation calls
`OffsetLayer.toImage(Offset.zero & size, pixelRatio: ...)`, then
`scene.toImage((pixelRatio * bounds.width).ceil(), ...)`. A returned image
whose dimensions differ from the plan is rejected and disposed before
publication. Asynchronous configuration checks continue rejecting obsolete
size/DPR/controller/budget results.

With `LIQUID_PROFILE_DIAGNOSTICS=true`, the existing internal
`LiquidSceneFrame.diagnosticSourceWitness` includes the actual full-source
plan, requested/effective ratio, allocation size, estimated RGBA bytes,
plan reuse and declared content revisions at capture and publication.
These are bounded primitive snapshots, not per-frame logs or CPU readback.
Declared invalidation revision is separate from geometry notifications and
internal rescheduling. A capture completed while newer content is pending
still follows the existing asynchronous previous-source policy; the witness
marks the newer declared revision rather than calling the result current.
There is no current-frame or presented-frame freshness claim. The estimate
is for one RGBA image, not total GPU memory, in-flight allocation, mipmaps,
or distinct allocations retained by detached consumers.

## Focused verification

* `test/liquid_scene_capture_plan_test.dart`: ordinary integer-grid parity,
  one-texel thin-scene regression, conservative dimension cap, fractional
  sizes, budgets, configuration matching and returned-size rejection.
* `example/integration_test/scene_test.dart`: actual native capture under
  a one-texel budget, coalesced recapture and geometry-only retention.
* `example/integration_test/scene_generation_diagnostics_test.dart`:
  real captured marker pixels and optical draws, plan reuse on content
  recapture and independent declared-content revision.

The regional planner, reservation and ticket helpers remain experimental.
A complete pre-capture demand registry, compatible optical mappings and
measured equivalence are still prerequisites to enabling cropped or atlas
sources; no arbitrary widget/compositor capture, atlas writes, source-age
measurements or performance win are claimed by this increment.
