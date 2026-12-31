# Carousel gap fixes — 2026-12-31

Scope: Carousel only. Reference inspected read-only from PRIVATE
`build/browser-final-2026-12-30/upstream-64e81488.git` and
`react-64e81488/node_modules/@ui-sdk/core/dist/components/carousel/*`
at `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`. No Tabs/lens files, foundation
shaders, pubspecs or versions changed. No Chrome, device, build or performance
run was performed; only Flutter widget/unit tests and analyzer were run.

## Implemented

### 1. Release spring matches UI SDK carousel physics

Source: `react-64e81488/node_modules/@ui-sdk/core/dist/foundation/motion/physics.js`
(`sheetPhysics.ios`: `response: 0.34`, `dampingRatio: 1`,
`momentumDampingRatio: 0.88`, `projectionRate: 0.99`,
`minFlingVelocity: 0.5` px/ms, `skipSnapPoints: true`),
`projection.js:2-20` (`projectDistance`, `chooseSnapTarget`,
`firstBeyond`), `machine.js:180-191,263-268` (release target and momentum
damping), and `carousel-motion.js:148-179` (spring settle). `droplet_carousel.dart`
disables PageView's built-in `PageScrollPhysics` (`pageSnapping: false`) and
supplies `_DropletCarouselPhysics` with:
- exact target selection via `carouselReleaseTargetPixels`: nearest page below
  500 px/s; otherwise projected `pixels + velocity*0.99/(1-0.99)/1000`, nearest
  candidate, with source `isBehind` next-page rule (`> extent + 0.5` /
  `< extent - 0.5`), `skipSnapPoints` semantics, page-unit
  `max(1, viewportDimension*fraction)`;
- source spring `omega = 2*pi/0.34`, critically damped (zeta 1) below 500 px/s
  and momentum zeta 0.88 at/above 500 px/s;
- source settle tolerance (`distance 0.5`, `velocity 20 px/s`).
Both horizontal and vertical release use the same law; behavior physics stays
in the parent chain for out-of-range bounds.

Residual: source rubber-band overscroll shape comes from the inherited
Flutter platform physics (out-of-range path), not UI SDK's `rubberBand`
helper; in-range release target/spring/tolerance match source. Source
`startSpring` also snaps immediately when distance < 0.5 px and velocity <
10 px/s; Flutter's scroll position still runs the short spring to the target.

### 2. Seamless logical looping via `DropletCarouselController`

Source: `carousel-api.js:138-152` (`followPage`) calls
`loop.rotateToward(index, heading)` before `motion.moveTo`; `carousel-loop.js`
rotates the slide order and shifts scroll position continuously, and
`carousel-layout.js:99-115` (`canLoop`) requires `maxScroll >= 2*step - 1`
(and at least two page groups). Source `carousel-dom.js:36-45` reorders DOM
slides without duplicating any slide.

Public API (breaking replacement, no deprecated aliases):
- `DropletCarousel.builder` and the Carousel controls now take
  `DropletCarouselController?` instead of `PageController?`.
  `DropletCarouselController` exposes `initialPage`, `viewportFraction`,
  `hasClients`, `index` (selected logical page), `page` (continuous cyclic
  logical position `[0, itemCount)`), `progress` (`page / itemCount`),
  `animateToPage`, `jumpToPage`, `nextPage` and `previousPage`.
- Attachment is exclusive: a second carousel or a disposed controller throws
  `StateError`; page targets outside `0..itemCount-1` throw `RangeError`.
  Programmatic moves update `index` and fire `onPageChanged` at target selection
  (UI SDK page-state timing), while `page`/`progress` follow the physical
  transition continuously. `nextPage`/`previousPage` follow the carousel's
  `loop` flag and return a no-op future at a non-looping edge.
- Every transition returns a future that completes when the glide settles, is
  superseded by another action, is detached, or the carousel/controller is
  disposed. Pending completers are completed directly (not hidden behind an
  async wait on the disposed physical controller).

Internal finite ring:
- The widget owns a finite `PageView.custom` over exactly `itemCount` physical
  slots. A cyclic rotation maps `logical = mod(slot + rotation, count)` and
  `slot = mod(logical - rotation, count)`; each page is wrapped in
  `KeyedSubtree(key: ValueKey<int>(logical))` with `findChildIndexCallback`
  mapping the logical key back to its current slot and
  `semanticIndexCallback` mapping each slot to its logical page index. Every
  logical page is mounted at most once (no duplicate interactive or semantic
  pages), child `State` survives rotation/recenter/drag/jump, and the
  scrollable semantics `scrollIndex`/`IndexedSemantics` indices report logical
  page indices rather than physical slot numbers.
