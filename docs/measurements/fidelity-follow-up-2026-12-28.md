# Fidelity follow-up · 2026-12-28

The upstream head was checked again and remains 64e81488d06060c6e5d3a4625a25d8fcf31afc0b. This pass focuses on the six newly added examples and independently measures their original React and Flutter implementations.

DeepSeek Flash implements the component and performance work. Independent Helium reviews challenge the source match and measurement validity. The initial review found missing state coverage, omitted faint glass/shadow pixels in the image mask, the wrong dark frosted family and a vertical Carousel blur-axis error. The implementation work addresses these findings and records the unresolved ones.

The older Tabs examples now use the public DropletAnimatedCounter, matching the source's composition with its shipped Counter. DropletCard now selects the current frosted default and its size-dependent control-to-panel shadow. Its explicitly selected radial profile is DropletCard.liquidMaterial(brightness). Dialog's radial material remains explicit. This intentionally removes the older DropletCard.referenceMaterial name without a deprecated alias.

Four new Card tests verify light/dark defaults, explicit radial appearance, and local/inherited material precedence. Additional per-component measurements, source equations and test results are recorded alongside this report. The implementations were frozen for the browser captures. Matched resting images now cover all six new examples in both themes. Open/query/close Select, dragged Carousels and both lifted lens styles are captured in the motion audit.

A metric is described as measured only if produced by an executable observation. Source constants are marked as source-derived. Device energy use, physical-phone frame timing and GPU/external memory are unavailable in the current environment and will not be inferred from JavaScript heap size or fake-clock frame counts.


The reference images were identical across each before/after pair. Eleven of the twelve resting comparisons improved. Dark vertical Tabs has a small regression, retained below. Pixel errors are on a 0–255 scale. Bounding-box error includes a symmetric 16 px pad around both foregrounds, and stage error covers the full viewport.

| Component | Theme | Before bbox MAE | After bbox MAE | Stage MAE before → after |
| --- | --- | ---: | ---: | ---: |
| carousel-basic | light | 3.847 | 1.643 | 3.301 → 1.434 |
| carousel-vertical | light | 2.224 | 2.003 | 1.383 → 1.249 |
| select-search | light | 1.164 | 0.732 | 0.632 → 0.399 |
| tab-bar-basic | light | 5.729 | 1.286 | 1.753 → 0.394 |
| tab-bar-lens | light | 13.377 | 2.959 | 3.536 → 0.789 |
| tabs-vertical | light | 6.819 | 2.757 | 1.28 → 0.522 |
| carousel-basic | dark | 10.623 | 3.46 | 9.152 → 2.981 |
| carousel-vertical | dark | 9.083 | 5.063 | 5.664 → 3.157 |
| select-search | dark | 2.634 | 2.227 | 1.426 → 1.206 |
| tab-bar-basic | dark | 2.0 | 1.818 | 0.571 → 0.519 |
| tab-bar-lens | dark | 4.436 | 4.094 | 1.059 → 0.962 |
| tabs-vertical | dark | 3.966 | 3.97 | 0.727 → 0.731 |

The resting captures use a 680 × 520 viewport, DPR 1, en-US and UTC, a 2400 ms warmup with 400 ms virtual steps and an additional fixed 320 ms with 16 ms steps. The same protocol is applied to both renderers. All reference glass hosts reported ready and all Flutter canvases reported ready. The public browser API does not prove the selected shader path of each Flutter surface. The initial 72 browser timing samples were collected with compilation contention and are retained as provisional.

The six browser motion traces all changed pixels in both renderers. Carousel motion-energy ratios are approximately 0.98 horizontal and 0.96 vertical. Floating Tab Bar and lens examples remain below source motion amplitude, approximately 0.38 and 0.51, which is a visible residual. Average motion-energy timing offsets range from approximately 32 to 57 ms. These characterize sampled pixel changes and should not be interpreted as input latency or device frame time.

The Counter-composed basic Tabs example improved stage MAE from 2.501 to 2.470 in light mode and from 2.996 to 2.956 in dark mode. Text/track geometry still needs further calibration. The shared Carousel now supports mouse drag in both axes and allows an explicit ScrollBehavior. Its default continues to suppress automatic paging scrollbars. Four focused tests cover mouse paging, idle settlement and input policy.

Source edge refraction/chromatic splitting on the Carousel, nonlinear frosted tone mapping, global hybrid bevel calibration, exact lens magnification and source glide springs remain open. The dark frosted profile matches the source more closely but can provide less than 4.5:1 white-text contrast over bright imagery. The high-contrast fallback and the stronger dark hybrid profile remain available.


The final browser-cost matrix contains 72 samples covering all six new examples, light/dark, React/Flutter and three repetitions in warm contexts. It ran with no concurrent builds, tests or screenshot jobs. The load heuristic flagged no contention, with a maximum 1-minute load of 2.55 on ten logical CPUs. The GPU was ANGLE/Metal on Apple M5. This was a Flutter dart2js/CanvasKit audit build. Wasm and physical-phone performance were not measured.

Both renderers generally delivered 16.7 ms median/p95 rAF intervals. Flutter reduced passive Carousel main-thread task work substantially on this fixture. Its interaction task/script work remained higher on the Tab Bar, vertical Tabs and Select. DOM layout/recalc costs, heap use, transfer sizes and per-repetition variation are retained in the final browser report. Main-thread and JS-heap figures exclude substantial renderer/GPU/external memory and should not be treated as total app costs. Warm-start readiness uses framework-specific gates and is not a direct input-latency comparison.

The final runtime suite passed 557 tests. Both repository verification suites passed. The final private full run includes all 557 runtime tests and the final scrollbar-policy regression test. The Gallery suite passed 125 tests, CLI passed 25, consumer fixtures passed eight, and the optional GPU suite passed 43. All 71 editable-source examples again matched their package counterparts at the tested fixed frame. Desktop/mobile Wasm and forced JavaScript walkthroughs passed on the staged Gallery.
