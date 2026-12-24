# Retained dependency notice custody (2026-12-09)

This is independent, offline evidence for PRD phase 7 and §§16–17. It does
not select a license, change any acceptance status, approve distribution,
or claim that every installed dependency is shipped in a release.

## Source33 current offline notice and web bundle audit (2026-12-10)

The current passing integrated, independent consumer and generated API runs
share source digest
`50366a1cffe41a8b591273e876bf56e9a163b70b218e72039a049e0f9aa54b4e`.
Their exact retained pre-build/pre-test dependency manifests, corresponding
locks and pinned SDK were used for four fresh actual notice audits. All
four exited zero, with exact notice bytes retained and distribution approval
false. Paths are relative to `D:/liquid-reference-pinned-54339a38/`.

| Input manifest | SHA-256 |
| --- | --- |
| `source33-integrated-release-1/dependency-before-native.json` | `e86935154e0f0202574522ca405f33b0bde4712b1ad9d42235ea93671d92efcd` |
| `source33-api-1/dependency-before.json` (tool and target) | `d8d6f72da8a3c812e4ff9d07a6aa2a3a83ec5420ed6854ff1f35e0ab7c999887` |
| `source33-clean-consumer-1/evidence/dependency-before.json` | `f17ce712fd1178ba62a410aa8faeb228ecadef43b4f506a617b5b45efff44e00` |

| Actual inventory | Packages | Exact notice blobs | SHA-256 |
| --- | ---: | ---: | --- |
| `source33-notice-audit-1/inventory.json` | 42 | 27 | `0ddde02114c2cad5465286c70e3944a617927830496e6523f1dacfb83c541d23` |
| `source33-notice-api-tool-1/inventory.json` | 19 | 11 | `2cbe3ebd7c6323426ae7df98c384d9d98b388d511b995fa7bffeca577eec828d` |
| `source33-notice-api-target-1/inventory.json` | 32 | 21 | `c82e63f257503ab0826dce99344ea1e5907685382c7be5b960c7914c79231d63` |
| `source33-notice-consumer-1/inventory.json` | 33 | 21 | `d90bfb3a8828c6c433ed67b0fc543faae9251d84295820ff978ecf57b9c8ac20` |

Actual `audit_release_inputs.py bundle --target web` against the frozen
source33 `example/build/docs-web` also passed, verifying the eight known
notice/font assets. Output `source33-web-bundle-audit-1.json` SHA-256
`196c5f1f7234b39c25396c8e7e4ccacb08868658e44a5e558ca4b1a42bb50938`.
The source33 example lock SHA-256 is
`cf66e16c17ca06981935b077b172b2f86718e00917bd9ed88da0c99830d0a628`.
These are offline resolved-inventory and known shipped-asset checks only.
Native/GPU artifact custody, exhaustive shipping reachability and legal
applicability/authorization remain separate; no license decision or
publication follows. See source33 checkpoint (historical archived revision 95f69352b075e4bdff574cb80312df72b2eb18a5; source path docs/rc1-source9-checkpoint.md, not part of the public Git history).

## Actual retained input and output identity

The following audits were run using the exact archived dependency manifests
and generated locks. No Flutter/Dart command, resolver, network request,
build, or historical evidence edit was made. The source-25 manifests are
bound to the passing independent API and clean consumer reports. The
source-27 example manifest is specifically the pre-native dependency
inventory; this audit makes no assertion about the outcome of that
integrated release run.

All paths below are relative to
`D:/liquid-reference-pinned-54339a38/`. The SDK was the separately restored
`sdk-3.50.0/flutter`, not the shared installation.

| Input manifest | SHA-256 |
| --- | --- |
| `source25-api-snapshot-2/dependency-before.json` (tool and target sections) | `1c139898f39a2d19f4d04ba1a012f4f8ad5f7bbe63ede8f0ee1f5dc43b2d4acd` |
| `source25-clean-consumer-1/evidence/dependency-before.json` | `7ed1bce079387f64c43882b95fad08cf08d6b8259491c3f3427b0614d1dfe25e` |
| `source27-integrated-release-1/dependency-before-native.json` | `3f359e7ea943d57eb2dd0e34e0e4aa39a4535f9198f49419d3a71772de0a2b6a` |

