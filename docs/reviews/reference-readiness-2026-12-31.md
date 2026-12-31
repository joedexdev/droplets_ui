# Reference Readiness Diagnosis — 2026-12-31

Tooling-only investigation of `tool/compare_gallery.mjs` strict React readiness.
No source behavior, style, shader, clock phase, warmup, catalog harness, or final
catalog run was changed.

## 1. Slide-to-confirm diagnosis: marker mismatch + forced context loss

The baseline failures for `glass-slide-to-confirm-compact` and
`glass-slide-to-confirm-mirror` were **not** source fallback and **not** a
paused clock.

Checked against the immutable React dist
`build/browser-final-2026-12-30/react-64e81488/dist`:

- The source component `glass-slide-to-confirm.tsx` uses its own `drawn()`
  callback (`drawn: () => { if (!lensOn || 'glassMoving' in root.dataset) return;
  root.dataset.glassMoving = '' ... }`) rather than the shared
  `data-glass-ready` marker. This is the documented component contract:
  the flat disc hides only after the lens has drawn its first frame
  (`[[data-glass-moving]_&]:opacity-0`).
- Before any readiness polling, the real DOM state was:
  - one visible `[data-glass-host]` with `data-glass-moving` present and no
    `data-glass-ready` (expected for this component);
  - `[data-glass-slide="disc"]` computed opacity `0`;
  - one in-host canvas `444×233` with a nonzero-alpha pixel count of `8146`,
    visible at its `444×233` CSS box, max alpha `255`.
- The old `probeReactReadiness()` created a new temporary
  `document.createElement('canvas').getContext('webgl2')` on **every** 100 ms
  poll while a host was unready. This hit Chromium's active-WebGL-context
  limit and evicted the page's oldest engine context.

### Exact forced-context-loss reproduction

In an owned headless debug session (immutable 64e81488 dist, 680×520, light,
controlled clock, `SURVEY=1` fast-forward 6×400 ms + 320 ms extra), calling the
old probe repeatedly produced this transition:

| point | `data-glass-moving` | canvas nonzero-alpha pixels | disc opacity |
| --- | --- | ---: | ---: |
| setup, before probes | `true` | `8146` | `0` |
| probe 1 | `true` | `8146` | `0` |
| probe 11 | `true` | `8146` | `0` |
| probe 16 | `false` | `0` | `1` |

On probe 16 Chromium lost the shared engine context; the engine's
`webglcontextlost` handler called the component's `lost()`, which stopped the
lens, deleted `data-glass-moving`, and cleared the canvas. The fallback flat
white disc became visible and the old readiness record reported
`hostCount:1, readyCount:0, canvasCount:1, webgl2:true`. That is the exact
plain-white-disc vs active-glass screenshot discrepancy.

## 2. Implemented strict readiness fix

Added `tool/gallery_readiness.mjs` and wired `tool/compare_gallery.mjs` to it in
both PUBLIC and PRIVATE mirrors:

- **WebGL capability is probed once per page** and the temporary context is
  released with `WEBGL_lose_context`. Readiness polling is DOM-only, so it can
  never create a sequence of contexts that evicts the page's renderer.
- **Generic marker:** visible `[data-glass-host]` hosts with
  `data-glass-ready` remain ready exactly as before.
- **Component-specific drawn marker:** `data-glass-moving` is accepted only
  for structurally identified source components whose `drawn()` callback
  publishes it:
  - `glass-slide-to-confirm`: host contains both
    `[data-glass-slide="thumb"]` and `[data-glass-slide="track"]`;
  - `glass-lens`: host contains `[data-glass-highlight]` and a
    `[role="radio"]` or `[role="tab"]` option.
  It also requires a visible in-host 2D canvas with backing dimensions ≥2×2,
  nonzero CSS box, visible style, and **nonzero rendered alpha pixels** from
  `getImageData`.