- Loop eligibility mirrors source `canLoop` plus directional room and target
  windows: loop is active only when `widget.loop`, `count >= 3` (source
  `maxScroll >= 2*step-1` for integer page steps ≥1 px), `count` covers both
  the maximum viewport cells (`ceil(1/fraction)+1`) and the directional guard
  `2r + 3` (with `r = ceil(1/(2*fraction) - 0.5)` neighbors visible around a
  centered page, one full slot of travel room on each side is needed so a
  one-page drag either way never exposes blank viewport), and the shortest
  programmatic glide window `count - 1 - 2r >= count ~/ 2` holds. Otherwise the
  carousel falls back to a finite track (for example `(count 4, fraction
  .4/.5)` and `(5, .3)` fall back) and rewinds rather than duplicating pages.
- Programmatic transitions plan a target inside the fully-covered safe slot
  band and preserve the current fractional physical page without rounding or
  snapping: they compute an integer rotation and fractional start page whose
  cyclic center logical position equals the current `page`, jump rotation and
  physical offset together only when needed to enter the safe window (visually
  continuous), animate, then recenter to the physical middle slot after
  settle. Long deltas up to `count ~/ 2` fit by construction; retargeting a
  mid-flight `animateToPage` keeps the fractional page. Edge snapshot offsets
  use `visualOffset = pixels + rotation * pageExtent`, and the edge shift folds
  deltas to the shortest cyclic period (`count * pageExtent`) so a modulo
  rotation wrap on recenter no longer jumps by `count * unit` or drops the
  bend overlay frame. `_jumpPhysical` suppression is synchronous with a nesting
  depth (no stale post-frame callbacks) and the edge ignores internal jump
  notifications, preventing extra ScrollStart/ScrollEnd capture pairs.
- User drags/flicks use the source release physics on the physical PageView.
  Recentering runs only after true rest (`ScrollEnd`, no active pointer or
  trackpad pan/zoom, `isScrollingNotifier == false`) so it never calls
  `jumpToPage` during an active drag or rebase pixels beneath an in-flight
  ballistic simulation. A continuous pointer drag across a loop boundary and
  catching a ballistic scroll under a new pointer are covered by regression
  tests; the physical pixels advance monotonically under the active gesture
  and stay frozen while held.
- Replacing the physical controller (`controller`, `itemCount`, `loop` change)
  resets `_scrollInProgress`, `_userScrolling`, pending restart and jump
  suppression so teardown of the old PageView cannot freeze autoplay. The edge
  resets its own scroll-active state on controller/itemCount replacement.
  `itemCount` shrink reconciliation uses `_notifyPageChanged` so a jump before
  the post-frame callback cannot emit a duplicate callback.

Independent-review follow-up fixes:
- External `Previous`/`Next`/`Indicators` subscribe to the controller but cache
  the discrete `controller.index` snapshot, so continuous page ticks during a
  drag/glide do not rebuild them; only a selection changes their state.
- Edge capture starts only after the real `ScrollEndNotification`, never on the
  drag-to-ballistic `UserScrollNotification(idle)` handoff, and content paint
  throttling also checks `position.isScrollingNotifier`. A capture skipped
  because `RenderRepaintBoundary.debugNeedsPaint` was true (or a transient
  snapshot error) retries for up to two frames via `ensureVisualUpdate` instead
  of dropping the refresh.
- `_DropletCarouselEdge` has an optional internal `scrollNotificationsSuppressed`
  predicate and `@visibleForTesting` cyclic-delta/shift hooks for regression
  coverage.

Exact loop limitations (reported, not hidden):
- The ring has one physical slot per logical page and only recenters at idle.
  For loop-active configurations passing the directional/window guard, a
  single one-page drag or flick across a boundary stays inside covered slots
  and is seamless. A single continuous drag or flick that tries to travel
  farther than the available physical ring slots in one gesture clamps at the
  physical edge until release; it does not wrap multiple times inside one
  gesture. Mid-gesture/mid-ballistic rotation rebase is deliberately not
  performed because `jumpToPage` cancels drag activity and
  `forcePixels`/rebasing would let a ballistic simulation's absolute next tick
  snap back. A hard flick that projects beyond the ring's physical extent
  likewise lands on the edge page rather than skipping multiple cycles.
- Small counts/wide viewports that fail the guard fall back to a finite
  non-looping track (rewinding programmatic wraps); finite edge pages may show
  normal trailing/leading padding, but no duplicate logical pages/semantics and
  no cyclic ring is claimed.
- A programmatic controller action or button during an active drag/ballistic
  intentionally supersedes that scroll (Flutter's normal scroll-activity
  behavior); it preserves the fractional logical page visually but is not a
  mid-gesture loop rebase that keeps drag velocity.
