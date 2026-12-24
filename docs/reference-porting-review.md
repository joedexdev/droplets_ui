# Reference porting review — first complete-tree pass

## Pin refresh check · 2026-12-20

`python3 -B tool/sync_references.py --check-updates` verified all six
local trees (3,297 blobs). React HEAD eb79ea7, liquid_glass_widgets
396d45e and Liquidum 0d0ff01 differ from the manifest. Renderer, g1455
and easy still match. No pins changed. See the
[check output](../reference/results/widgets-controls/references.jsonl).


All six exact revisions in `reference/upstream_manifest.json` are locally
readable without lazy retrieval. This review identifies mechanisms, not speed
rankings. No upstream implementation was copied into production in this pass.
Comments containing upstream device timings are not our benchmark evidence.

| Reference | Observed approach | Candidate for our architecture | Constraint |
| --- | --- | --- | --- |
| Original Liquid Glass | Web engine plus shared live-demo registry | Fidelity target and responsive catalog | Browser timing is not directly comparable to native raster duration |
| liquid_glass_renderer | Retained clipped capture pass; low-resolution geometry matte and reusable GPU textures | Bound captures and retain geometry independent of material/source | Impeller/Flutter GPU support, texture ownership and transform freshness |
| g1455 | One recorded backdrop picture, atlas slots, retained atlas layouts and hardware-specific resolution policy | Multi-surface regional capture/atlas experiment | Per-slot bleed and mapping; current frame must not sample a stale slot |
| liquid_glass_widgets | Disjoint backdrop layer hoisting and frost budget; lightweight shader | Group only nonoverlapping compatible surfaces; specialize exact no-dispersion case | Nested composition, clipping, offscreen registration and optical model differ |
| Liquidum | Shared glass backdrop, separate frost passes and label-mask atlas | Foreground warp experiment and shared compatible frost work | Label semantics and freshness must remain intact; no visual-only replacement of interaction |
| liquid_glass_easy | Live shader filter on Impeller, captured source on Skia, retained shape bakes | Shape-only cache and renderer-specific mapping | Engine differences, transform correctness and cache reference counts |

## Evidence anchors (relative to pinned repository root)

* Original: `src/site/component-grid.tsx`, `src/docs/demos.ts`,
  `src/site/doc-page.tsx`. The same live widget supplies the card preview and
  documentation demo. Our nine-demo catalog follows this pattern independently.
* Renderer: `packages/liquid_glass_renderer/lib/src/internal/capture_pass.dart`
  computes region plus bleed, clips to enclosing screen clip, snaps outward to
  physical pixels and updates retained layers during compositing.
  `internal/backdrop_seed.dart` plans bounded passes, rectilinear transforms and
  target-size hysteresis. `internal/flutter_gpu_geometry_renderer_native.dart`
  uses reusable low-resolution geometry mattes and a bounded texture ring;
  comments explicitly warn that scene references may outlive ring entries.
  `internal/render_liquid_glass_geometry.dart` separates relative transform
  polling and geometry cache rebuilding. `internal/retained_glass_clip.dart`
  tracks common and individual clip ancestry.
* g1455: `lib/src/proxy/proxy_pipeline.dart`, `proxy_atlas.dart`,
  `proxy_resolution.dart`, `proxy_retention.dart` (same directory), and
  `lib/shaders/glass_surface.frag`. Stable logical keys select atlas slots;
  bleed is part of the capture footprint and displaced texture coordinates are
  clamped to their own slot. Retention avoids unnecessary repacking. Do not
  import the hardware cost table as a measured result on this machine.
* Widgets: `lib/src/renderer/glass_backdrop_group_boundary.dart` tracks
  hoisted layers and excludes offscreen or overlapping incompatible candidates;
  `glass_frost_budget.dart` is a scoped budget. `shaders/lightweight_glass.frag`
  has separate optical paths including a no-extra-tap case when coordinates
  match. This is not evidence that removing a tap in our different model is
  pixel-identical.
* Liquidum: `lib/src/glass_backdrop.dart` maintains backdrop ownership and
  snapshots; `lib/src/glass_render.dart` owns frost layers, shaders and label
  atlases; `shaders/glass.frag` samples label masks and bounded shape arrays.
  Inspect exact label generation and input mapping before a foreground port.
* Easy: `lib/src/widgets/lens/liquid_glass_shape_cache.dart` acquires/releases
  shape bakes and allows explicit exclusion. `lib/src/widgets/render/`
  `impeller_liquid_glass_lens.dart` consumes the live backdrop through
  ImageFilter.shader; `skia_liquid_glass_lens.dart` uses captured input with
  blur/border composition. `lib/assets/shaders/metaball_glass.frag` supports
  geometry field textures and analytic paths.

## Experiment order and acceptance

1. Establish repeatable same-source baseline pixels and freeze the current
   baseline. Isolate arithmetic changes with the original strict paired gate.
2. Benchmark region-bounded capture and retained layout separately on moving
   and static sources, at mixed DPR, fractional transforms and clipped edges.
   Verify exact source coordinates, clip ancestry and no self-capture before
   measuring. This is the highest architectural potential for multi-surface
   scenes, not a proven win. Do not downsample the reference tier to obtain a win.
3. Test shape-only geometry cache on stationary geometry/moving backgrounds,
   moving geometry and high churn; record texture lifetime and process memory.
4. Compare specialized shader paths and shared frost work only at matched
   optical output. A passing scene with one surface does not prove overlap or
   nested composition. The sharp-elision rerun remains experimental.
5. Evaluate foreground warping independently from native hit testing and
   accessibility. Preserve the full PRD and its numeric fidelity thresholds.

For competitive measurements, match renderer capabilities, viewport/DPR,
source images and motion, scene count/geometry, material and optical error,
warmup and run duration. Report fallback modes separately; never rank an
unsupported renderer against true glass. The renderer package's documented
GPU route requires an appropriate supported target; this Windows host alone
cannot certify its mobile/macOS runtime. Further source and nested-license
review and execution are outstanding. This is a prioritized engineering
study, not a completed exhaustive comparative benchmark or a license decision.
