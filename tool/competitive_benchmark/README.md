# Competitive benchmark audit and reproducible next steps

Source-only audit, 2026-12-08. No timing data was collected by this work.
The original shader benchmark is runnable tooling, not a substitute for a
matched full application comparison.

## Checkout update · 2026-12-20

All six pinned checkouts now pass the offline tree check. Use
`python3 -B tool/sync_references.py --restore` to populate missing folders.
See the [source review](../../docs/reference-porting-review.md) and
[current results](../../docs/widgets-first.md). The earlier missing blobs
described below were local to the December 8 audit.

## Alternative Flutter renderer — historical blocker

The research clone `.research/renderer` resolves to
`9292da98aa1b07953cab098b725a988546f22414`. Its worktree contains only
`.git`; it is a partial clone. The Git tree lists:

- `packages/liquid_glass_renderer/pubspec.yaml` and
  `lib/liquid_glass_renderer.dart` (package paths).
- `example/integration_test/benchmark_test.dart`,
  `example/lib/performance_probe.dart`, `example/tool/benchmark.sh`,
  `example/tool/parse_benchmark_results.dart`, and
  `example/tool/results/{performance-audit,shared-layer-performance}.md`.
- `.github/workflows/benchmark.yaml`, and nested licenses for the
  renderer and third-party Flutter/Inigo Quilez code.

Offline object checks verified that the package manifest, public export,
benchmark test, performance probe and shell runner are absent blobs.
The exact render-object blob and package Apache-2.0 LICENSE are present.
Only that render-object Dart source was present among the inspected
package lib Dart and manifest paths. No matching cached liquid package was
found in the default Windows Pub hosted directory. This is not proof
that an alternative cache cannot exist.

Recheck without accidentally lazy-fetching objects:

```powershell
$env:GIT_NO_LAZY_FETCH='1'
git -C .research/renderer rev-parse HEAD
git -C .research/renderer ls-tree -r --name-only HEAD
git -C .research/renderer show HEAD:packages/liquid_glass_renderer/pubspec.yaml
git -C .research/renderer show HEAD:packages/liquid_glass_renderer/example/integration_test/benchmark_test.dart
git -C .research/renderer show HEAD:packages/liquid_glass_renderer/lib/src/rendering/liquid_glass_render_object.dart
```

The retained render object explicitly distinguishes real GPU matte plus
final shader filter from fake blur plus surface shader. It caches geometry
identities, transforms and matte revisions, uses a seeded backdrop pass and
sizes captures from shape bounds. Do not benchmark fake glass or force a
different source strategy to make a speed comparison. Exact dependency
versions, required SDK flags, public widget constructors, native support
and upstream benchmark commands cannot be established from missing blobs.
No dependency or package API has been invented.

Practical route after separately authorized hydration: obtain the exact
missing Git objects and locked dependencies, verify nested notices and
the example's benchmark/test source; materialize a separate ignored
checkout; run its actual native profile probe (not debug integration
timings). Add a common scene adapter only after reading the public API.
Use the same SDK/engine/device, a no-effect baseline, one and four
nonoverlapping lenses, retained and actually moving source, identical
physical pixels/DPR and fixed quality. Require output-pixel gates before
claiming equivalent quality; document alternate renderer appearance as
non-equivalent if it cannot match the original optics. Record actual
source capture or age when possible and distinguish live from explicit
source semantics. Do not silently compare retained snapshots to live
scrolling. Collect independent >=30s profile trials after >=5s warmup,
alternate order, keep raw UI/raster/cycle/RSS data and exact artifact hashes.

## Original WebGL2: what is locally runnable

The original audit used an ignored `.research/original` checkout at
`54339a38f2c8df4fd52243ece1e813cc4eeeaa86`. The original site requires
the pinned pnpm lockfile, React/TanStack/Vite and related dependencies;
no node_modules directory was present. Its actual engine
`src/components/liquid-glass/engine.ts` uses partial texSubImage2D uploads
(1699–1704), mip regeneration, bounded scissor draws (2755–2758) and rAF
scheduling. The existing repository runner
`tool/reference_capture/capture.mjs` extracts exact committed VERTEX and
FRAGMENT shaders and supplies synthetic textures and uniform fixtures.
It forces SwiftShader and PNG readback; it is an optical reference, not
timing evidence.

