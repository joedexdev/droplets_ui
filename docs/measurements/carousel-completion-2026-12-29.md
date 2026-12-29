# Carousel completion measurements · 2026-12-29

Scope: public `DropletCarousel` (`droplet_carousel.dart`), dedicated edge helper
(`droplet_carousel_edge.dart`), standalone asset `shaders/carousel_edge.frag`
(registered by root in `pkg/droplets_ui/pubspec.yaml`), and the pinned demos
`carousel_basic_demo.dart`, `carousel_vertical_demo.dart`,
`carousel_demo_support.dart`.

Reference (read-only): private `build/fidelity-02/upstream` at pin
`64e81488d06060c6e5d3a4625a25d8fcf31afc0b`:
`src/components/liquid-glass/glass-carousel.tsx`, UI SDK core
`carousel-autoplay.js`, `carousel-motion.js`; demos `glass-carousel-basic.tsx`,
`glass-carousel-vertical.tsx`; prior measurements
`reference/results/fidelity-follow-up-2026-12-28/carousel-2026-12-28.md` and
`build/fidelity-03/after/{light-survey,dark-survey,light-motion}`.

## Implemented source gaps

- **`CAROUSEL.bend` optics** — `carousel_edge.frag` implements the source
  `BEND_FRAGMENT` equations: exponential `fall(d, l)` using `uDepth`/`uMeet`,
  `push` with `bow` stronger along the middle line, `swell` across the other
  axis, colour split (`red` at `s + push * split`, `blue` at `s - push * split`,
  green from the point), and the source handover
  `m = clamp((min(left,right) - uDepth) / max(uMeet - uDepth, 1))` with
  `c *= (1 - m) / max(1 - c.a * m, 1e-4)`. `uTurn` rotates all sums for the
  vertical carousel. Defaults equal `CAROUSEL.bend`:
  `push 2, reach 2, swell 0.095, swellReach 0.89, bow 0.31, depth 3.15, split 1.255`;
  `meet 0.4` equals the source `MEET`. Geometry mirrors source `paint`:
  `full = max(1, reach * depth * length)`, `room = floor((along - length) / 2)`,
  `thick = min(round(full), room)`, glass only at `thick >= 8`, `bent = round(glass * (1 - meet))`.
- **Real optical sampling, no fake bend, no 8 backdrop passes** — the row is
  painted normally inside one `RepaintBoundary`. On load, layout/size change,
  itemCount/controller/config change, and scroll end, one `toImageSync` snapshot
  (capped at DPR 2 like the source `ratio = min(2, devicePixelRatio)`) is cached.
  One `CustomPainter` binds that cached image once and draws only the two end
  bands (each `glass` deep) through the shader; a cheap `ShaderMask` (`dstIn`,
  six-stop gradient) applies the source slide handover mask only while the glass
  is drawn. No `BackdropFilter`, no per-frame widget capture. During a drag the
  cached picture is translated by the live scroll delta (`uShift`) and recaptured
  once at rest.
- **Programmatic glide** — default page/control transitions now use
  `DropletCarouselGlide`: critically damped `omega = 5` (`CAROUSEL.glide`) with
  analytic `1 - (1 + w t) e^(-w t)`, evaluated over 2300 ms. Derived for the
  324 px demo step: residual `0.041 px` and speed `0.19 px/s` at 2300 ms, below
  the source rest threshold (`< 0.05 px` and `< 1 px/s`); `Curve.transform(1)`
  supplies the final `<= 0.05 px` snap. Explicit `duration`/`curve` overrides
  remain available. Drag release stays on PageView's own spring, matching the
  source split.
- **Exact autoplay pause/resume/cancel** — `DropletCarousel` now mirrors UI SDK
  `createAutoplay`: pausing (pointer, focus, covered route, disabled
  `TickerMode`, reduced motion, app lifecycle not resumed, navigation) preserves
  the unspent interval; resuming continues from there; a page change or turning
  autoplay on restarts a full interval; rotation always wraps where enabled;
  disposal cancels both timers. Elapsed pause time is measured from a 16 ms
  interval clock (sub-frame accuracy), with a one-shot timer firing exactly on
  the interval so widget-test clocks land on it.