- **Control-canvas family attestation:** the six control-renderer demos with
  no `data-glass-*` marker are attested only through exact source-proven
  direct-child structure, visible finite geometry correctly centered on and
  covering the control host, positive nonzero 2D raster pixels, `webgl2:true`,
  and all visible canvases attested (section 5).
- **Fail closed:** missing markers, moving markers on unknown structures,
  missing/blank/unreadable canvases, unattested visible canvases, or any
  unready visible host remain failed/unknown; there is no generic
  `canvasCount > 0` exception.
- Readiness records now carry `genericReadyCount`,
  `componentDrawnReadyCount`, `movingMarkerCount`,
  `rejectedMovingMarkerCount`, `renderedCanvasEvidenceCount`, `readyMarker`,
  plus control fields `controlCanvasCount`, `controlCanvasAttestedCount`,
  `controlCanvasUnattestedCount`, `controlCanvasKnownFamilyCount`,
  `controlCanvasFamilies`, `controlCanvasRejected`, `controlCanvasStatus`,
  and audit `controlCanvasEvidence` (family, dimensions, painted pixels,
  max alpha, geometry/center/coverage flags).
- No virtual clock advancement, `warmupMs`, `extraWarmupMs`, `clockStepMs`,
  or ordering phase was changed.

Helper/readiness tests: `tool/compare_gallery_readiness_test.mjs` (26 tests in
both mirrors); private helper suite with `gallery_motion_test.mjs` and
`stage_error_test.mjs` passed 38/38.

## 3. Readiness capture binding schema

To prevent stale `readiness.json` from certifying a rerun, `readiness.json` now
contains top-level `captureBinding`:

```json
{
  "schema": "gallery-readiness-capture-binding/1",
  "pin": "<source pin>",
  "theme": "light | dark",
  "viewport": {"width": 680, "height": 520},
  "dpr": 1,
  "hover": false,
  "warmupMs": 2720,
  "extraWarmupMs": 320,
  "clockStepMs": 400,
  "traceIntervalMs": 0,
  "strictReadiness": true,
  "readyTimeoutMs": 5000,
  "sourceIndexSha256": "<sha256 of react/dist/index.html>",
  "flutterMainSha256": "<sha256 of flutter main.dart.js>",
  "driverSha256": "<sha256 of executed compare_gallery.mjs>",
  "readinessDriverSha256": "<sha256 of tool/gallery_readiness.mjs>",
  "motionDriverSha256": "<sha256 of tool/gallery_motion.mjs>",
  "readinessPolicy": {"react": "<READINESS_MODULE_VERSION>: <REACT_READINESS_POLICY>", "flutter": "<Flutter policy>"},
  "artifacts": {
    "<captured-id>-r.png": "<sha256 of file bytes>",
    "<captured-id>-f.png": "<sha256 of file bytes>"
  },
  "artifactsSha256": "<sha256 of canonicalJson(artifacts)>",
  "bindingSha256": "<sha256 of canonicalJson(captureBinding without bindingSha256)>"
}
```

`artifacts` covers every captured screenshot pair in the output run (base and
state/trace IDs). `canonicalJson` recursively sorts object keys and emits no
whitespace; Python can recompute the same digests with:

```python
json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
```

Final `capture.json` also carries:

```json
{
  "readinessDriverSha256": "...",
  "captureBinding": {
    "schema": "gallery-readiness-capture-binding/1",
    "artifactsSha256": "...",
    "bindingSha256": "..."
  },
  "readinessSha256": "<sha256 of exact readiness.json bytes>"
}
```

Current tool hashes at proof time:

- `tool/gallery_readiness.mjs` (both mirrors):
  `b514e3f88523a75c5bc4648f76dcfa23cd0b2d7a087672a0a78d2685d0ef3460`
- PRIVATE `tool/compare_gallery.mjs` (unchanged frozen driver, captured as
  `build/fidelity-06/capture-driver-v2/compare_gallery.mjs`):
  `d3965c75e32b6dca80577f2a0c41bdcce49fd6b3212071de8620fbd031097d5b`
