# Source-audited hidden demo interaction recipes

Pin: `54339a38f2c8df4fd52243ece1e813cc4eeeaa86`.
`hidden_demo_recipes.mjs` is a side-effect-free data module. The 19 hidden
placements are available only in the separate, explicitly noncanonical
build which reveals Examples. The public Badge hero also has an additive
recipe, applicable to both canonical and expanded builds. This audit
does not alter the pinned checkout or the capture runner.

## Integration contract

Import the exports into `reference_docs_capture.mjs` after prime authorizes
integration. Check `hiddenRecipePin === pin`. After the existing `recipes`
object is initialized, use:

```js
Object.assign(recipes, publicBadgeRecipes, expanded ? hiddenDemoRecipes : {})
const recipeAudit = { ...publicBadgeAudit, ...hiddenDemoAudit }
```

The merge order intentionally replaces the earlier, weaker hidden Pull,
Action reset, Tabs icons and vertical Button Group recipes when expanded.
Do not merge a new array for `glass-card-widgets`: absent recipe means
baseline only, whereas an empty array would be falsely reported as a
recorded interaction. Expose `recipeAudit[id]` in plan/placement metadata;
for passive Card widgets, preserve `not-attempted` and the source-specific
reason. Keep public and expanded evidence separate. No runtime imports,
file operations, dependencies or browser launches occur on module import.

All steps in `hiddenDemoRecipes` and `publicBadgeRecipes` use the existing
`click`, `hold`, `drag` and `wait` kinds; selectors and exact names use the
runner's stage-scoped uniqueness/hit-test contract. `alternateName` is only
an exact duplicated text layer, never substring matching. `expectState`
uses actual native ARIA or host data-state attributes; `expectText` uses
the runner's existing scoped live text witness. No direct state, event
handler or engine manipulation is authorized. No step assumes a missing
control is usable. Keep the runner's release-on-failure behavior.

### Necessary extension for actual badge hover

Each of seven badge recipes captures baseline and two later moving
frames at real scheduler time. They are **motion-only**, not stateful
click actions. Badge text is painted beneath the optical lens; the DOM
accessible text cannot prove its current painted position. Source
`glass-badge.tsx` registers `pointerenter` and `pointerleave` on the actual
positioned `offsetParent`, and only `pointerType === 'mouse'` increases
the rate toward 3.5×. Touch does not have that hover behavior.

To exercise that input, add one new explicit action kind to the runner:

```js
// In interact(), after the static-only/missing-recipe gate:
const steps = [ ...recipes[id],
  ...(!mobile ? (badgeDesktopHoverRecipes[id] ?? []) : []) ]
// Iterate steps instead of recipes[id]. Inside the kind dispatch:
// else if (s.kind === 'hover') {
//   if (mobile) throw Error('Mouse hover is desktop only')
//   step.target = await target(id, s)
//   await pointer('move', step.target)
//   await pause(s.wait)
// }
```

Keep `hover` out of compatible recipe arrays until that explicit dispatch
exists; the current runner does not reject all unknown kinds, so an
unhandled kind could otherwise produce misleading output. A hover step
must dispatch mouse movement with no buttons pressed through CDP, not
call a DOM event handler. Selectors in `badgeDesktopHoverTargets` identify
the actual source-authored parent, not the pointer-events-none badge. The
following wait records a second frame while the pointer remains there.
Do not run the hover extension for mobile or synthesize mouse events on a
touch device. Record the plan's distinct desktop/mobile steps. Timed
frames plus pointer input are evidence for later optical comparison, not
a numerical claim that the marquee achieved the expected rate. Compare
the actual pixels and timestamps, including possible skipped phases and
software-rendering fallback. The rest observation can already be hovered
if the pointer happens to be inside the parent; do not assert a rate
ratio without verifying pointer location and real optical frames.

### Navigation witness (no new action kind needed)

