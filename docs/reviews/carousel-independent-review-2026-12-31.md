# Independent Carousel review — 2026-12-31

Scope: Read-only independent review of the PUBLIC `droplets_ui` Carousel logical-controller changes committed as `18e0dcce669ba63a9a9bc275ee93cbca6f7940b9` (`18e0dcc`), diffed against base `900e9aa074c5db00bc0b04b64e0afe4312b22ec7` (`900e9aa`). No runtime, demo, test, or config files were edited during this review; no Chrome, device, build, or performance run was performed.

- **Source identity:**
  - PUBLIC HEAD (reviewed revision): `18e0dcce669ba63a9a9bc275ee93cbca6f7940b9` (`18e0dcc`)
  - Base compared against: `900e9aa074c5db00bc0b04b64e0afe4312b22ec7` (`900e9aa`)
  - PRIVATE HEAD (sibling repo at write time): `a2d86e9b4fa758fcd3c4e1550192a227528cebdf`
  - Upstream React reference cited by Carousel implementation: `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`
  - SHA-256 of `git diff 900e9aa` across `droplet_carousel.dart`, `droplet_carousel_edge.dart`, `gallery_carousel.dart`, `droplet_carousel_test.dart`, `droplet_carousel_edge_test.dart`, `carousel_mouse_test.dart`: `77a090b565c2b47581b1033d8bc432f43699f83921f4a93668c19f0e4b9922e0`

## Verification run (narrowly scoped)

- `pkg/droplets_ui`:
  `flutter test --no-pub test/droplet_carousel_test.dart test/droplet_carousel_edge_test.dart test/carousel_mouse_test.dart`
  → **60 passed**
- `pkg/droplets_ui/example`:
  `flutter test --no-pub test/carousel_fidelity_test.dart test/carousel_gallery_test.dart`
  → **8 passed**

---

## Concrete findings

### 1. High — Small-count peeking carousels expose blank viewport edges during drag and `delta = 2` glides even though `_canLoopFor` enables looping

- **Where:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:495-512` (`_maxViewportSlotsFor` / `_canLoopFor`), `droplet_carousel.dart:1049-1058` (`_startProgrammatic` clamp fallback).
- **Problem:** `_canLoopFor` checks only `count >= ceil(1/viewportFraction) + 1`, which guarantees unique coverage at **one static centered slot**, not during a `±1` drag from `center = count ~/ 2` or a `delta = 2` programmatic glide.
  - For `(count: 4, viewportFraction: 0.4)` (explicitly asserted `loops: true` in `pkg/droplets_ui/test/droplet_carousel_test.dart:1749-1754`), `center = 2` and half-viewport span is `1 / (2 * 0.4) = 1.25` pages. Dragging forward 1 page to slot `3` puts the viewport right edge at `3 + 1.25 = 4.25` while slot `3` ends at `3.5` → **`0.75` slide extents (30% of the viewport) are blank** until release & recenter.
  - For `(count: 4, viewportFraction: 0.5)`, `_neighborRadius = 1`, `center = 2`: dragging 1 page to slot `3` exposes **`0.5` slide extents (25% blank)** on the right, and `animateToPage` with `delta = 2` triggers `low > high` (`1 > 0`), falls back to `startSlot = 1, targetSlot = 3`, and exposes the same 25% blank edge on the target frame.
- **Test repro:** Mount `DropletCarousel.builder(itemCount: 4, controller: DropletCarouselController(initialPage: 3, viewportFraction: 0.4))`, drag forward 1 page (`Offset(-viewport * 0.4, 0)`), and hold before release (or call `animateToPage` with `delta = 2` on `(4, 0.5)` and pump to settle before recenter): the trailing slide ends well inside the viewport with empty space behind it.

### 2. High — `_scrollInProgress` and `_userScrolling` are not reset when `_replacePhysical` destroys the active `PageView`

- **Where:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:650-693` (`didUpdateWidget`).
- **Problem:** When `controller`, `itemCount`, or `loop` changes mid-drag/mid-scroll, `_replacePhysical` swaps `key: ObjectKey(physical)` and disposes the old `PageController`. `_navigating` is cleared, but `_scrollInProgress` and `_userScrolling` are **not**. Because the old `PageView` is torn down without sending `ScrollEndNotification`, both flags remain `true` permanently—freezing `_canAutoplay` (`false`) until another scroll starts and ends.
- **Test repro:** Mount `autoplay: true, itemCount: 4`. Start a drag and move slightly so `_scrollInProgress = true` and `_userScrolling = true`. Rebuild with `itemCount: 5` (or `loop: false`), release the pointer, and advance past `autoplayInterval`: autoplay never resumes.

