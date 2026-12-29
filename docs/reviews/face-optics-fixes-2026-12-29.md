# Final re-review — face optics fixes (`0.2.0-dev.1`)

Date: 2026-12-29
Reviewer: independent review sub-agent
Scope: current uncommitted working tree in `liquidglass_ui_public` (HEAD `be54534` plus working changes), not an older commit. Read-only review: no runtime/tool edits, commits, pushes, adb, or worktrees.

## Result

No high/medium blockers found in the F1–F8 fixes or in the gamma-prefilter integration on the current tree.

## Verification performed

- `dart tool/generate_shaders.dart --check` → pass ("Deterministic candidate and legacy source checks passed")
- `dart tool/generate_cohesion_shader.dart --check` → pass (chained check exit 0)
- `dart tool/generate_merged_shader.dart --check` → pass
- `dart tool/frost_optimization/check_arithmetic_generator.dart` → pass
- `flutter test test/droplet_gamma_prefilter_test.dart test/droplet_face_optics_test.dart test/droplet_material_fidelity_test.dart test/droplet_material_hybrid_test.dart` → **24/24 passed** (covers F2 reflection, F4 default prefiltered gamma, F6 vertical-side hairline, F7 scalar spill, F8 right-vs-left kit rim, all 8 shader variants loading/compiling, live face ABI, and F5 sequential dye/clear/explicit-dye assertions).
- `python3 pkg/droplets_ui_cli/tool/build_registry.py --check` → exit 0 (registry matches current pubspec/shaders/source)
- `python3 pkg/droplets_ui_cli/tool/gallery_recipes.py --check` → exit 0
- Did not rerun the full 55-test author set, static analysis, or any benchmark; no benchmark claims are made from unit/widget tests.

## F1–F8 disposition

- **F1 resolved.** Preset legacy optics restored (`frosted: 1.8/1.0`, `hybrid: 1.8/1.5`, `frostedDark: 2.3/1.0`, `hybridDark: 2.6/1.0`); `DropletFaceProfile` carries the exact upstream face values separately. Cohesion/merged shaders untouched; non-edge (`radial`/`bezel`) and tinted paths do not bind face uniforms (`_isEdgeFrost` guards binding), so no face calibration leaks into legacy consumers.
- **F2 resolved.** Reflection block emitted only for `_reflection` variants (non-press and press), reads `uDetail.w` (bound from `o.reflection`) and `uEnvironment.z` (`o.reflectionReach`), uses `faceAround` on `uInput`, and is absent from non-reflection variants. Pixel test confirms red neighbour reflection.
- **F3 resolved.** Prefiltered `faceAround` now performs one `sampleBlurredAt(p)` read decoded with `faceDecodeBlur`; spill is at most 4 `uBlurred` reads in the 12 px rim band (3 when hue low, 0 extra when `spill == 0`) and 1 in the interior. Non-prefiltered/live `faceAround` is a 2-tap diagonal average; non-prefiltered residual remains documented as a disclaimer.
- **F4 resolved.** `prefilter_gamma.frag` is declared in `pubspec.yaml` and mapped in CLI registry; `DropletShaderPrograms.loadAsset` awaits `warmUpPrefilterGamma()` before resolving any `_frost` + `_prefiltered` program. `PrefilterKey` is now 4 ints with rounded gamma ×10000, threaded through `SharedExplicitBlur.acquire`, `DropletSceneFrame.prefilteredForSigma`, `_ExplicitPainter`/`_blurredForExplicit`, and `_RenderScenePaint` cache keys. Encoder power-encodes straight RGB premultiplied by alpha before the Gaussian; shader decodes `pow(straight, 1/gamma)` preserving alpha; `decodeGamma` is forced to `1.0` when prefilter returns null and raw `image` is used. Default prefiltered pixel test passes.
- **F5 resolved.** Calls are deterministic/synchronized for tracked tint (`a→b→restore` clear), explicit `dye:` is not clobbered by later `tint:` copies, and `clearDye:` is available; tests cover sequential updates, clear/restore, and explicit dye preservation.
- **F6 resolved.** `_FaceHairlinePainter` draws straight top/bottom at `capAlpha`, full straight vertical sides at `flankAlpha` for their full height, and 6-segment corner arcs evaluated with `|sin(theta)|` normalY; gated on loaded `program != null`, not high contrast, edge-frost only. Vertical-side pixel test passes. The documented brightness-derived page-luma approximation remains as a stated disclaimer, not a blocker.
- **F7 resolved.** Spill contribution is multiplied by `uFaceMeta.z`; pixel test confirms `0.0 < 0.5 < 1.0`.
- **F8 resolved for the reported omissions.** Kit branch adds back-side rim darkening and `_press` aim lean; right-vs-left rim pixel test passes. Residual scope note: non-press kit constants remain curated rather than fully uniform-driven, but the reported equations now match the cited upstream constants and the docs no longer rely only on centre-pixel evidence.

## High-risk checks

- **Alpha/gamma correctness:** encode divides premultiplied RGB by alpha (guarding near-zero alpha), applies power to straight RGB, re-premultiplies; decode divides by blurred alpha before inverse power. Fallback null path uses `decodeGamma = 1.0`, avoiding inverse-gamma corruption of raw straight images.
- **Lifetime/ownership:** in `_createGammaBlur`, `picture`, `encoded`, blur `picture`, and shader are disposed in `finally` only after both `toImageSync` calls return independent images; returned image ownership matches existing caller contracts (`SharedExplicitBlur.release`, scene LRU/oversized disposal, per-surface `_blurred` clone disposal).
- **Budget:** gamma path computes extent/bytes through `prefilteredBlurExtent` before allocating and honors `maxBytes`; scene cache eviction/oversized-slot and byte accounting are unchanged and gamma-keyed. GPU prefilter helper has no gamma parameter but has no in-repo callers and is not on the runtime path.
- **Lazy loader race:** concurrent prefiltered program loads await the single shared `_gammaLoading` future; a failed warm-up resets `_gammaLoading` and `loadAsset` removes the failed future from `_programs`, so retry is possible; no prefiltered program resolves before `_gammaProgram` is ready.
- **Asset copy/PUB payload:** `prefilter_gamma.frag` and `carousel_edge.frag` are declared in `pkg/droplets_ui/pubspec.yaml`; CLI `build_registry.py` maps `prefilter_gamma.frag` to `droplet_prefilter.dart` and the decoded registry payload contains all 39 current shader files and matches current core files; both registry checks pass. Actual `dart pub publish --dry-run` was not run in this review (root owns final payload verification).

## Non-blocking observations

- `DropletFaceProfile` dartdoc still says the prefiltered explicit shader "reuses the separable linear blur sampler"; after F4 it uses the gamma-encoded prefilter and inverse-gamma decode. Update the comment before publish.
- The gamma prefilter encoder samples the source once at the downsampled extent before the Gaussian (single bilinear fetch) rather than power-encoding at full source resolution; this is an approximation at very high frequencies and is not covered by a checkerboard/high-frequency test.
- `createGpuPrefilteredBlurImage` is not gamma-aware (no callers in this repo).