- **Controls source shadows** — `carousel_demo_support.dart` draws the source
  `shadow-sm` exterior (light `0x1A000000`, dark `0x40000000`, 2 px down, 3.4 σ)
  in a foreground pass clipped to the outside of each disc and of the dot pill,
  so it never enters the live `DropletSurface` backdrop (the residual noted on
  2026-12-28). The pill and every control now carry it, with no extra backdrop.
- **Pinned demos** — both demos pass `bend: DropletCarouselBend.standard` and
  `slideGap: 16` (the source passes `bend` without `fade`), and use
  `DropletCarouselGlide` for dot/neighbour/keyboard programmatic selection.

## Derived vs measured

Derived only (source equations, checked by permanent unit tests):
- `DropletCarouselEdgeGeometry` for horizontal 680 px window / 308 px slide /
  16 px gap: `full 1940.4`, `room 186`, `glass 186`, `bent 112`, `meet 186`,
  `push 35.55 px`, `reach 35.55 px`, `swellReach 15.82 px`, `depth 112`.
- Vertical 264×512 frame / 307.2 px slide: `full 1935.36`, `room 102`,
  `glass 102`, `bent 61`, `meet 102`.
- Narrow 320 px window: `room 6 < 8`, so no glass and no mask (fallback).
- Glide points at `t = 0, .05, .1, .2, .35, .5, .75, .99` match the analytic
  spring to `1e-12`; 324 px rest residual/speed above.
- Falloff is `1` at the edge and `0` at/beyond depth; push is positive at the
  left end, negative at the right, zero at the middle; centre-line push is
  `(1 + bow)` times edge-line push; split offsets are `±push * 1.255`.

Measured in this pass (Flutter 3.50.4 widget tests, `flutter test`):
- Core `test/droplet_carousel_test.dart` + `test/carousel_mouse_test.dart`:
  31 passed.
- New `test/droplet_carousel_edge_test.dart`: 7 passed (glide, geometry,
  fallback, fall/bow/split, defaults, active mask with zero `BackdropFilter` and
  stable idle frames, autoplay pause preserving 600 ms of a 1 s interval).
- Example `test/carousel_fidelity_test.dart` + `test/carousel_gallery_test.dart`:
  8 passed. These load and compile the registered
  `packages/droplets_ui/shaders/carousel_edge.frag` through the Flutter engine
  and assert the active `ShaderMask`, no `BackdropFilter`, one exterior shadow
  wrapper on the pill, `4` wrappers on vertical controls / `2` on basic, plus
  geometry, dot morph, hover/lifecycle pause, keyboard wrap and reduced motion.
- `dart format` and `flutter analyze` on all touched library, example and test
  files: no issues.

Not measured in this pass (explicit):
- No device/Android adb, native GPU or Wasm wall-clock timings, frame budget or
  rebuild counts; root owns device/browser measurement. No speedup is claimed.
  (The design adds zero backdrop passes and no per-frame captures; costs are one
  settled snapshot + one mask composite + two band draws.)
- No post-change static pixel pairs or optical shader pixel fixture were
  captured here (no browser/device capture allowed in this scope); the prior
  static scores remain basic `3.261` / vertical `1.269` MAE vs reference from
  `carousel-2026-12-28.md`, not re-baselined. Dark-mode captures were not
  re-measured.

## Actual residuals

- **Loop-boundary motion** — PageView has finite pages; a distant selection or
  loop wrap (`|target - index| > 1`, e.g. 6 → 0) still jumps as one selection
  rather than rotating seamlessly through virtual pages like UI SDK. Autoplay
  and adjacent steps glide.
- **Glide endpoint** — the 2300 ms curve tracks omega 5 analytically and clamps
  at 1; a ≤0.04 px snap on a 324 px step replaces the source's final rest-frame
  snap at 0.05 px. Drag release keeps PageView's spring, not omega 5.
- **Cached source freshness** — the snapshot recaptures on load, size/layout,
  itemCount/controller/bend/gap changes and scroll end; arbitrary in-slide
  content mutations while idle (e.g. a video frame, hover state, late image)
  are not observed. During an active drag the cached snapshot is shifted by
  scroll delta, not re-pictured per frame; slide scale/dim changes mid-drag are
  approximated until the settle capture.
- **Fade/blur ends** — source `fade` (4-layer progressive backdrop blur, off in
  both pinned demos) is not ported; the demos pass `bend` only, matching the
  source's pinned plain-clip configuration.