- PUBLIC `tool/compare_gallery.mjs` (package-path difference only):
  `a1f1e93259bfa5b011cfcd81329e866ca86a6ab1bdacbccea680c591ae546fef`
- `tool/compare_gallery_readiness_test.mjs` (both mirrors):
  `175d4c359e6bd7c5b4a6521257df03d49217ff5c7b7e8496792c0b5bf054197f`
- Frozen driver-v2 `gallery_motion.mjs` (same as v1/tool):
  `5cdfbb5b46e778aa5275a0851bb4877c34b0bcc94be01b05f7122ff859aee016`
- Frozen driver-v1 remains unchanged; its module hash is the earlier
  `4609927ba5dabb664d79fbead65e9c07e37e5bd13526dfa622db39646554295e`.

## 4. Proof of phase and pixel stability

Using `REUSE_BUILDS=1 SURVEY=1 STRICT_READINESS=1 EXTRA_WARMUP_MS=320
READY_TIMEOUT_MS=5000` with the immutable React dist and baseline Flutter
build:

- **Phase metadata is identical** to the old light baseline `capture.json`
  for all fields except the newly added provenance/binding fields:
  `pin, theme, viewport, dpr, locale, timezoneId, hover, warmupMs,
  extraWarmupMs, clockStepMs, traceIntervalMs, traceEndMs,
  densePhaseOnsetMs, strictReadiness, requireFlutterShaderProof,
  readyTimeoutMs, coopCoepHeaders, flutterBackendExpected, fontStrategy,
  flutterMainSha256, sourceIndexSha256, motionDriverSha256`.
- **Existing ready demos are pixel-identical:** `glass-button-pull` and
  `glass-tabs-basic`, both React and Flutter PNGs, were byte-identical to
  baseline.
- **Slide React is corrected, not mutated:** strict light and dark runs both
  exit `0`; both compact and mirror report `status:'ready'`,
  `shaderReadiness:'data-glass-moving+rendered-canvas'`,
  `componentDrawnReadyCount:1`, `renderedCanvasEvidenceCount:1`, and painted
  canvases. Light compact React changed from old fallback
  `3a4e11dbce22…` (flat disc after forced context loss) to real glass
  `07e14c343dc1…`; dark compact changed from `7d87745ca581…` to
  `e14f86b55cec…`.
- Flutter `glass-slide-to-confirm-compact` was byte-identical; Flutter
  `glass-slide-to-confirm-mirror` varies run-to-run even under the old driver
  (baseline `caf6fda9…` vs old-driver rerun `346dd7db…`), so that variation is
  existing render nondeterminism, not caused by readiness.
- On final light/dark proof runs, Python recomputation matched
  `artifactsSha256`, `bindingSha256`, every per-file artifact hash,
  `capture.json.readinessSha256`, and the capture/binding cross-reference.

## 5. Control-canvas readiness attestation (implemented for the six)

Scope: `checkbox`, `checkbox-colors`, `switch`, `switch-colors`,
`range-slider`, `range-slider-colors`. All six previously reported
`canvas-without-host-marker` (`hostCount:0`) in both themes; they now report
strict `ready`.

### Source mechanism

These demos render through the separate control renderer in
`src/components/liquid-glass/controls/glass/runtime.ts` via
`Checkbox.tsx` (`useGlassCap`), `Switch.tsx`, and `RangeSlider.tsx`, each
calling `useGlassCanvas`. The runtime lazily loads a shared WebGL2 context and,
in `present()` after `gl.drawArrays`, clears and copies the shared GL canvas
into each view's own 2D `<canvas>` via `drawImage`. `render()` draws the
control's track/well/lens layers first. If WebGL2 is unavailable, the runtime
throws and the control canvas stays zero-pixel blank; there is no DOM/CSS
fallback that paints those canvases.

**They publish no drawn evidence marker at all**: in both light and dark
debug captures, `markerCount` was `0` for every one of the six demos (no
`data-glass-host`, `data-glass-ready`, `data-glass-moving`,
`data-glass-fallback`, or `data-glass-slide`). The harness therefore attests
the exact source drawing path and its visible raster output, not a marker.

