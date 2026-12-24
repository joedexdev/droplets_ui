# Liquid UI internal beta preview · 2026-12-20

> **Historical engineering checkpoint.** For the current branch, runtime and
> verification instructions, see [STATUS.md](STATUS.md). The old commands and
> metrics below reproduce their original revision, not the latest Gallery.

For the newer field, menu, card and Widgets work use
[`refactor/widgets-first`](widgets-first.md). The commands below reproduce
the previous integrated beta.

**Try the gallery now.** Use the integrated branch `beta/performance-fidelity`.
It starts from main at `5fa7eae` and selectively ports work from
`pref-experiment-01` at `44d03ef`. Both original tips are preserved. The
[engineering review](performance-review.md) records the branch cleanup,
Windows results, solver tradeoff and proposed order of work.

## Run the preview

From a clean clone with [the local toolchain](../README.md#local-setup),

```bash
git fetch origin
git switch beta/performance-fidelity
git pull --ff-only
cd pkg/liquid_ui/example
flutter pub get --enforce-lockfile
flutter run -d macos -t lib/docs_main.dart
# Or make a self-contained build and serve it over loopback.
flutter build web --release --no-web-resources-cdn -t lib/docs_main.dart
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/web
```

The December 20 local archives are in `pkg/liquid_ui/example/build/`.
They are disposable build outputs. To rebuild on macOS run
`bash tool/build_beta_preview.sh` at the repository root. It creates a
fresh directory with both archives, checksums and the source revision.
No upload or publication step runs.

For an internal app, pin the preview source in `pubspec.yaml`. The gallery
builds here use this revision. Later documentation and evidence can move
independently of the pinned code.

```yaml
dependencies:
  liquid_ui:
    git:
      url: https://github.com/joedexdev/liquidglass_ui.git
      ref: c75ba787cbb8b64645c0049b49f33c6a71a5d271
      path: pkg/liquid_ui
```

Try changing the billing plan mid-roll, opening and reopening Select in
dark mode and dragging both endpoints of the range demo. Toggle reduced
motion while hovering a checked box. Enable it again after moving away.
The press light should clear without requiring another pointer move.

## What changed

| Area | Decision and evidence |
| --- | --- |
| Scene and range | Coalesce neighbor notifications while publishing mutations immediately. Rebuild only the optical subtree on lens ticks. The focused tests cover 1,024 → 32 listener calls per burst and 24 → 0 native configuration replacements. |
| Motion and input | Share checkbox pointer observation by view. Keep native input, clear stale aim on motion changes and skip idle toggle ticks. Respect accessible navigation across controls and page effects. Hold the alternative spring solver because the fully moving case slowed on both hosts. |
| Textures | Share immutable live sources only for equal view, extent, scale, colors and track geometry. Keep an unchanged lease through a negative release oscillation. Drop on key change, settlement or disposal. No historical cache. |
| API and gallery | [Lens travel and cohesion rim](public-api.md#composition-and-identity) let a label follow the lens state and a border follow one joined contour. Select uses a 0.3 logical pixel inner rim. The [fixture](../pkg/liquid_ui/example/test/cohesion_rim_test.dart) preserves alpha and limits changed pixels to the contour in three optical profiles. Billing and distance digits reuse opaque glyph layouts and keep rolling across unchanged parent rebuilds. |

## Native range results

Apple M5, macOS 27.3 arm64, Flutter 3.50.3, Dart 3.14.3, Profile,
Impeller MetalSDF. Eight 240 logical pixel ranges at 1600 × 1200 physical
pixels, DPR 2 and 60 Hz. Each cycle drives all eight with synthetic touch
events and 20 moves, then leaves 800 ms between gestures. The first two
modes reject changes. Moving accepts the proposals with distinct end values.
Each run checks starts, ends and requests per control, explicit sources
during warmup and a quiet final second.

**The largest remaining allocation cost is changing the interval.** The
[first screen](../reference/results/beta-macos-2026-12-19/matrix.json)
and [rebound screen](../reference/results/beta-macos-2026-12-19/rebound.json)
each used four cycles per mode with diagnostics on. Compare the rows without
extra repaint boundaries. The gesture counts match.

| Mode | Requests per range | Images before → after | Source pixels after | Shared acquisitions after |
| --- | ---: | ---: | ---: | ---: |
| Identical fixed intervals | 84 | 8 → 1 | 259,072 | 7 |
| Distinct fixed intervals | 84 | 64 → 8 | 2,072,576 | 0 |
| Moving intervals | 80 | 704 → 648 | 167,878,656 | 0 |

The next press can arrive before the spring settles. An initial follow-up
failed preflight with one image created and zero released after 800 ms.
The runner now drains the last spring for 600 ms before resetting warmup
counters and before reading final counts. All successful diagnostic runs
had equal creates and releases, zero missing sources and zero explicit
fallbacks. Binds are aggregate. Pixel counts are cumulative work, separate
from peak resident memory. In the first screen, adding repaint boundaries
changed raster p95 from 1.791 to 2.532 ms for shared, 2.693 to 1.686 for
distinct and 1.666 to 1.615 for moving. One short sample per cell provides
too little evidence for a default change.

**Sustained timings** came from [three fresh processes](../reference/results/beta-macos-2026-12-19/sustained.json)
before rebound retention, with moving values, diagnostics off, at least
five seconds of warmup and 24 cycles over 30+ seconds per launch.

| Median of nearest-rank launch percentiles | p95 | p99 |
| --- | ---: | ---: |
| Build | 1.690 ms | 2.238 ms |
| Raster | 1.705 ms | 2.341 ms |
| Total span | 3.782 ms | 4.907 ms |

Zero of 5,561 reported raster durations exceeded 16.67 ms. These are
Flutter frame timings. Actual presentation misses, GPU duration and
thermal stability remain unmeasured. Some local work overlapped sampling.
There is no matched sustained main comparison or 10× speed claim. The
Windows overrun baseline cannot be transferred to this host.

The first diagnostic binary was built during integration. `checkoutAtRun`
identifies the checkout when launched. Use the embedded binary hashes for
identity. Each JSON summary links by SHA-256 to a sibling `.json.gz` with
raw frame rows, interaction counts and render reports. The export omits VM
service logs.

### Repeat the experiment

Run from the repository root. Keep the window visible at a fixed size.
Use a new destination for each invocation. Replace the executable path for
another desktop host.

```bash
out="$(mktemp -d)"
app=pkg/liquid_ui/example/build/macos/Build/Products/Profile/liquid_ui_example.app/Contents/MacOS/liquid_ui_example
(cd pkg/liquid_ui/example && flutter build macos --profile \
  -t lib/range_profile_benchmark.dart --dart-define=LIQUID_PROFILE_DIAGNOSTICS=true)
python3 -B tool/range_profile.py "$app" "$out/matrix" --compare-boundary --seconds 4 --runs 1
(cd pkg/liquid_ui/example && flutter build macos --profile -t lib/range_profile_benchmark.dart)
python3 -B tool/range_profile.py "$app" "$out/moving" --modes moving
echo "$out"
```

Use `--controls 1` for the single-range control. The [runner](../tool/range_profile.py)
records each process separately and emits `evidence.json` and
`evidence.json.gz`. The [workload](../pkg/liquid_ui/example/lib/range_profile_benchmark.dart)
exits on invalid gestures or incomplete optical diagnostics.

### Rejected changes

Two smaller source textures reduced 259,072 pixels to 58,864 or 129,536.
Both changed a color channel by one level at DPR 2, x = 209.5 and press
0.45. Keep the full texture and the exact pixel requirement. To reproduce
the second failure, use a disposable checkout of `fb4b0cb`, pipe the
decompressed [half-height patch](../reference/results/beta-macos-2026-12-19/rejected-half-height.patch.gz)
to `git apply` there, then run `flutter test test/range_source_equivalence_test.dart`
from the example. The patch includes the test.

## Paired browser results

The December 19 comparison used main `5fa7eae`, preview `ac222b3` and
upstream `54339a3` in Chromium 151. Each theme used a 680 × 520 stage,
56 Select pairs and 25 custom tab pairs. The clock advanced in 16 ms
steps with dense sampling at each phase onset and a 128 ms interval
afterwards. The repeated React frames matched. These are the recorded
summary values. Temporary per-frame files from this first pass were lost
when the session resumed. Recreate the traces with the
[gallery driver](visual-audit.md#paired-motion-traces).

| Demo | Timing distance in ms, main → preview | Whole-stage mean RGB error, main → preview |
| --- | ---: | ---: |
| Select, light | 43.73 → 43.35 | 1.148 → 1.143 |
| Select, dark | 89.71 → 85.74 | 2.691 → 2.705 |
| Custom tabs, light | 128.78 → 130.28 | 2.590 → 2.568 |
| Custom tabs, dark | 111.93 → 113.30 | 2.462 → 2.447 |

Lower is better for each metric. Select moved closer in timing with
a small dark appearance regression. Tab appearance moved closer but timing
drifted further away. At 384 ms Flutter still showed a traveling lens and
hard-clipped digits while the source lens was already near its destination.
Compare two captured folders against the same reference pixels with
`node tool/compare_motion_revisions.mjs before/dark-motion after/dark-motion report.json`.
The [tool](../tool/compare_motion_revisions.mjs) checks clock, source,
viewport, phase and driver agreement and reports repeated reference drift.

## Billing tabs follow-up

On December 20 the original preview reproduced the earlier custom tab
scores in both themes. A quarter-em vertical mask on moving digits improved
appearance but increased timing distance on its own. The source also
responds to a 100 ms hold before selection. The second experiment added
that preview and restored the flat lens color gradually as the spring
closed. The native radio still determines selection. Cancellation clears
the preview. The mask adds a bounded layer only while digits roll.

| Metric | First preview | Fade alone | Integrated `c75ba78` |
| --- | ---: | ---: | ---: |
| Dark timing distance, ms | 113.30 | 122.97 | 25.50 |
| Light timing distance, ms | 130.28 | 140.07 | 30.51 |
| Dark RGB error | 2.447 | 2.368 | 1.526 |
| Light RGB error | 2.568 | 2.503 | 1.598 |

The [four reports](../reference/results/beta-tabs-2026-12-20/) contain
the build hashes, phases and per-frame differences. Read them with
`gzip -dc`. Each compares 25 pairs at the same cadence as above, using
the original preview's React pixels. All repeated React frames matched.
At 512 ms the selected label is readable again while the digits still roll.

| First preview | Integrated preview |
| --- | --- |
| ![First preview at 512 ms](../reference/results/beta-tabs-2026-12-20/baseline-dark-512.png) | ![Updated billing highlight at 512 ms](../reference/results/beta-tabs-2026-12-20/hold-dark-512.png) |

The measured reduction in timing distance is 4.3–4.4× on this interaction.
The result describes one scripted hold per theme. It cannot establish
frame speed or full parity. The preview still slides toward the held option
where the reference grows a separate lens. Next isolate that difference,
measure rapid reversals and check the mask cost on device. The focused
rerun passed 22 package tests and five gallery tests, including the
[100 ms hold and cancellation](../pkg/liquid_ui/example/test/tabs_custom_hold_test.dart).

## Resume and release

The [browser report](../reference/results/beta-tabs-2026-12-20/gallery-smoke.json)
records two attempts on the same final web bundle. The first passed desktop
but timed out on the narrow viewport waiting for the result count after
entering `range`. A fresh launch passed both sizes including theme changes,
search, native slider nodes, bundled Dart source and return navigation.
Recheck text input focus and filtering under load. The cause is unresolved.
The mobile viewport is emulated. The driver now identifies the live range
article by its source path instead of the short catalog tile caption.

1. Use the branch commands above and `bash tool/verify_all.sh` at the root.
   Local shader generation, analyzers, 309 package, 49 gallery, five clean
   consumer, 51 Node and 35 Python tests passed. The known notice and lock
   checks passed. Some package tests used shader fallback. Both gallery
   release builds succeeded. The Mac app has an ad hoc signature.
2. Run the pinned Flutter 3.50.0 / Dart 3.14.0 API check in CI. The two
   declarations were compared with local Dart 3.14.3 output, retaining the
   pinned snapshot header. Live Actions status remains unconfirmed. Check
   the [last documented runner issue](STATUS.md#earlier-light-and-dark-fidelity-work--december-2026).
3. Profile accepted drags on Windows and a physical phone. Separate the
   cost of track rasterization from the translucent frost layer and shadows.
   Test a procedural track sampled at refracted coordinates against the
   rejected crop fixture before considering replacement. Compare alternating
   launches with identical pixels and check peak bytes and offscreen release.
   Target a tenfold reduction in measured overruns only on hosts with a
   reproducible nonzero baseline.
4. Finish the matched gallery and physical device checks, including
   interrupted switch motion, digit edges, Select reopening, semantics,
   simultaneous drags, thermal behavior and the complete Linux run.
   Track [PRD gates](prd-gates.md) separately from the internal preview.
5. Keep `publish_to: none` while ownership, license terms, dependency
   notices, distribution identity and signing are unresolved. No public
   package, tag or release has been issued.
