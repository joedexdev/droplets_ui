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

Helper/readiness tests: `tool/compare_gallery_readiness_test.mjs` (20 tests in
both mirrors); private helper suite with `gallery_motion_test.mjs` and
`stage_error_test.mjs` passed 32/32.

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
  "readinessPolicy": "<REACT_READINESS_POLICY>",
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
  `4609927ba5dabb664d79fbead65e9c07e37e5bd13526dfa622db39646554295e`
- PRIVATE `tool/compare_gallery.mjs`:
  `d3965c75e32b6dca80577f2a0c41bdcce49fd6b3212071de8620fbd031097d5b`
- PUBLIC `tool/compare_gallery.mjs` (package-path difference only):
  `a1f1e93259bfa5b011cfcd81329e866ca86a6ab1bdacbccea680c591ae546fef`
- `tool/compare_gallery_readiness_test.mjs` (both mirrors):
  `9a6304d0a60d708ed1d1f4c5c3e85007099203e49e0b1d8474fe5ecd760b1f85`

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

No final catalog run was started without `FINAL_ARTIFACT_GO`.