### Observed structural and raster evidence

All observed canvases were visible (`display:block`, `visibility:visible`,
`opacity:1`, max alpha `255`), direct children of source control hosts, and
independently painted in both themes:

| family | structural signature | light/dark canvases | painted pixel counts (nonzero alpha) | backing dims 1× |
| --- | --- | --- | --- | --- |
| Checkbox | direct child `canvas[aria-hidden="true"].pointer-events-none.absolute` of `button[data-slot="checkbox"][role="checkbox"][type="button"]` | 2 / 4 | compact `1097, 996`; colors `1097 ×4` | `40×57` |
| Switch | direct child `canvas...` of `button[data-slot="switch"][role="switch"][type="button"]` | 1 / 4 | `1703` each | `120×112` |
| RangeSlider | direct child `canvas...` of `div[data-slot="slider-track"][data-orientation="horizontal"]`, with a `[data-slot="slider-thumb"] [role="slider"]` input and parent chain `div[data-slot="slider"][role="group"][data-orientation="horizontal"]` → `div[data-slot="field"]` | 1 / 4 | slider `4505`; colors `5271, 5272, 5270, 5273` | slider `380×113`; colors `444×113` |

Each canvas covers its control host box and shares its horizontal center
(e.g. Checkbox canvas `39.6×57.2` around `22×22`; Switch `119.9×112` around
`63.9×28`; RangeSlider `380×112.5` around `320×33.5`). Vertical offsets come
from the source shadow margins and are preserved as source geometry.

### Implemented strict rules

`controlCanvasFamilyFromStructure()` accepts only the exact source-proven
direct-child hierarchy, roles, and orientation above, plus the source canvas
markers `aria-hidden="true"`, `pointer-events-none`, and `absolute`.

`controlCanvasEvidenceAccepted()` requires all of:

- visible canvas and host style/geometry with finite, nonempty CSS box and
  backing store;
- horizontal center alignment within 0.5 px CSS layout rounding and canvas
  coverage of the host box;
- readable 2D `getImageData` with **positive nonzero** alpha pixels and
  `maxAlpha > 0` (no arbitrary screenshot-tuned pixel threshold; counts and
  dimensions are recorded for audit);
- `webgl2:true` from the once-only capability probe;
- **all visible canvases attested**: canvases inside a visible
  `[data-glass-host]` are covered by that host's readiness rule; every
  standalone visible canvas must be an attested control canvas. Unrelated or
  mismatched canvases remain `canvas-without-host-marker` (unknown); a known
  control family with wrong center/coverage/hierarchy, blank pixels, unreadable
  pixels, or missing WebGL2 fails closed as `fallback`.

New negative tests in `tool/compare_gallery_readiness_test.mjs` cover unrelated
canvases, wrong hierarchy/role/type/orientation/source classes, off-center and
non-covering geometry, hidden/non-finite/zero-backing geometry, blanks,
unreadable canvases, missing WebGL2, partial family coverage, runtime context
loss leaving blank canvases, and DOM-only polling without per-poll WebGL
context creation. Total readiness tests: 20; private helper suite: 32/32 pass.

### Verification

- New strict runs on the six demos in both light and dark exited `0`; every
  React record is `status:'ready'`,
  `readyMarker:'control-canvas+rendered-canvas'`, `controlCanvasStatus:'attested'`,
  with all family counts/evidence dimensions and painted-pixel counts recorded,
  and binding hashes/PNG-byte checks pass.
- Capture phase metadata is identical to the valid old light/dark baseline
  captures. **All 24 PNGs (6 demos × 2 renderers × 2 themes) are byte-identical
  to those old captures** — clocks, styles, and rendered pixels are unchanged.