The original site's dependency-free instrumentation scripts
`.research/original/perf/glass/gpu.mjs` and `perf/lib/cdp.mjs`
are present. Once an actual pinned production site build is available,
`node perf/glass/gpu.mjs --url http://127.0.0.1:5211 --to 0.8`
times individual draw/upload/mipmap/clear calls during slider motion.
The default CDP launcher is macOS Chrome/ANGLE Metal-specific and uses
a phone-style viewport; it must be deliberately adapted for Windows.
It does not check GPU disjoint or enforce bounded pending query count,
and aggregates durations across contexts by rAF count. Use it as
diagnostic instrumentation, not an end-to-end comparative result.
`perf/glass/twin.mjs` is a scissor/pixel proof tool, not timing.
The site's production build/serve dependency closure is not available
offline in this audit; do not run install or fetch as a workaround.

## New isolated synthetic shader workload

Use Node 22+ from the repository root. The parser check and
`test_b01_motion.py` read the pinned engine with `git show`. A fresh clone
omits `.research/original`. For the synthetic workload alone, the following
one-time setup fetches the commit without checking out or executing site
code. Skip this step if the local research repository already has the pin.

```bash
git init .research/original
git -C .research/original fetch --no-tags --depth=1 https://github.com/bilalgursen/liquid-glass.git 54339a38f2c8df4fd52243ece1e813cc4eeeaa86
```

Only measured or smoke runs require Chrome. The parser check works offline
once the pinned source is available.

```powershell
node tool/competitive_benchmark/run_original.mjs --software --check
node tool/competitive_benchmark/run_original.mjs --software --fixture edge-isolated-1x --freshness retained --warmup 1 --seconds 2 --out .dart_tool/original-software-smoke
node tool/competitive_benchmark/run_original.mjs --hardware --fixture edge-isolated-1x --freshness retained --warmup 5 --seconds 30 --out .dart_tool/original-retained-1
node tool/competitive_benchmark/run_original.mjs --hardware --fixture edge-isolated-1x --freshness scroll --warmup 5 --seconds 30 --out .dart_tool/original-scroll-1
```

Use `--browser <path>` if required. `--check` parses composed source
without launching a browser. Each actual invocation owns one browser,
one temporary profile, local file page and bounded CDP connection. No
dependency installation or remote app requests. Browser close and
targeted owned-process fallback clean up; never terminate the user's
existing Chrome. Hardware mode rejects unverified/software renderer
strings; software mode is diagnostic only. Optional `--queries`
requires EXT_disjoint_timer_query_webgl2; use separate instrumentation
trials because queries change overhead.

The tool mechanically reuses the existing reference driver's exact
initialization, backdrop and material-uniform mapping and reads pinned
shader objects, with no lazy fetching. It supports the original 320×224
single-layer phase-zero edge, frost, radial and bezel fixtures (DPR 1/2
where fixtures exist). Each trial moves a lens sinusoidally. Retained mode
uploads/mipmaps source once; scroll mode updates a horizontally wrapped
opaque 2D source and uploads/mipmaps it each phase. Each phase composites
the source and shader canvas. Phase-zero PNG source/composite/layer,
renderer string, configuration, raw samples, shader/source/tool hashes
and logs are retained. This deliberately excludes full engine scheduling,
DOM capture, foreground text, scissor optimization, partial uploads,
multi-layer ordering, frost prepass and environment capture. It is an
explicit-texture shader workload, not actual upstream site throughput.

Metrics: source stage, WebGL submission, 2D composition submission, cycle
submission and rAF interval (wall-clock). Optional timer query covers
WebGL upload/mipmap, uniforms, clear and draw; it excludes 2D capture,
composition and browser presentation. Disjoint invalidates accumulated
samples, outstanding queries are capped at 32, unresolved/skipped counts
are reported. No synchronous readback during measured phase. rAF intervals
are not actual presentation FPS, and submission times are not GPU time.
No browser RSS or hardware counter equivalence with Flutter is asserted.

This is not currently a matched Flutter performance scene: existing
portable benchmark uses a different ListView, foreground, dimensions and
motion. For a defensible cross-runtime comparison, create a separate
Flutter app rendering the exact phase-zero fixture source PNG at
320×224, same lens and material mapping as existing reference pixel
tests, no foreground, same horizontal source offset and sinusoidal motion.
Match actual committed phase and physical geometry, require pixel parity
on phase 0 and sampled moving phases, then compare complete application
throughput/latency, not WebGL query time against Flutter raster wall
time. Full browser-vs-native comparison requires separately instrumenting
both actual applications and documenting browser/engine overhead.

No runtime execution or comparative performance data is claimed here.
