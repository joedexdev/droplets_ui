# Pinned alternative Flutter renderer: source audit

Audited 2026-12-08. Scope: the PRD's `liquid_glass_renderer` reference,
not the other four alternative Flutter packages. Source authority is the
tree at commit `9292da98aa1b07953cab098b725a988546f22414` in
`https://github.com/whynotmake-it/flutter_liquid_glass.git`, matching
`reference/upstream_manifest.json` and the local
`.research/renderer` HEAD. No checkout, builds, installs, benchmark runs,
or production edits were made. No speed ranking is supported.

## Exact source custody

Paths in this document are relative to `packages/liquid_glass_renderer/`.
The following objects were present and read using
`git --no-lazy-fetch cat-file -p <blob>`:

| Path | Blob |
|---|---|
| lib/src/rendering/liquid_glass_render_object.dart | 9e64f535163f8ec5ae7547805887e21a27ced25f |
| lib/liquid_glass_renderer.dart | bff3f3a26ec77aa109a07d22f91c4a64d64bb289 |
| example/integration_test/benchmark_test.dart | a70176f14e0183de5da92fdab42e40a2f345c60e |
| pubspec.yaml | 113dbcd879de492ded3705c9652e053478f3c484 |
| example/pubspec.yaml | ea2121dcad6f1d105ba3e4f5d55ef5466de07453 |

Each path/blob mapping came from the pinned tree or the verified local
object inventory. Line anchors below refer to that exact revision.

## Rendering, geometry and capture contracts

The public barrel exports `LiquidGlass`, `LiquidGlassLayer`,
`LiquidGlassBlendGroup`, `LiquidGlassCapture`, `FakeGlass`,
`LiquidGlassSettings`, `LiquidGlassAppearance`, `LiquidGlassColorModel`,
`LiquidGlassVisibility`, and oval/rounded rectangle/rounded superellipse
shape types. This confirms the named API, but does not establish the
missing capture class's constructor or image-lifetime semantics.

The render-object implementation contains these mechanisms:

| Anchor in lib/src/rendering/liquid_glass_render_object.dart | Observed behavior |
|---|---|
| 24–52 | Capture sizing contract includes material contour, backdrop sampling reach and exterior shadows; retained frames distinguish empty, idle and active. Hidden drawable shapes keep a previous encode while idle, but unhide requires geometry cache rebuilding. |
| 106–126 | Bounds collection excludes detached, unsized and unpainted registrations; gathers shape data, resolves geometry-to-layer transforms and transforms/combines bounds. |
| 343–383 | Seeded backdrop pass planning is skipped when disabled, reach is nonpositive, or already inside a seeded fractional-opacity pass. An enclosing capture suppresses nested seeding. Pass sizing is retained to avoid repeated bucket resizing. |
| 385–428 | Uniform compositor movement updates the retained effect-layer offset. Paint prepares geometry, paints the glass effect, then paints foreground in its original ancestry. |
| 431–498 | Collection is separated from effect paint: update paint order, track onstage membership, poll relative transforms, rebuild geometry if necessary, collect transformed bounds, commit inputs, reset compositor translation, update ancestor clips. |
| 568–628 | Encoded input snapshots reuse existing entries and compare render-object identity, geometry-cache identity and exact matrix entries. |
| 630–699 | Compositor poll uses last committed frame, rather than possibly stale encode, as baseline; mismatched contributor membership, cache/revision, child transforms or missing transforms prevent translation reuse. |
| 701–746 | A shared translation requires all matrices to differ only by x/y translation (other matrix entries within 1e-6), and all deltas agree within 1e-6. |
| 748–773 | Encoded matte reuse additionally requires matching object identities, matte revisions and translated bounds. |
| 777–797 | Before submission, sync composition opacity and ancestor clips, then handle shared translation or invoke the miss handler. |
| 850–886 | Material outset, sample reach and shadow bounds are distinct; effectBounds gathers cached shape data and expands for all three. |
| 1012–1019, 1046–1097 | Disposal covers composition/clip resources; geometry link maintains registration, dirty state and paint ordering. |