- GPU-context eviction instrumentation on all six demos: exactly 2 WebGL2
  contexts are created (id1 = control runtime shared context, id2 = once-only
  readiness probe temporary context); only id2 is lost via its intentional
  `WEBGL_lose_context` release. After 60 additional DOM-only readiness probes,
  the created count remains 2, runtime id1 is never lost, and every control
  canvas remains attested with unchanged painted-pixel counts.

## 6. Carousel bent-glass attestation (implemented)

### Initial false fallback

`before-verified/{light,dark}-survey/readiness.json` reported `57 ready + 2
fallback`, both Carousel demos. The records showed all real glass hosts were
ready (`glass-carousel-basic`: `hostCount:2`, `readyCount:2`,
`genericReadyCount:2`, `unreadyCount:0`; `glass-carousel-vertical`:
`hostCount:5`, `readyCount:5`, `genericReadyCount:5`, `unreadyCount:0`), with
`webgl2:true`. The status became `fallback` only because the control-canvas
rule treated the two source `canvas[data-glass-carousel-glass]` WebGL surfaces
as unattested standalone canvases (`controlCanvasCount:2`,
`controlCanvasRejected.unknownFamily:2`, `controlCanvasStatus:'unattested'`).
That was a harness false positive, not source fallback.

### Source proof

In the immutable 64e81488 source `src/components/liquid-glass/glass-carousel.tsx`:

- `show(on)` toggles `frame.toggleAttribute('data-glass-carousel-bent', on)`
  only with `show(drawn)` after `paint()` returns true; `paint()` runs
  `gl.clear(...)` and `gl.drawArrays(...)`.
- `gone()` removes `data-glass-carousel-bent` when either WebGL context is lost;
  `back()` re-creates program state and draws again.
- The two canvases are exact direct children of
  `div[data-glass-carousel-frame][data-glass-carousel-bent]`, with direct
  `[data-glass-carousel-window][data-slot="carousel-viewport"]` child and parent
  `div[data-glass-carousel][data-slot="carousel"][role="region"][data-orientation]`;
  window and root orientations match (`horizontal`/`vertical`).
- Observed live state in both themes: 2 canvases per carousel, backing
  `186×390` (basic) / `296×102` (vertical), within frame bounds,
  `isContextLost:false`, `CURRENT_PROGRAM` non-null, `VIEWPORT` `[0,0,w,h]`,
  drawing buffer matching backing. Source screenshots show the bent glass
  ends and Flutter comparison images remain valid.

### Implemented rule

Module version `gallery-readiness/3.0-carousel-attested` adds
`carouselGlassStructureValid`, `carouselCanvasEvidenceAccepted`, and
`summarizeCarouselCanvases`:

- Exact source structure only: `data-glass-carousel-glass`, `aria-hidden`,
  `pointer-events-none`, `absolute`; direct frame child with
  `data-glass-carousel-frame` + `data-glass-carousel-bent` + direct
  `data-glass-carousel-window` child; parent `data-glass-carousel` with
  `data-slot="carousel"`, `role="region"`, valid matching orientation.
- Geometry: finite nonempty visible canvas/frame boxes, canvas fully within
  frame bounds.
- Evidence: existing WebGL2 context only, queried **after** exact structure and
  nonzero backing dimensions; no context is created or queried on unknown/2D
  canvases; no GL state changes, context loss, or current-program changes (only
  read-only `isContextLost`, `getParameter(CURRENT_PROGRAM)`, `getParameter(VIEWPORT)`).
- All-visible-canvas invariant preserved: control/unknown and carousel
  candidates are partitioned; unknown or mismatched canvases still fail closed;
  partial carousel coverage, lost context, missing/blank program/viewport, or
  missing `webgl2` fail closed. Valid host+carousel pages report
  `mixed-data-glass-ready+carousel-glass-webgl`; `readyMarker` is null on
  fallback. Records add `carouselGlassCanvasCount`, `carouselGlassAttestedCount`,
  `carouselGlassUnattestedCount`, `carouselGlassStatus`,
  `carouselGlassRejected`, `carouselGlassEvidence` (dims, geometry, bent marker,
  orientation, context/program/viewport), and `readinessModuleVersion`.
