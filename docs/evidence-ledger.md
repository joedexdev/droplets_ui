# Research evidence ledger

All six repositories have local research clones at the recorded commits in
reference/upstream_manifest.json (ignored by Git). Source inventory and
selected entry points were inspected. A full line-by-line audit and package
version inventory remain pending; no competitor performance figures are adopted.

| Reference | Inspected source | Hypothesis to test |
| --- | --- | --- |
| Original (MIT) | engine.ts:1398–1428, GlassLens contract | Preserve rim falloff and signed bend; calibrated optical model still pending |
| Renderer (Apache-2.0 root) | packages/liquid_glass_renderer/lib/src/rendering/liquid_glass_render_object.dart | Cached geometry and GPU matte; compare simple and merged geometry |
| g1455 (MIT) | lib/src/proxy/proxy_atlas.dart | Deterministic padded shelf packing and area-based merge; test source age |
| Widgets (MIT) | test/perf/shader_tap_budget_test.dart | Numeric/tap-budget regression tests; measure real GPU cost separately |
| Liquidum (MIT) | lib/src/glass_backdrop.dart | Shared frost and backdrop reads; verify ordering, use per-scene ownership |
| Easy (MIT) | lib/assets/shaders/metaball_glass.frag | Analytic smooth-union gradient and derivative alternatives; compare accuracy and raster cost |

The original optical model now informs the shared production edge, radial,
bezel, frost and reflection profiles and bounded two-shape union. Numerical
comparisons against the pinned reference are in `production-milestone.md`.
The other repositories remain independent experiment candidates, not approved
implementations or measured competitive baselines.
Inspect nested third-party notices before any future reuse.

The renderer-convergence evidence is indexed in `renderer-convergence.md`.
`tool/competitive_benchmark/` contains source-audited pinned original WebGL2
synthetic comparison tooling; no current comparative timings are claimed.
The alternative Flutter renderer's partial clone is missing required package
and benchmark blobs, so an offline runnable competitor build is not yet
available. The synthetic original fixture is not equivalent to the complete
upstream React/DOM engine scheduling workload.