The Button link uses the actual `a[data-glass-host][href="/docs"]`
and a normal CDP click. It navigates away from the demo, so stage DOM
inspection after input may return `count:0`; the following page should be
the real Introduction route. Existing screenshot metadata contains
`before.url` and `after.url`. The existing recipe is therefore only
input-and-frame evidence until the destination is verified. To turn it
into a behavioral witness, add a narrowly scoped `expectLocation` field
or equivalent check for this exact recipe: bounded poll for same-origin
`location.pathname === '/docs'`, `document.readyState === 'complete'`,
and the Introduction heading before capturing. Do not substitute a
programmatic navigation. Let existing `nav(page,theme)` restore the Button
page afterward. No new action kind is needed for this.

## Source audit inventory

| Hidden demo | Classification | Real observations and limits |
| --- | --- | --- |
| button-tinted | motion-only | Held Continue/Publish/Delete/Cancel/Extra large. No callbacks. |
| button-link | navigation | Read the docs -> `/docs`; requires destination witness above. |
| button-scrim | motion-only | Plan the trip/Watch the film pressed and released; no trip/film logic. |
| button-corners | motion-only | New project/Open pressed; both use rounded-2xl; no callbacks. |
| button-pull | motion-only | Add round and Hold and drag wide buttons pulled across ruler and released; engine handles pointer motion and recoil. |
| action-button-reset | stateful | Blue Add to cart pending/success/auto-reset, rose Send (fails) pending/idle/error label. 900ms work, 2400ms reset. |
| tabs-icons | stateful | Grid initially; List/Rows/Grid selected by native radio and checked state. 4/2/6 layout blocks. |
| badge-colors | motion-only | Notes/Radio/Studio tile marquees; desktop hover Notes. |
| badge-palette | motion-only | Six independent cells; desktop hover Open. |
| badge-product | motion-only | Sale overlaps product/page; desktop hover product parent. |
| badge-dock | motion-only | New on Store button; desktop hover Store; no dock navigation. |
| badge-tint | motion-only | Sold out, tint .35, speed .25; desktop hover striped cover. |
| badge-inline | motion-only | Popular on Team row; desktop hover row. |
| card-widgets | passive | Still wallpaper and fixed values, no live source or interaction. Baseline only. |
| range-slider-colors | stateful | Four single-value fields; Blue30 ->85 and Pink75 ->15 via track drag and actual aria-valuenow; Green/Orange baseline. |
| switch-colors | stateful | Blue/Green/Orange/Pink start true; toggle each false then true. |
| checkbox-colors | stateful | Default checked=true, not false; toggle each false then true. |
| button-group-split | motion-only | Follow and Follow options press same group; no popup/clipboard actions. Repeated Copy/Cut/Paste deliberately not targeted. |
| button-group-vertical | stateful | Zoom 3->4->5->4->3 via exact Map toolbar buttons; My location is inert. |

Public `glass-badge-basic` is motion-only too: New on a single card, with
the Turkish month set after mounting from the real browser date. Desktop
hover targets the card parent; mobile receives timed moving frames only.

The slider target is a specific source-authored field's track; the SDK
thumb is a 1px pointer-events-none element. `RangeSlider.tsx` jumps to the
pointer's normalized position when a press misses the lens and then
applies delta/areaW, rounded by step=1. Blue and Pink start sufficiently
far from the track center at the canonical layout widths for that jump;
the actual aria value must be checked, not assumed. If responsive clipping,
touch cancellation or rounding causes a mismatch, preserve it as partial
and diagnose from real target/track and state records. `useSyncedState`
shows that value/checked props in these demos are locally interactive even
without callbacks. The archived canonical manifest confirms role/name
and aria-checked/aria-valuenow shape for the same controls.

The Action buttons use source-unique host color classes, `data-state` and
`aria-busy`; the failure label is separately checked because the runner's
two witness types would overwrite one another if combined on one step.
The 900ms pending and 2400ms success windows are real, not extended for
capture. A slow CDP screenshot can miss a phase: report partial and keep
its evidence. Pre-shot DOM witnesses do not alone prove that the captured
pixels represent that state. Likewise a held or moved frame requires
actual rendered review; marker or input alone does not establish optics.

## Validation boundary

Source audit used pinned demo TSX, shared button/layer/engine, badge,
tabs, Action, toolbar and input-control implementations. No browser
launch, build, install, native suite or modification of existing files
is part of this task. Static inventory and recipe schema checks are
separate from runtime hit-testing, optical parity and captured coverage.
