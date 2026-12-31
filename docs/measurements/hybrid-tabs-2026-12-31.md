# Hybrid tab motion and rendering cost · 2026-12-31

The development build uses public commit `bce7be7016c60fc70cae21c9db9c9e3e15de78df`. The baseline is the published dev.4 source `a349de3ccecdde391539bca720d0effaf9199938`. The React reference is `64e81488d06060c6e5d3a4625a25d8fcf31afc0b`. The [measurement files](../../reference/results/tabs-2026-12-31/) include artifact hashes, observations and sample counts.

## What changed

Basic and Vertical Tabs now retain one transparent image of the real labels. The clear pill composites the label ink, refracted track, two distance-field shadows and landing light in a single bounded draw. The highlight and lens have separate repaint signals. Geometry ticks avoid widget builds and source recapture. A track color or radius update changes uniforms. New ink still invalidates the image.

The fast path applies to a clear pill on an externally painted track with zero inset and opaque track and page colors. Custom optics, rounded rectangles and inset tracks keep the general renderer. Accessibility settings and failed shader preparation retain a flat selection. The local track and page colors approximate the scene. Full surroundings reflected in the rim, pointer-directed light and exact mip sampling remain open.

Checkbox examples match the reference’s 38 and 42 logical pixel row pitch. The rows split taps at the visible midpoints and expand for wrapped or larger text. Tapping the caption selects the same checkbox. The example links in the generated documentation now include supporting Dart imports.

## Visual comparison

Both revisions use the **same original reference frames** for scoring. Chrome 159 captured CanvasKit at 680 × 520, DPR 1, after 2,720 ms of controlled warmup. Vertical Tabs has 16 frames and Basic Tabs has 25 per theme. Each pair has matching timestamps and input phases. Motion error compares the distribution of visual changes over space and time. Timing error measures the difference in the timing of visual changes, in milliseconds. Lower values are better.

| Demo | Theme | Motion error, dev.4 → update | Timing error (ms) | Mean RGB error across frames |
|---|---|---:|---:|---:|
| Basic | light | 0.4380 → 0.4251 | 22.38 → 13.30 | 0.726 → 0.699 |
| Vertical | light | 0.6609 → 0.1890 | 39.24 → 2.45 | 0.624 → 0.449 |
| Basic | dark | 0.4505 → 0.4452 | 28.11 → 23.37 | 0.853 → 0.823 |
| Vertical | dark | 0.7616 → 0.1734 | 173.80 → 9.58 | 0.893 → 0.512 |

All four traces responded. The repeat React run changed 15 of 25 light Basic frames, with mean RGB drift 0.0158. Its smaller gain warrants caution. The other three reference traces repeated exactly. Static reference PNGs matched byte for byte. The capture harness verified WebGL2 and a ready Flutter canvas. It cannot attest shader selection from the canvas alone.

| Resting demo | Theme | Bounding-box MAE, dev.4 → update | Subject MAE, dev.4 → update |
|---|---|---:|---:|
| glass-tabs-basic | light | 3.254 → 3.249 | 35.872 → 35.872 |
| glass-tabs-vertical | light | 2.142 → 2.145 | 33.824 → 33.824 |
| checkbox | light | 9.870 → 2.006 | 73.003 → 16.915 |
| checkbox-colors | light | 14.851 → 2.150 | 71.008 → 11.032 |
| checkbox | dark | 11.887 → 2.855 | 98.937 → 29.602 |
| checkbox-colors | dark | 17.090 → 4.049 | 82.450 → 22.707 |
| glass-tabs-basic | dark | 3.858 → 3.854 | 16.640 → 16.647 |
| glass-tabs-vertical | dark | 2.696 → 2.697 | 9.766 → 9.777 |

The resting Vertical Tabs error increased by less than 0.004 in each theme. The largest static improvement was the light color checkbox group. Differences in rim contrast and text rasterization remain visible.

## Browser cost of four Vertical Tabs clicks

Each browser build includes the same six component fixtures. Each test measures Vertical Tabs only. Four separate runs used Chrome 159 on an Apple M5 with ANGLE Metal at 680 × 520, DPR 1. The existing uninstrumented driver ran five warm repetitions per theme and framework, with 500 ms settling and 1,500 ms each for passive and interaction windows. There were 80 samples. Both backends ran the same four clicks. The benchmark checks backend loading, cross-origin isolation, request failures, process churn and host load. Each run alternates Flutter and React. Wasm ran baseline first and JS ran candidate first.

Values are median CPU milliseconds summed over matched Chromium processes. The GPU process column measures CPU time in that process. The rAF column reports median within-run p95 intervals and describes browser pacing. Neither measures GPU execution time.

| Backend | Theme | Flutter dev.4 | Flutter update | Change | React in baseline run | React in update run | Flutter GPU process, dev.4 → update | Flutter p95 rAF, dev.4 → update |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| Skwasm | light | 563.2 | 495.6 | -12.0% | 542.9 | 461.7 | 161.2 → 139.9 | 16.67 → 16.67 |
| Skwasm | dark | 589.8 | 498.6 | -15.5% | 508.1 | 436.2 | 180.6 → 151.1 | 16.67 → 16.67 |
| CanvasKit | light | 792.6 | 599.1 | -24.4% | 512.0 | 537.6 | 211.1 → 157.1 | 16.67 → 16.67 |
| CanvasKit | dark | 780.9 | 651.4 | -16.6% | 441.1 | 513.2 | 198.3 → 170.0 | 16.67 → 16.67 |

