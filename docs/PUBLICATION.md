# Development release 0.2.0-dev.5 · 2027-01-02

Pub.dev accepted [droplets_ui](https://pub.dev/packages/droplets_ui/versions/0.2.0-dev.5) and [droplets_ui_cli](https://pub.dev/packages/droplets_ui_cli/versions/0.2.0-dev.5). Both dry runs had zero warnings. The downloaded archives matched their published SHA-256 values. All 177 runtime files and 19 CLI files matched the public checkout byte for byte.

- Runtime SHA-256 `6576d2a5b9396e09d44a9900251be089c3a207b147d43125ac4acf843357d868`
- CLI SHA-256 `167e99beba125c961fee0f8881f6f469b4309fd48901e7b7cc0650e950de624a`

The standalone hosted example resolved dev.5 and passed analysis and its rendering test. The hosted CLI installed Settings Card, Input, Select and Dropdown Menu examples in a separate Flutter app. That app passed analysis without a runtime dependency. A second clean consumer installed all 38 entries together with the hosted CLI and passed Flutter analysis.

The [Gallery](https://droplets.makerr.site/) serves release `6a67fe0d6c4ee253` from [public source f6bf5cf](https://github.com/joedexdev/droplets_ui/commit/f6bf5cf020572d6c4c49cb64d15c063cb5e41af9). The previous release was `02176fbc7946ff54`. The release manifest covers 778 paths, including compressed and versioned responses. The public HTTPS checks passed for the app, install guides, assets and expected missing paths.

# Publication follow-up · 2026-12-30 · 0.2.0-dev.3

Live Gallery release 74b58e197ff47f8b (source 3ebdc58) is active. Served code, fonts, branded assets, compression/cache/security headers and missing/private artifact responses pass verification.

Runtime and CLI 0.2.0-dev.3 are published. Both dry runs reported zero warnings. Pub.dev metadata and downloaded archives agree on SHA-256. The updated standalone hosted example resolves the published runtime and passes analysis and its shader-rendering test. A clean source-only CLI app installs Input and Select examples and analyzes without a runtime dependency.

- droplets_ui: SHA-256 07edff8e2275f249bf5507396c5c478c8254768692b19f5a7aef322c1607795e, 494680 bytes.
- droplets_ui_cli: SHA-256 898079acc24ed0b9d28eb5fcd3ccb82427a336cbe3295d08d5d3a1e5cbf57945, 494075 bytes.

The fix supplies the enabled-semantics flag that Flutter Web requires for native text input; read-only behavior remains intact. Real desktop/mobile browser retries pass email entry, validation, replacement, city filtering, filtered selection and source copying. Both full repository gates pass: 611 runtime, 137 public / 132 private Gallery, 25 CLI and eight consumer tests. Earlier optical/performance evidence remains attached to its original runtime revision.

# Publication update · 2026-12-30

Runtime and CLI **0.2.0-dev.2** were accepted by pub.dev with zero dry-run warnings. A fresh hosted runtime consumer resolves, analyzes and renders a Widgets-only glass surface and interactive button with gamma shader assets. The hosted CLI activates and installs Carousel, Tabs and Action Target into a separate clean consumer that analyzes without a runtime package dependency.

Downloaded runtime archive SHA-256: af1ccbc8ea7c12f8f800136e2299575ee0163cdbfde9d2b59c1bb2b5b9618e64. CLI archive: 3dd23cbae8d9b7ade1a7e206f1b559033abd7a06b8e134b0b07ee8581166f45b. Both match pub.dev metadata. Runtime code was frozen at d5d261a53c41dc7c16d125e08ab7fe2375349912. Later Gallery-only local symbol font and browser audit fixes are separate from the published runtime payload.

The new development release contains source-driven lens geometry and settling fixes, clone-safe blur sharing, regional-demand bookkeeping avoidance, stronger lifecycle/selection tests, complete Gallery inventory and updated native profiling tools. All performance evidence remains scoped; no universal100× claim is made.

---

# Publication update · 2026-12-29

Runtime **0.2.0-dev.1** and source CLI **0.2.0-dev.1** were both accepted by pub.dev. Both publish dry-runs returned zero warnings and one expected prerelease-version hint. The runtime payload is approximately 481 KB compressed. The release uses Flutter >=3.50.4 / Dart ^3.14.4 and contains breaking Droplet API names, shared source-calibrated face shaders, gamma-aware cached frost, popup-only shared frost, cached optical lenses and 38 editable-source CLI items.

Source runtime commit: 23b54865209402bbcae9a783182c38be809f2aed, followed by a worker-check lint-only commit. Hosted versions are immutable. MIT and complete third-party notices remain in both payloads and copied CLI source. Physical phone evidence and fidelity residuals are recorded in the dated measurement reports.

---

# Public source and evidence custody

The independent public development-preview snapshot contains reviewed current project code and documentation, not the preceding private Git objects, raw third-party reference media or raw private captures. Original history stays in the private archive.

- The current hosted versions are runtime **0.1.0-dev.2** and CLI **0.1.0-dev.3**. Use `dart install droplets_ui_cli@0.1.0-dev.3` then `droplet add button`. Both now include the icon-button label geometry fix; both originally launched at 0.1.0-dev.1. Each carries MIT original-code LICENSE, NOTICE and Credits; the source installer includes notices in consumer-owned source. Both uploads were explicitly authorized and independently verified.
- See the [license ledger](third-party-license-ledger.md) for provenance and required original notices. Lué Studio is credited as historical contact-form inspiration; current validation motion is independently redesigned. Old motion source files are not exported in the archival snapshots. MIT-licensed published Glimm expressions were verified and their license retained.
- Flutter runner icons: 37 stock files byte-matched to an official Flutter 3.50.4 template; [SDK license](../licenses/Flutter-SDK-LICENSE.txt) retained. Gallery fonts have applicable notices; two compiled shader bundles are from auditable shader sources.
- The README screenshot is actual native Droplets UI Gallery output. Its SHA-256 and the preserved historical pre-rename screenshot hash are recorded in the snapshot manifest.
- The four active experiments are included along with frozen benchmark code and an independent performance archive with source delta and three historical numeric results. Historical sources are not standalone builds. Manifest records original source-relative paths and hashes. Curated measurements exclude raw captures, logs, sensitive paths and incidental strings. Prior private history and raw evidence remain preserved.
- Standard Linux CI checks are separate from native/physical/platform evidence. Physical iOS/Android and native Windows/Linux stress/thermal acceptance remain deferred. A workflow definition is not a passing run.

## Published package custody

- [droplets_ui 0.1.0-dev.1](https://pub.dev/packages/droplets_ui/versions/0.1.0-dev.1): archive SHA-256 a01ffbcc515f6a29e996e9e36d93355d3f48da9685e8840f89dfefe93ef4f1b4; prepublication dry-run 389 KB compressed.
- [droplets_ui_cli 0.1.0-dev.1](https://pub.dev/packages/droplets_ui_cli/versions/0.1.0-dev.1): archive SHA-256 15337ab03dac979f14b8d836d15237d44456611dc0372b9df88e84764ec0eed6; prepublication dry-run 377 KB compressed.
- Exact released source revision: 4933587500eec4735540f110ae7e2ee9d34fc08e. Both local official Pana reports 160/160; zero dry-run warnings. The hosted consumer lock records the actual runtime archive SHA. The complete Gallery and test harnesses were excluded from the runtime publish payload. Public repo Gallery/tests use the current local source intentionally; the standalone hosted consumer uses its pinned public package and CI checks it separately. No new version or re-upload is implied by docs/CI follow-up commits.

## Icon-button motion release

- Published source revision: `9a6ef10fa084a597466dde349217c06f8a4c3894` (runtime and generated CLI source registry).
- [droplets_ui 0.1.0-dev.2](https://pub.dev/packages/droplets_ui/versions/0.1.0-dev.2): official archive SHA-256 `560ce7462fed5a7e9a1c01b869c02c64ad8c0cc9609a39ce5767c2cc05a16762`; publish dry-run 389 KB, zero warnings.
- [droplets_ui_cli 0.1.0-dev.3](https://pub.dev/packages/droplets_ui_cli/versions/0.1.0-dev.3): official archive SHA-256 `e31010094d08dca4507995393bfc0258db04b9db190a570750c879b3a9ab6362`; publish dry-run 378 KB, zero warnings.
- Both archives were accepted by pub.dev and retain the verified publisher `makerr.site`. The full local release gate passed (339 runtime, 77 Gallery, 6 interop, 2 pure Widgets, 10 CLI tests plus tool tests and analyzers). The hosted runtime consumer installed the new archive and passed its analyzer and shader-rendering test. Real platform frame-rate and physical-device acceptance remain out of scope.
- Gallery evidence: the release-time intrinsic-width change of 15.39 logical pixels in Play/Pause is now continuous over 200 ms, with the existing hover/press springs and text reveal retained. The matched 60 Hz widget-test clock confirms geometry continuity, not real GPU frame performance.

The live interactive Gallery and documentation is served at [droplets.makerr.site](https://droplets.makerr.site). The new immutable archives include the current documentation URL. Older published archives remain unchanged.

## Hosted clean-consumer verification for 0.2

Both pub.dev version endpoints and downloaded archive SHA-256 values were verified. Runtime archive: 2bd42b5eaae53395f54e709560ca963bfa99ea078abc1fad5b8486662d569264 (492960 bytes). CLI archive: a39d24aeba11b13b9b502bfcc7b00cfcdf19c1a8c54c97cc417e75b2140e4541 (491846 bytes). A fresh app resolved the hosted runtime, analyzed without issues, rendered a Widgets-only glass surface and interactive button, and loaded gamma-aware frost assets. Hosted CLI activation succeeded, and a separate clean app installed Carousel, Tabs and Action Target with examples and copied shaders; its analysis passed without the runtime package dependency.