- Tests: 26 readiness tests pass in both mirrors (exhaustive structure,
  hierarchy/role/orientation/bent negatives; geometry/WebGL/context/program/
  viewport negatives; partial coverage; host+unknown; missing WebGL2; static
  context-lookup safety; module version/policy/binding proof). Private helper
  suite passes 38/38.

### Verification status (full 59 static baseline complete)

Frozen driver-v2 is `build/fidelity-06/capture-driver-v2` (compare_gallery
`d3965c75...`, gallery_motion `5cdfbb5b...`, updated gallery_readiness
`b514e3f8...`); frozen v1 remains unchanged. Fresh full 59 static baseline
both themes with `--source-identity`-equivalent exact React `64e81488` +
baseline-all Flutter `4ed` ran into new `build/fidelity-06/before-final-attested`
with `SURVEY=1 STRICT_READINESS=1 EXTRA_WARMUP_MS=320 READY_TIMEOUT_MS=5000`;
both themes exited `0`.

- Readiness summary both themes: `total:118`, `reactReady:59`,
  `reactComponentDrawnReady:2`, `reactControlCanvasReady:6`,
  `reactFallback:0`, `reactCanvasWithoutHostMarker:0`, `reactNoGlassHost:0`,
  `flutterCanvasReadyShaderUnobserved:59`, `flutterCanvasNotReady:0`.
  Ready marker breakdown: 49 `data-glass-ready`, 2
  `data-glass-moving+rendered-canvas` (Slide), 6
  `control-canvas+rendered-canvas` (controls), 2
  `mixed-data-glass-ready+carousel-glass-webgl` (Carousel).
- Carousel records are ready with 2/2 `carouselGlassAttestedCount`:
  basic `186×390` horizontal and vertical `296×102` vertical, `frameBent:true`,
  `webglPresent:true`, `webgl2:true`, `contextLost:false`,
  `currentProgram:true`, `viewportValid:true`, all attested.
- Phase metadata equal to `before-verified` (pin, theme, viewport, dpr,
  locale/timezone, hover, warmup/extra/clock step, trace/dense settings,
  strictness/ready timeout, Flutter backend/font policy, Flutter main/source
  index hashes, driver/motion driver hashes).  Binding checks all pass:
  `artifactsSha256`, `bindingSha256`, every per-PNG artifact hash,
  `capture.json.readinessSha256`, capture/binding mirror, module version and
  policy object includes `gallery-readiness/3.0-carousel-attested`.
  Output file hashes:
  - light readiness `c72f4883fbd19830b3fab0d65ec9c4bbd59846508adc850a2184ba954939117c`,
    capture `7c4107b133fbc5401ace08da5a4bfe8bf45603152843a83a5a0e9a67d73a8011`,
    artifactsSha256 `1b076649f6dcefa856ab70bd8c222730bbc22ebae17a8edfbb1c9e6226c84368`,
    bindingSha256 `391e9d52f7d25eb1413dd55013387690e0c4519d2660a626cbdc9774800897f3`
  - dark readiness `87a291f38bb6b0286fc5b2f41f043252a356c2e108d11d35ca5a627fe9a5568c`,
    capture `9cb5383edb7c4e3647ae8bb1dfb9685ae50e4bdd100eaa18f9334ba37e79f1ae`,
    artifactsSha256 `ee7d7b6cc9385d3d5d89a1e4cf69272e40a9ea60a93f18599799148ec63d8b57`,
    bindingSha256 `6e175ca1acd958b7333271e32427d7f40e8f6beedd0ae5d956cb6ae3e14900c4`
