# Full catalog walk + same-artifact retries — 2026-12-30

Artifact: frozen `release-c89031e` (`pkg/droplets_ui/example/build/web`) with the
complete manifest (33 component pages / 92 placements / 71 distinct sources /
6 guides / 40 shaders). All runs used `--catalog-continue --catalog-code
--catalog-interactions`, retained the full manifest in `report.catalogManifest`
(selected subsets in `selectedPages` / `selectedGuides`), and are sanitized
only by replacing local absolute paths with `<PRIVATE>` / `<PUBLIC>` / `<HOME>`.

## Reports (failed steps retained honestly)

| File | Scope | Result |
| --- | --- | --- |
| `full-desktop-light/report.json` | complete desktop/light walk | 153 steps, 19 failures (interaction recipe mismatches + 2 index-scroll failures) |
| `full-mobile-light/report.json` | complete mobile/light walk | 153 steps, 17 failures (interaction recipe mismatches) |
| `retry1-desktop-light/report.json` | badge, select, search, input, toast, menu, dialog, surface, introduction | failures fixed except input + select_search/menu_sides/dialog (fixed in retry2) |
| `retry1-mobile-light/report.json` | badge, select, search, input, toast, menu, dialog | same |
| `retry2-desktop-light/report.json` | select, input, search, menu, dialog | all pass except input hero + input variant |
| `retry2-mobile-light/report.json` | select, input, search, menu, dialog | all pass except input hero + input variant |

Aggregated across the full walk + retries for this same artifact:

| Measure | Desktop/light | Mobile/light | Total |
| --- | ---: | ---: | ---: |
| Component pages verified | 32/33 | 32/33 | missing **input** |
| Guide routes verified (rendered headings + clipboard markdown) | 6/6 | 6/6 | 6/6 |
| Route placements verified (preview + interaction + code where variant + return) | 90/92 | 90/92 | **90/92** |
| Interactions verified (non-partial) | 90 | 90 | **90/92 placements** |
| Variant code-copy/source checks | 58/59 | 58/59 | 1 missing (input variant, because interaction aborts before Code) |
| Variant return witnesses | 58/59 | 58/59 | 1 missing (input variant) |

**Missing on both viewports: `input` page hero (`input_basic_demo.dart`) and
`input/input_basic_demo` variant (2 of 92 placements; 1 of 59 code copies).**
Dark-theme cohorts and non-catalog gallery targets were not part of this pass.

## Harness-only fixes validated in retries

- Guide heading witnesses updated to current guide sections (Introduction,
  Building a screen, For AI agents) and AI clipboard markdown check.
- Desktop index rail reset to top before locating virtualized earlier rows
  (fixes Surface / Introduction after Dialog / Floating Tab Bar).
- Mobile merged `Back Back ...` AX names accepted with strict top-left hit
  region preserved.
- Interaction recipes matched to current accessible names/roles: Badge
  label+value merge, Badge Dock `Selected: ... New`, Select trigger label,
  Search result-dismissal witness, Toast merged live-region status, Toast
  custom merged status, Menu Sides `up/left/right/down` enum state and menu
  close waits, Menu Options `Refresh ⌘+R` shortcut pattern, Dialog
  replace-selection with platform Meta+A (`commands:['selectAll']`), touch
  typing for search fields, Select · Search cities open + visible city
  selection.

## Remaining real app defect (blocks genuine 92/92 interactions)

`input_basic_demo.dart` wraps a raw `EditableText` in `Semantics(label:
'Email', ...)` without `enabled: true`. On the frozen web build Chrome AX
reports the textbox as `{disabled: true}` and the real DOM `<input>` has
`disabled=true`; real pointer clicks and 86 Tab key traversal attempts cannot
focus it, so `Input.insertText`/char key events never reach the field. The
empty-submit validation (`Subscribe` → `Enter your email address.`) IS
observed, but typed-invalid/corrected typing cannot be genuinely verified.
`select_search_demo.dart` has the same `Semantics(label: 'Search cities', ...)`
wrapper issue (AX textbox `disabled: true`); its browser interaction recipe now
verifies popover open + visible city selection and explicitly notes that the
disabled AX filter field is not faked (widget test covers filtering).