### 3. High — `DropletCarouselEdge` triggers a synchronous `toImageSync` capture mid-ballistic-fling on `UserScrollNotification(idle)`

- **Where:** `pkg/droplets_ui/lib/src/controls/droplet_carousel_edge.dart:673-685` (`_handleScroll`).
- **Problem:** When a user releases a drag into a ballistic fling, `DragScrollActivity` exits and dispatches `UserScrollNotification(direction: ScrollDirection.idle)` **before** the ballistic animation finishes. Line 680 clears `_scrollActive = false` and calls `_scheduleCapture()` immediately, taking a synchronous `toImageSync` snapshot mid-motion (and re-enabling content throttling while still scrolling). The existing test `pkg/droplets_ui/test/droplet_carousel_edge_test.dart:724` sets `ticking.value = false` right before `gesture.up()` and does not assert `debugCaptureCount` during the ballistic phase.
- **Test repro:** Mount a `bend` carousel with `ticking.value = true`, fling with velocity `> 500 px/s`, release pointer, record `debugCaptureCount` on the release frame, and pump 16 ms frames while `physical.position.isScrollingNotifier.value == true`: a capture occurs before `ScrollEndNotification`.

### 4. Medium–High — `visualOffset` wraps modulo `itemCount`, causing a `±count * unit` discontinuity in `DropletCarouselEdge._shift` on rotation wrap

- **Where:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:544-553` (`_visualPixels`), `droplet_carousel.dart:841-851` (`_recenterAtRest`), `droplet_carousel.dart:1057-1062` (`_startProgrammatic`), and `pkg/droplets_ui/lib/src/controls/droplet_carousel_edge.dart:550-561` (`_handleController`).
- **Problem:** `_rotation` is reduced via `_mod(..., count)` rather than kept unwrapped. Example (`count = 4`, `center = 2`, `unit = 340`): rest on logical `1` (`R = 3`, `slot = 2`, `visual = 1700`, stored as `source.pixelsAlong`). Drag forward to logical `2` (`slot = 3`, `visual = 2040`, `delta = +340`). On `_recenterAtRest(logical: 2)`, `R` wraps `3 → 0` and `slot` jumps `3 → 2`, so `_visualPixels` jumps `2040 → 680` (`shift = -1020`, i.e. `-3 * unit` against `source.pixelsAlong = 1700`). Until the post-frame capture completes, `shift.abs() <= bleedLimit` becomes `false` and the bend overlay drops out for a frame. The same wrap jump happens on line 1057 in `_startProgrammatic`.
- **Fix direction:** Either keep an unwrapped rotation counter for `_visualPixels`, or compute the shortest cyclic delta modulo `count * unit` in `_handleController`.
- **Test repro:** With `count = 4, bend: standard, viewportFraction: 0.5`, settle at logical `1`, drag to logical `2` and release; record `_shift.value` inside `_recenterAtRest`'s synchronous `jumpToPage(center)` notification before the next capture.

### 5. Medium — `_scheduleReconcile` bypasses `_notifyPageChanged` and can emit duplicate `onPageChanged(clamped)`

- **Where:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:709-722`.
- **Problem:** Line 717 calls `widget.onPageChanged?.call(_index)` directly instead of `_notifyPageChanged(_index)`. If `itemCount` shrinks `5 → 3` while `_index == 4` (`_pendingClamp = 2`), and the caller invokes `controller.jumpToPage(2)` before the post-frame callback fires, `_notifyPageChanged(2)` fires `onPageChanged(2)` and sets `_reportedIndex = 2`, then the post-frame callback still matches `_pendingClamp == _index` and fires `onPageChanged(2)` a second time.
- **Test repro:** Mount `itemCount: 5`, `jumpToPage(4)`, clear `changed`, rebuild with `itemCount: 3`, immediately call `controller.jumpToPage(2)` before `tester.pump()`, then `tester.pump()`: `changed` is `[2, 2]`.

