# Optional GPU dependency and distribution custody

2026-12-09. Root-only audit and execution handoff; no acceptance promotion,
legal decision, release, signing, tagging or SDK execution in this audit.
PRD phase 6, phase 7 and §§16–17 remain normative.

## Actual local inputs and retained evidence

The strict existing `python -B tool/check_notice_custody.py --require-tracked-locks`
check passed, including all seven locks and the committed API baseline. This
is known-source custody only. The following actual live locks and existing
package configurations were inspected:

| Scope | Lock dependencies (hosted / SDK / path) | Lock SHA-256 |
| --- | --- | --- |
| `pkg/liquid_ui_gpu` | 33 (27 / 5 / 1) | `9470d144393013181f991864ea949aa3cb8a205f88f2bc358f57c0164a83d1db` |
| `pkg/liquid_ui_gpu/example` | 43 (33 / 8 / 2) | `71d6e6a6fbfaa3c581cab7aeccb99abcf37396e1eb48957b2ab7e4efe528f43d` |
| `experiments/flutter_gpu_probe` | 37 (30 / 7 / 0) | `f5ac09d0dd60f811b4b18907d5d92589e723e26cb8e3f1945f557fa4b8125ad7` |

Each existing configuration names exactly its lock dependencies plus the
local project (34/44/38 names respectively). Their actual config hashes:

| Scope | `.dart_tool/package_config.json` SHA-256 |
| --- | --- |
| GPU package | `4b354fab1f7ebfe2ebe4f7e0d804e835ee895c8a9cc886f88d4e4c1f7e59d35b` |
| GPU example | `43ef95f485bd26b9518beb4f3358380759532d56c2d08a03f7863b568003cac5` |
| GPU probe | `a04ef3d4dd0e922d2ea4d4b34ac1050e6bfed242fe964d7baca2a427fa8205ba` |

All three configurations are stale with respect to the restored pinned SDK.
They claim Flutter 3.50.0 / Dart 3.14.0, but their actual SDK roots point
at `/home/developer/develop/flutter`, whose read-only HEAD, engine version
and Dart version stamp are now respectively
`7ba05ddf9b7af365a5d690bd7c42718d74a17a75`,
`243fd893673d44defeb76ee3f6d310a5f386b419` and `3.14.2`.
Do not use these configurations for pinned release acceptance. The restored
D: SDK has the required framework HEAD
`ab2912035e160d9cad6306df307576da6128ebdb`.

All currently resolved hosted package roots, versions and root license
presence matched their locks. In addition, all 27 GPU package hosted
identities matched source25 API-target retained hosted identities and all
33 GPU example hosted identities matched source27 pre-native example
hosted identities, including recorded archive hash declarations and every
previously inventoried notice byte hash. This is an actual cross-check of
shared hosted cache contents, not a GPU-specific resolved-byte manifest
or an upstream archive re-verification.

The bounded retained scan covered 27 dependency/manifest JSON candidates
from D: run/evidence directories and repository reference dependency
manifests. No GPU package/example/probe resolved file manifest was found.
The source26 GPU internal ZIP (13 members, independently verified in
[dependency-notice-custody-audit.md](dependency-notice-custody-audit.md))
is source archive evidence, not a dependency manifest. No unrelated
baseline or consumer manifest was relabeled as GPU evidence.

The GPU dependency `flutter_gpu` lives under the restored SDK's
`bin/cache/pkg/flutter_gpu`, **not** `packages/flutter_gpu`. Its actual
pubspec SHA-256 is
`19932698b373b40bd9329d0a116d0b69b6da68994a3f26f6803f3dcc74d2baf9`.
It has no root license file there. The offline notice auditor now recognizes
only that exact cache location for this name and retains the verified
Flutter parent-license candidate without inferring applicability. The
engine/cache package's own provenance and obligations remain to review.

## Current source/shader custody

Actual tracked GPU and probe files (34 and 36 respectively) match Git
commit `46a5aa0481417534aa6b4ad0eda440bd2e3dcc27`, using exact Git
blob identities and checkout SHA-256s. The optional package's existing
four custody entries were independently checked using Python Git-blob
hashing: normalized fragment, vertex and generated binding, plus exact
compiled binary all match `shaders/production.bundle.json`.

| Actual file | SHA-256 |
| --- | --- |
| `shaders/production.shaderbundle` | `8b56cdc7d687a67e4d4831de9e88fb845b388f08e45946a4eb8f980ced0d3529` |
| `shaders/production.frag` | `521f666a8769982d1014bfedb2a792cb8088a825ee6f9a4e56c60561a2c0e500` |
| `shaders/production.bundle.json` | `e85234e35393c73476495d448857fdf9542162c29c328516b979761d9b12316f` |
| `NOTICE.md` | `efcad958d5986b184c925821add1a6e2bcfd48baf8fb1b69a142d77e18d8b239` |

