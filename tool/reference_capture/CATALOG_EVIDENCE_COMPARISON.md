# Catalog evidence comparison index

`compare_catalog_evidence.py` is a read-only consumer of retained capture files.
It does not launch browsers, build, invoke tests, crop pixels, rescale images,
compute similarity scores, or rank renderers. Its output is a new JSON index of
actual evidence and explicit comparison gaps. Python 3.9+ standard library.

The separate `measure_catalog_pairs.py --index <verified-index> --out <new-json>`
consumer uses Pillow to recheck the actual PNG hashes and dimensions and
calculate absolute physical viewport RGB MAE/p95/max and changed-pixel counts.
These are descriptive composition differences, never optical acceptance.
Stage crops are restricted to the existing complete `stage-pixel-scope-candidate`
contract, equal observed integer extents, common source/phase/renderer, with no
resampling or best-fit alignment. No interaction phase pairing is inferred and
every output keeps `normativePass:null` and `rankingAllowed:false`.

## Invocation

From the repository root, using actual coverage indexes (produced by
`merge_docs_captures.py`) and actual Flutter `--scope catalog` reports:

```powershell
$r = 'reference/results/performance-milestone/rc1-validation'
python -B tool/reference_capture/compare_catalog_evidence.py `
  --reference-index "$r/canonical-light-coverage-3.json" `
  --reference-index "$r/canonical-dark-coverage-1.json" `
  --inventory "$r/rc1-catalog-inventory-2.json" `
  --flutter 'D:\liquid-reference-pinned-54339a38\flutter-docs-source-1\catalog-button-1\report.json' `
  --out 'D:\liquid-reference-pinned-54339a38\catalog-evidence-button-pilot-index.json'