These hashes match the associated retained run report's dependency-before
reference. Each audit additionally verified the actual lock bytes against
the manifest's lock hash, exact package-name closure, installed pubspec
names and hosted versions, and the recorded notice file path, length and
SHA-256. Each generated inventory has the following identity:

| New evidence directory (each contains inventory.json and raw SHA-named text blobs) | Resolved packages (hosted / SDK / local) | Distinct notice blobs | inventory.json SHA-256 |
| --- | --- | --- | --- |
| `dependency-notice-audit-1-api-tool` | 19 (18 / 0 / 1) | 11 | `89e114846467228d234dab44f6127a85c6d6f5e9b4d5f8b9b0a236bcb0b15a6a` |
| `dependency-notice-audit-1-api-target` | 32 (27 / 4 / 1) | 21 | `0e570807e1e1d8c3a8f036082dea2652e8c2c1893ab1b9c925fc2d831c144fe3` |
| `dependency-notice-audit-1-consumer` | 33 (27 / 4 / 2) | 21 | `90651388168f85c98a14df9f8eae35128a18e7f430c9a1d96fb7f858f0513579` |
| `dependency-notice-audit-1-example` | 42 (33 / 7 / 2) | 27 | `88f7f0cfbce86bd3eca793270aed3caf6f663bdab20c6b4fb65ae802e9826716` |

Across the four scopes there are 50 distinct external
`(name, locked version, source)` identities and 29 distinct notice byte
blobs, including local-project notices. These are not counts of distinct
licenses or shipped packages. All hosted dependency root license files
were present and matched the retained file inventory. The nested
`crypto/third_party/wycheproof/LICENSE` and `intl/PATENTS` were also retained.
The 1,331,982-byte `sky_engine/license` is an aggregated notice, retained
without truncation or rewriting, SHA-256
`0d5050142d6b4605704d8844fcd5656ac23e718cf8f7d1e41149950da5edb4ef`.

Five SDK package roots lack their own root license file in these manifests:
`flutter_driver`, `flutter_localizations`, `flutter_test`,
`fuchsia_remote_debug_protocol` and `integration_test`. The tool records a
verified parent-license candidate, not automatic legal inheritance. The
actual Flutter root LICENSE is 1,544 bytes, SHA-256
`a3a9fd82f800a47377f7d3f60c60a5c91cae0495be8f329031e1448ce0f5dab9`;
its CRLF-normalized text matches the LICENSE Git object at the pinned
framework HEAD. The raw Git text SHA-256 is
`a598db94b6290ffbe10b5ecf911057b6a943351c727fdda9e5f2891d68700a20`.
No local original-code license status was promoted.

## Source30 exact dependency and documentation-web custody

Source30 is a separate retained integrated release run; it does not
supersede the earlier scope-specific API/consumer or source26 preview
evidence. The retained `source30-integrated-release-1/validation.json`
records `passed`, with source digest
`99e8f1fd327d124e9853cb74b468d5ccecfe64ed9c2665c91f5e68c2c0591e8d`,
finished UTC `2026-12-09T20:31:57.2421254Z`. All twelve recorded step
exit codes were zero. The actual report, dependency manifests and lock
were independently rehashed read-only:

| Retained input or report (relative to the D: evidence root above) | SHA-256 |
| --- | --- |
| `source30-integrated-release-1/validation.json` | `28dfce9ff5325c16bfbfb9c1d8d6de732524902b70581808a7cfe7e2cc881a2a` |
| `source30-integrated-release-1/dependency-before-native.json` | `e9f120dadf182fa37c9c96ce95d949abce0e5026e892fff5de56b61cf6759951` |
| `source30-integrated-release-1/dependency-after-build.json` | `e859adb2c9a81a9ba1e888920b96febecb7b57057905adf002d69f2b1cf983ff` |
| `source30-integrated-release-1/dependency-after-build-transition.json` | `959b3a01f920be95711926c941318fcef687360d34d11bedd2719a3ed047b5a8` |
| `flutter-integrated-source-30/liquid_ui/example/pubspec.lock` | `cf66e16c17ca06981935b077b172b2f86718e00917bd9ed88da0c99830d0a628` |
| `source30-notice-audit-2/inventory.json` | `f4f693e032e53657e5e2308224c141ce71d89df60724cceea1a4474b9ad2db56` |
| `source30-web-bundle-audit-1` (JSON file, no extension) | `c57c3e7a9095e4de780fcc5660330aebd8a9f72d112008e976ea353fefdfc0a8` |