- When the guard disables looping, a requested loop wraps via a finite rewind
  animation rather than duplicating pages.

### 3. Edge content freshness: non-starving throttled captures

Source: `glass-carousel.tsx` MutationObservers (`grown`, `written`) retake
slide pictures when content changes, and source video/canvas updates are real
content changes rather than one trailing DOM mutation.

Previously `droplet_carousel_edge.dart` reset a 32 ms debounce timer on every
repaint, which could starve forever for a continuously ticking
painter/video/AnimatedWidget sampled at 16 ms. It now uses a **32 ms throttle**
whose window starts on the first content paint:
- later paints within the window coalesce; the timer is never pushed out by
  new paints;
- when the window closes, one post-frame capture snapshots the latest rendered
  content (latest revision);
- `_scheduleCapture` coalesces to at most one scheduled post-frame capture per
  frame, and an immediate geometry/invalidation capture absorbs any pending
  throttled timer;
- while actually scrolling (`ScrollStart` through real `ScrollEnd`, ignoring
  the early `UserScrollNotification(idle)` emitted when a drag hands off to a
  ballistic fling), the timer is cancelled and captures are suppressed; the
  real `ScrollEnd` schedules one fresh capture; no per-frame geometry captures
  occur and internal carousel jump notifications are ignored;
- captures skipped for `debugNeedsPaint`/transient snapshot failure are
  retried on the next frame(s) with bounded attempts instead of left stale;
- static settled pages repaint zero times after their initial capture, so
  there is no self-capture feedback loop.

Regressions cover a continuously ticking `CustomPainter`/`AnimatedBuilder` at
idle (multiple source image updates before it stops while remaining bounded
below one snapshot per frame), zero recaptures on static settled widgets,
zero captures while a baked edge content ticker is dragged through a ballistic
fling and exactly one after real scroll end, a forced dirty-paint skip that
retries and captures one frame later, and an explicit logical jump that
recaptures the bend source once. A recenter regression verifies bend shift
stays cyclic-continuous (no `count * unit` jump) and adds no extra edge
capture.

Residual: the throttle intentionally allows at most one capture per 32 ms
window while content keeps changing (bounded cost, not a per-frame guarantee of
freshness); captures still use `RenderRepaintBoundary.toImageSync` under the
existing pixel/dimension budget. No browser/device timing or GPU cost
measurement was run.

### 4. Idle in-slide content mutation refreshes cached edge snapshots

`droplet_carousel.dart` wraps each page in a render-paint observer when `bend`
is active and publishes a content revision notifier without `setState`/rebuild
of the carousel. `droplet_carousel_edge.dart` feeds that signal into the
throttle above; scroll start cancels pending content captures and scroll end
still captures once. Continuous in-slide animations refresh at the bounded
throttle instead of one capture per frame. Fade-only carousels do not allocate
snapshots.

### 5. Opt-in progressive fade/blur ends (`DropletCarouselFade`)

Source default verified at `glass-carousel.tsx:789`:
`GlassCarouselSlides({ ..., fade = false, bend = false, ... })` — fade is off
unless explicitly requested; both pinned demos call `<GlassCarouselSlides bend>`
only (`glass-carousel-basic.tsx:56`, `glass-carousel-vertical.tsx:58`). The
Flutter `DropletCarousel.builder` `fade` defaults to `null` (off), matching.

Source: `GlassCarouselSlides` `fade` prop and `Blur` component (`326-339`,
`804-810`):
`edge = min(20cqw, 240px)` (or `20cqh` vertical), default blur `16`, `4`
layers with blur `blur / 2^(3-i)`, each layer masked by a gradient ramp over
outer bands, plus the symmetric frame fade mask; source hides backdrop-filter
layers below Tailwind `sm` (640 px viewport width), leaving fade only.

Added public `DropletCarouselFade` (`edgeFraction: 0.20`, `maxEdge: 240`,
`blur: 16`, `layers: 4`) and optional `fade` on `DropletCarousel.builder`
(exported from `droplet_carousel.dart`). Pinned demos still pass `bend` only, so
their default visuals/BackdropFilter count are unchanged. Fade uses a
`ShaderMask(dstIn)` linear symmetric mask over the viewport stack; at viewport
width >= 640 px and `blur > 0`, four progressive `BackdropFilter` bands per end
are painted with the source sigma progression/mask stops; narrower layouts use
fade only. Fade-only skips edge shader loading and snapshot capture.