These are useful independent design anchors: separate encode snapshots
from current committed geometry; prove shared transforms before reusing
retained layers; bound sampling by actual effect reach; keep foreground
ancestry and clip synchronization. They suggest experiments for our
diagnostic-backed optimization, not permission to copy code or an
assertion that our capture/render semantics are identical. In particular,
the geometry rebuild internals, actual GPU matte allocation/batching,
capture freshness and nested capture behavior require the missing
implementation objects. Only the caller-side contracts are established.

## Benchmark entry point and limitations

`example/integration_test/benchmark_test.dart` is locally present, unlike
the earlier broad evidence-ledger blocker. It is an application entry
point with `Future<void> main()`, not a conventional testWidgets test.

* Lines 12–44: exact defines are
  `LIQUID_GLASS_BENCHMARK_SCENARIO` (default staticSingle),
  `LIQUID_GLASS_BENCHMARK_WARMUP_SECONDS` (3),
  `LIQUID_GLASS_BENCHMARK_MEASURE_SECONDS` (8) and
  `LIQUID_GLASS_BENCHMARK_REPETITION` (1).
  Native configuration on method channel
  `dev.liquid_glass_renderer/benchmark` can override them.
* Lines 49–101: wait for first frame and warmup; optional native trace mode
  gates scene start on a file and emits repeated adjacent windows
  (default 500 ms) with frame counts and optional GPU busy time. Trace
  and normal measurements are different workflows.
* Lines 104–218: normal run attempts memory stabilization before sampling,
  subscribes to scheduler FrameTiming, counts vsync separately, marks
  measurement start/end, records build/raster/total microseconds per
  frame, native memory and optional command-buffer GPU data; emits schema
  5 JSON and summary. Android additionally chunks frame/memory output
  because logcat truncates long lines. Summary falls back to vsync tick
  count if timings are empty: that is not proof of rendered frame throughput.
* Lines 221–232: percentile uses sorted values and rounded
  `(length - 1) * percentile` index; empty samples yield null.
  A comparison should recompute a common percentile from raw samples.
* Lines 235–315: optional native Metal command-buffer intervals provide
  union busy time and window metadata; missing plugin/platform failures
  mark unavailable. Memory stability attempts up to three five-second
  intervals, requiring absolute slope <=2 MB/s and recent footprint
  range <=16 MB; unavailable sampling is not zero memory.
* Lines 511–601: two-second reversing animation controller and separate
  one-pixel pulse in a RepaintBoundary keep static scenarios on real
  vsync without rebuilding their glass subtree. Trace-gated workload
  does not run until the gate opens.
* Lines 630–664, 778–818: staticSingle uses
  `LiquidGlass.withOwnLayer` and rounded superellipse radius 32;
  plainStatic uses the tile without glass. translatedSingle moves shape
  within its layer; ancestorTranslatedLayer moves the layer itself;
  scaledRotatedSingle applies rotation and nonuniform scaling to a
  rounded rectangle. These are different invalidation workloads.
* Lines 818–1108: grouped versus independent 4/8/16-motion, shared
  backdrop, sparse shapes, relative merge, resizing, fake/real and
  scrolling/idle app scenarios offer useful separate workload categories.
  They are not yet mapped to our exact geometry, material or captured
  source pixels.

The upstream shell runner, workflow and parser have not been inspected
in this audit. Do not invent invocation flags or assert its host build
configuration, trace tooling or independent repetition policy from the
entry point alone.

## Version and platform scope

