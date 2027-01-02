# Development preview status

## Gallery and published dev.5 · 2027-01-02

The [live Gallery](https://droplets.makerr.site/) and both published packages now target **0.2.0-dev.5**. This development release includes search and dropdown optimizations, notification scheduling, action outlines, disabled reflections, dropdown alignment, and right-to-left slider fixes. [Release verification and hashes](PUBLICATION.md) cover [droplets_ui](https://pub.dev/packages/droplets_ui/versions/0.2.0-dev.5) and [droplets_ui_cli](https://pub.dev/packages/droplets_ui_cli/versions/0.2.0-dev.5).

The Gallery covers 33 component pages, 59 additional variant placements and six guides. All 53 displayed Dart snippets compiled, and 487 documented property names resolved. The installer has 38 entries and 71 distinct demo recipes.

Four full Chromium walkthroughs used the same WebAssembly build with Metal, in light and dark themes on desktop and emulated mobile. Each passed all 92 preview checks, 59 exact variant source copies and returns, and six guides. The light desktop rerun allowed the live region to announce a simulated send failure before retrying. The final reports recorded no browser errors or blocked external requests.

On the physical Xiaomi M2007J22G running Android 15, three profile launches measured a median 0.162 ms to set an early matching prefix in 100,000 rows. A miss still took 104.673 ms. The closed 100,000-entry menu measured 1.176 ms of framework draw time. For 2,000 refreshed items, fixed-width layout measured 0.585 ms and loose constraints measured 187.909 ms. These timings exclude presentation. Delayed HTTP with one truncated response per batch completed in a median 303.968 ms over 12 warm batches. All 27 component trials ran, with an 828.578 ms worst raster frame while opening searchable Select. First-open latency remains a concern.

The final physical follow-up ran 60 native optical tests. It passed 51 and exposed nine failures in the search, slider, menu, page, sweep and dialog fixtures before disconnection. After fixture corrections, all nine cases passed across targeted Pixel 9 API 36 emulator runs. The nested menu also passed on macOS. The physical phone has not rerun those nine cases. The search comparison permits one 8-bit step per channel on fewer than 1% of the sampled pixels outside the lens. Layout tests isolate keyboard insets, and light-theme fixtures set their appearance explicitly.

## Startup and tab selection · 2026-12-31

The [live Gallery](https://droplets.makerr.site/) serves **02176fbc7946ff54** from public commit `5a6462a`. The runtime and CLI on pub.dev remain **0.2.0-dev.4**. [Startup and frame measurements](measurements/startup-2026-12-31.md) show a median 3.36 s first visit and 387 ms reload over public HTTPS, 1.79× and 5.44× faster respectively. The controlled cold runs improved 1.54–1.85×. All four focused Gallery checks and both repository verification suites passed.

The macOS Vertical Tabs first-selection raster peak fell from 54.96 to 4.09 ms after preparation. The total frame peak improved 9.60×. Longer preparation frames and increased process memory remain concerns. No new phone measurements were available.

## Hybrid tab motion and Gallery update · 2026-12-31

The earlier Gallery served **2d7ad2585423754a** from public source `bce7be7`. It replaced `0290521293716c75`. The development branch and Gallery include these changes. The runtime and CLI on pub.dev remain at **0.2.0-dev.4**.

Basic and Vertical Tabs now draw the clear lens and shadow together and reuse the captured labels as the indicator moves. Checkbox demos use reference row spacing and support tapping the caption. Vertical Tabs motion error fell 71% in light mode and 77% in dark mode. Checkbox bounding-box error fell 76–86%. Resting Vertical Tabs error rose slightly.

[Matched measurements](measurements/hybrid-tabs-2026-12-31.md) showed 12–24% less median browser CPU time over four selections. React also varied across runs and remained faster. CanvasKit recorded five intervals over 20 ms versus two before, while Skwasm recorded none in either build. On macOS, the median of total frame p95 increased 19% for selection and 22% for pointer motion. One selection frame reached 89.73 ms. No current Android device was visible in ADB. A 100× application speedup remains unproven.

Both verification suites passed. That Gallery run exercised Tabs and Checkbox in light and dark modes on desktop and emulated mobile. All 32 interactions, 24 source copies and 24 returns passed with Skwasm and Metal confirmed. The [full catalog walk](reviews/catalog-2026-12-31.md) below applies to the earlier dev.4 artifact. [Release checks](measurements/release-2026-12-31.md) cover hosting and public HTTPS verification.

## Fidelity, complete catalog and published dev.4 · 2026-12-31

Runtime and source CLI **0.2.0-dev.4** are published. Downloaded archive SHA-256 checks pass and all 124 runtime / eight CLI Dart library files match the release checkout. Hosted Material/Cupertino and Widgets-only consumers pass eight tests; the published source installer generates the Carousel/Tabs/Slide compositions successfully.

Source-derived Slide hybrid face/continuous shimmer, Basic Tabs geometry, floating-bar foreground and Carousel continuity/capture/semantics fixes are integrated. Helium independently rechecked all nine Carousel findings with no blockers. Both combined verification pipelines pass: 655 core tests, public 145 / private 140 Gallery tests, 25 CLI tests and eight consumers, plus generator, notice/font, API and 53 compiling snippet checks.

The final Gallery catalog passes on **one immutable Wasm artifact** (source `a349de3`): desktop/mobile × light/dark, each 33 component pages, six guides, 92 placements/interactions, 59 source-copy/return checks and zero errors. All 59 static pairs pass readiness in both themes before/after. See [static and motion evidence](../reference/results/fidelity-2026-12-31/README.md) and [catalog audit](reviews/catalog-2026-12-31.md). Pixel identity, per-widget web shader activation and complete motion parity remain unclaimed.

The [browser performance report](measurements/browser-fidelity-2026-12-31.md) covers 288 main samples and 48 focused repeats on Skwasm and CanvasKit. Helium independently verified all 192 main-run groups. CanvasKit Vertical Tabs showed the largest interaction CPU gap against React. The focused repeats did not reproduce a consistent large increase against the Flutter baseline. Candidate Flutter interaction windows had a callback p95 near 16.67 ms, with some intervals reaching 50 ms. The results do not establish a universal 50× or 100× gain. No dev.4 phone measurement is available.

Live Gallery release **0290521293716c75** replaces `74b58e197ff47f8b` with the exact catalog-tested build. Desktop/mobile Wasm docs smoke passes; the hosting activation verifies 431 packaged artifacts. Final public HTTPS verification results are recorded in the release log. The Pearl branding, self-hosted fonts, atomic release/rollback and security/cache rules are retained.


## Source motion, cache lifetime and complete catalog audit · 2026-12-30

Runtime and CLI **0.2.0-dev.3** are published. Downloaded pub.dev archives and clean hosted consumers passed verification. The Gallery keeps the Pearl identity, adds self-hosted symbol fonts for code and shortcut labels, and documents Flutter-style callbacks and explicitly animated controls.

Floating bars now use one source-derived spring trajectory with directly driven lens geometry. Renderer fixes avoid unnecessary regional bookkeeping and clone-equivalent blur work, retain canonical source identity through high-contrast transitions, and register bottom-sheet legacy consumers correctly. Cancellation, ownership, real merged-shader pixels, nested page hosts and selection-copy behavior have direct tests.

[Visual evidence](measurements/fidelity-completion-2026-12-30.md) covers all 59 source demos in both themes and six motion recipes against reference HEAD 64e81488. Floating-bar motion error improves, but energy and timing remain different. One small dark mirror crop regression is retained. Pixel identity is not claimed.

[Physical Android](measurements/phone-components-final-2026-12-30.md) records 54 final windows: tolerance misses fall from 32 to 28 in the same-day comparison; popup opening and selection improve, query raster p95 increases slightly. All idle trials produce zero frames/builds. [Native macOS](measurements/macos-components-2026-12-30.md) records 54 final windows with no build/raster budget misses, two total-time scheduling outliers and higher resident memory than the earlier contended baseline. Different host conditions prevent attributing every delta to code.

The complete catalog inventory contains 33 component pages, six guides, 92 preview placements, 71 editable sources, 38 CLI recipes and 40 shaders. The retained full walk and targeted fixes cover all 33 component pages and 92 placements in both light viewports, with 59 variant code-copy/return checks. This is an explicit two-build delta: 90 placements and all six guides on c89031e, then five Input/Select placements with real typing/filtering on 3ebdc58. Seventy of 71 demo sources and all shaders are unchanged. The shared editor enabled-semantics fix is separately covered by core regression tests; source hashes do not imply whole-build equivalence. Dark catalog interaction cohorts were not run. Source coverage and functional coverage are reported separately. Both repository verification suites passed: 611 runtime tests each, 132 private / 137 public Gallery tests, 25 CLI tests and eight consumer tests. Analyzers, 52 compiled documentation snippets and 487 API property checks pass. Fresh desktop/mobile docs walkthroughs also pass in Wasm and forced JavaScript mode. Live Gallery release **74b58e197ff47f8b** (Gallery 3ebdc58) is active. HTTPS byte, security/cache/compression, branded assets and missing/private artifact checks pass; both self-hosted symbol fonts match their local SHA-256. [Final browser performance](measurements/browser-final-2026-12-30.md) records 144 warm samples: actual Skwasm and CanvasKit verified, both strict contention checks pass, no runtime/network errors. Median interaction rAF p95 is 16.67ms across all six demos and both themes. Carousel passive CPU is lower; interaction CPU remains mixed, including higher CanvasKit Tabs cost. Native frame time and browser rAF remain separate. [Performance targets](measurements/performance-targets-2026-12-30.md) explicitly separate the 100× aspiration from measured results and unavailable Windows/Linux/iOS hardware.

## Source fidelity, physical Android and actual Wasm · 2026-12-29

The current pass adds source-derived frosted/hybrid face shaders with a gamma-aware shared cache, reflection and dye fixes, bounded rim sampling and normal-based hairlines. Carousel gains corrected edge refraction/chromatic splitting, spring glide and pause/resume timing. Lens foreground captures are retained across geometry ticks, with source-like fade, grace and cancellation. Independent DeepSeek and Helium reviews and their fixes are recorded under docs/reviews.

The Gallery has 33 pages in five groups, 92 preview placements and 71 editable demo sources. Dedicated Carousel and Floating Tab Bar pages show install commands and real source. Both desktop and mobile complex-source walkthroughs passed after fixing the bundled syntax worker. The source CLI owns copied Dart and shader files, with 71 fixed-frame matches to the package.

Full light comparison covers all 59 source demos: eight crops improve, 48 stay unchanged at reported precision, and three have small recorded increases. All five changed new components improve in dark captures; Select resting pixels stay unchanged. Motion remains approximate, including floating-bar deformation and Carousel release trajectories. See [fidelity evidence](measurements/fidelity-completion-2026-12-29.md).

Physical Android profiling covers 54 windows with rooted read-only GED counters and restored device state. All six demos are idle with zero frames and zero host rebuilds. Select popup opening remains the measured hotspot in the initial run; a bounded popup-only prefilter is being measured separately. Native FrameTiming and React browser rAF are kept separate. See [phone evidence](measurements/phone-components-2026-12-29.md).



The published runtime and CLI are both **0.2.0-dev.1**, verified from downloaded pub.dev archives and clean hosted consumers. Final full checks pass in both repositories (592 runtime, 134 public Gallery / 129 private Gallery, 25 CLI, eight consumer tests); optional GPU tests pass 43. All 71 source-installed render pairs match the package at the fixed fixture frame.

Live release **09aef9007dc0c2e2** is deployed at https://droplets.makerr.site from runtime 23b5486. Desktop/mobile actual Wasm and forced JavaScript docs walkthroughs pass, including new Carousel/Floating Tab Bar pages and the large-source syntax worker. Served bytes, cache/security/compression and missing/private artifact behavior pass verification. The phone was disconnected before the popup-only optimization rerun; the user chose to finish with the recorded measurements. No on-device speedup is claimed for that final change.

The [final browser report](measurements/browser-final-2026-12-29.md) records 144 warm samples across actual Skwasm and CanvasKit, both themes and six demos. Both runs have zero page/network errors, verified backend requests and Flutter interaction rAF p95 near 16.67 ms without >50 ms intervals. CPU remains component-dependent. CanvasKit has no host-contention flag; Skwasm carries a flagged host-load limitation. Whole-browser process CPU, GPU process CPU and main-thread work are kept distinct. No universal 50× speedup is claimed.

## Fidelity follow-up with independent Helium review · 2026-12-28

The [follow-up report](measurements/fidelity-follow-up-2026-12-28.md) records the DeepSeek Flash implementations, independent Helium reviews and the [review dispositions](measurements/review-dispositions-2026-12-28.md). All six newly added reference examples have matched light/dark resting captures and light-mode interaction traces. Eleven of twelve resting comparisons improved. One dark vertical-Tabs comparison regressed slightly and remains reported.

The [final browser-cost report](measurements/browser-final-2026-12-28.md) contains 72 warm-context samples across both themes on ANGLE/Metal, with no contention flagged. It records rAF pacing, main-thread durations, JS heap/DOM metrics, transfer sizes and artifact hashes. Flutter Carousel passive work is lower on this fixture, while Tabs and Select interaction CPU remains higher. This is a dart2js/CanvasKit measurement. The hosted Wasm build is functionally tested, with phone/Wasm performance still unmeasured.

The [live Gallery](https://droplets.makerr.site) is updated to release 7991a16de96dd901, built from the tested c0db9f2 Gallery revision. Desktop/mobile Wasm and forced JavaScript walkthroughs passed.

The latest public runtime run passed 557 tests. Gallery tests passed 125, CLI tests 25, consumer fixtures eight and optional GPU tests 43. All 71 editable-source examples matched the package at the fixed test frame. New mouse-drag tests cover horizontal/vertical paging, idle settlement and explicit ScrollBehavior overrides.

DropletCard now defaults to the current frosted face. Its explicit radial factory is DropletCard.liquidMaterial(brightness), replacing DropletCard.referenceMaterial without an alias. Dark frosted is calibrated separately from hybrid. Its closer source match carries documented contrast tradeoffs over bright imagery.

## Gallery fidelity review · 2026-12-28

The [fidelity review](fidelity-2026-12-28.md) records the latest reference revision, visual evidence, remaining optical gaps and reproduction commands. All 59 reference examples now have previews. The Gallery has 60 variants across 92 route placements. All 71 demo source files match their CLI-installed versions at the tested frame. The guides compile 48 examples and check 457 property names.

Both final repository verification suites passed. Each ran 548 runtime tests, 101 Gallery tests, 25 CLI tests and eight consumer tests. The optional GPU suite passed 43 tests. The final light and dark capture scores and the outstanding browser accessibility issue are recorded in the review.


The [live Gallery](https://droplets.makerr.site) runs release `888e0e94e5c7deea`, built from public Gallery revision `c02987c`. Both desktop and mobile walkthroughs passed in Wasm and forced JavaScript mode. Live HTTPS checks matched the release bytes and verified compression, content types, caching, cross-origin and security headers, and missing-file responses. Both repositories are pushed to `feature/droplet-0.2`. No package was published to pub.dev.

## Droplet 0.2 source preview

The runtime and CLI on this branch are being prepared together. See the [upgrade guide](migration-0.2.md) and [API guide](public-api.md). The Gallery has 31 component pages, including four motion demos and four editable workflows. The CLI registry contains 38 entries. The published packages still use the previous API.

### Verification for the 0.2 preview

Both repository verification suites passed with Flutter 3.50.4 and Dart 3.14.4. Each ran 513 runtime tests, 88 Gallery tests, 25 CLI tests, six Material and Cupertino consumer tests and two Widgets-only tests. The optional GPU suite passed 43 tests. The native macOS action fixture passed two tests.

The package and CLI versions of all 65 demo sources rendered identical fixed frames in the Flutter test renderer. The harness exercised 44 distinct install commands across 86 route placements and loaded 37 shader programs per consumer. The button and date-reel fixture also matched at rest and during a held press. This comparison covers those fixtures and timestamps only.

The compiled installer upgraded both a published dependency and editable source installed by the 0.1 CLI. It preserved local edits on conflict, retained shared files on removal and passed a fail-then-retry interaction with the installed settings example. Both package publication dry runs reported zero warnings and a version suggestion. No package was published.

The Gallery compiles 35 snippets and checks 312 documented property names. The release build passed the desktop and mobile Wasm walkthroughs. The same JavaScript fallback passed both layouts when forced in a copy of the build. One desktop search check timed out before a clean rerun. Phone hardware was unavailable during this API pass. The earlier Android measurements below apply to the earlier rendering build.

## Earlier verification

- Flutter 3.50.4 / Dart 3.14.4; native Widgets-only runtime, 77 Gallery placements, Shiki syntax and 28 registry entries (22 component families).
- Prior rename checkpoint: 336 runtime, 74 Gallery, 6 interop and 2 pure Widgets consumer tests, 9 CLI, 53 Node and 39 Python passed; analyzers and 26 snippets checked. The independent validation-motion change at that checkpoint adds 3 focused passing tests, regenerates the registry and preserves the API snapshot. Actual native Gallery walkthrough passed and produced the README capture.
- Historical catalog proof: 56/56 identical resting-frame package-versus-source-install Flutter comparisons, 35 recipes, 37 shader programs loaded. Not React parity or physical device acceptance.
- Prior visual evidence: 216 static and 160 interaction pairs across sizes/themes, plus 12 corrective pairs; reveal/close timing, pressed dark Scrim/refraction and some optics still require review.
- Optional GPU remains experimental. Historical performance experiments are preserved separately.

## Earlier rendering preview · 28 December 2026

The [scene guide](scene-performance.md) explains when to share a live
backdrop, retain a full image or capture a smaller region. The Gallery
uses a painted wallpaper sized for the visible stage. Button and segment
animations avoid rebuilding unchanged controls. The editable registry
and API snapshot track this source. The optional native GPU backend can
batch lenses and reuse blur results. Web uses portable runtime shaders.

The Xiaomi M2007J22G completed short profile trials and regional pixel
checks. Sustained thermal behavior, other devices, accessibility and
remaining visual differences still need review. The APIs in this preview
are ahead of the packages on pub.dev.

### Local verification and hosted preview

The full verification script passed with 395 runtime, 88 Gallery, 10 CLI
and eight consumer tests. The separate GPU suite passed 43 tests. The
hosted-package example resolved the published runtime and passed its
analyzer and widget test. The API snapshot and editable registry match
the source.

The [Gallery build](https://github.com/joedexdev/droplets_ui/commit/25216f0f0cf6fcfd734e14e4e69e2e8276444b28)
is deployed as `37a606dfaba61977`. Chrome loaded the Wasm module at desktop
and phone sizes and completed the docs walkthrough. The release shaders
passed six checks with CanvasKit and six with Wasm. These were browser
tests on macOS. The [physical phone results](scene-performance.md) come
from separate native profile runs.

## Published motion release

The icon-button geometry fix removes the instantaneous Play/Pause width and icon jump while retaining final layout, glass springs and reduced-motion behavior. Runtime and source CLI were both republished under the same verified publisher. The complete local gate passed 339 runtime, 77 Gallery, 6 interop, 2 pure Widgets and 10 CLI tests, plus tool tests and analyzers. The actual hosted runtime consumer resolved the new archive and passed its widget/shader and analyzer checks; both dry-runs reported zero warnings. Official online scores may be processed asynchronously.

## First publication verification

The published package payloads come from public source revision 4933587500eec4735540f110ae7e2ee9d34fc08e. Official Pana 0.23.20 scored both locally **160/160** before upload; both official publish dry-runs exited zero with **0 warnings**. The actual hosted runtime independently resolved version 0.1.0-dev.1 from pub.dev, analyzed cleanly, mounted a Widgets-only LiquidScene and button, and loaded its packaged shader. The hosted CLI was installed as a native standalone executable, listed 28 IDs, copied button and date-reel into a separate consumer (65 file changes), performed zero-change reinstall/diff, analyzed and rendered both controls, and loaded a copied shader without importing the runtime package. The renamed Gallery native button/copy-toast capture passed; 28 focused runtime, 9 CLI and 6 focused Gallery tests also passed. These checks are scoped, not physical-device acceptance. Official online analyzer results are independently available on the package Score tabs.

## Next steps

1. Maintain the published dev prerelease, track official pub.dev analysis and future releases, and preserve required license notices. Do not overwrite immutable hosted package versions.
2. Repeat matched-quality profiling on the current SDK. Use [performance review](performance-review.md) and [historical experiment](../experiments/archive/pref-experiment-01) to select measured bottlenecks before optimizing.
3. Close remaining visual residuals with matched-clock renders; keep optical fidelity and accessibility.
4. Broader physical iOS and Android coverage, native Windows/Linux, full accessibility-device coverage and sustained thermal/GPU tests are **deferred by the owner for this dev preview**, not passed or waived for a production release.
5. Keep CLI and Gallery examples derived from canonical Dart; report real CI outcomes honestly.

See [evidence custody](PUBLICATION.md). Dated reports document historical checkpoints, not today's acceptance.


The 0.2.0-dev.3 follow-up fixes enabled semantics on custom editors and the raw Select Search editor. All 611 runtime tests pass in each repository; the optical shaders and animation implementation are unchanged. Performance and fidelity results retain their recorded d5d261a5 runtime identity and are not relabeled as dev.3 measurements.
