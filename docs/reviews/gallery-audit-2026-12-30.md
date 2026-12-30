# Gallery Catalog Audit & Coverage — 2026-12-30

- **Repository:** `liquidglass_ui_public` (working tree based on `5593e3b`; Pearl branding and v2 social asset preserved; unrelated concurrent runtime/benchmark edits left untouched).
- **Scope:** Gallery catalog inventory and browser-release manifest, preview/source/install/use/semantics gates, browser smoke build-artifact hashes, CLI recipe/source and shader checks, and Gallery documentation snippets. No runtime controls, demos, README/version/pubspec/root-owned files were edited by this task.
- **Mode:** Static/source + focused unit/widget/snippet verification and manifest generation only. No full browser walkthrough, visual comparison, Wasm/JS runtime capture, native device run, or performance measurement was performed in this pass.

## Exact catalog coverage

Source: `pkg/droplets_ui/example/lib/component_catalog.dart`, `catalog_reference_content.dart`, `pkg/droplets_ui_cli/gallery_commands.json`, `pkg/droplets_ui_cli/lib/src/registry.g.dart` (via `build_registry.py`) and `pkg/droplets_ui/shaders/`.

| Measure | Count |
| --- | ---: |
| Component pages | **33** |
| Route placements (heroes + variants) | **92** |
| Hero placements | **33** |
| Variant placements | **59** |
| Distinct demo source files | **71** |
| CLI recipe source entries | **71** |
| Source CLI installable items | **38** |
| Declared runtime shader assets | **40** |
| Guide routes | **6** |

Verified page layers remain Primitives (4), Controls (13), Navigation (7), Motion (5), Blocks (4). Every component page has a `catalogReferenceContent` article; every article has description, use/not-for, usage snippet, notes, properties, accessibility and limitations. Every route placement has exact source bytes, a CLI recipe whose IDs all exist in the registry, a `droplet add ...` command matching `gallery_commands.json` and `catalog_cli_commands.g.dart`, and a recipe shader list whose files exist and match the embedded registry payload. The `Menu · Button group` shared-source placement and the `Floating Tab Bar` reuse of `tabs action-target` remain explicitly documented.

## Inventory tooling and pinned distinction

- `tool/audit_catalog_inventory.py` keeps its **default pinned reference mode unchanged** (requires `.research/original` at `54339a38...`; 25 upstream pages, 54 variant sources, 55 variant placements).
- New `--current-catalog` mode audits the complete current Flutter catalog without the private upstream checkout and emits `schema: catalog_browser_manifest/2` with `scope: current-catalog`, canonical `sourceDigest`, exact SHA-256 maps for all 71 sources and 40 shaders, CLI recipe map, 38 CLI items, 33 pages and 6 guides. It fails on missing/unregistered sources, missing CLI recipes or stale generated commands, unknown/undeclared/mismatched recipe shaders, and count drift.
- Generated complete manifest for the root/browser run: **`reference/catalog-browser-manifest-2026-12-30.json`**.
- `pkg/droplets_ui/example/tool/browser_release_smoke.mjs` now accepts the complete current manifest (and retains the legacy pinned schema for historical comparison records). For the current schema it verifies all 71 source assets against manifest SHA-256 and release build bytes, verifies all CLI recipe IDs/commands against `gallery_commands.json` and `catalog_cli_commands.g.dart`, verifies every recipe shader's raw GLSL source SHA-256 against the manifest and structurally validates the Flutter-compiled JSON release asset (`format_version`, non-empty backend shader code), recording source and compiled-asset SHA-256 separately (`report.catalogShaderAssets`) without claiming raw-byte or semantic source equivalence, requires 33 pages / 92 placements / 71 sources / 38 CLI items / 6 guides, and walks all 33 component pages plus 6 guides (including Source CLI and Credits guides). `catalog_interactions.mjs` gained audited interaction plans for the 15 Flutter-only/newer assets so interaction coverage assertion accepts all 71 sources.

## Strengthened coverage gates