```

The archived Button pilot is **diagnostic**, not the new release: it failed
overall on mobile return; its completed page/variant screenshots are real.
The six copied PNGs in `docs-baseline-button-pilot-1` alone are not a report.
Use the original D: report with its full hash/viewport/source custody. Replace
the audit and report arguments with the *actual matching release* audit and
report(s) for a fresh release. Supply additional `--reference-index` for the
expanded light/dark indexes when complete, with disjoint theme/viewport scopes.
The utility rejects overlapping indexes/reports instead of choosing a nicer
image. Merge reference attempts first. For Flutter, choose one actual report
per placement; reports must agree on build root and main JS digest. Use separate
indexes for different Flutter releases. Omit `--flutter` for reference-only gap
inventory. Output uses exclusive create; existing evidence is not overwritten.

## Identity and custody

- Recheck each retained reference manifest SHA against its merge run entry;
  call the actual merge/verifier again (including transient trace custody), and
  require identical selection, identity, route and placement records. Absolute
  paths from merge indexes must still resolve. Missing/tampered evidence fails,
  not silently replaced with a similarly named copy. Each canonical/expanded
  mode has its own build/content/visibility/asset identity; mixed renderer
  recovery remains labeled per run. Recipe evolution does not change the
  pinned placement inventory.
- Check clean tracked upstream HEAD and every raw pinned demo digest against
  the actual source audit. Compare the runner's normalized TSX digest separately
  (the audit hashes raw bytes). Retain the observed Code hash and actual Dart
  asset path/hash; require exact audited variant asset. Check retained Flutter
  main.dart.js and bundled asset bytes against their report hashes when present;
  absent build files are explicit gaps. Main JS + listed asset digests do not
  establish a complete Flutter build-tree digest.
- Verify original PNG digest, IHDR dimensions, viewport/DPR and time order;
  retain source report/manifest hashes, run/step/interaction statuses, actual
  GPU/browser/asset provenance, DOM observations, original frame paths and
  distinct interaction frames. Hash custody is not a signature, renderer proof,
  or pixel equivalence. The upstream merger verifies accepted coverage, not all
  optical states. A failed Flutter run is diagnostic, not accepted parity.
- Join on **(visibility mode, viewport, theme, page slug, demo ID)**. There are
  25 pinned routes, 21 component pages, 54 unique TSX IDs, 55 placements in the
  expanded inventory, and 36 canonical placements per viewport/theme. The
  shared group demo appears on two pages and is counted twice only as those
  distinct placements. The output lists both page keys. Over two themes and
  two viewports, canonical expected=100 routes/144 placements; expanded
  expected=100/220. A missing expanded index is 0 observed, not a copy of
  canonical. Flutter's extra `flutter-range` is reported separately (page and
  hero), not a mapped upstream component. The upstream `range-slider` ID is the
  pinned single-slider demo, not the Flutter two-thumb extension.
- Flutter `hero-<page>` is separate evidence, with actual hero asset and the
  pinned hero's audited variant asset shown. Even identical demo names are not
  proof that the independently implemented hero is the mapped stage. The
  mapped pair uses `variant-<page>-<demo>`, including the pinned hero's own
  explicit variant route; no fallback from missing variant to unrelated hero.

## Scopes (not rankings)

- `unpaired`: missing accepted reference selection or exact Flutter frame.
  Retained reference attempt metadata is still listed.
- `page-composition-review`: compare real full viewport page-top captures
  manually for overall layout, spacing, typography, reading-column/navigation
  composition. Guide section shots and Flutter guide-body shots are retained
  separately, not paired by ordinal or assumed same content. No stage score.
- `exact-placement-review`: exact mapped variant, nominal upstream idle and
  Flutter preview frame available for human review. The original screenshots,
  actual reference stage DOM observations and Flutter preview AX record remain
  separate. The Preview tab rectangle is NOT stage bounds; `idle` filename
  alone is not proof of matching visual state/source. Different view clipping,
  dynamic backgrounds and renderer paths cannot be ignored.
- `stage-pixel-scope-candidate`: reserved for complete observed stage evidence
  on BOTH sides, passed Flutter report/step, verified build/asset bytes,
  same observed browser and GPU, identical full visible stage pixel extents,
  exact phase/state witness and same actual source frame digest, renderer ready
  and same renderer identity. No crop or score is performed even for candidates.
  Existing Flutter narrow mobile emulation (`mobile:false`, touch only during
  trusted recipes) differs from upstream mobile (`mobile:true`); current mobile
  pairs are not pixel-scope candidates. Different renderer modes stay explicit.

Interaction frames/held samples are indexed independently using their actual
step reports and hashes. `press`, `press-release`, `success`, etc. are not a
cross-runtime phase mapping. Never choose an arbitrary crop or nearest timestamp.

## Additional stage capture contract (coordinate with both runners)

Current reference captures include `dom.rect` and idle `stageVisibleFraction`
before PNG; Flutter has `catalogPreviews[].tab` and AX labels, not actual stage
geometry. For geometric review, record real RenderBox/semantics stage bounds
or scoped DOM stage rectangle, directly before and after the particular PNG,
not guessed offsets from the tab. Attach to the individual screenshot record
as `stageEvidence` (reference `assetSha256` is its normalized TSX hash; Flutter
is exact bundled Dart asset hash):

```json
{
  "scope": "demo-stage",
  "page": "<actual page slug>",
  "demo": "<actual pinned demo ID>",
  "asset": "<actual source path>",
  "assetSha256": "<actual digest>",
  "before": {
    "t": "<numeric performance.now immediately before screenshot bracket>",
    "rect": {"x": "<CSS px>", "y": "<CSS px>", "w": "<CSS px>", "h": "<CSS px>"},
    "theme": "<actually observed theme>",
    "visibleFraction": "<numeric visible fraction>",
    "clipped": "<boolean including app-bar/viewport/ancestor clipping>",
    "phase": "<actual observed phase>",
    "stateKey": "<shared, independently audited comparable-state identity>",
    "witness": {"<actual DOM/AX/renderer witness>": "<actual observed value>"},
    "sourceFrameSha256": "<actual captured optical input frame digest, not code hash>",
    "rendererReady": "<boolean based on actual renderer witness>",
    "renderer": "<actual renderer identity>"
  },
  "after": "<same structure observed immediately after screenshot bracket>"
}
```

This is a schema illustration, **not data to fill in from assumptions**. Use
actual numbers/booleans/objects. If a field cannot be observed, omit it or mark
unknown; leave the comparison blocked. `before.t <= frame.before.t <=
frame.after.t <= after.t` in the same page clock. Report full stage geometry
only when observed bounds agree and the stage is unobscured. Fractional physical
coordinates may support geometry review but not an exact native pixel crop.
With actual Flutter bracketed geometry and only legacy upstream DOM pre-state,
the index reports an observed size delta explicitly labeled pre-versus-bracketed,
not a matched-pixel comparison. A stage candidate also requires observed idle
state and source/renderer readiness in both brackets, not a synthetic key or
inferred renderer marker. A shared `stateKey` must come from a separately
source-audited phase contract; a common source frame digest must be measured
from real source pixels, never inferred from similar art or source-code SHA.
Transient phases require actual compositor-frame/state custody on both sides,
not this idle-only bracket. No real candidate is asserted by the current data.

## Motion phase comparison (separate from idle)

`motionPhases` on each mapped placement contains `matches` and `unmatched`.
The latter retains captured phase files, their SHA-256, attempt provenance,
reported phase or capture name, and concrete eligibility gaps. Historical
nonselected attempts remain unmatched; reported steps with no corresponding
retained completed frame also appear with a null frame. A failed step's held
or blocked screenshot cannot substitute for its missing completed frame.
Neither nominal phase names nor elapsed times are matching keys. Multiple
equally eligible counterparts are ambiguous and all remain unmatched.

The following is the opt-in **future capture contract**, not evidence supplied
by the current runners:

- Each phase frame carries the complete `stageEvidence` bracket above, with
  non-idle `phase`, stable `stateKey`, typed nonempty `observedState` object,
  side-specific actual runtime `witness`, independently observed full integer
  stage pixel bounds, ready renderer identity, and actual source raster digest.
- Each frame carries `motionEvidence` with `frameId` and three descriptors:
  `contract`, `trace`, and `source`. Each descriptor has a relative `file`
  (next to the retained screenshot) and exact `sha256`; the source descriptor
  also has `dimensions: [width,height]`. The source is a separate retained PNG
  of actual optical input. Its bytes must agree with the observed source hash.
- The independently source-audited shared contract JSON binds `pin`, `page`,
  `demo`, `referenceAssetSha256` (normalized TSX) and
  `flutterAssetSha256` (exact Dart asset). Each entry in `phases` declares a
  unique `id`, `stateKey`, typed `observedState`, and
  `witnesses: {reference: {...}, flutter: {...}}`. Each side's before/after
  runtime observations must satisfy its own exact witness, rather than copying
  the other side's raw DOM or AX structure. The same contract bytes and
  comparable observed state must be retained on both sides.
- The hash-bound trace JSON carries `scope: "demo-stage"`, `page`, `demo`,
  `asset`, `assetSha256`, `captureKind: "compositor"`,
  `clock: "page-monotonic-ms"`, and `overflow: false`. Its strictly increasing
  `samples` contain the actual stage observations. Its `frames` contain
  unique `id` values, compositor timestamp `t` on that same local clock,
  `sha256`, `dimensions`, `contractSha256`, and actual per-frame
  `phase`, `stateKey`, `observedState`, `witness`, `sourceFrameSha256`,
  `renderer`, and `rect`. The selected frame must be present in that trace
  with the same retained PNG identity. Its timestamp must fall between the
  screenshot's own before/after times and the actual adjacent trace samples
  (at most 250 ms apart). The compositor timestamp is strictly before the
  after sample. All identity observations must agree within that bracket.

The comparator rechecks the retained original manifest/report hash and exact
per-frame metadata, source/contract/trace bytes, compositor frame, and actual
runtime browser/GPU/mode. It accepts only a unique peer with the same contract,
phase, typed state, source raster identity and dimensions, ready renderer,
and stage physical extents. Each runtime uses its own local clock; equality
of absolute or relative time is neither required nor sufficient. This is a
custody and eligibility check on captured evidence, not a signature or proof
that a producer's claims are true. No producer should populate missing
observations from the schema, expected recipe, code hash, or screenshot.

`measure_catalog_pairs.py` independently rechecks eligible motion matches
against the retained artifacts, then crops only the observed equal-size stage
rectangles without resize or alignment. It uses the existing alpha-aware
diagnostics: opaque RGB, or separate alpha and premultiplied RGB for
transparency, never an assumed background. The motion result is separate from
the existing idle and page-composition diagnostics. Unmatched phases remain
in the measurement output, with no pixels scored; there is no normative
parity result or ranking. Historical indexes without `motionPhases` retain
their original idle-only measurement scope.

Source12's selected reference motion captures and Flutter interaction frames
have no complete motion contract. The retained reference transient trace
format can prove local compositor timing and DOM state, but does not establish
a shared phase/source/renderer identity. Flutter's screenshot/AX recipe
observations likewise do not establish compositor-frame source custody.
These historical observations remain diagnostic and unmatched.

### Exact pixel grid diagnostics for fractional stage bounds

Stage size equality alone does not establish an exact local pixel grid.
For two independently bracketed stages the index records physical edges,
physical size, fractional origin, and the rectangle of wholly contained
original pixel cells (`stageGridDiagnostic`). A fractional edge cell is
excluded, not rounded into the crop. Only exactly equal physical sizes,
fractional origins, and nonempty interior extents permit an interior
comparison. A different fractional origin blocks measurement; neither
translation nor resampling is used.

For a qualifying geometry-only interior, the measurement tool rechecks
the retained original manifest/report hash, exact placement and frame
metadata, PNG custody and actual bounds before applying the existing
alpha-aware diagnostics under the separate `stageInterior*` keys.
This diagnostic does not establish common source, renderer or state,
does not include fractional edge pixels, and is not counted in
`stagePairs` or `motionStagePairs`. The stricter full-stage idle
candidate still requires integer full-stage bounds and its existing
state/source/renderer gates; measurement now also rechecks those
brackets and original report custody instead of trusting the index label.
Reported clips inconsistent with full visibility and nonnumeric bounds
are rejected.

Actual retained source12 index-2 geometry: canonical 144 idle frames,
142 fully visible legacy pre-DOM observations, zero independent stage
brackets; expanded 220 idle frames, 218 valid full-visible geometry
brackets, zero integer full-stage physical rectangles. For example,
desktop reference x=345.5, y=320.375, width=758, height=384;
mobile reference physical x=68, y=635.125, width=650, height=680.
These are observed fractional positions, not a rounding error to repair.
The interrupted source27 desktop-light report contains 92 screenshots,
10 idle stage observations (8 exact mapped variants and 2 separate heroes),
54 interaction screenshots without stage brackets. Comparing those
8 mapped variant rectangles with expanded reference geometry found equal
sizes and x=345.5 in every case, but different fractional y origins in
all eight. None supports an exact common interior grid. Source28's
integrated directory contained no retained browser report at inspection.
No new actual optical or interior measurement is asserted here.

Minimal acquisition: exact scoped mounted preview identity, page/demo
and asset digest, actual stage rectangle, clipping and visibility,
theme, viewport/DPR and read timestamps on both sides of the actual
PNG. Preserve scoped actual control/state observations and motion policy.
Record optical source raster digest and executed renderer identity only
when independently observable; a ready marker, source code digest or
output screenshot is insufficient. For motion, the actual compositor
frame and adjacent trace samples are additionally mandatory. Changing
or rounding an observed rectangle, or inheriting idle geometry for
a transient frame, cannot satisfy these gates.

### Local compositor acquisition and archive diagnostics

The reference transient recorder now retains actual scoped DOM stage
observations on each active-state animation-frame sample, rather than only
at state entry: rectangle, clipping, controls/text, animations/overlays,
raw engine host/ready/canvas markers, and the monotonic/epoch interval of
the DOM reads. The existing state-entry DOM and frame selection remain
separate. Source raster digest, per-frame renderer identity, and renderer
readiness remain null; a ready DOM attribute or canvas does not attest
which renderer executed. The full motion contract above is unchanged.

`transient_phase_audit.py` reads retained manifests, digest-bound traces,
frame metadata, and any uniquely selected PNG. It reports local-only
state/geometry brackets when adjacent true-state samples have unchanged
route/theme/scroll, full-DPR dimensions and stable, visible integer stage
geometry, with the compositor timestamp strictly between their read
intervals. It retains rejected frame/phase observations and dropped-frame
counts. The comparator attaches this local evidence to retained reference
screencasts without upgrading their motion matching scope. Flutter
interaction screenshot request brackets are listed separately; idle
stage geometry is never inherited.

For example, the following metadata-only command reads existing archives
without launching a browser, decoding full images, or editing them:

```powershell
python -B tool/reference_capture/transient_phase_audit.py `
  --reference-manifest reference/results/performance-milestone/rc1-validation/public-light-transient-toast-1/manifest.json `
  --reference-manifest reference/results/performance-milestone/rc1-validation/public-light-transient-toast-2/manifest.json `
  --flutter-report D:/liquid-reference-pinned-54339a38/source27-catalog-matrix-1/desktop-light/report.json
```

