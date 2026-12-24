# Release input custody audit (2026-12-09)

Scope: root engineering checks only. This is not an acceptance-status change,
legal opinion, publishable package, signed artifact, tag or release approval.
The PRD phase-7 and §§16–17 requirements remain normative.

## Verified local evidence

The source-25 independent consumer report and API generation/check report
were read without altering the retained evidence. Both record status
`passed` and source digest
`7ff004d55ba8a01dc7a9c72e1d1b1760de4737a73c5b9df31986e75e8cd4f7fc`.
The consumer report records verified SDK and dependency custody. The API
report records the generated baseline hash. The three corresponding live
files were independently hashed and match the retained reports:

| Artifact | SHA-256 |
| --- | --- |
| `docs/public-api-snapshot.json` | `85662028aad145a351141199e3545d9ce6724ec10ec1eec8ad3818890cb19a06` |
| `experiments/clean_consumer/pubspec.lock` | `7d41160536e17d8a1c5ec3a5d6f220ccbd1732fcddb6fd9029e7eaf943227ccd` |
| `tool/api_snapshot/pubspec.lock` | `8fb768b7fb3bd281f03613392a6440bcb5f68d97221a84c32954274395fc9b17` |

Retained evidence paths on the research host, relative to
`D:/liquid-reference-pinned-54339a38/`:

- `source25-clean-consumer-1/evidence/validation.json`, SHA-256
  `d822bb649dc5edec3cd384c109d93d7ee12f2cd8ef0ac13866bc59d293b94492`.
- `source25-api-snapshot-2/report.json`, SHA-256
  `3527bc92d1b7542d0c929eb4f4e8382e972a1fbd440df7b4e15d6e44c4ef4f70`.

The integrated release run is separate; this audit does not read an active
run as a finished result. The local known-source notice check passed, including
all seven physically present locks, API baseline, source-only notice and
asset custody. The strict check failed because the above three inputs were
not yet checked into Git. This is a concrete commit-review prerequisite,
not a missing-file failure or permission to fabricate replacements.

All four notices retain the identical archived glimm MIT text, checked by
SHA-256 `77857966ba6e2e8d39cbc9f910f3044568d8b4ea52da9c87b03fd9e64f648f55`.
The historical archive evidence covers the verified published shader
expression; it does not establish the exact website/demo lineage or all
other borrowed material. See [third-party ledger](third-party-license-ledger.md).

## New root-only CI checks

The eight pinned SDK jobs now check the actual SDK before dependency
resolution and again after their work: selected launcher root, framework
Git HEAD, engine and Dart cache stamps, actual Flutter machine version and
hashes of launcher, VM, Flutter tools snapshot and stamps. They retain
pre/post JSON reports. The latest-stable job remains explicitly advisory,
and no installed SDK is repaired or upgraded by the checker. These are
selected identity/byte checks, not a complete SDK/engine/toolchain attestation.
GitHub runner execution and the platform-specific paths still need real CI
verification; mutable action tags and hosted runner images remain externally
reviewed dependencies.

The build matrix audits actual notice/font bytes, not merely source asset
declarations. The APK check reads the actual ZIP member
`assets/flutter_assets/NOTICE.md` and all known font/license members,
rejects duplicate names and records APK and asset hashes. The Windows,
Linux, macOS and unsigned iOS builds locate exactly one target-specific
Flutter asset root, reject missing/ambiguous roots and compare all known
asset bytes. Both documentation and diagnostics web bundles are checked.
Native asset reports cover the known assets, not a whole binary manifest,
and no build or signing was performed for this audit.

A separate source-preview job constructs and reopens deterministic internal
ZIPs from tracked clean package source. It classifies root paths, includes
only package metadata, Dart library sources and reviewed shader extensions,
requires all declared shader files and the actual complete notice blocks,
excludes example/test/tool/build material, checks obvious credential
markers and records each included file, excluded tracked path and archive
SHA-256. It uploads only the JSON evidence, not the ZIPs. The preview
explicitly reports `publishable: false`. This is deliberately **not** the
package manager's archive selection or `flutter pub publish --dry-run`;
no claim of equivalent publish payload or comprehensive secret scanning
is made.