The update used less median process CPU on both Flutter backends. CanvasKit exceeded 20 ms on five of 885 interaction intervals versus two of 888 for dev.4. Neither Skwasm build exceeded 20 ms. None of the Flutter interaction samples exceeded 50 ms. React still used less median process CPU than the updated Flutter build in each matched group.

React CPU varied between runs. Its drop on Wasm was similar in size to Flutter’s, so those runs alone do not isolate a shader speedup. Short-window figures should be read with their individual samples and the reference in each run. The measurements do not establish a 100× gain in frame rate, CPU time or whole-app performance.

## CanvasKit WebGL2 diagnostics

A separate opt-in probe counts main-thread API calls. It rejects process CPU measurements, React and worker rendering in the same invocation. Each cell is a median of three warm repetitions. Both window lengths use the same four selections. The longer window spreads them out so more of each landing is observed. The window ends after the fourth click and does not guarantee a complete final decay.

| Window | Theme | Texture creations, dev.4 → update | Framebuffer binds | Program links | Draw calls |
|---|---|---:|---:|---:|---:|
| 1500 ms | light | 72 → 1 | 611 → 0 | 7 → 1 | 1532 → 732 |
| 1500 ms | dark | 61 → 1 | 512 → 0 | 6 → 1 | 1130 → 909 |
| 3000 ms | light | 86 → 1 | 737 → 0 | 7 → 1 | 2628 → 1972 |
| 3000 ms | dark | 74 → 1 | 629 → 0 | 6 → 1 | 1894 → 1807 |

Counts describe API work. They do not measure allocated bytes, latency or Skwasm worker activity. A zero count means the operation was absent during the measured window.

## Native macOS

Two pairs of profile runs used an Apple M5, Impeller Metal, 800 × 600 logical pixels, DPR 2 and a 60 Hz display. Each app bundled the same benchmark harness with only the four Vertical Tabs entries in `kTrialSpecs`. Both pairs ran three rotated rounds per build, update first in pair one and dev.4 first in pair two. Each selection window recorded five taps and each pointer window recorded four taps and 32 moves.

Direct launches sometimes lost focus. The reported pairs both used LaunchServices with the original app bundles and the same lifecycle checks. Interrupted launches are excluded. All four runs completed their 12 windows. The table uses the median of per-window p95 values in microseconds, excluding windows without frames. Counts are summed over both runs with a 17,167 µs tolerance.

| State | Frames, dev.4 → update | Build p95 | Raster p95 | Total p95 | Tolerance misses |
|---|---:|---:|---:|---:|---:|
| idle | 2 → 0 | 317 → — | 5020 → — | 5436 → — | 0 → 0 |
| rebuild | 576 → 576 | 1232.5 → 1240 | 1051 → 988 | 2366 → 2380 | 0 → 0 |
| selection | 570 → 566 | 939.5 → 1008 | 1033 → 1582.5 | 1953 → 2325.5 | 0 → 1 |
| pointer | 576 → 576 | 620 → 496 | 1018.5 → 1582.5 | 1860 → 2274.5 | 0 → 0 |

The update cut median frame build time during selection and pointer motion, but the extra raster cost more than offset that reduction. Selection total p95 increased by 19% and pointer total p95 by 22%. Both pairs showed the regression. Idle yielded only two dev.4 frames and zero update frames, too few for a timing comparison.

One frame in the first selection window took 89.73 ms, including 87.45 ms in raster. The entire second update launch peaked at 7.75 ms. The automatic warmup exercises idle only. First use of the lens is a plausible contributor to the spike, but the timing data cannot identify its cause.

No Android device appeared in ADB. Earlier phone measurements remain tied to their original revision. No new iOS, Linux or Windows timing is included.

### Impeller sampling experiments

The first experiment replaced each unrolled sampling branch with a loop on Impeller, preserving the center fetch at zero radius and the same four diagonal offsets at positive radius. The asset dropped from 43,648 to 25,544 bytes. The [two trial launches](../../reference/results/tabs-2026-12-31/macos-loop.json) recorded 2,652 µs selection and 2,250.5 µs pointer total p95. One frame took 44.70 ms. The smaller asset offered no consistent timing advantage over the update. This was a separate experiment with no claim of pixel equivalence.

A second experiment shared the center, red and blue sampling logic and built a 21,864-byte asset. App lifecycle interruptions invalidated the timing runs. Neither experiment is in the shipped shader.

## Gallery and regression checks

The Wasm release and its JavaScript fallback come from the same public commit. The full current source inventory contains 33 component pages, six guides, 92 placements, 71 demo sources and 41 shaders. The focused browser walk covers the two changed pages, eight placements and six source copies per viewport and theme. It checks both selected tool descriptions on the Vertical Tabs route.

An earlier functional run loaded CanvasKit on a disabled GPU. Those results were excluded from the hardware evidence. The checker now rejects empty, disabled and software renderer identifiers, checks a live WebGL2 context, and supports `--require-wasm` to insist on the Dart Wasm and Skwasm responses without the JavaScript entry. The accepted Gallery checks use that policy on desktop and emulated mobile in light and dark mode. Desktop and mobile docs smoke also passed on the same Wasm artifact.

Both repository verification suites passed. The public suite ran 656 package tests, 147 Gallery tests, 25 CLI tests and eight consumer tests. A separate clean Flutter project installed `tabs` and `checkbox` from the regenerated CLI. Its local imports analyzed cleanly, and all 12 lens tests passed against the installed source. The registry includes the lens shader and the Gallery docs link the Dart support files used by each example.
