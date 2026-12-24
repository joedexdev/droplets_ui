# Public source and evidence custody

The independent public development-preview snapshot contains reviewed current project code and documentation, not the preceding private Git objects, raw third-party reference media or raw private captures. Original history stays in the private archive.

- The current hosted versions are runtime **0.1.0-dev.1** and CLI **0.1.0-dev.2**. Use `dart install droplets_ui_cli@0.1.0-dev.2` then `droplet add button`. Only the CLI changed; both originally launched at 0.1.0-dev.1. Each carries MIT original-code LICENSE, NOTICE and Credits; the source installer includes notices in consumer-owned source. Both uploads were explicitly authorized and independently verified.
- See the [license ledger](third-party-license-ledger.md) for provenance and required original notices. Lué Studio is credited as historical contact-form inspiration; current validation motion is independently redesigned. Old motion source files are not exported in the archival snapshots. MIT-licensed published Glimm expressions were verified and their license retained.
- Flutter runner icons: 37 stock files byte-matched to an official Flutter 3.50.4 template; [SDK license](../licenses/Flutter-SDK-LICENSE.txt) retained. Gallery fonts have applicable notices; two compiled shader bundles are from auditable shader sources.
- The README screenshot is actual native Droplets UI Gallery output. Its SHA-256 and the preserved historical pre-rename screenshot hash are recorded in the snapshot manifest.
- The four active experiments are included along with frozen benchmark code and an independent performance archive with source delta and three historical numeric results. Historical sources are not standalone builds. Manifest records original source-relative paths and hashes. Curated measurements exclude raw captures, logs, sensitive paths and incidental strings. Prior private history and raw evidence remain preserved.
- Standard Linux CI checks are separate from native/physical/platform evidence. Physical iOS/Android and native Windows/Linux stress/thermal acceptance remain deferred. A workflow definition is not a passing run.

## Published package custody

- [droplets_ui 0.1.0-dev.1](https://pub.dev/packages/droplets_ui/versions/0.1.0-dev.1): archive SHA-256 a01ffbcc515f6a29e996e9e36d93355d3f48da9685e8840f89dfefe93ef4f1b4; prepublication dry-run 389 KB compressed.
- [droplets_ui_cli 0.1.0-dev.1](https://pub.dev/packages/droplets_ui_cli/versions/0.1.0-dev.1): archive SHA-256 15337ab03dac979f14b8d836d15237d44456611dc0372b9df88e84764ec0eed6; prepublication dry-run 377 KB compressed.
- Exact released source revision: 4933587500eec4735540f110ae7e2ee9d34fc08e. Both local official Pana reports 160/160; zero dry-run warnings. The hosted consumer lock records the actual runtime archive SHA. The complete Gallery and test harnesses were excluded from the runtime publish payload. Public repo Gallery/tests use the current local source intentionally; the standalone hosted consumer uses its pinned public package and CI checks it separately. No new version or re-upload is implied by docs/CI follow-up commits.

The live interactive Gallery and documentation is served at [droplets.makerr.site](https://droplets.makerr.site). Public repository package source now has a documentation URL for the next published version; immutable 0.1.0-dev.1 pubspecs and READMEs were not re-uploaded.