The notice audit covers the actual **42 resolved packages** (33 hosted,
7 SDK, 1 path dependency and the example project), with **27 distinct
notice text blobs**. The inventory records `inventoryVerified: true`
and `distributionApproved: false`. The pre-native manifest and lock
hashes match the inventory, and the manifest/transition hashes match
the integrated report's custody record. Independently rerunning the
notice inspector in memory against the retained manifest, actual
resolved files and exact lock reproduced every package row in the
existing report, and every one of the 27 raw SHA-named text files
matched the actual bytes and recorded hash. The retained files were
not rewritten. This is a pre-native resolved dependency notice scope,
not a production-only dependency or redistribution inventory.

The web report records eight known assets in the actual
`flutter-integrated-source-30/liquid_ui/example/build/docs-web/assets`
directory. Each was independently read, rehashed, checked against the
recorded byte length, and compared byte-for-byte with its source under
the frozen example:

| Asset | Bytes |
| --- | ---: |
| `NOTICE.md` | 18,022 |
| `assets/fonts/Geist-OFL.txt` | 4,387 |
| `assets/fonts/GeistMono-OFL.txt` | 4,387 |
| `assets/fonts/CalSans-OFL.txt` | 4,381 |
| `assets/licenses/hugeicons.txt` | 1,066 |
| `assets/fonts/Geist.ttf` | 169,056 |
| `assets/fonts/GeistMono.ttf` | 171,948 |
| `assets/fonts/CalSans.ttf` | 756,388 |

The built example NOTICE SHA-256 is
`9881bc00f1268ed36d3e93f733999cff56ca9e457834ed52a75e4377a92b5153`.
Separately, the actual generated web `assets/NOTICES` is 1,385,477
bytes, SHA-256
`1ef1ec178b533419bacd7d391ce9f3531cc4628b79b9c5837fba3e2e43ce35f0`;
`assets/AssetManifest.bin` is 12,384 bytes, SHA-256
`d9ceb304ed487ee61e93ca743ac872a48240f71d0dfcb487b0c2a9ca646bb8e2`.
These two additional actual-file hashes were independently observed;
neither was part of the eight-asset audit report. The generated
`NOTICES` is not identical to the authored NOTICE and does not
contain the glimm copyright string, which is instead retained in
the separately shipped authored NOTICE. This observation is not a
conclusion about required notice placement or license compliance.
The source30 evidence is documentation-web only: it does not
establish diagnostics-web, native release artifact or optional GPU
shipment custody, nor exhaustive generated-license applicability.

## Existing distribution preview checked independently

The retained `source26-source-preview-1/source-preview-report.json`
(SHA-256 `95ab6094ddfec914aab3e30de52abccc8f65924997700371f5c262ae83bf1a10`)
records `publishable: false`. Both actual ZIPs were opened read-only,
their complete member ordering compared with the report, and every member's
size and hash independently verified:

| Source26 internal preview | Members | ZIP SHA-256 |
| --- | ---: | --- |
| liquid_ui | 124 | `3f4e8b7c4a43c116e0a06c2d24122933822549636e1afa0ff0240ad5943d31a5` |
| liquid_ui_gpu | 13 | `ff72dc20049883b0e64ed292f51c7793d805f5651bfb3e867c4d8588106b9305` |

This closes verification of these retained internal archives only. It is
not a pub archive, real pub dry-run, or source30 artifact.

### Source-preview tooling review

The existing preview job intentionally constructs restricted,
deterministic, nonpublishable internal ZIPs. It rejects unreviewed
payload paths, missing declared shaders, changed notice blocks and
obvious credential markers; it uploads the report rather than the
archives. It excludes examples/tests/tools, which is not necessarily
what a real package-manager archive would contain.