### Reproduction

From a clean, reviewed checkout, with Python 3.11+:

```powershell
python -B -m unittest discover -s tool -p test_audit_release_inputs.py
python -B -m unittest discover -s tool -p test_check_notice_custody.py
python -B tool/check_notice_custody.py --require-tracked-locks
python -B tool/audit_release_inputs.py source --out D:/fresh-source-preview
# Use the actual existing native build directory, not a staged fake:
python -B tool/audit_release_inputs.py bundle --target windows --build D:/actual/example/build --out D:/windows-assets.json
```

The SDK mode is invoked only in an authorized SDK execution slot after
installing the exact pinned SDK, and may invoke its version command:

```powershell
python -B tool/audit_release_inputs.py sdk --out D:/sdk-before.json
# Run the actual pinned CI/validation commands in the approved slot.
python -B tool/audit_release_inputs.py sdk --before D:/sdk-before.json --out D:/sdk-after.json
```

Eight new lightweight tests passed locally: synthetic SDK wrong identity,
wrong stamp and monitored-byte drift, actual source asset comparisons against
synthetic target-layout fixtures, missing/changed APK/native assets,
reproducible preview, unexpected paths, credential markers, missing shader
and publication-guard rejection. All ten existing notice tests also passed.
The synthetic layouts are tests of the auditor, not platform evidence. No
Flutter, Dart, build, packaging registry, browser or remote CI command ran.
The working package tree was actively changing, so the actual clean-checkout
source preview is not asserted to have passed here.

## Remaining gates and required authority

| PRD scope | What remains |
| --- | --- |
| Phase 7: API/clean consumer | Source-25 scoped passes above; review and commit the exact three inputs and run clean external CI. No historical compatibility decision is inferred. |
| Research/license P0 | Historical full notices are present, but exact glimm website/demo revision and any other inherited expression still require source/rightsholder confirmation or approved removal/reimplementation. Complete exact transitive SDK/dependency, font/icon and built-artifact license inventory and legal review. |
| Original-code license | Owner must select the copyright holder and distribution terms; baseline LICENSE is a development placeholder, GPU LICENSE and CHANGELOG are absent. Do not choose these on behalf of the owner. |
| Package readiness | Both pubspecs intentionally say `publish_to: none`; repository/homepage metadata absent; no .pubignore policy reviewed; optional GPU has a local path dependency and experimental SDK dependency. Decide intended baseline/optional distribution scope and dependency strategy, verify registry identity/name availability via authorized read-only check, review the real package-manager payload and secret scan. Only after appropriate metadata/licensing decisions, use a nonpublishing pub dry-run on an isolated candidate; do not remove publication guards in the live tree merely to pass a dry-run. |
| CI §16.2 | No configured remote was found. Run the actual PR/build/test matrix on authorized Windows/Linux/macOS hosts, retain failures/skips and logs/artifacts, independently review action commit pins and CI environment. Existing optional/advisory jobs do not establish baseline parity. |
| Platform/device evidence | Current Windows and local browser evidence is limited to its recorded source/renderer. Android APK build is not physical Android testing; unsigned iOS build/simulator is not physical iPhone/iPad testing. Real Android and iOS devices, macOS/Linux hosts, supported backend/renderer evidence, manual assistive-technology checks and sustained physical GPU/lifecycle/benchmark captures remain required where not already separately demonstrated. No simulator, software browser or desktop test substitutes for hardware. |
| Release artifact custody | New checks are scoped to known notice/font bytes and internal source preview. Complete actual artifact manifests and reproducibility, native/optional extension notice custody, exhaustive secrets/vulnerability review and real pub dry-run remain pending. |
| Publication/signing/tagging | Explicitly excluded; no publish, signature, tag, push or credential use. Existing build matrix can perform platform-default development signing; it is not a production signing or distribution step. |

Owner approval and real device/CI access are external dependencies; they
cannot be created by a local static check. No normative gate is promoted.