- Byte identity vs valid `before-verified` old captures: **205/236 PNGs are
  byte-identical** (controls 24/24 identical; Slide React 4/4 identical;
  Carousel Flutter 4/4 identical; Carousel React 1/4 identical with three
  tiny diffs of 11 pixels max3, 1 pixel max1, 40 pixels max1; other 172/196).
  The remaining 31 diffs are established run-to-run raster/animation
  nondeterminism, not readiness/source changes: old `before` vs
  `before-verified` already differed on 28/236 PNGs, and an independent third
  rerun with the same v2 driver produced `new==rerun!=old` for
  `glass-carousel-basic-r`, `glass-badge-tint-f`, `glass-date-reel-basic-f`;
  `old==rerun!=new` for `glass-badge-tint-r`; and three distinct hashes for
  `glass-action-button-reset-r` / `glass-date-reel-basic-r`.  The new baseline
  is complete and authoritative; old receipts remain untouched.

No final catalog run was started without `FINAL_ARTIFACT_GO`.

## 7. Catalog dark-theme harness witness correction (2026-12-31)

The frozen a349 catalog harness failed dark cohorts deterministically in
`setupCatalog()`: after the real second theme click it waited fixed 500 ms, then
captured `catalog-explicit-dark` as the stale white frame (corner `[255,255,255]`)
while its own later `failure.png` showed the rendered dark catalog (corner
`[13,14,16]`, tooltip `current dark`). Both concurrent and serial retries failed;
this was a harness paint-wait race, not a runtime/theme failure.

Approved harness-only correction in both mirrors
(`pkg/droplets_ui/example/tool/browser_release_smoke.mjs` and PRIVATE
`pkg/liquid_ui/example/tool/browser_release_smoke.mjs`):

- Added `catalog_theme_witness.mjs` + `catalog_theme_witness_test.mjs` with
  pure `decideThemeWitness` and bounded `waitForThemeWitness`:
  - requires `clicked: true` before observing;
  - waits for actual AX theme `current light/dark` **and** a bounded sequence
    of freshly captured frames;
  - dark acceptance preserves the existing `luminance(light)-luminance(dark)
    >= 64` threshold; stale frames are rejected and retried up to a bounded
    8s timeout;
  - wrong AX state fails closed without capturing/accepting;
  - the helper never clicks; `setupCatalog` keeps exactly one real theme click
    per transition and records attempts, AX themes, frame SHA-256/sampled
    hash/corner RGB/luminance/delta and timing in
    `report.catalogThemeWitness`.
  - `report.harnessProvenance` records actual executed runner SHA, all local
    helper/import hashes, and closure SHA.
- Negative helper tests cover stale frames then fresh, never-fresh timeout,
  wrong AX fail, no extra clicks, pre-click rejection, threshold boundary, and
  harness integration (no fixed 500ms pause). `verify_all` wildcard helper suites
  pass 116/116 in both mirrors.
- Frozen updated harness outside archive:
  `PRIVATE/build/fidelity-06/final-catalog-20261231/updated-harness`:
  runner `5476232a2dbd229180c94a1071d473e56ecdb01cdaeff599dc272740da33b97f`,
  helper `79967f5afb29cce7665daa761921c986fd3a23526646a4e64afac5658bc7ec94`,
  closure `61e166129de63ebffcfa64f89d247eed643593fee4ec1a5c700e8762494d1abe`.
- Immutable archive a349 untouched (archive runner still
  `125765672908977fd4bfcd7ef063a4f757dbe16f7da21118ee6bd3c1b0b5397e`);
  old failed receipts remain preserved/failed.
- Corrected all-four catalog run on the same archive artifact/fresh manifest
  passed: all four cohorts passed with 33 pages/6 guides/92 placements/92
  non-partial interactions/59 code copies/59 returns, 0 failures/errors/blocked;
  identical five artifact hashes, manifest sourceDigest, identity sha,
  buildTree sha and actual harness provenance across all reports. Dark witness:
  desktop 3 attempts (`light`→`dark`→`dark`, accepted `7b6dac6a...`, delta
  241.07), mobile 4 attempts (`light`→`dark`→`dark`→`dark`, accepted
  `5a76c28f...`, delta 241.07). `check_final4.py` PASS.