The former report identified actual member hashes but not the Git
commit or per-member Git objects. A preflight Git diff alone also did
not prove that checkout bytes read later still matched the committed
objects or that the first archive remained unchanged after constructing
the second. The targeted update to `tool/audit_release_inputs.py` now
selects an explicit current HEAD, reads its actual committed tree,
rejects unsupported objects/case collisions, verifies each selected
checkout payload against its Git blob (only UTF-8 textual CRLF-to-LF
conversion is permitted; binary shader bundles require exact Git bytes),
records the commit and per-member blob/checkout SHA-256 in schema 2,
and rechecks source inventory, member bytes, both archive hashes and
HEAD after the full batch. Output must be a fresh directory separate
from the checkout. Existing publication guards remain unchanged.

Twelve release-audit tests passed (including four new blob binding,
binary/text normalization, source-after-write drift and output-overlap
negative controls), and all eight dependency-auditor tests passed.
The strict `python -B tool/check_notice_custody.py --require-tracked-locks`
gate also passed with all seven actual locks and committed API baseline.
No fresh actual ZIP preview was produced during this audit because
the live baseline has concurrent modified/untracked source files.
The new committed-tree reader was exercised read-only against actual
HEAD `82a5f7caeb898ea48f2d79a0e54f0030b4d70d6e`: 124 baseline and 13 GPU
allowlisted candidates were identified; the baseline
`lib/src/foundation/liquid_group.dart` correctly differed from its
committed blob during active development, while all 13 GPU candidates
matched. No dirty checkout preview was accepted.
The source26 archives and source30 retained evidence are untouched.
After a new clean reviewed commit, use:

```powershell
python -B -m unittest discover -s tool -p test_audit_release_inputs.py
python -B tool/audit_release_inputs.py source --out D:/fresh-reviewed-source-preview
```

This is internal byte custody, not `flutter pub publish --dry-run`.

## Reproduce the offline audit

Run with the exact retained manifest, associated lock, project name and
selected SDK, and a fresh disjoint D: output. Example:

```powershell
$base = 'D:/liquid-reference-pinned-54339a38'
python -B tool/audit_dependency_notices.py `
  --manifest "$base/source25-api-snapshot-2/dependency-before.json" `
  --manifest-sha256 1c139898f39a2d19f4d04ba1a012f4f8ad5f7bbe63ede8f0ee1f5dc43b2d4acd `
  --section tool `
  --lock "$base/source25-api-snapshot-2/stage/tool/api_snapshot/pubspec.lock" `
  --project liquid_ui_api_snapshot `
  --sdk-root "$base/sdk-3.50.0/flutter" `
  --out "$base/fresh-dependency-notice-audit"
python -B -m unittest discover -s tool -p test_audit_dependency_notices.py
```

The other audited project names are `liquid_ui` (API target section,
`stage/pkg/liquid_ui/pubspec.lock`), `liquid_ui_clean_consumer` (flat
manifest, retained `evidence/consumer-pubspec.lock`), and
`liquid_ui_example` (flat manifest, actual frozen
`flutter-integrated-source-27/liquid_ui/example/pubspec.lock`).
Do not substitute a newer lock or a guessed manifest hash. The auditor
uses the lock's direct-main/direct-dev/transitive classification as
recorded, without inferring runtime reachability. It verifies license-like
filename candidates at any depth in the recorded dependency inventory;
embedded source headers or arbitrarily named licenses need separate review.
The original seven focused synthetic tests passed; they exercise successful nested
notice retention and rejection of drift, missing root license, wrong path,
wrong closure, wrong installed version and traversal. The eighth checks
the exact `flutter_gpu` SDK cache root. To reproduce the source30 inventory
in a new output directory (never overwrite its original):

```powershell
python -B tool/audit_dependency_notices.py `
  --manifest "$base/source30-integrated-release-1/dependency-before-native.json" `
  --manifest-sha256 e9f120dadf182fa37c9c96ce95d949abce0e5026e892fff5de56b61cf6759951 `
  --lock "$base/flutter-integrated-source-30/liquid_ui/example/pubspec.lock" `
  --project liquid_ui_example `
  --sdk-root "$base/sdk-3.50.0/flutter" `
  --out "$base/fresh-source30-notice-review"