- **Shadow probe** — exterior pill/disc shadow presence and geometry are tested
  structurally; its exact pixel delta at `(380, 472)` was not re-captured here.


## Independent review fixes (2026-12-29, second pass)

Addressed `docs/reviews/carousel-lens-independent-2026-12-29.md` findings in
Carousel-owned files:

- **H1** — `_edgeMask` trailing stop `[1 - bent]` is now transparent
  (`0x00000000`), matching the source symmetric mask. `carouselEdgeMaskStops`
  and colors are exported for tests; pixel symmetry/translucency test renders
  the real shader with a half-transparent source and checks mirrored ends,
  soft handover alpha (`edge > hand > 0`) and zero alpha in the middle.
- **H2** — `paintCarouselExteriorShadow` now uses one path with
  `MaskFilter.blur(BlurStyle.outer, 3.4)` and no `Path.combine`, no clip, no
  offset leak. A pixel fixture paints solid green inside the shape and black
  shadow over it: interior stays exactly `[0,255,0,255]`, exterior below is
  shaded. Pill/step/play controls all use this path.
- **H3** — Horizontal shift now honors RTL (`carouselEdgeShift`, tested ±);
  when `|shift|` exceeds the computed glass bleed (push*bow + swell) the edge
  falls back to the live unmasked slides instead of shifting a viewport-only
  snapshot into transparent holes. Glass/mask return after the settle capture;
  no per-frame captures. Widget test drags beyond the bleed and checks mask
  disappears, returns at settle, and no `BackdropFilter` exists.
- **M1** — Cache validity now includes viewport size, logical slide length,
  DPR/ratio, brightness (platform + `DropletTheme`), material/button material,
  text scaler, directionality, and controller identity; dependency changes and
  controller/axis/bend/gap/count updates clear the cache and recapture once.
  Old images retire post-frame; `toImageSync` checks attached/needs-paint and
  enforces a 1,000,000-pixel / 4096-px budget (scaling ratio down or falling
  back to live slides). Tests verify one capture at idle, zero captures over
  idle frames, recapture on cross-axis resize and brightness change.
- **M4** — Removed the 16 ms periodic timer. Autoplay now stores `Stopwatch`
  elapsed time on pause (`_autoplayRemaining = armed - elapsed`); only the
  single one-shot expiry timer exists. Test pauses 300 ms into a 1200 ms
  interval with real elapsed time, holds 3 s, resumes, confirms no advance at
  500 ms and advance by 1000 ms (a full reset would still be waiting).
- **M5** — Page state, `onPageChanged`, and a full interval now start at
  programmatic selection time (tick/dot/control), not at the 50% crossing; the
  autoplay timer runs during the 2.3 s glide, so dwell between advances is the
  configured interval (matching UI SDK createAutoplay), and the demo progress
  bar resets at selection. If `interval < glide` the tick during an unfinished
  glide is skipped and re-armed. `loop: false` explicitly stops at the last
  page (both buttons and autoplay); `loop: true` wraps. Comments/docs now match.
  PageView's own halfway callback is deduplicated against the selection notice.

Updated tests (`flutter test`, Flutter 3.50.4):
- `pkg/droplets_ui/test/droplet_carousel_test.dart` +
  `droplet_carousel_edge_test.dart` + `carousel_mouse_test.dart`: **41 passed**
  (edge file now 10 tests, adding shader pixel symmetry/translucency, mask/RTL
  unit, cache invalidation + scroll fallback, Stopwatch pause).
- `pkg/droplets_ui/example/test/carousel_fidelity_test.dart` +
  `carousel_gallery_test.dart` + new `carousel_shadow_test.dart`: **9 passed**
  (new real pixel fixture for H2 exterior shadow non-leakage).

Still not captured here: post-fix `fidelity-05` light/dark browser scores,
phone-native/Wasm timings (root owns them). No new speedup claim; the design
remains one settled snapshot, one `ShaderMask`, two band draws, zero backdrop
passes and zero per-frame captures. Residuals from the earlier list remain
(distant loop jump, idle in-slide mutation staleness, no source fade/blur,
mid-drag scale/dim approximation; hover pause on the demo still resumes its
progress fraction while re-passing autoplay true because only bool autoplay is
exposed).