- `catalog_route_source_audit_test.dart`: fails on missing route registration or CLI source mapping (bijection between 71 entry sources and `catalogCliItemsBySource`), mismatched CLI commands, missing or stale bundled shader bytes for all declared `.frag` files, missing per-route `Live preview: <source>` stage semantics / reduced-motion hint / explicit child nodes, and missing Preview, Code, Install editable source, Try it, Installation, Usage, Accessibility or Current limitations sections in copied page Markdown.
- `tool/test_catalog_inventory.py`: verifies manifest counts, exact source SHA-256, CLI command shapes, shader lists, separate pinned-reference metadata, and negative missing-route/CLI/shader cases.
- `pkg/droplets_ui/example/tool/compiled_shader.mjs` + `compiled_shader_test.mjs`: accepts a real Flutter compiled shader JSON fixture and rejects empty/invalid JSON, missing `format_version`, missing backend, and empty/non-string shader code. Structural validation is not runtime shader correctness proof.
- `pkg/droplets_ui/example/tool/build_artifacts.mjs` + `build_artifacts_test.mjs`: `browser_release_smoke.mjs` records `report.buildArtifactSha256` at startup for `main.dart.js`, `main.dart.wasm`, `main.dart.mjs`, `flutter_bootstrap.js` and `shiki_tokenize_worker.js` (all five required in release mode; missing/mutated artifact fails closed). Tests cover exact hashes, mutation sensitivity per file and fail-closed missing files.

## Verification performed in this pass

