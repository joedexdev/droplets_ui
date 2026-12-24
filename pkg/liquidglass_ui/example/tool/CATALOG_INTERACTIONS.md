# Catalog interaction recipes

## Scope and integration

The standalone `catalog_interactions.mjs` is an import-only module for
`browser_release_smoke.mjs` (catalog mode). It does not launch a browser,
install dependencies, change Flutter state, navigate using private APIs,
or write its own files. The caller owns Chrome/CDP, fresh route mounts,
deadlines, screenshots and the report. All tests must use the real
rendered demo and a hydrated Flutter accessibility tree. This is not
an optical comparison tool.

The recipe map uses the actual Dart source asset basename rather than
the upstream TSX ID or a guessed page title. The live inventory has 56
distinct source assets: all 54 pinned variants, the separate
`press_demo.dart` hero, and the Flutter-only `range_demo.dart` hero.
20 other component heroes reuse their relevant variant (22 total
component routes including Button and the Flutter extension, excluding
the four guides). Capture hero and variant
placements individually, even if the implementation is shared.

From the existing harness:

```js
import {
  catalogHeroAsset, assertCatalogInteractionCoverage,
  runCatalogInteraction,
} from './catalog_interactions.mjs';

// In runCatalog(v, labels), after manifest and articleOptions are defined:
const api = {
  page, axNames, nodeRect, visibleRect, wheel, pause, until,
  screenshot, different, viewport: v, articleOptions,
};
const coverage = assertCatalogInteractionCoverage(
  manifest.pages.flatMap(row => [
    catalogHeroAsset(row), ...row.variants.map(x => x.asset),
  ].filter(Boolean)),
);
report.catalogRecipeCoverage = coverage;
report.catalogInteractions ??= [];

// In the current catalog page or variant step, after preview(name):
const asset = /* catalogHeroAsset(row) OR variant.asset */;
const prefix = /* 'hero-' + row.slug OR 'variant-' + row.slug + '-' + variant.demo */;
const outcome = await runCatalogInteraction(api, {
  asset, prefix,
  inputMode: v.name === 'mobile' ? 'touch' : 'mouse',
});
report.catalogInteractions.push(outcome);
checkpoint();
if (outcome.status === 'partial') {
  throw new Error('Catalog interaction blocked: ' + JSON.stringify(outcome));
}
```

Run each recipe on a freshly mounted preview (initial source state).
Do not run the hero recipe while its Code tab is selected or after
mutating its controls. Variant recipes can run after their code check
only if the caller restores Preview and its original state. Do not
mount a duplicate demo privately or navigate with Dart state injection.
Use unique screenshot prefixes including page/placement; duplicate
source assets are expected. The adapter accepts the actual functions
and page object above; it does not import the smoke script or take over
its process. If a route/step is blocked, preserve the report and let
the existing harness fail or explicitly mark that scope incomplete.
Do not reinterpret a partial report as a pass.

The default desktop mode uses trusted CDP mouse movement, press and
release. Mobile uses actual CDP touchStart/touchMove/touchEnd with
temporary touch emulation; the existing harness's mouse wheel remains
the route scroll mechanism. Keyboard events use real CDP keydown/up
and typing uses Input.insertText only after verifying the focused
browser editor; no DOM value assignment, fake DOM click, direct
callbacks or state manipulation. Touch recipes select the alternative
horizontal/vertical group actions in place of mouse-focus keyboard
steps. A Range Slider recipe still requires native exposed endpoint
semantics/focus and external keyboard events.

## Evidence and classifications

- `state-witnessed`: the recipe's attempted steps finished and at least
  one explicit AX state/label postcondition was observed. This is not
  comprehensive interaction or optical parity.
- `static-not-interactive`: source has no actionable state. Badge
  colors, palette and product are passive, not failed button tests.
- `motion-recorded`: Card moving source changes actual sampled screen
  pixels between frames; this is not a warp or cadence test.
- `input-recorded`: real input/frame without a state assertion.
- `partial`: missing/ambiguous target, missing state change, failed
  focus, screenshot or CDP command. No fabricated success.

