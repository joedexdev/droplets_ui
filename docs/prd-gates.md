# PRD gate audit

[PRD §17](../PRD.md) governs acceptance. This table retains the December
8–10 assessments and incorporates the later Android and theme evidence where
applicable. The December 24 Gallery/CLI and source-audit evidence is recorded
in [current status](STATUS.md); it does not close these comparative or physical
gates. See also [Source33](acceptance.md).

The [December 19 preview](beta-progress.md) adds Mac range timings,
texture lifetime evidence, a joined rim pixel fixture and release builds
for macOS and web. The comparative performance and fidelity gates stay open.

| PRD gate | Status | Evidence / remaining work |
| --- | --- | --- |
| API-01–05/07 | PARTIAL | `pkg/droplets_ui` exports and conventional Flutter constructors; theme, motion, native controls and contextual shorthand tests. A generated API snapshot and clean consumer are checked. Broader style tokens remain open. |
| API-06/08 | PARTIAL | Native typed overlays/controllers, action/slide lifecycle and gallery; menu, popover, popup, search and expansion tests pass in 59-test portable suite, Components native Windows viewport interactions passed; route optical morph and change governance not complete. |
| ARCH-01/02 | PARTIAL | Shared generated GLSL, common Dart physics, optional separate GPU transport mechanically derived; no mandatory GPU dependency. Atlas/planner and complete backend policy not accepted. |
| Research and license | PARTIAL/BLOCKED | `reference/upstream_manifest.json`, `NOTICE.md`, exact six complete pinned source trees (zero missing blobs after recovery), original 21-page inventory in `rc1-parity.md`. Pinned alternative `liquid_glass_renderer` 1.0.0-dev.3 declares real Impeller/Flutter GPU glass on macOS/iOS/Android, fake glass on web; Windows not declared. Source recovery is not runnable dependency closure, licensing approval or a benchmark. Nested license review, distribution license and publishing remain open. |
| OPT-01/02/03 | PARTIAL | Isolated native explicit profiles, pressed and ordered overlap, efficient edge frost MAE 2.666543/p95 8, generation and GPU custody. General transforms, shadow/environment capture, alpha/color and all profiles/DPR still open. |
| GEO-01 | PARTIAL | Explicit unions, retained mixed-color groups and simultaneous drags with up to five bodies. Android covers both themes and fixed native input bounds. Arbitrary live merge and rotation/shear remain open. |
| MOT-01–04 | PARTIAL | Analytic spring and retarget tests; suite 10 Date Reel catch/cancel, native staggered glyph pixels, nested Menu, Action and recorded popup return geometry pass. Matched upstream normal-speed trajectories, complex glyph shaping and broader interruption coverage remain. |
| SRC-01 | PARTIAL | Explicit image ownership and supported live/scene paths; actual moving pixels and coalesced capture publication. General age policy, ambiguous targets, unsupported external texture and nested/rotated cases not closed. |
| RND-01/02/05 | PARTIAL | Local explicit/live and portable fallback, ordered overlap and disjoint fallback grouping. Identity degradation excluded from parity; planner, arbitrary live geometry and capability matrix incomplete. |
| RND-03 | PARTIAL | Retained scene image and geometry invalidation; exact DPR1/2 equivalence and no inherited rebuild on fresh capture. Atlas and demonstrated raster-tail benefit unresolved. |
| RND-04 | PARTIAL | Regenerated optional GPU nine-profile parity, native generation/lifecycle and retained immutable output. Real overlapping pressure, resized cases, interactive press and sustained comparative benefit not yet accepted. |
| RES-01/02 | PARTIAL | Program cache, per-surface mutable handles, one inflight scene capture and optional GPU backpressure. Resource stress, bounded allocation instrumentation, texture lifecycle on all platforms unresolved. |
| QLT-01 | PARTIAL | Deterministic hysteresis/opt-out tests, actual FrameTiming scope, cohesion auto integration. Real pressure/recovery and visual stability/benefit not yet accepted. |
| DIA-01 | PARTIAL | Bounded compile-time mapping/filter/capture/bind aggregates; 5 enabled diagnostics tests pass. Actual instrumented moving live and retained scene reports complete (907/1821 cycles); directLive and moving multi-scene preflight failures retained. See `performance-milestone.md` for counts, wall spans and 53 hash-verified original archived files. Controlled overhead, source-age and moving scene capture measurements remain open. |
| CMP-01–03 | PARTIAL | Surface, lens, group, explicit cohesion and Motion Studio native evidence. General merge and foreground optical geometry remain. |
| CMP-04–16 | PARTIAL | See [native controls](rc1-native-control-gates.md): 22 component catalog entries, 55 placements of 54 pinned variants, 62/62 native scoped gates including recorded stretch, foreground refraction, Gather/Sweep, Date Reel, radial Card, optical range, group transfer and nested submenu. Full reference composition, actual matched trajectories, every variant's optical interaction and all-platform acceptance remain open. |
| FID-01–03 | PARTIAL | Pinned 13-fixture corpus, explicit/live/GPU metrics. Native 50-image opaque clip control and actual optical trajectory/displacement 14-state DPR1/2 pass (centroid fix, max straight-edge alpha error .5, displacement max .154335 physical px); original failed images retained. Suite 9 repeats 24 exact-zero fractional scene/explicit comparisons, Sweep prefilter and control witnesses. Full matched reference pages, normal-speed phases, general transforms/higher DPR and full numerical domains remain open; no threshold relaxation. |
| PERF-01/02 | PARTIAL | Historical sustained retained and paired frozen-bundle protocol. Earlier matched Windows short screen failed fractional phase for both freshness cohorts; subsequent short screen 6 passed all eight sampled optical gates after explicit mapping correction. Both clip and full-frost candidates remain rejected; their strict paired exact-pixel gates failed. No current equivalent-quality sustained ranking; adapter execution, frozen current binaries, actual hardware counters and broader devices pending. |
| A11Y-01 | PARTIAL | Native focus/keyboard/RTL, semantics and reduced-motion tests; comprehensive text scale, high contrast, screen reader, platform/device testing outstanding. |
| SEC-01 | PARTIAL | Offline runtime, typed image ownership/disposal and notice ledger; dependency/license audit and all-platform capture failure/resource testing remain. |
| Platform support | PARTIAL/BLOCKED | Earlier Windows and current web release builds passed. Linux native fixtures and physical Android rendering passed scoped checks. Full catalog browser coverage, macOS/iOS and broader device coverage remain open. |
| Release quality | PARTIAL/BLOCKED | Docs, examples and pinned CI are in place. The remote runner could not start because of account billing settings. Remaining platform gates and distribution review stay open. |

Full gate history at `c4eb778` (historical archived revision c4eb7780c8e8fe2e3b375141e26f03395100218a; source path docs/prd-gates.md, not part of the public Git history).