Room: implemented from `glass-carousel.tsx:689-702,1088-1104`:
`tall = max(16, ceil(across*swell/2)+2)` for active glass, `pad = bend ? tall
: 16`, `room = fade && blur > 0 ? max(pad, ceil(blur*2.5)) : pad`. The Edge
wraps its expanded frame in an `OverflowBox` so layout size stays the viewport
while the frame gains `room` cross-axis padding (negative-margin equivalent),
the viewport remains centered at its original position, and blur bands/fade
mask cover the expanded frame. `carouselFadeRoom` and widget layout/band-size
tests cover horizontal and vertical room (680×360 viewport → 440 px tall bands;
264×512 → 344 px wide bands).

Residual: callers that wrap the whole carousel in an outer clip at viewport
bounds (as the pinned demos currently do, though they do not enable fade/blur)
will still clip this room; the source clips only the viewport, not the frame.
Opt-in fade/blur remains off by default; no browser/phone cost measurement of
the opt-in path was run.

## Files changed (PUBLIC)

- `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart`
- `pkg/droplets_ui/lib/src/controls/droplet_carousel_edge.dart`
- `pkg/droplets_ui/lib/src/blocks/gallery_carousel.dart`
- `pkg/droplets_ui/example/lib/catalog_variants/carousel_basic_demo.dart`
- `pkg/droplets_ui/example/lib/catalog_variants/carousel_vertical_demo.dart`
- `pkg/droplets_ui/example/lib/catalog_variants/carousel_demo_support.dart`
- `pkg/droplets_ui/example/lib/catalog_reference_content.dart`
- `pkg/droplets_ui/test/droplet_carousel_test.dart`
- `pkg/droplets_ui/test/droplet_carousel_edge_test.dart`
- `pkg/droplets_ui/test/carousel_mouse_test.dart`
- `pkg/droplets_ui/example/test/carousel_fidelity_test.dart`
- `pkg/droplets_ui/example/test/carousel_gallery_test.dart`
- `docs/reviews/carousel-gaps-2026-12-31.md`

No PRIVATE files were edited by this pass (PRIVATE has concurrent unrelated
edits); root still owns mirroring PRIVATE and regenerating API snapshots,
registry, version/lock files, `CHANGELOG.md` and public API docs. Note that
existing root-owned docs/CHANGELOG text that still says the gallery/builder
accepts a standard `PageController` needs the root refresh (this pass did not
edit those files). `DropletCarouselFade` and `DropletCarouselController` are
public API changes.

## Verification run

- `dart analyze` on the Carousel source, block, demos, tests and example tests:
  no issues.
- Core:
  `flutter test test/droplet_carousel_test.dart
  test/droplet_carousel_edge_test.dart test/carousel_mouse_test.dart`:
  **73 passed**.
- Gallery block: `flutter test test/droplet_gallery_block_test.dart`: **1 passed**.
- Example: `flutter test test/carousel_fidelity_test.dart
  test/carousel_gallery_test.dart test/carousel_shadow_test.dart`:
  **9 passed**.
- Coverage includes:
  - controller attachment ownership/validated targets, logical index/page/
    progress, selection-time `onPageChanged`, wrap `nextPage`/`previousPage`,
    interrupted animation and disposal future completion, external dispose while
    attached; `itemCount` shrink clamp callback dedupe across a jump;
  - seamless forward/backward programmatic wraps with continuous page values
    and keyed child `State` preservation; horizontal/vertical drag-and-release
    wraps at both boundaries; directional/coverage/window guard fallback for
    small peeking counts `(4,.4)`, `(4,.5)`, `(5,.3)` with unique pages; long
    delta glide inside the safe target window;
  - continuous multi-move pointer drag across a loop boundary with monotonic
    physical pixels, cyclic forward page deltas, and no mid-gesture rebase;
    catching a ballistic scroll under a new pointer freezes pixels with no
    recenter jump until release; physical controller replacement mid-drag
    resets scroll flags so autoplay resumes; mid-flight `animateToPage`
    retarget preserves the fractional page without snapping;
  - external controls stay unbuilt during partial drag page ticks and rebuild
    only at discrete index selection; scroll semantics report logical
    `scrollIndex`/child indices in both full and peeking layouts;
  - release spring exact target/projection/next-page rule and momentum zeta;
  - fading/room geometry and mask/BackdropFilter counts;
  - idle mutation throttle, continuously ticking CustomPainter updates while
    running, static zero recaptures, zero captures during ballistic scroll,
    one after real scroll end, explicit jump recapture, dirty-paint capture
    retry, cyclic recenter shift continuity and no extra recenter capture.

These are deterministic Flutter widget/unit tests, not pixel/duration
measurements against the React reference on device or browser; no motion
energy, GPU cost or capture-cost claim is made until root re-captures.
