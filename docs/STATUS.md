# Development preview status

[Live interactive documentation and Gallery](https://droplets.makerr.site).

[droplets_ui **0.1.0-dev.2**](https://pub.dev/packages/droplets_ui) and [droplets_ui_cli **0.1.0-dev.3**](https://pub.dev/packages/droplets_ui_cli) are published development prereleases (not RC1). The public package manifests now use default pub.dev metadata; all other experimental/fixture packages retain publication guards. The original private history is preserved separately.

## Droplet 0.2 source preview

The runtime and CLI on this branch are being prepared together. See the [upgrade guide](migration-0.2.md) and [API guide](public-api.md). The Gallery has 31 component pages, including four motion demos and four editable workflows. The CLI registry contains 38 entries. The published packages still use the previous API.

## Earlier verification

- Flutter 3.50.4 / Dart 3.14.4; native Widgets-only runtime, 77 Gallery placements, Shiki syntax and 28 registry entries (22 component families).
- Prior rename checkpoint: 336 runtime, 74 Gallery, 6 interop and 2 pure Widgets consumer tests, 9 CLI, 53 Node and 39 Python passed; analyzers and 26 snippets checked. The independent validation-motion change at that checkpoint adds 3 focused passing tests, regenerates the registry and preserves the API snapshot. Actual native Gallery walkthrough passed and produced the README capture.
- Historical catalog proof: 56/56 identical resting-frame package-versus-source-install Flutter comparisons, 35 recipes, 37 shader programs loaded. Not React parity or physical device acceptance.
- Prior visual evidence: 216 static and 160 interaction pairs across sizes/themes, plus 12 corrective pairs; reveal/close timing, pressed dark Scrim/refraction and some optics still require review.
- Optional GPU remains experimental. Historical performance experiments are preserved separately.

## Source preview · 28 December 2026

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