- `python3 -B tool/audit_catalog_inventory.py --current-catalog` — passed; manifest generated with exact counts above.
- `python3 -B -m unittest discover -s tool -p 'test_catalog_inventory.py'` — passed (3 tests).
- `python3 -B tool/agent_docs.py --check` — passed (38 components, 43 files).
- `python3 -B pkg/droplets_ui_cli/tool/gallery_recipes.py --check`, `python3 -B pkg/droplets_ui/example/tool/sync_cli_commands.py --check`, `python3 -B pkg/droplets_ui_cli/tool/build_registry.py --check` — passed earlier in pass.
- `dart run tool/check_catalog_snippets.dart` from `pkg/droplets_ui/example` — passed: 487 documented property identifiers resolve in the reviewed public API; 52 displayed Dart snippets compile against current public Flutter APIs across all 33 component articles and Dart guide snippets.
- `node --test pkg/droplets_ui/example/tool/build_artifacts_test.mjs` plus existing catalog harness tests (`catalog_index_navigation_test.mjs`, `catalog_return_witness_test.mjs`, `catalog_group_pointer_witness_test.mjs`, `catalog_interaction_capture_metadata_test.mjs`, `catalog_range_witness_test.mjs`, `catalog_slide_witness_test.mjs`) — 44 tests passed.
- Dart formatter/analyzer and route audit: `dart format test/catalog_route_source_audit_test.dart`; `flutter analyze --no-pub test/catalog_route_source_audit_test.dart` — no issues; `flutter test --no-pub test/catalog_route_source_audit_test.dart` — **2/2 tests passed** (all 92 placements / 71 sources, exact bundled source, CLI copy, accessible labelled preview + reduced-motion hint, shader bundle membership, and Try it/Installation/Usage/Accessibility/Current limitations Markdown headings).
- Fixed variant detail routes in `component_catalog.dart` to inherit their parent page's reference article (`_articleForEntry`), so every variant article exposes install, usage, API, accessibility and limitations instead of only hero pages.
- `flutter test --no-pub test/catalog_reference_article_test.dart test/component_catalog_test.dart test/all_catalog_variants_test.dart test/catalog_variant_controls_test.dart` were not run in this pass (focused route/snippet gates and full browser walk remain root's post-freeze gate).

## Unverified / remaining

- **Full browser walkthrough was not run here** (parallel builds/runtime edits active): no guarantee for final Wasm/JS release, mobile/desktop screenshots, browser interactions or guide clipboard copy. Root must run `browser_release_smoke.mjs --scope catalog --catalog-manifest reference/catalog-browser-manifest-2026-12-30.json` against the frozen final build (with `shiki_tokenize_worker.js` present) and inspect `report.buildArtifactSha256`, `catalogManifest`, `catalogPreviews`, `catalogInteractions`, `catalogCodeCopies`, `catalogGuides` and `catalogFailures`.
- Full visual/pixel equivalence, motion parity, native platform and performance evidence remain separate from this static/doc audit and are not claimed.
- Existing catalog statement: `DropletFloatingTabBar` remains an editable Gallery helper composition (`tab_bar_support.dart`), not a promoted public package API; the manifest and page copy reflect that honestly.
- Concurrent runtime edits by other agents may change source hashes; regenerate the manifest after the tree freezes if any of the 71 demo sources, CLI recipes or shaders change (the browser runner fails closed on stale hashes).

## Same-build targeted browser retries (later 2026-12-30)

After the `build/` reset, reports from the earlier full catalog walk were
unavailable. On `release-c89031e` with the complete manifest, targeted
same-build retries verified **3 component pages / 8 placements** (Surface 1;
Button group 4; Accordion 3) and **3 guide routes** (Introduction, Building a
screen, For AI agents), 0 failures. Harness fixes: current guide heading
witnesses and merged mobile `Back Back ...` AX label matching with the strict
top-left hit-region filter preserved. Sanitized reports/screenshots and exact
coverage/residuals are in `reference/results/catalog-2026-12-30/`. The
remaining **30 component pages / 84 placements** and dark/code/interaction
cohorts are **not yet verified** in this pass.


## Full catalog run on frozen release-c89031e (2026-12-30)

Same-build sanitized reports are in `reference/results/catalog-2026-12-30/`.
Full desktop/light and mobile/light walks each executed all 33 component pages
and 6 guide routes (153 step records per viewport) with
`--catalog-continue --catalog-code --catalog-interactions` and the complete
33-page/92-placement manifest retained.

- **Aggregated genuine coverage after same-artifact targeted retries: 32/33
  component pages, 6/6 guides, 90/92 placements, 90/92 non-partial interaction
  records, 58/59 variant code/return checks, 0 runtime network/console errors.**
- Full-run failures were harness interaction-recipe/index-scroll defects and
  were fixed and revalidated by selected retries except the two `input`
  placements.
- **Residual actual app defect:** `input_basic_demo.dart` wraps `EditableText`
  in `Semantics(label:'Email')` without `enabled:true`; frozen web AX/DOM marks
  the textbox disabled, pointer clicks and Tab traversal cannot focus it, and
  typed input is impossible. `select_search_demo.dart` has the same missing
  `enabled:true` pattern; its browser recipe now verifies open + visible city
  selection and explicitly does not fake filter typing (widget test covers it).
  Suggested fix: add `enabled:true` to those two demo `Semantics` wrappers (or
  wrap `DropletEditableText` editor in `Semantics(enabled:true)`), rebuild,
  regenerate hashes, and rerun `--catalog-selected-pages input`. **92/92 is not
  claimed until that rebuild/retry completes.** Dark cohorts remain unrun.


## New artifact targeted delta (3ebdc58 / release-dev3)

Root fixed enabled semantics (`droplet_editable_text.dart`, select-search
demo) and rebuilt. Targeted same-artifact retries for `input,select` on
desktop/light and mobile/light passed **9/9 steps, 0 failures, 5/5 placements
and interactions, 3/3 code/returns**, including real native Select-Search
filter typing (`Ankara` typed, `Berlin` removed, `City, Ankara` selected) and
Input typed/replaced values with strict focus. The temporary disabled-textbox
proxy/Tab fallback was removed from the harness. `dev3-source-delta.json`
proves 70/71 demo source hashes + all shader/CLI hashes unchanged (only
`select_search_demo.dart` demo source changed). Combined with old c890 90/92
(unchanged source proof): 33/33 pages, 92/92 placements, 92/92 interactions,
59/59 variant code/returns across the two light viewports; guides remain 6/6
from old artifact (only dev.3 version strings changed). Dark cohorts unrun.