The actual retained toast attempts contain 17 and 19 compositor frame
metadata records respectively (34 and 38 frame/phase observations for the
two queries). Every frame was 393×852 instead of the required 786×1704;
neither trace selected a full-DPR PNG. Neither legacy trace has adjacent
per-sample stage reads. The interrupted source27 desktop-light report
contains 54 interaction screenshot records, all without per-frame stage
evidence. Zero local full-stage compositor brackets and zero cross-runtime
matches were established. Frame metadata alone is not verified PNG custody.

The new acquisition path has synthetic transport and schema tests only;
it has not yet been exercised in a real browser run. Actual optical input
identity and executed renderer identity still require instrumentation
in each runtime. No matching output pixels are used to manufacture those
identities.

A metadata-only diagnostic against the existing
`source12-catalog-evidence-index-2.json` (364 placement rows; no image decode
or new capture) found zero motion matches. Canonical retained 370 reference
and 146 Flutter phase captures plus 13 Flutter missing-step observations;
expanded retained 664 reference and 208 Flutter captures plus 16 missing
steps. All 1,388 captured phase observations lack the full motion contract.
These are placement-scope counts, not unique files: canonical and expanded
can reuse the same Flutter capture. This diagnostic used the historical
selected index, not a fresh all-attempt archive rebuild.

## Lightweight validation

`python -B tool/reference_capture/test_compare_catalog_evidence.py` and
`python -B tool/reference_capture/test_measure_catalog_pairs.py` exercise
gate logic with explicitly synthetic test fixtures only (no browser/build/native
run). They cover unique and ambiguous phase identity, missing evidence,
source and renderer mismatch, trace custody, typed state and timestamp
adversaries, retained failed attempts, and alpha-aware crop measurement.
The actual archived Button pilot plus canonical light/dark indexes were
also read through the utility; canonical 100/100 routes and 144/144 placements,
two page-composition and two mapped-placement pairs, zero stage-pixel candidates.