The README's earlier copied-fragment/bundle hashes are historical, not the
current custody record. No recompilation, source-derivation rerun or
compiler authentication is claimed by the hash check. The previous
Windows optical and lifecycle results remain source-specific.

## Authorized next isolated resolution

The new root runner copies the exact selected baseline snapshot and
the GPU package/example tracked checkout bytes matching an explicit
Git commit. It requires their actual locks, a fresh D: output, explicit
restored SDK root and actual existing pub cache. It never copies a
live package_config. It records source identity, checkout Git objects,
source/lock hashes, SDK/command evidence, actual package_config paths
and complete resolved file inventories using the existing package byte
helper, plus exact license-like files with the existing notice auditor.
It verifies SDK identity before/after every command and compares the
final actual closure to the captured one. The only resolving commands
are `flutter pub get --offline --enforce-lockfile` in the copied
GPU package and example. The optional probe is a separate opt-in.
No native runner preparation, test, compilation, build or distribution
is performed. Offline pub resolution is not a network firewall; the
operator must use an already restored complete SDK/cache in the exclusive
slot and treat any missing artifact as a blocker.

After the current exclusive run has released the SDK, for example:

```powershell
$base = 'D:/liquid-reference-pinned-54339a38'
python -B tool/reference_capture/validate_gpu_dependency_custody.py `
  --snapshot "$base/flutter-integrated-source-28" `
  --source-digest 0859982376c671dbf46dae40ac4c6b6d642329f6dea32fb8b748c9ffd0e9b6c6 `
  --gpu-head 46a5aa0481417534aa6b4ad0eda440bd2e3dcc27 `
  --flutter-root "$base/sdk-3.50.0/flutter" `
  --pub-cache "$env:LOCALAPPDATA/Pub/Cache" `
  --out "$base/gpu-dependency-custody-1"
```

The source28 digest above is read from its existing identity; the runner
will verify all source bytes at invocation. Substitute only an explicitly
chosen immutable successor and its recorded digest. Use a fresh output
if a prior attempt exists. Add `--include-probe` only when its separate
scope is wanted; any generated tracked probe source drift fails closed.
Review `evidence/report.json`, source identity, manifest and raw notice
hashes. The runner reports distribution approval false. No actual
GPU resolution was executed for this audit.

Lightweight validation:

```powershell
python -B -m unittest discover -s tool -p test_audit_dependency_notices.py
python -B -m unittest discover -s tool/reference_capture -p test_validate_gpu_dependency_custody.py
```

Eight notice and six runner synthetic tests passed. The real tracked
source and shader hashes above were verified separately without an SDK
command.

## Actionable remaining gates

1. Run isolated GPU dependency custody above; retain actual manifest/lock
   and notice identities. Audit SDK/engine/cache package provenance and
   embedded source headers, complete original archive and security review.
   The restored GPU package has no own root license; do not infer rights
   from a parent-license candidate.
2. In a subsequent authorized slot, run `pkg/liquid_ui_gpu/tool/prepare.dart
   --check`, custody regression, locked analyze/unit/native lifecycle and
   optical comparison against the same frozen baseline. PRD phase 6
   requires measured benefit without fidelity/freshness loss; if not
   proven keep experimental. Reconcile actual generated shader provenance
   and old README hashes; do not just rewrite record hashes. Capture
   physical device/backend and sustained performance evidence.
3. Review `.github/workflows/ci.yml` optional-gpu job against an actual
   authorized external run. Its legacy `example/tool/prepare_windows.ps1`
   invokes plain `flutter pub get` despite CI's preceding enforced
   resolution. Final lock drift checks exist; eliminate the implicit
   resolver in a separately approved package edit and retain actual
   native runtime artifact/notice evidence. The optional GPU example has
   no local NOTICE or LICENSE; shipping obligations must be reviewed in
   the actual host bundle. No configured Git remote was found. Verify
   external action pins and run the complete supported CI/platform matrix,
   not merely local Windows tests. The GPU probe remains advisory.
4. Owner/legal: choose original copyright holder and terms, resolve exact
   glimm website/demo and other inherited expression, review dependency
   notices and intended redistribution. Keep baseline LICENSE placeholder
   and missing GPU LICENSE/CHANGELOG as blockers, not licenses inferred
   from upstream MIT. Both packages remain `publish_to: none`.
5. Package metadata/release strategy: review missing repository/homepage
   and .pubignore policy, GPU local path dependency on baseline and
   experimental SDK dependency, registry name availability and actual
   package-manager payload. Source26 internal preview is not pub dry-run.
   After owner decisions, run nonpublishing dry-run on an isolated
   candidate, retain full actual package/native artifact manifests,
   source/runtime notices, secret/vulnerability review and reproducibility
   evidence. Obtain separate authorization for any actual publishing,
   signing or tagging.

No source28 integrated/native acceptance inference follows from this audit.