### 6. Medium — Mid-flight `animateToPage` retarget snaps `physical.page` backward/forward via `raw.round()`

- **Where:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:1003-1011`.
- **Problem:** Calling `animateToPage`/`nextPage`/`previousPage` while the carousel is mid-glide (or mid-drag) rounds `physical.page` and synchronously calls `_jumpPhysical(currentSlot)`, snapping up to `0.5` pages before starting the next glide. Both visual slides and `controller.page` jump discontinuously.
- **Test repro:** `animateToPage(4, duration: 2s, curve: Curves.linear)`, pump to `page ≈ 1.49`, call `animateToPage(2)` and pump one frame: `controller.page` jumps to `1.0` before gliding to `2.0`.

### 7. Medium — External controls rebuild on every scroll pixel/frame

- **Where:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:555-558`, `droplet_carousel.dart:1551-1557` (`_CarouselStepButtonState`), `droplet_carousel.dart:1781-1787` (`_DropletCarouselIndicatorsState`).
- **Problem:** `_handlePhysicalScroll` calls `_carouselController._notify()` on every pixel tick. External `Previous`, `Next`, and `Indicators` attach `_changed` (`setState(() {})`) directly to the controller even though they only depend on discrete `index` (not continuous `page`). Every drag/glide frame triggers unnecessary rebuilds of all external control widgets.

### 8. Low–Medium — `_jumpPhysical` suppression flags lack a generation counter, and `_capture()` drops pending refreshes if `debugNeedsPaint` is true