```

## CI and release gate reconciliation

Reviewed the actual root `.github/workflows/ci.yml` and PRD phase 7,
§16.1–16.3 and §17. The workflow has push, pull-request and manual
triggers, read-only contents permission and checkout credential
persistence disabled. Existing known-source notice, source-preview,
API snapshot and clean-consumer jobs, pinned checks, six-target build
matrix, native desktop integration, iOS simulator, advisory latest
stable and GPU probe and independently staged optional GPU job are
implemented. The pinned SDK/asset evidence and lock checks are
useful engineering guards; no actual external CI run is established
here. No Git remote was configured in the inspected checkout.

| PRD requirement | Concrete remaining work / prerequisite |
| --- | --- |
| §16.2 external pinned/minimum/latest CI | Authorize and provision actual remote CI and device hosts; verify action commit SHAs instead of mutable major tags and record runner/toolchain identity. Confirm minimum-supported SDK and run that matrix if it differs from the pinned SDK. Latest-stable and GPU-probe jobs are advisory, not baseline parity. Review required-check policy so experimental optional GPU failure does not block the approved portable scope; the optional-gpu job itself is not marked continue-on-error. |
| §16.1 coverage and source validation | Existing unit/widget, shader/ABI, API and consumer gates are not a current-source proof of the ≥85% testable pure-Dart core target; no `--coverage` gate is present in CI. Run scoped coverage and review actual uncovered branches. |
| §16.2 scheduled/release candidate | No schedule trigger, dedicated physical-device benchmark job or pub dry-run job is present. Set up authorized physical hosts/devices, lifecycle/optical/cross-backend and sustained workloads, retain raw artifacts, failures/skips and exact identity. Existing manual workflow dispatch is not scheduled device execution. |
| Dependency/security audit | CI known-source checker covers checked-in locks/notices, not every installed archive or runtime-native dependency. Reproduce manifest-bound notice inventory for selected release closures and optional GPU, review exact SDK/engine and generated notice obligations, verify original archives and perform independently authorized vulnerability/secret review. |
| §17 packaging/reproducibility | Generate current reviewed internal preview after commit, then inspect actual package-manager payload and full native/web artifacts including generated license assets and exact release manifests. No actual current pub dry-run is evidenced. Source30 documentation-web eight-asset check and generated notice hash are scoped, not full artifact reproducibility. |
| Owner authorization | Resolve inherited expression and original license decisions, intended redistribution scope, metadata and optional extension dependencies before dry-run candidate approval. No publication, signing, tag or push is authorized. |

Existing `source30-gpu-native-stage-1` is a separate native staging
directory; its native-evidence directory had no top-level report at
inspection. Do not infer actual GPU closure or performance from staging.
See the independent GPU readiness and benchmark procedures for required
execution. This audit makes no changes to CI orchestration or shared
acceptance status.

## Remaining exact blockers

- **License applicability and approval:** original-code copyright holder and
  license remain owner decisions. Historical glimm notice is present for
  the matched published expression; exact demo lineage and other inherited
  material remain unresolved. A full notice/obligation review, including
  patent notices and nested third-party terms, must assess actual intended
  distribution. Filename and byte custody alone do not constitute clearance.
- **Archive provenance and security:** locked hosted archive SHA-256 values
  are recorded as declarations; this audit does not reconstruct or verify
  every original upstream archive, rehash every installed source file, or
  scan for vulnerabilities. Independently verify any missing upstream
  archive identity, complete license/embedded-header and vulnerability
  review, including SDK/Dart/engine/toolchain and platform-native
  dependencies. Optional GPU resolved dependency/notice inventory is not
  covered by the baseline/tool/consumer/example audited closures; its separate lock, actual resolved
  tree, shader bundle and native artifact need their own retained evidence.
- **Actual shipment:** inspect notices in each final source/native/web
  deliverable, including runtime-generated license bundles, and compare
  exact runtime dependency inventory rather than treating all test/dev
  dependencies as shipped. The existing known-asset checker is not a
  complete distribution manifest. Full device/platform evidence remains
  separately necessary; no physical-device pass follows from this audit.
- **Package readiness and authority:** retain `publish_to: none` until
  explicit authorization. Owner-selected original-code license, GPU
  LICENSE/CHANGELOG, metadata, package-manager inclusion policy, registry
  identity/name availability, optional GPU dependency/release strategy,
  real isolated nonpublishing dry-run and complete artifact manifests remain
  necessary. External CI execution, action pin verification and actual
  target-platform/device acceptance remain separate.

No publish, sign, tag, license selection, registry lookup or acceptance
promotion was performed.