Suggested root/owner fix (requires rebuild, not applied here): pass
`enabled: true` on those two demo `Semantics` wrappers (or make
`DropletEditableText` expose `Semantics(enabled: true, ...)` around its editor),
rebuild, regenerate manifest hashes, and rerun `--catalog-selected-pages input`
(and select_search filter typing if restored). Do not claim 92/92 until then.


## New artifact targeted retry (public 3ebdc58 / private release-dev3)

Root accepted the verified Input/Select-Search semantics defects and fixed them
in public commit `3ebdc582fac1f306bf958be197368028386855d8` with a fresh build
at `PRIVATE/build/fidelity-05/release-dev3` and manifest
`dev3-catalog-manifest.json`. Old 90/92 reports remain labeled as the old
`release-c89031e` artifact and are not relabeled.

New same-artifact targeted retries `dev3-retry-desktop-light/report.json` and
`dev3-retry-mobile-light/report.json` ran
`--catalog-selected-pages input,select --catalog-code --catalog-interactions`
on the complete 33-page manifest:

- Both viewports: **status passed, 9/9 steps, 0 failures, 5/5 previews,
  5/5 interactions state-witnessed, 3/3 variant code copies and returns.**
- Restored strict real typing: Input typed `not-email` / replaced with
  `sample@example.com` (with real native editor focus); Select Search typed
  `Ankara` into the native filter, witnessed `Berlin` absent, then selected
  `Ankara` with trigger witness `City, Ankara`. Disabled-textbox pointer-proxy
  exception and Tab fallback were removed from the harness.
- Added `pkg/droplets_ui/example/tool/catalog_select_search_recipe_test.mjs`
  asserting the real filter typing recipe and absence of the old exception.

**Source-hash delta proof (`dev3-source-delta.json`):** 71 demo sources in both
manifests; exactly **1 changed** (`lib/catalog_variants/select_search_demo.dart:
enabled:true`); **70/71 demo source hashes unchanged**; shader and CLI
manifests byte-identical. New artifact main/wasm/mjs/bootstrap/shiki hashes are
recorded separately. Public source diff also includes the central
`droplet_editable_text.dart` enabled-semantics fix, `catalog_reference_content`
dev.2→dev.3 version strings, and harness/recipe test changes.

**Aggregate exact delta (both desktop/light and mobile/light):**
old c890 artifact covered 32/33 pages (90/92 placements, 58/59 variant
code/returns); dev3 retry adds the 2 missing Input placements and re-verifies
Select's 3 placements with strict real filter typing + code/interactions on the
new artifact → **33/33 component pages, 92/92 placements, 92/92 non-partial
interactions, 59/59 variant code/returns** when combining old 90/92 + dev3
targeted delta with the 70/71 unchanged demo-source hash proof. Guides remain
6/6 verified on the old artifact (dev3 changed only `dev.2`→`dev.3` version
strings in reference content). Dark cohorts were not run; this is an explicit
same-artifact delta aggregation, not a relabel of old reports.


### Harness provenance for dev3 retry

Both dev3 reports record runner SHA-256
`125765672908977fd4bfcd7ef063a4f757dbe16f7da21118ee6bd3c1b0b5397e`
and recipes SHA-256
`cd94aa3fec4a298a97ac82f4542ade54bc1f2d4ed8a0032eed1400ddd2caa5dd`. `catalog_interactions.mjs` has working-tree-only selector
fixes after the `3ebdc58` freeze (autofocus active-editor typing for the
Select-Search filter, and punctuation-aware touch key codes for `@`/`.`); these
are harness-only and do not change the release build or demo source hashes.


### Shared-runtime scope

The 70/71 unchanged-source result concerns demo files, and CLI recipe equality concerns recipe inventory/commands. The shared DropletEditableText implementation and the generated CLI payload changed to supply enabled semantics; no whole-runtime equivalence is inferred from demo hashes. The dev3 Input/Select delta is verified directly on the rebuilt artifact, and all core/Gallery/CLI/consumer gates pass separately. This remains combined evidence across named builds, not a full single-build traversal or a dark-theme interaction certification.
