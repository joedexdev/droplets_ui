# Gallery visual audit · 2026-12-12

Compared the [pinned React demos](https://github.com/bilalgursen/liquid-glass/tree/54339a38f2c8df4fd52243ece1e813cc4eeeaa86/src/docs/demos)
against Flutter at `9c5f89c` and during this revision. **The largest visible
improvements were in composition, color and typography.** Held glass,
shadows, moving text and page transitions still need work.

## Android and simultaneous touches · 2026-12-13

The M2007J22G on Android 15 passed eight native tests covering ordinary
pulls, simultaneous joining, source tracking, focus and independent input.
The fixed viewport uses DPR 1 to keep the geometry comparable. The three
rows show a connected triple, two pairs and two pairs with an untouched
middle button. Tints and press lights retain independent origins.

![Three, four and five native buttons under two simultaneous touches](audit/android-multitouch.png)

The group now walks connected neighbors and draws separate components.
Its optical scale uses resting height, preserving bevel depth during a
stretch. The clear program uses the existing reflection model, and opaque
neighbor registration follows the moving surface. A native pixel test
checks that reflected source colors reach the new position while the
input rectangle stays fixed. Page movement during a pull and arbitrary
rotated layouts remain outside this verification.

The [profile reports](../reference/results/android-2026-12-13/summary.json)
use the full 1080 × 2340 display at DPR 2.75 and 60 Hz. Each fresh launch
has five seconds of warmup and thirty seconds of measurement, with four
moving frosted surfaces over scrolling content.

| Trial | Build p95 | Raster p95 | Total p95 | Recorded frames above 16.67 ms |
| --- | ---: | ---: | ---: | ---: |
| 1 | 1.852 ms | 3.668 ms | 7.564 ms | 0 / 1,818 |
| 2 | 1.924 ms | 3.964 ms | 7.877 ms | 0 / 1,818 |
| 3 | 1.908 ms | 3.751 ms | 7.810 ms | 0 / 1,818 |

Peak process RSS ranged from 297 to 307 MB. Android reported thermal
status zero throughout. FrameTiming includes pipeline overhead and does
not measure hardware GPU time or every presentation deadline. This
workload excludes fused buttons. The raw reports and source diff are
retained beside the summary. The runner's zero-size warmup window was
rejected before measurement and corrected by waiting for window metrics.
The older desktop-sized workload was also excluded. Interrupted host
builds and local checks were repeated in a retained terminal.

## Hold and drag after `c4eb778`

The old preview painted each capsule separately. The press flash followed
the pointer off the button. The [moving pair](liquid-group-merge.md#dragging-neighboring-buttons)
now uses one optical field. The held light stays at the press origin and
the shadow blends into the resting neighbor. The dark preview uses a black
20% tint. All four icons in the pull and playback demos use the pinned
Hugeicons outlines.

React is on the left and Flutter on the right. Each theme shows four holds
at 512, 1,728, 2,944 and 4,224 ms. The center moves left and right, then
Add and Record each move inward.

![Four pull directions in light and dark themes](audit/pull.png)

| 680 × 520, DPR 1 | Pairs | Timing distance | Motion error |
| --- | ---: | ---: | ---: |
| Earlier light | 45 | 179.31 ms | 0.646 |
| Revised light | 45 | 76.60 ms | 0.324 |
| Revised dark | 45 | 27.54 ms | 0.226 |

Each gesture has 128 ms pressed, 384 ms pulled and 704 ms returning.
The [metrics](#paired-motion-traces) cover the whole trace sampled every
128 ms and at input boundaries. Flutter's rim and ruler are sharper,
and the reflection at the colored end is weaker. These web captures
precede the narrow preview padding change. The Linux test then verified
the merged geometry at 300 px, where the preview now has extra sampling
room behind the ruler. Use `TRACE_MS=16` to inspect first contact.

## Frame-by-frame review after `631ad9f`

The original popup responds differently to the keyboard and pointer.
Escape removes it immediately. Pointer dismissal lets the glass return.
The first capture showed Flutter still shrinking after Escape. The shared
popup now observes input before the native action consumes it and leaves
focus, selection and dismissal with the native control.

The menu and morph paths use a common Dart [motion model](../pkg/liquid_ui/lib/src/physics/liquid_popup_motion.dart).
The menu grows along the placement axis. Morph starts with a small recoil,
waits 100 ms to expand, then lets the drop spring start at 200 ms.
The text scales to fit the rounded body, and blur stops below two physical
pixels. Stretch keeps its separate recorded history for interrupted returns.

I compared the five positions and velocities to the pinned `engine.ts`
spring and the grow and morph branches of `glass-popup.tsx` at 60, 90 and
120 Hz. The input was 350 ms open, 100 ms closing, 1.2 s reopening and
450 ms closing, rounding each duration to a whole number of ticks. Across
1,134 steps the maximum absolute error was below 1e-13. That measures the
integrator under identical input. It excludes native layout, route lifetime,
display timing and rendering. The [regression tests](../pkg/liquid_ui/test/liquid_popup_motion_test.dart)
keep selected upstream samples, including the third frame after reversal.

The message toolbar expands the word, its gap and both side paddings on the
same 320 ms curve. The 16 ms capture shows the word arriving gradually and
retreating on pointer exit. The initial active Select option is separate
from committing a choice. Other changes align the payment button's resting
and pending widths, the rename dialog spacing and the popup typography.

Each row below contains two pairs. Each pair shows **React on the left**
and **Flutter on the right**. From top to bottom the pairs show Snooze
at 96, 160, 320 and 576 ms, Dropdown at 192, 320, 960 and 1,024 ms,
Popover at 256 and 320 ms, and Menu at 256 and 448 ms. The pointer left
Snooze at 480 ms. Escape was pressed after the 960 ms dropdown frame.

![Timed pairs showing label reveal, dismissal and two popup shapes](audit/paired-frames.png)

The following are measured distances over the **full gesture**. Lower is
closer. Timing is a difference in the distribution of image changes over
time. It is sensitive to the amount of movement in each phase, so a score
of 46 ms does not imply a uniform 46 ms delay. The signed motion error is
sensitive to small displacements of moving edges. See [paired motion
traces](#paired-motion-traces) for definitions.

| Light demo | Interval | Paired frames | Timing distance | Motion error |
| --- | ---: | ---: | ---: | ---: |
| Snooze hover and leave | 16 ms | 61 | 14.30 ms | 0.762 |
| Dropdown and Escape | 64 ms | 26 | 5.59 ms | 0.545 |
| Menu and Escape | 64 ms | 26 | 25.94 ms | 0.476 |
| Popover and Escape | 64 ms | 26 | 4.37 ms | 0.512 |
| Select, choose Express, reopen and Escape | 64 ms | 51 | 45.92 ms | 0.472 |

Select showed Express on the trigger and the second row gained its highlight
with the text on reopen. The neck, shadow and row stagger still differ.
Flutter's Snooze rim is darker, the menu is slightly narrower, and Material
icons and font weights are distinguishable. Opening frames still show less
light around the Flutter trigger. These captures cover the 680 × 520 web
stage at device pixel ratio 1. They cannot establish phone GPU performance.

### Dialog, slider and payment follow-up

Two more traces sampled Rename and Brightness every 80 ms. The additional
35 pairs cover opening, Escape, a slider drag from 40 to 72 and release.
The native dialog route previously took 600 ms to reverse because the
framework only forwarded the entrance duration. The exit now takes 150 ms,
and the scrim reaches its full dim level by 200 ms. Both dialogs were gone
160 ms after Escape. Their intermediate scrim brightness and shadows still
differ. Both sliders reported 72 and the held lens covered the track edge.
Flutter's lens is darker. The full-gesture timing distances were 89.98 ms
and 10.79 ms respectively.

The Pay now strip showed contraction and a wave centered on the button.
The Flutter press stays darker and its success pulse has a deeper green.
The local preview measures the button before contraction, lets the page
bend behind it and excludes only the actual trigger from the palette
comparison. The page host cancels the visual turn when a kept action resets
or the viewport changes. The caller still waits for the underlying work,
which prevents a duplicate request and a permanently pending action.

Native checks now distinguish keyboard opening from pointer recoil and
verify that a group retains its explicit optical material. The native
group transfer matched the independently rendered textured lens on all
619 discriminating samples, with zero mean difference across the measured
rim region. This compares two Flutter draws against the same scene.
The Move to submenu originally extended beyond the captured grid, so the
optical layer could not sample its backdrop. Positioning it alongside the
lower parent rows kept the card inside the scene. The native gallery test
now opens the submenu and selects a folder. A separate nested menu fixture
matched all 2,720 discriminating radial samples.

The dialog fixture supplies a scene above the navigator for its radial pixel checks.
The production gallery can fall back to the dimmed backdrop when no
such scene exists. The XL confirmation check inspects zero reflection on
the cached resting lens and compares its held reflection with a separate
render of the same source.

## Interaction review after `f00c564`

The columns show **pinned React**, **earlier Flutter** and **revised Flutter**.
The rows show Select reopening with Express selected, the stretch dropdown,
dark search after typing `a`, and the rename dialog. The middle column
includes the dropdown overlap found during this pass. The previous dialog
frame was captured during entry. These are individual samples at comparable
interaction states, with different frame timings.

![Select, stretch dropdown, search and dialog comparison](audit/interaction.png)

These samples show mean absolute RGB channel error against the pinned
reference on a 680 × 520 stage. Lower values indicate closer colors and
placement in these frames. The table excludes transitions where different
animation phases would dominate the comparison.

| Open state | Earlier Flutter | Revised Flutter |
| --- | ---: | ---: |
| Dark search with `a` | 9.28 | 3.65 |
| Basic dropdown | 2.14 | 1.32 |
| Menu | 3.02 | 1.74 |
| Popover | 4.24 | 3.68 |

**React on the left, Flutter on the right.** The crops show Snooze hover,
a slider drag, the payment strike and the wave. The action stays centered
as the grid bends. The two clocks reach different points in the hover
and checkmark animations. The Flutter success pulse is wider and the
background text blurs more strongly in this sample.

![Hover, drag, payment strike and success wave](audit/interaction-motion.png)

| Interaction | What changed | What still differs |
| --- | --- | --- |
| Select | The native trigger stays visible during stretch. Selected and hovered backgrounds follow each row’s reveal. Reopening keeps the chosen value and uses the same chevron. | The glass neck and row stagger reach their targets at different times. |
| Message toolbar | The label uses the same progress for clipping, width and opacity. The reflective fallback reads the current layout instead of animating toward an already moving width. | Snooze is narrower when fully expanded. |
| Dropdown, menu and popover | Shared panel motion clips text to the moving shape and limits unequal glyph scaling. Native focus and hit targets stay in place. The fallback animates the surface and contents together. | Shadow falloff, icon shapes and spring timing still vary. |
| Stretch dropdown | The local navigator has 464 logical pixels of height so a centered trigger and the full menu fit. When placement overlaps the trigger, the component grows one panel without a hole through its rows. | The pinned HTML stage is 384 pixels tall and allows its popup to overflow. |
| Layered search | The input stays put. Icons inherit the foreground color, metadata is aligned to the trailing edge, and the row layout uses the animated panel width. | Flutter’s 48-pixel rows place the third result a little lower. |
| Dialog | The standard examples use the app navigator so the modal barrier covers the viewport. Inline Share remains local. The rename dialog uses the available width up to 448 pixels. Closing starts from the visible scale and opacity. | The reference has more vertical space before the action row. |
| Pay now | Both page snapshots omit the kept action. During Gather and Sweep the opening around the live control follows its current bounds. The completion announcement stays out of layout so the centered preview no longer shifts up during the wave. | The timing and tint of the wave still need device checks. |
| Slider and range | The focus outline paints behind the track and thumbs. Native keyboard focus remains visible and touch follows the platform highlight policy. | Held lens lighting still differs. |

The [package checks](../pkg/liquid_ui/test/liquid_interaction_frames_test.dart)
exercise intermediate frames, focus, reversals and capture pixels.
The [gallery checks](../pkg/liquid_ui/example/test/gallery_interaction_frames_test.dart)
cover repeat selection, payment alignment, typed dark search and full-screen dismissal.
The comparison uses release web builds. The fallback handoff was also tested
in widgets and the final popup builds were recaptured. Widget tests can use fallback rendering
when the shader assets are unavailable.

## Resting appearance

Left to right, the columns show **React**, **Flutter before** and **Flutter
after**. Each tile is a centered 500 × 240 crop at the original scale. Rows
show switch colors, brightness, Deploy, tinted buttons, distance tabs and
compact confirmation. The old switch counter falls partly outside the crop.

![Six rows of reference, baseline and revised demo renders](audit/rest.png)

The table reports mean absolute RGB channel differences from React on the
full 680 × 520 light stage. Lower is closer on these particular frames. The
shared neutral background can hide large local errors. A shift by one pixel
also affects the result. Treat these as diagnostics for individual demos.

| Demo | Before (0–255) | Revised sample (0–255) |
| --- | ---: | ---: |
| Switch colors | 3.305 | 0.144 |
| Checkbox | 1.359 | 0.727 |
| Brightness slider | 2.026 | 0.621 |
| Deploy | 6.471 | 1.316 |
| Tinted buttons | 14.834 | 1.851 |
| Tabs with icons | 3.839 | 0.787 |
| Basic tabs | 3.273 | 2.430 |
| Basic Sweep | 17.141 | 2.753 |
| Basic menu | 0.085 | 0.096 |
| Inline dialog trigger | 2.573 | 2.573 |

The pull demo and toast types initially moved further from the reference.
Ruler button styles and toast spacing were adjusted again after those
captures. Their final scores remain unverified. Animated stripes, clock
labels, shimmer and startup motion make a single frame especially unreliable.

## Motion and effects

**React on the left, Flutter on the right.** The first three rows show a held
switch, slider drag and partial confirmation. The last shows Deploy after
release. Each crop is 440 × 160. Compare the right edge of the switch, the
shadow under the slider, the refracted letters inside the confirmation thumb
and the brightness of the pending action.

![Two columns of held controls and pending action](audit/gesture.png)

The same pointer coordinates were used on both sides. Samples included
switch, checkbox, slider, compact confirmation, clear button, Deploy, basic
tabs, search, accordion, toast and Sweep. The driver waits 260 ms while held
and requests images at 120 and 750 ms after release, with two later Deploy
samples. Some screenshots took several seconds. Filenames denote **target**
times. A screenshot may skip a whole transition. The log includes actual
request and completion offsets. No frame rate or exact spring timing can be
inferred from these samples.

## Coverage and follow-up

All 54 distinct upstream demo files had a desktop light baseline pair.
Forty demos had additional light renders during development. The comparison
isolates each demo on a common stage, with the docs theme and optical host.
It excludes surrounding site navigation, documentation text, repeated
placements and Flutter-only additions such as the dual-thumb slider.
Tall examples show the initial viewport. The previous interaction suite
covers other behaviors independently.

| Family | Findings and remaining checks |
| --- | --- |
| Switch, checkbox, slider | Shared palette and labels, corrected order and slider width. Retained native hit targets and accessible state. Checkbox rows are still wider apart. Held lenses are darker, with weaker shadows. |
| Buttons and groups | Tinted sizes and labels now match the reference choices. Clear Play was already close. Check unbacked link, props, scrim, pull and group reflections on detailed backgrounds. |
| Action | Blue Deploy, white spinner and separate reset row. Expanding the live region removed the captured blue rim from sampled Gather frames. Droplet separation, pending cyan glow, success timing and the failure/reset demo still differ. |
| Tabs | Corrected hierarchy and track colors. The distance value uses a Flutter slide and fade. Reference digits roll individually. Billing geometry still differs. |
| Confirmation | The default resting lens can now sample its cached track. Check dark tint, label refraction, shimmer, first drag, release and the timestamped mirror separately. |
| Accordion | Aligned grid and header padding and removed the dark pressed overlay. The expanded close affordance is on the left in Flutter and upper right in React. |
| Badges, cards and date reel | Compare badge controls, moving marquees, card patterns and projected reel positions with frozen time. Rest frames cannot resolve neighbor reflections in motion. |
| Dialog, dropdown, menu, popover and select | Trigger typography and material improved in several variants. Inline Share is too transparent. Check submenu edges, stacked scrims and close transitions at narrow widths. |
| Input and search | Resting search is centered. The typed results now open beneath the centered input. Check field shadow, suggestion location and rejection motion. |
| Toast and Sweep | The payment stage is closer at rest. The basic payment uses the page host when mounted. Check the host-free fallback, option controls, toast offsets and stacked dismissal. |

Dark spot checks covered checkbox, Deploy, tinted buttons, search, compact
confirmation, billing tabs, brightness and switch. The confirmation thumb
looked white beside the reference's blue tint. Search looked lighter and
billing tabs shorter. Repeat with a controlled idle phase.

1. Capture both implementations at the same animation progress with identical
   data, including opening, cancellation, failure and reversal. Inspect small
   crops over a patterned background before changing shader constants.
2. Repeat the comparison in the actual gallery at narrow and wide widths,
   both themes, higher device pixel ratios and reduced motion. Include focus,
   keyboard and touch interaction.
3. Profile the same gestures on the same hardware with equivalent optics,
   recording build and raster percentiles, missed frame budgets, memory and
   capture work. The [slider scheduling regression](performance.md) measures
   avoided work on rebuild. A speed advantage over React remains unproven.

## Reproduce

[compare_gallery.mjs](../tool/compare_gallery.mjs) was built independently
of the catalog recipes and golden images. It exports the manifest commit
from the local Git clone in `.research/original`, installs locked upstream
dependencies in a fresh directory and builds both demos. It uses the bundled
fonts, a temporary Flutter entry point, loopback servers and headless
Chromium with WebGL and software rendering allowed. The original checkout
is left untouched. The baseline was rendered with the same setup while
developing this script.

Run from the repo root with the example's Flutter dependencies resolved.
This run used Flutter 3.50.3, Node 26, pnpm 10.31 and Playwright 1.62.1.
Use a new output path after changing either app. If needed, set `PNPM` to
the pnpm executable and `CHROMIUM` to the browser executable.

```bash
work=$(mktemp -d)
npm install --prefix "$work" playwright@1.62.1 pngjs@7
export NODE_PATH="$work/node_modules" CHROMIUM=/usr/bin/chromium
(cd pkg/liquid_ui/example && flutter pub get)
MOTION=1 node tool/compare_gallery.mjs "$work/run" '.' light
REUSE_BUILDS=1 node tool/compare_gallery.mjs "$work/run" 'switch|slider' dark
```

To inspect specific states, use the same builds with the stepped browser clock.
The driver covers select, button group, both action dropdowns, menu, popover,
search, rename, alert, stack, basic payment and brightness slider. Other demos
still produce a resting pair. CSS compositor animation, async completion
and GPU rendering can progress independently of the JavaScript clock.

```bash
REUSE_BUILDS=1 STATES=1 DIFF=1 node tool/compare_gallery.mjs "$work/run" \
  'select-basic|button-group-basic|dropdown-menu-(basic|stretch)|glass-menu-basic|popover-basic|dialog-basic|sweep-basic|^range-slider$' light
REUSE_BUILDS=1 STATES=1 DIFF=1 node tool/compare_gallery.mjs "$work/run" 'search-basic' dark
```

`DIFF=1` requires ImageMagick 7. It writes `differences.json` in the theme
directory, ranked by the largest mean absolute RGB error in a 40 × 40 tile.
`x` and `y` locate its top left in the 680 × 520 frame. For example, the
dark `a` query scored 3.65 across the stage, but 38.44 in the tile at
(160, 440) where the last result sits lower. Set `MAX_TILE_ERROR` to a
number from 0 to 255 to fail a run above an agreed tolerance. Calibrate
that limit per stable state and renderer. The report and sheet include only
the current invocation, so old files cannot pass as fresh comparisons.

Open `$work/run/light/index.html` or `$work/run/dark/index.html`. Files
ending in `-r.png` come from React and `-f.png` from Flutter. Reused builds
retain earlier samples. Check that both sides reached the intended state.
For a single pair, ImageMagick computes the table metric with

```bash
cd "$work/run/light"
magick switch-colors-r.png switch-colors-f.png -compose difference -composite \
  -format '%[fx:mean*255]' info:
```

### Paired motion traces

Use the same builds with `pngjs` installed alongside Playwright. Choose only
demos with a gesture or state recipe. The following commands produce
independent reports. Save each report before reusing the same theme folder.

```bash
REUSE_BUILDS=1 TRACE_MS=128 node tool/compare_gallery.mjs "$work/run" '^glass-button-pull$' light
REUSE_BUILDS=1 TRACE_MS=128 node tool/compare_gallery.mjs "$work/run" '^glass-button-pull$' dark
REUSE_BUILDS=1 TRACE_MS=16 node tool/compare_gallery.mjs "$work/run" 'button-group-basic' light
REUSE_BUILDS=1 TRACE_MS=64 node tool/compare_gallery.mjs "$work/run" \
  'glass-(dropdown-menu-basic|menu-basic|popover-basic|select-basic)$' light
REUSE_BUILDS=1 TRACE_MS=32 TRACE_CLOSE=pointer node tool/compare_gallery.mjs "$work/run" 'popover-basic' light
```

Open `light-motion/play.html` for side-by-side playback. Scrub with the
slider or arrow keys to examine individual frames. The left side is React.
`index.html` lists all pairs and `motion.json` records measurements.
`TRACE_MS` must be a positive multiple of 16. Increasing it reduces the
number of PNGs while the controlled clock still advances in steps of at
most 16 ms. Input boundaries are always included. Use `TRACE_END` in ms to
stop early. The default close uses Escape. `TRACE_CLOSE=pointer` clicks
outside the popup. The driver pauses Chromium's animation timeline and
seeks running document animations along with each clock advance.
Per-renderer JSON records the phase and CSS transition times.

The [comparison](../tool/gallery_motion.mjs) checks dimensions, timestamps,
phase, frame IDs and movement. It sums absolute RGB changes between adjacent
frames for each renderer. **timingMs** is the area between the two cumulative
movement curves after normalizing each to one. Moving the same change 16 ms
later scores 16 ms. **motionError** divides the absolute difference between
signed changes by the total absolute change in both sequences. Zero means
identical RGB changes. One includes motion at entirely different pixels
or times. A constant color offset cancels, so use `DIFF=1` alongside traces
to check appearance. Either metric can be affected by a moving background,
font or shader difference. A small timing score does not prove that the
intended element moved.

`MAX_TIMING_MS` and `MAX_MOTION_ERROR` (0 to 1) make excess error fail the
run. Calibrate limits per demo, theme and sample interval. The metrics
are descriptive by default. The synthetic tests exercise missing pairs,
static color offsets, stationary renders, late motion and reversed motion.
Playwright's clock cannot synchronize asynchronous raster uploads, timer
completion in every runtime or actual GPU presentation.