Each step includes intended query, state witness, before/after AX
rows, actual target rect, mouse/touch/key event records, frame stats
and actual elapsed milliseconds. AX target resolution is restricted
to real names/roles (and for native sliders their actual
aria-valuetext); it rejects ambiguous visible candidates, except the
source-audited repeated editor sizes where a uniquely largest
visible target is required. Target scrolling happens before reading
the baseline. A changed-value witness needs a real baseline and a new
distinct label/value. Explicitly allowed existing observations are
used for wait-only asynchronous observations (e.g. success that may
have already landed after the preceding pending frame), and closure
checks. These are observations, not independent causal proofs.
State text may be accessible offscreen; screenshots are actual
viewport frames, not necessarily a crop of the state witness.

Recipes that require current-preview state use the unique matching Live
preview accessibility subtree, including actual descendants. Missing or
ambiguous scope fails closed. Whole-page witnesses from previous demos do
not substitute for a stage-only witness. In pointer gesture mode Flutter
3.50's web engine intentionally disables its incrementable DOM input proxy.
The range recipe allows only a measured native slider proxy in that mode,
requires the demo's actual framework descendant focus, and proves distinct
endpoint changes using trusted keys and observed controlled values. It
does not claim the disabled DOM proxy owns AX focus. Return navigation
records the original click point within the returned visible tile, not a
second click or proof that the scroll offset is unchanged. Raw scroll and
target geometry deltas remain in the report.

Compact confirmation observes success during the actual held drag before
release, then checks the reset state. Reduced-motion Sweep uses its actual
return trigger rather than demanding standard-motion phases. On Flutter
3.50 web, enabling accessibility semantics sets accessibleNavigation;
standard motion is therefore observed separately, without overriding
actual accessibility policy (see CATALOG_STANDARD_MOTION_CAPTURE.md).

Action Deploy samples pending Gather and post-success Wave windows
with real wall-clock elapsed time and proves pending/success/reset.
It has no public optical phase/renderer-ready marker; a successful
deployment may use the ordinary fallback. Sweep Basic and Options do
expose actual Gather/Wave/complete status labels; these prove the
state transitions but not shader correctness. No synthetic motion
clock, forced optical state, or asserted frame phase.

Button Group message actions, split actions and vertical map use real
leaf actions and distinct horizontal/vertical key directions with
verified native AX focus when available. Narrow responsive wrapping
does not imply cross-leaf cohesion or focus parity. Nested menu
recipes open the actual submenu, select an item and exercise Escape.
Source33 desktop-light passed Archive, ArrowRight/Enter Reported and
Snoozed, but failed the subsequent More-menu open witness in three
placements. The centered toolbar can change width as Snooze reveals or
collapses. The exact cause of the failed click is not established by the
retained pre-click AX rectangle alone. The More mouse recipe therefore
reacquires its unique stage-scoped target after a trusted hover, requires
two agreeing post-hover measurements, then verifies the rectangle again
after its witness baseline. It records all measurements, never retries
a press, and fails closed on instability or ambiguity. The actual menu
open, selection, closure and touch assertions are unchanged. Synthetic
transport tests prove this guard, not real browser acceptance.
Other coverage includes action retry/reset, native link return,
tab selection, checkbox/switch counts, slider value changes,
typed Select, dropdown/popover, delayed search, input validation,
dialog results, accordion expansion, toast arrivals/actions and
promise replacement, date presets, and Sweep direction/palette.

## Limits

This is a source-audited recipe inventory, not a runtime result.
Flutter web AX role/name/value merging, focus and actual visible
geometry must be checked by a serialized browser pilot. Some
interaction recipes are intentionally bounded, not exhaustive:
no independent toast swipe/expanded stack acceptance, exact Date Reel
fling, browser-level per-pixel lens/neck/refraction, slider thumb
arbitration geometry, reduced-motion and accessibility compliance,
or matched upstream animation trajectories. Duplicated menu/button
names or absent roles can block. Tooltip exposure can vary.
Scope deadlines in the current smoke runner (max 180 seconds as
previously audited) may need a narrow --catalog-page run, not a
parallel/heavy full-catalog pass. The adapter never changes the
harness deadline. Before/after frames and actual AX witnesses must
remain separately classified.

Validation under the active reference capture freeze: Node syntax
check, import and source inventory enumeration succeeded: 56/56 keys
(52 interactive, 3 static, 1 motion-only). No browser run, build,
existing file edits, or native test execution. Runtime recipes are
unverified until prime's serialized integration and pilot.