- **Where:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:819-829` (`_jumpPhysical`), `droplet_carousel.dart:1062-1068`, `pkg/droplets_ui/lib/src/controls/droplet_carousel_edge.dart:605` (`_capture`), `droplet_carousel_edge.dart:775`.
- **Problem:**
  - Two overlapping `_jumpPhysical` calls across consecutive frames allow the first post-frame callback to clear `_suppressScrollNotifications` / `_suppressPhysicalPage` prematurely; also `_suppressScrollNotifications` swallows the initial `ScrollStartNotification` when `_jumpPhysical(startSlot)` is immediately followed by `animateToPage` on lines 1062–1068.
  - In `_capture()`, `if (render.size.isEmpty || render.debugNeedsPaint) return;` drops the snapshot refresh without rescheduling, leaving edges stale until another event occurs.
  - Because `_jumpPhysical` runs inside `DropletCarouselEdge`'s `NotificationListener` (line 775), programmatic recentering triggers an extra `ScrollStart`/`ScrollEnd` capture pair in `DropletCarouselEdge`.

### 9. Low — `PageView` scroll semantics still report physical slot indices

- **Where:** `pkg/droplets_ui/lib/src/controls/droplet_carousel.dart:1243-1260`.
- **Problem:** Each page's own label and `DropletCarouselIndicators` (`"Slide ${i + 1} of $count"`) are unique and logical, and no duplicate pages are mounted, but `PageView`'s underlying `ScrollSemantics` still exposes the centered physical slot index (`count ~/ 2` at rest) rather than the logical `index`.

---

## Area-by-area assessment

- **Continuous drag / rebase:** Active drag and ballistic catch tests genuinely prevent mid-gesture `jumpToPage` rebasing (`_isIdleForRecenter` guards pointers + `isScrollingNotifier`). Remaining gaps are the `_visualPixels` modulo wrap jump (#4), `UserScrollNotification(idle)` mid-fling capture (#3), and `itemCount`/`loop`/`controller` swap leaving scroll flags stuck (#2).
- **Ownership / State / semantics:** Exclusive controller attachment, external disposal handling, and `KeyedSubtree(ValueKey<int>(logical))` + `findChildIndexCallback` `State` preservation are solid (0 duplicate pages mounted). Semantics gap is physical slot index in `ScrollSemantics` (#9), plus redundant scroll-frame rebuilds on external controls (#7).
- **Controller futures & `onPageChanged` semantics:** Pending completers settle cleanly on completion, supersession, `jumpToPage`, detach, and external/widget dispose. Selection-time `onPageChanged` is consistent except for the duplicate-callback race on `itemCount` shrink (#5) and mid-flight snap on retarget (#6).
- **Small-count coverage:** Unique-key invariant holds and `(2, 1.0)`, `(3, 0.5)`, `(3, 0.2)`, `(4, 0.3)`, `(3, 0.4)` fall back correctly. However, `(4, 0.5)` and `(4, 0.4)` pass `_canLoopFor` while still exposing 25–30% blank viewport edges during drag/glide (#1).
- **Throttled capture freshness:** Switching from 32 ms debounce to 32 ms throttle legitimately prevents starvation during continuous painting while keeping idle static pages at 0 recaptures and dragging content suppressed until `UserScrollNotification(idle)` fires early (#3).

---

## Residuals and honest assessment of the one-gesture multiwrap limitation

The architectural reason stated in `docs/reviews/carousel-gaps-2026-12-31.md:94-103` is **technically honest and accurate**: on a finite `itemCount`-slot `PageView`, calling `jumpToPage` mid-drag cancels the drag activity, and rebasing pixels beneath an active `ScrollSpringSimulation` causes snapback unless a custom `ScrollPosition`/`ScrollActivity` rebases simulation state too.

Residuals to track honestly:
- **Overstated sentence in `carousel-gaps-2026-12-31.md`:** *"One loop boundary crossing per drag/flick is seamless"* holds for the 7-slide pinned demos (where `center = 3` gives 3 slots each side, though dragging all the way to slot `0`/`6` still approaches the edge with ~`0.05–0.13` slide margin on `basic`), **but does not hold for small peeking carousels that pass `_canLoopFor`** such as `(4, 0.5)` or `(4, 0.4)` (#1), where even a single-page wrap drag shows 25–30% blank space until release.
- **Hard wall on `count = 3, viewportFraction = 1.0`:** `center = 1` gives only 1 slot in each direction, so any drag > 1.0 page or hard flick hits `maxScrollExtent` rather than projecting across the wrap boundary.
- **No browser/device measurement in this review:** Findings are based on source inspection and deterministic Flutter widget/unit tests only; no Chrome, phone, build, GPU, or capture-cost measurement was run.

---

## Follow-up recheck — 2026-12-31 (`a349de3` vs `b30ddab`)

Scope: Read-only independent second-opinion recheck of all 9 original findings against the committed fix revision. No runtime, demo, test, or config files were edited; no Chrome, device, build, or performance run was performed.

- **Follow-up source identity:**
  - PUBLIC HEAD (rechecked revision): `a349de3ccecdde391539bca720d0effaf9199938` (`a349de3`)
  - Base compared against: `b30ddab1cbe131a8320520298845d569ea57f601` (`b30ddab`)
  - PRIVATE HEAD (mirrored): `d556097d4765e1c63a44d06c10c79dd5eac26281` (`d556097`)
  - SHA-256 of `git diff b30ddab a349de3` across `droplet_carousel.dart`, `droplet_carousel_edge.dart`, `droplet_carousel_test.dart`, `droplet_carousel_edge_test.dart`: `9ef51f23f2cf1e1c34480fe4fcba2836a75a151a70e6e6b70c44cec4852970a0` (exact match with the working tree reviewed and tested prior to commit)
  - Diff size: `4 files changed, 993 insertions(+), 152 deletions(-)`

### Verification run (narrowly scoped)

- `pkg/droplets_ui`:
  `flutter test --no-pub test/droplet_carousel_test.dart test/droplet_carousel_edge_test.dart test/carousel_mouse_test.dart`
  → **73 passed** (`exit 0`)
- `pkg/droplets_ui/example`:
  `flutter test --no-pub test/carousel_fidelity_test.dart test/carousel_gallery_test.dart`
  → **8 passed** (`exit 0`)

### Per-finding status

| # | Original finding | Status | Verification (lines & tests) |
|---|---|---|---|
| 1 | Small-count peeking carousels expose blank viewport edges under `_canLoopFor` | **Fixed** | `droplet_carousel.dart:520-527` enforces `coverage = max(2*radius + 3, _maxViewportSlotsFor(fraction))` and `safeWindow = count - 1 - 2*radius >= count ~/ 2`. Verified numerically: `(4, 0.4)` (`coverage=5`), `(4, 0.5)` (`coverage=5`), `(5, 0.3)` (`coverage=7`), `(8, 0.3)` (`safeWindow=3 < 4`) all fall back to finite tracks; `(5, 0.4)`, `(5, 0.5)`, `(9, 0.3)`, and 7-slide pinned demos (`basic` `~0.4765`, `vertical` `~0.633`, `safeWindow=4 >= 3`) loop with covered ±1 drag room and full shortest-glide window. Covered by `small counts fall back when viewport coverage exceeds pages`, `directional loop guard falls back for small peeking counts`, and `long delta loop glide stays inside safe target window`. |
| 2 | `_scrollInProgress` / `_userScrolling` stuck after `_replacePhysical` | **Fixed** | `droplet_carousel.dart:605-615` clears `_scrollInProgress`, `_userScrolling`, `_autoplayRestartPending`, `_jumpSuppressionDepth`, `_suppressScrollNotifications`, `_suppressEdgeScrollNotifications`, and `_suppressPhysicalPage`. `droplet_carousel_edge.dart:546-552,579-583` also clears `_scrollActive` and cancels `_contentTimer` on controller/`itemCount` change. Covered by `replacing physical mid-scroll resets scroll flags for autoplay`. |
| 3 | `DropletCarouselEdge` captures mid-ballistic-fling on `UserScrollNotification(idle)` | **Fixed** | `droplet_carousel_edge.dart:673-685` ends `_scrollActive` only on real `ScrollEndNotification`. Both `_capture()` (`:662`) and `_handleContentPaint()` (`:735,:740`) also guard on `_isScrolling` (`position.isScrollingNotifier.value`). Covered by `ticking edge content does not capture during ballistic fling`. |
| 4 | `visualOffset` modulo wrap causes `±count * unit` discontinuity in `DropletCarouselEdge._shift` | **Fixed** | `droplet_carousel_edge.dart:257-261` adds `carouselEdgeCyclicDelta` using Dart Euclidean `%` (always non-negative for positive divisor), verified for `-1360 → +340`, `+1360 → -340`, `-1700 → 0`, NaN, and zero period; applied at `:616-623` when `visualOffset != null`. Covered by `edge cyclic delta folds whole-period recenter jumps` and `recenter keeps bend shift continuous and adds no capture`. |
| 5 | `_scheduleReconcile` bypasses `_notifyPageChanged` (duplicate `onPageChanged`) | **Fixed** | `droplet_carousel.dart:748` calls `_notifyPageChanged(_index)`. Covered by `itemCount clamp callback is deduplicated across a jump`. |
| 6 | Mid-flight `animateToPage` retarget snaps `physical.page` via `raw.round()` | **Fixed** | `droplet_carousel.dart:1061-1126` (`_planLoopGlide`) and `:1182-1213` (`_startProgrammatic`) preserve the continuous fractional `physicalPage` (`centerLogical = _modDouble(physicalPage + _rotation, count)`) and select the shortest covered glide without rounding; non-looping calls animate directly from the live fractional page. Covered by `retargeting a mid-flight animateToPage keeps fractional page` (`viewportFraction: 1.0`). |
| 7 | External controls rebuild on every scroll pixel/frame | **Fixed** | `_CarouselStepButtonState` (`droplet_carousel.dart:1668-1701`) and `_DropletCarouselIndicatorsState` (`:1907-1940`) snapshot `widget.controller?.index` and ignore notifications when the discrete index is unchanged. Covered by `external controls rebuild only on discrete index changes` (`builds == 0` during partial drag). |
| 8 | `_jumpPhysical` lacks nesting counter; `_capture()` drops dirty-paint refreshes; recenter triggers extra edge capture | **Fixed** | `_jumpPixels` (`droplet_carousel.dart:873-899`) uses synchronous `try/finally` with `_jumpSuppressionDepth` and saves/restores `_suppressEdgeScrollNotifications` (`suppressEdge: true` on `_recenterAtRest`, `_finishProgrammatic`, and `_planLoopGlide` rotation adjustment; `false` on explicit `jumpToPage` and reduced/zero-duration jumps so explicit jumps still recapture once). `droplet_carousel_edge.dart:747` checks `scrollNotificationsSuppressed`. `_scheduleCaptureFrame` (`:644-655`) bounds retries to `_captureRetryAttempts < 2` (max 3 total attempts). Covered by `explicit carousel jump recaptures bend source once` and `edge capture retries after a dirty-paint skip`. |
| 9 | `PageView` scroll semantics report physical slot indices | **Fixed** | `droplet_carousel.dart:1359-1391` switches to `PageView.custom` with `SliverChildBuilderDelegate(..., semanticIndexCallback: (Widget _, int slot) => _logicalForSlot(slot))`. Covered by `scroll semantics report logical slide indices` and `peeking scroll semantics expose logical child indices`. |

### Verdict and remaining minor residuals (non-blocking)

**Verdict: All 9 original findings are resolved with targeted regression coverage; no blocking issues found in `a349de3`.**

Minor non-blocking residuals to keep documented:
1. **Finite-ring one-gesture multi-wrap limitation (honestly documented):** As stated in `docs/reviews/carousel-gaps-2026-12-31.md`, a single continuous drag/flick cannot wrap multiple times inside one gesture and clamps at the physical ring edge until release; configurations failing `_canLoopFor` fall back to a finite non-looping track with rewind animations and no duplicate pages/semantics.
2. **Non-monotonic semantic indices when a peeking viewport straddles the wrap seam:** When a loop-active peeking carousel rests near `0` (e.g. `count = 5, initialPage = 0, viewportFraction = 0.5`), visible slots hold logical pages `[4, 0, 1]`, so `IndexedSemantics` indices are accurately logical (`4, 0, 1`) rather than physical (`1, 2, 3`), though non-monotonic across the seam—inherent to reordering logical slides on a finite ring.
3. **Test coverage note (non-bug):** `retargeting a mid-flight animateToPage keeps fractional page` exercises `viewportFraction: 1.0`. The peeking rotation-changing branch in `_planLoopGlide` (`plan.rotation != _rotation` with `_jumpPhysicalPage(plan.start, suppressEdge: true)`) is mathematically sound (shifting pixels by an integer multiple of `unit` preserves fractional position visually) and has no observed defect, though it is not directly exercised with `viewportFraction < 1.0` mid-glide.
4. **No browser/device measurement in this recheck:** Results are based on source inspection and deterministic Flutter widget/unit tests only; real Gallery/browser/device checks remain owned by root's `a349de3` verification pass.
