# Widgets preview · 2026-12-20

> **Historical engineering checkpoint.** For the current branch, runtime and
> verification instructions, see [STATUS.md](STATUS.md). The old commands and
> metrics below reproduce their original revision, not the latest Gallery.

## Controls handoff

Continue on `refactor/widgets-controls`. Controls and feedback landed in
52dce01, IME and forms in 84fe216 and [automatic attraction](liquid-group-merge.md)
in abf4873. The slider, range, segmented actions, app bar and destinations
are now Widgets implementations. Optical springs update separately from
gesture targets. The range uses a shared layout calculation for hit
coordinates and lens centers. It no longer measures Material thumb paints
and publishes them one frame later.

Fields use `LiquidInputDecoration`. The optical shell has a direct
EditableText reference. Tests exercise IME composition, external controller
replacement, clear, validation and reset. The clean consumer remains an
independent interoperability fixture.

The slider release at `29d567f` passed 317 package tests, 52 gallery tests
and 5 consumer tests. The [browser smoke run](../reference/results/widgets-controls/slider-smoke.json)
checked 14 steps on desktop and phone dimensions. Update the rendered Dart
sentinel whenever the example declaration changes. The release asset must
also match the source byte for byte. The tab controller in `35dc261` shares
selection with PageView and restores a borrowed selection on remount.

Modal routes and the dialog demos moved in `83f8bfd`. The search route
now shares a LiquidSearchController with its trigger. Out-of-order results,
repeated open, controller replacement, outside taps, selection-only edits
and completions after removal have focused coverage. A local RTL trigger now
keeps its reading direction and physical trailing edge in an otherwise LTR
app. Internally owned text controllers survive the reverse transition if
the anchor is removed, including when another view opens before it ends.
See [regression tests](../pkg/liquidglass_ui/test/widgets_search_route_regressions_test.dart).
On December 23, both desktop and phone-sized macOS Components integration
cases passed the complete search/select/destination/return flow. Phone-sized
macOS is not a physical iOS or Android result.

The December 23 API snapshot was generated directly with the new pinned Dart 3.14.4 and analyzer 14.8.0. Its declaration bodies did not change as part of the SDK upgrade. Historical SDK headers below describe earlier runs; a local check is not a remote CI run.


## Parent preview

Application revision
`7905a61` builds on `beta/performance-fidelity` at `b34aebc`. The first field
preview was `19fcba2`, the browser fix was `5def8fc` and the Widgets search
port was `db86b66`. The [previous review](performance-review.md)
records the experiment ports and removal of merged branches. No further
remote feature branch was fully merged into main on this pass.

```bash
git fetch origin
git switch refactor/widgets-controls
git pull --ff-only
python3 -B tool/sync_references.py --restore
python3 -B tool/sync_references.py --check
bash tool/build_beta_preview.sh
```

The build prints a fresh directory under `pkg/liquidglass_ui/example/build`.
It contains web and macOS ZIPs, hashes and a revision record. The
[parent browser report](../reference/results/widgets-first/indexed-smoke.json)
records the hashes for `7905a61`. The archives stay out of Git.

## What changed

* **Search and Email.** The cohesion shader faded its shadow at the field's
  rectangular boundary. That works for a padded group and cuts off a tight
  capsule. The two fields now share tint, blur, saturation and caster values.
  An opt-in painter extends to the outer shadow's finite reach. It translates
  back into body coordinates, so the image mapping, hit area and editor stay
  fixed. The [pixel test](../pkg/liquidglass_ui/example/test/cohesion_rim_test.dart)
  compares the body and the alpha falloff beyond its lower edge.
* **Dropdown.** An inner Material theme restored rectangular hover paint on
  the launcher. The entry styling is now scoped inside the menu. The labeled
  demo also showed a redundant Options tooltip. It now exposes one name.
  The route still handles keyboard navigation, dismissal and selection.
* **Cards.** Restored weekday baseline alignment, event spacing, weather
  caption opacity and music tile sizing. The calendar's worst dark desktop
  tile improved from 89.75 to 81.80. The phone widget card is still the
  largest remaining difference in this sample.
* **Editing.** The Email demo now uses `LiquidEditableText`. The supplied
  editor gives the shell its focus node and controller directly, avoiding
  descendant walks on this path. The clear action has a single hit target,
  a keyboard action and a Widgets tooltip. The phone layout releases the
  space for validation text after dismissal. The form now uses Widgets FormField validation.

## Import boundary