The exact package declares version **1.0.0-dev.3**, Dart
`>=3.13.0 <4.0.0` and Flutter `>=3.47.0`. The example declares Dart
`>=3.13.0`, Flutter `>=3.47.0`, and a path dependency on the renderer.
The package depends on SDK Flutter GPU and flutter_gpu_shaders ^0.5.2;
the package manifest says real glass requires Impeller and Flutter GPU
on macOS/iOS/Android. Web is declared as fake-glass fallback.
Windows and Linux are not declared package platforms; a native Windows
comparison is not justified by this manifest. The real final-render
shaders are deliberately not ordinary pubspec runtime-effect shaders:
the manifest says they cannot be expressed in SkSL and are built by a
hook into build/shaderbundles/*.iplr. Only the fake surface shader is
listed under the ordinary shaders key. Actual hook behavior and native
SDK build compatibility are not verified here. The manifest specifies
constraints, not a resolved dependency lock or measured engine build.

For real-glass comparison, first obtain the actual dependency and tool
closure and verify an upstream-supported backend on the same physical
device as our build. Web fake glass must be labeled separately, with no
quality-equivalent real-renderer ranking. Compare source age, geometry,
material/optical output, capture/clipping, DPR, foreground and motion
phase before accepting comparable subsets. Use separate fresh processes,
same build mode and measurement windows, raw timing samples, and report
GPU busy time only when the same metric is available for both. Static
retained workloads and active invalidation workloads should have separate
results. No build, runtime fidelity check or timing is available here.

## Missing objects and retrieval blocker

The local repository is a partial clone (origin advertises blob:none).
An initial and post-fetch `git --no-lazy-fetch cat-file --batch-check`
reported these exact pinned objects missing:

| Path | Blob |
|---|---|
| lib/src/internal/render_liquid_glass_geometry.dart | a89d88aeeafa10f3bfa62c9e8b35ebd0ecc81e96 |
| lib/src/internal/flutter_gpu_geometry_renderer_native.dart | 6e84b75e6987f9eb8b5f6071c6815a9ec214fd09 |
| lib/src/internal/capture_pass.dart | c3270823758f107fa935f6ac80f2dd0874c6ee4c |
| lib/src/liquid_glass_capture.dart | 2d586878b882e74602c5d2b2d713498e5f52b2ce |
| test/src/backdrop_optimization_test.dart | 0b997d79d81e68822c789d973b2136783abd2c5b |
| README.md | 8232862770eba9d33d6c7be37d26717fa141bfff |
| example/tool/benchmark.sh | 68d67927fadea2dca74d941f5d113488f4d45d58 |
| repository-root .github/workflows/benchmark.yaml | 95a7fc516b2e62113d7d35f55c44f3c5c310c7c5 |

One authorized normal Git retrieval was attempted against the exact
origin, with the eight OIDs above as arguments:

```text
git --no-lazy-fetch fetch --no-tags --no-write-fetch-head --no-recurse-submodules origin <eight exact blob OIDs above>
fatal: bad revision 'a89d88aeeafa10f3bfa62c9e8b35ebd0ecc81e96'
error: https://github.com/whynotmake-it/flutter_liquid_glass.git did not send all necessary objects
```

Exit 1. Subsequent no-lazy inventory confirmed all eight missing; no
broader fetch or alternative retrieval was attempted. Additional local
inventory found the following absent objects (not requested remotely):

| Path | Blob |
|---|---|
| lib/src/rendering/liquid_glass_layer.dart | a2302675d7902c305cadb42c8f8eb65e2e70f25b |
| lib/src/internal/flutter_gpu_geometry_renderer.dart | 6ae33838bcc6726a33c99d151eb39bceaca7a882 |
| lib/src/internal/flutter_gpu_geometry_renderer_web.dart | 38a23c1c611873401019e355c97cc04ef42326 |
| example/integration_test/geometry_batch_test.dart | d4014926f75ea375940ff57128e152a7c21ebf7a |
| example/integration_test/liquid_glass_capture_test.dart | 53088f15a4923bf24e28697596977720c10c94e2 |
| test/src/geometry_submit_batching_test.dart | c9d00f583c7b714e203d655e2eb4ea0156e0fb09 |
| test/src/geometry_texture_reuse_test.dart | ebdd27f65163828031b4a9e9c31c43e38cc3cf74 |
| lib/assets/shaders/gpu/geometry_fragment.glsl | f8d8e7fef9dc549bbb953347106e1f5b644505aa |

The parser is listed in the tree as
`example/tool/parse_benchmark_results.dart`, blob
`1ced96d4657c49c7a5e5bcd412be427892bede54`; its local availability
was not checked. The package's third-party license entries were listed
but their contents were not audited. No source reuse is authorized by
this audit alone.

The PRD's alternative geometry/capture implementation and optimization
test audit remains incomplete because of the above missing objects.
The current available render-object, public barrel, package metadata
and benchmark entry point are independently verified and can guide the
next experiment without asserting a competitor performance result.