Use [the Widgets API](public-api.md#flutter-widgets-hosts) for the 133
declarations exported by `package:liquidglass_ui/widgets.dart`. The analyzer
[walks the import graph](../tool/api_snapshot/snapshot.dart) during snapshot
generation, including private code. The optics share a backdrop scope
without importing the button and search implementations. Flutter Widgets
owns the checkbox cycle, radio group, focus and sliding selection. Shared
theme defaults use `LiquidButtonStyle`, date order uses `LiquidDateOrder`
and an explicit `LiquidBrightness` can override system appearance.

**The package conversion is partial.** The full library still has 9 Dart
files importing Material and the gallery has 65, down from 44 and 96 files
using either design system. The direct Cupertino dependency is gone.
Material still resolves Cupertino transitively. Installing this package
therefore still resolves both. No claim of reduced binary size follows
from the import counts.

## Measurements

Mean absolute RGB error across the whole 520 logical pixel high stage,
in 8-bit levels per channel. Lower is closer to the pinned React image.
Each cell compares the original beta with the updated component. The
desktop viewport was 680 wide at DPR 1 and the phone viewport was 393
wide at DPR 2. These are Chromium release renders at a controlled time.

| Sample | Desktop light | Desktop dark | Phone light | Phone dark |
| --- | ---: | ---: | ---: | ---: |
| Email | 3.583 → 0.705 | 3.135 → 0.548 | 8.490 → 1.244 | 7.856 → 0.937 |
| Search | 1.469 → 0.363 | 0.347 → 0.116 | 2.253 → 0.717 | 0.691 → 0.340 |
| Dropdown idle | 0.202 → 0.143 | 0.186 → 0.156 | 0.539 → 0.440 | 0.503 → 0.463 |
| Dropdown hover | 0.775 → 0.206 | 1.194 → 0.218 | — | — |
| Dropdown exit | 0.199 → 0.152 | 0.195 → 0.168 | — | — |
| Live cards | 2.388 → 1.896 | 2.606 → 2.050 | 1.683 → 1.496 | 1.728 → 1.551 |
| Widget cards | 2.936 → 2.090 | 3.835 → 2.855 | 4.462 → 4.462 | 5.043 → 5.043 |

[Evidence directory](../reference/results/widgets-first/) contains paired
PNGs (`r` for reference and `f` for Flutter), separate editor builds,
decoded pixel hashes and the worst 16 × 16 logical pixel tile per stage.
Use the `-email.json` and `-search.json` files for the corresponding
Widgets editors. These samples precede the selection menu wiring. The
plain theme JSON retains the previous search measurement for comparison.
Card and dropdown images predate the editor replacements. Static averages can hide
localized errors, and hover at 320 ms and exit after 960 ms sample only
two points on the transition. The [comparison tool](../tool/compare_glass_stages.mjs)
rejects a changed reference, viewport, device scale or capture clock.

To reproduce, use the [visual audit setup](visual-audit.md), including
Playwright, pngjs and Chromium. Run the capture once per revision from
separate checkouts into fresh directories. Repeat with `dark`, with
`STAGE_WIDTH=393 STAGE_DPR=2` for phone size or with `HOVER=1` for the
desktop dropdown. The checkout must match the Flutter build being reused.

```bash
node tool/compare_gallery.mjs "$out" '^glass-(input-basic|search-basic|dropdown-menu-basic|card-basic|card-widgets)$' light
node tool/compare_glass_stages.mjs "$before/light" "$after/light" "$results" glass-input-basic glass-search-basic glass-dropdown-menu-basic glass-card-basic glass-card-widgets
```

### Shadow cost

[macOS profile samples](../reference/results/widgets-first/field-profile.json)
cover eight animated 240 × 48 two-shape fields with a retained image,
Metal Impeller, 800 × 600 logical window, DPR 2 and 60 Hz. Each variant
ran three times in one process, alternating pair order. Each interval
used two seconds of warmup and six seconds of motion.

| Median per-interval percentile | Clipped | Extended |
| --- | ---: | ---: |
| Build p95 | 0.320 ms | 0.339 ms |
| Raster p95 | 1.717 ms | 1.684 ms |
| Raster p99 | 1.863 ms | 1.777 ms |
| Raster over 16.67 ms | 0 / 1,083 | 0 / 1,083 |

The intervals overlap. Treat the cost as comparable here. The harness
isolates the optical workload and excludes text handling, live capture
and menus. Frame timings cannot establish GPU time, end-to-end input
latency, a 10× gain or performance on a phone. To repeat on macOS,

```bash
cd pkg/liquidglass_ui/example
flutter build macos --profile --no-pub -t lib/field_profile_benchmark.dart
build/macos/Build/Products/Profile/liquidglass_ui_example.app/Contents/MacOS/liquidglass_ui_example
```

## Verification and handoff

* `bash tool/verify_all.sh` passed shader checks, analysis, 51 Node,
  35 Python, 314 package, 52 gallery and five consumer tests. Some package
  tests exercise shader fallback. The gallery pixel test loads the shader.
  The API semantic checks passed 19 tests. Local Flutter was 3.50.3 with
  Dart 3.14.3. The API inventory retains the CI target header of 3.14.0.
  The exact pinned CI run remains unverified. The GitHub connector returned
  404 and the local GitHub CLI had no authenticated session.
* Known notices, tracked locks and the internal source audit passed.
  Public signing, distribution approval and the remaining [RC gates](prd-gates.md)
  are open. No branch was merged and no package was published.
* The [first web run](../reference/results/widgets-first/gallery-smoke.json)
  saw the focused catalog input briefly report `range`
  and then become empty with 22 results. The driver now waits for the same
  empty focused editor across two animation frames before one trusted input.
  Three consecutive fresh runs passed all 14 steps across desktop and
  emulated mobile on the same web bundle. The driver change isolates a
  timing dependency. Recheck rapid typing on physical devices.

## Search follow-up

Both search variants use Flutter Widgets. The shared editor uses
`TextSelectionGestureDetectorBuilder` for tap, word and drag selection.
The layered panel uses focusable actions, a painted search glyph and a
bounded loading arc that stops under reduced motion. Email and search
use Flutter's menu actions for the current selection. Group tests check
the retained `EditableTextState` while eligibility changes. The
[Widgets host test](../pkg/liquidglass_ui/test/api/widgets_host_test.dart) covers
composing text, Select all and disabled input. Delayed responses, cancellation,
repeated activation and keyboard completion are covered by
[layered search tests](../pkg/liquidglass_ui/test/liquid_layered_search_test.dart).

The search-only change increased desktop mean error by 0.0018 in light
and 0.0007 in dark. The worst light tile improved from 25.72 to 24.07.
Phone peak errors fell from 35.16 to 31.74 and from 35.68 to 31.37.
Keep the Widgets version and revisit the glyph and hint against live
captures. The unchanged idle image cannot establish typing latency.

## Indexed search

The original loop rebuilt accent expressions and split every label into
words for every query. An open panel now caches folded static strings and
clears the cache when the layer identities change. Provider strings bypass
the cache. Each rank retains only the first `limit` rows in source order.
The scan still checks all candidate IDs and records every matching layer
so the chip list and duplicate handling survive truncation. Cache size
depends on the number of distinct static labels and keywords. Measure
retained memory before using very large catalogs.

### Native profile

[Raw samples](../reference/results/widgets-first/search-profile.json) compare
`db86b66` with `7905a61`. Both use the same Widgets editor and the same
[benchmark source](../pkg/liquidglass_ui/example/lib/search_profile_benchmark.dart).
The Mac ran four fresh processes in baseline, indexed, indexed, baseline
order at 60 Hz, DPR 2. One pass warmed the app. Five more passes each
changed a controller through 11 queries, spaced by 80 ms after each frame.
The search held 1,000 synthetic local items, six visible results at most,
one layer and a retained image. Each column pools 110 observations per build.

| Duration in ms | Baseline median | Indexed median | Baseline p95 | Indexed p95 |
| --- | ---: | ---: | ---: | ---: |
| Synchronous controller update including listeners | 26.526 | 0.776 | 36.661 | 1.210 |
| Controller update through framework end of frame | 33.863 | 16.782 | 51.344 | 21.289 |

The synchronous work improved about 34×. Frame completion improved about
2× and still exceeded one refresh interval at p95. The second row includes
the first. Neither measures keyboard delivery, actual screen presentation,
network waits or scrolling. Both launches of each revision had similar
frame medians. Run this target on an idle desktop. For the baseline, copy
the same fixture into a separate checkout of `db86b66`.

```bash
cd pkg/liquidglass_ui/example
flutter pub get --enforce-lockfile
flutter build macos --no-pub --profile -t lib/search_profile_benchmark.dart
build/macos/Build/Products/Profile/liquidglass_ui_example.app/Contents/MacOS/liquidglass_ui_example
```

### Ranking in isolation

[AOT results](../reference/results/widgets-first/search-ranking.json) give
the median across seven batches of 11 queries. For 1,000 entries the old
folding and ranking code took 91.743 ms. Clearing the new cache before
each query took 7.392 ms and reusing it took 1.009 ms. For 32 entries the
same three values were 2.884, 0.248 and 0.035 ms. These batches exclude
sorting, Flutter, asynchronous providers and I/O. The script compares
5,000 deterministic cases against the previous implementation, including
accents, combining marks, non-Latin scripts and word separators.
`tool/verify_all.sh` runs this equivalence check without timing thresholds.

```bash
dart compile exe tool/benchmark_search.dart -o /tmp/liquid-search-benchmark
/tmp/liquid-search-benchmark
```

## Next engineering work

1. Verify touch selection, paste, IME composition and accessibility on
   physical iOS and Android devices. Measure query-to-paint with delayed
   providers and a scrolling results list.
2. Replace the remaining Material popup route and menu item contracts
   using Widgets overlay and focus primitives. Retain nested navigator
   placement, Escape, arrow navigation and group glass motion. Recheck
   hover, open and exit independently in both themes.
3. Port notifications and the gallery shell. Remove the
   manifest dependencies only when both consumers can run without them.
   Measure the widget card at phone width separately from live cards.
4. All [six pinned checkouts](../reference/results/widgets-controls/references.jsonl)
   passed offline verification. Review new heads with
   `python3 -B tool/sync_references.py --check-updates` without moving pins.
   Use the [source review](reference-porting-review.md) to compare bounded
   capture and atlas reuse on a matched scrolling scene. Track image
   freshness, peak texture memory, raster tails and worst tile errors
   before changing the default renderer.
