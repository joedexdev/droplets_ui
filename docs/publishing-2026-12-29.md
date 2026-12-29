# Publishing review — droplets_ui 0.2.0-dev.1 and droplets_ui_cli 0.2.0-dev.1

Reviewed 2026-12-29 in the public repository (`liquidglass_ui_public`). This is an
independent pre-publication review, not the publication itself. Root owns
`pubspec.yaml` files, versions, commits and the final publish commands; this
review did not edit them, run an actual publish, log in, print credentials,
commit, push, create worktrees, or delegate work. The older private
`docs/release-input-custody-audit.md` describes a stale pre-publication setup
(`publish_to: none`, absent metadata, different host paths) and is not used as
a gate here; the public repository has already published validated 0.1
packages and the current explicit publication authorization applies.

## 1. Version and registry state

| Package | pub.dev latest | Published versions | Local pubspec | Result |
| --- | --- | --- | --- | --- |
| `droplets_ui` | 0.1.0-dev.2 | 0.1.0-dev.1, 0.1.0-dev.2 | **0.2.0-dev.1** | No version conflict |
| `droplets_ui_cli` | 0.1.0-dev.3 | 0.1.0-dev.1, 0.1.0-dev.2, 0.1.0-dev.3 | **0.2.0-dev.1** | No version conflict |

Both local versions were kept at the instructed `0.2.0-dev.1`. Each dry-run
reports one hint that the version is not an incremental update and suggests
`0.2.0` for a breaking release; this is expected for a breaking development
prerelease and does not block publishing.

## 2. Metadata and dependency review (read-only)

- `droplets_ui`: name, description, version, `repository`
  (`https://github.com/joedexdev/droplets_ui`), `documentation`
  (`https://droplets.makerr.site`), `issue_tracker`, three topics, SDK
  `^3.14.4`, Flutter `>=3.50.4`. Runtime deps: `flutter` (SDK) and
  `intl: ^0.20.3`. Dev deps: `material_ui: ^1.14.0`, `flutter_test`,
  `flutter_lints: ^6.0.0`. Lock resolves `intl 0.20.3`, `material_ui 1.14.0`,
  `cupertino_ui 1.1.8`. 37 shader entries were declared before the in-flight
  `carousel_edge.frag` addition (see blocker below).
- `droplets_ui_cli`: name, description, version, same repository/docs/issue
  URLs, three topics, SDK `^3.14.4`, executable `droplet: droplet`. Runtime
  deps: `analyzer ^14.8.0`, `crypto ^3.0.7`, `path ^1.9.1`,
  `pub_semver ^2.2.0`, `yaml ^3.1.3`, `yaml_edit ^2.2.4`. Dev deps:
  `lints ^6.1.0`, `test ^1.32.0`.
- No path or git dependencies in either pubspec; no private package names in
  the runtime dependency graph. `material_ui` and `cupertino_ui` are dev-only
  interoperability inputs and are not shipped by `droplets_ui`; the CLI ships
  only its own Dart source and embedded canonical sources.

## 3. Payload dry-run, exclusions and content scan

Commands were run from each package directory with the repository Dart/Flutter
(`Dart 3.14.4`, `Flutter 3.50.4`):

```sh
(cd pkg/droplets_ui && dart pub publish --dry-run)
(cd pkg/droplets_ui_cli && dart pub publish --dry-run)
```

Two states were observed because other agents were editing runtime sources
during this review:

1. **Coherent snapshot (first run, ~13:56):** both commands exited `0`, with
   **0 warnings and 1 hint each** (the breaking-version hint above).
   `droplets_ui`: 447 KB compressed; `droplets_ui_cli`: 458 KB compressed.
   `pkg/droplets_ui_cli/tool/build_registry.py --check` and
   `gallery_recipes.py --check` both exited `0`; CLI `dart analyze` reported
   "No issues found!" and CLI `dart test` reported "+25: All tests passed!".
2. **Mid-edit runtime snapshot (second run, 14:03):** a parallel runtime
   change added `lib/src/controls/droplet_carousel_edge.dart` and
   `shaders/carousel_edge.frag` and modified frost shaders/controls. Both
   dry-runs now exit `65` with warnings, and registry regeneration checks fail
   (details in §3.1/§6). This snapshot is **not publishable as-is**.

Current payload contents at 14:03 (from the dry-run file tree):

- `droplets_ui` (171 files, 472 KB compressed): `README.md`, `CHANGELOG.md`,
  `LICENSE`, `NOTICE.md`, `Credits.md`, `llms.txt`, `analysis_options.yaml`,
  `pubspec.yaml`, `example/main.dart` only (the full Gallery shell, assets,
  fonts, tests, tooling and platform folders are excluded), `lib/**` Dart
  sources (public entrypoints plus `src/{blocks,controls,foundation,geometry,physics,theme}`),
  and `shaders/` fragment sources. Excluded: `.dart_tool/`, `build/`,
  `coverage/`, `test/`, `pubspec.lock`, `.metadata`, `example/{android,ios,web,macos,linux,windows,lib,assets,shaders,test,tool,integration_test}/`,
  `example/pubspec.*`, `example/{NOTICE,Credits,README}.md`,
  `example/{analysis_options.yaml,.metadata,.flutter-plugins-dependencies}`.
- `droplets_ui_cli` (19 files, 459 KB compressed): `README.md`,
  `CHANGELOG.md`, `LICENSE`, `NOTICE.md`, `Credits.md`, `llms.txt`,
  `analysis_options.yaml`, `pubspec.yaml`, `bin/droplet.dart`,
  `example/main.dart`, `gallery_commands.json`, `lib/droplets_ui_cli.dart`,
  `lib/src/{installer,migrate_dart,migration,receipt,registry,registry.g,support}.dart`.
  Excluded: `.dart_tool/`, `build/`, `coverage/`, `test/`, `tool/`,
  `integration/`, `pubspec.lock`, `.DS_Store`, `*.log`. All consumer source
  and shader files are embedded in `lib/src/registry.g.dart` (compressed
  archive), not shipped as loose files.

Verification performed on the payload:

- **Private paths / secrets scan:** parsed the 171 + 19 payload files from the
  dry-run tree and scanned for `/Users/`, `youssefdawoud`, `D:/`, `C:\`,
  `/home/`, `/private/var`, `opencode`, `liquidglass_ui_public`,
  `liquidglass_ui_private`, `accessToken`, `refreshToken`, `idToken`,
  `BEGIN ... PRIVATE KEY`, `pub-credentials`, `ghp_`, `gho_`, `AIza...`,
  `sk-...`, `password=`/`secret=`: **0 hits** in both payloads. The embedded
  registry archive was separately decoded earlier (schema 2, 38 items, 185
  payload files, 37 shaders) and also had **0 hits**; re-run after registry
  regeneration.
- **No scratch/test/build content** in either payload; `example/main.dart` is
  the only example file. No binaries in the payload.
- **Core imports** in payload Dart files resolve only to `flutter`, `intl`, or
  self (`package:droplets_ui/...`); no unexpected package imports.
- **CLI source completeness (coherent snapshot):** registry revision hash
  matched `registryRevision`; 38 items = 30 components + 4 motion (`animated-*`)
  + 4 blocks; no missing files referenced by items; every item's payload
  includes `LICENSE`, `NOTICE.md` and `Credits.md` copied to
  `lib/ui/droplet/`; only `card`, `date-reel` and `settings-card` add `intl`
  (`^0.20.3`); all four blocks have runnable examples; shader set equals the
  canonical core shader set byte-for-byte at that time; pinned upstream
  reference `54339a38f2c8df4fd52243ece1e813cc4eeeaa86`; 166 rename entries
  (157 types + 4 show helpers + 5 optional GPU exports).
- **CLI commands exercised:** `droplet list --type component` (30 ids),
  `--type motion` (4), `--type block` (4), and `droplet view settings-card`
  (block, files 97, shaders 37 at the time, deps `card, slider, dropdown-menu,
  action-button, button`, `intl ^0.20.3`, example available).
- **`.pubignore` review:** both files are correct and need no changes; the
  dry-run confirms only package metadata/source/shaders/licenses/example are
  included. `coverage/` and `build/` already excluded; nested `.dart_tool/`,
  `test/`, etc. are matched by the existing patterns.

### 3.1 In-flight runtime blocker at review close (must be resolved by root/runtime owner before publish)

The parallel carousel/frost work was uncommitted when this review closed:

- `pkg/droplets_ui/shaders/carousel_edge.frag` exists and is shipped by the dry-run
  (the whole `shaders/` directory is included), but `pkg/droplets_ui/pubspec.yaml`
  (root-owned, read-only for this review) does **not** declare
  `- shaders/carousel_edge.frag`.
- `python3 pkg/droplets_ui_cli/tool/build_registry.py --check` and
  `gallery_recipes.py --check` fail with
  `ValueError: Unresolved shader family: .../droplet_carousel_edge.dart`
  because `carousel_edge.frag` is not in the pubspec's declared shader set
  that the generator validates against. `build_registry.py` already has the
  pending one-line family mapping; `registry.g.dart` has not been regenerated.
- Core dry-run warnings: at 14:03 `dart analyze` also reported two transient
  warnings (`unused_field` `_program` in `droplet_carousel_edge.dart:245` and
  `unused_local_variable` `pc` in `droplet_tabs_optical_lens.dart:493`); the
  runtime agent cleared both by 14:04. At 14:04 the core dry-run reports one
  warning (16 checked-in files modified in git) plus the hint; the CLI dry-run
  reports one warning (3 checked-in files modified: `CHANGELOG.md`,
  `README.md`, `gallery_commands.json`) plus the hint.
- Required before publishing: finish the runtime edits; root adds the new
  shader to `pkg/droplets_ui/pubspec.yaml`; regenerate the registry
  (`python3 pkg/droplets_ui_cli/tool/build_registry.py`) and recipes
  (`python3 pkg/droplets_ui_cli/tool/gallery_recipes.py`); rerun both `--check`
  commands, CLI `dart analyze`/`dart test`, and both dry-runs from a clean
  committed tree, expecting 0 warnings (only the breaking-version hint).
  `pkg/droplets_ui/example/lib/component_catalog.dart` earlier had two
  analyzer warnings in excluded example source (`_categories`,
  `_categoryDescriptions`); they do not enter the payload and are being edited
  by the Gallery agent.

## 4. Licenses, notices and attribution

- `LICENSE`: identical MIT license, "Copyright (c) 2026 Youssef Dawoud", in
  both packages. `Credits.md`: identical in both packages. `NOTICE.md`:
  identical 12,441-byte package notice in both packages; the root
  `NOTICE.md` (25 KB, includes Gallery-only Geist font OFL text) is
  intentionally larger. Gallery fonts are not in either payload, so omitting
  Geist from the package notice matches the shipped assets.
- Package `NOTICE.md` preserves MIT texts for bilalgursen/liquid-glass,
  Distortion Waves 0.1.0, glimm (verified 1,082-byte MIT text from six npm
  archives, SHA-256 `77857966...f648f55`), Apple Accordion and Glisse, plus the
  BSD-3-Clause text for Flutter UI dependencies and attribution-only notes
  for Emil Kowalski, Lué Studio and Apple HIG.
- CLI license custody verified: every registry item includes `LICENSE`,
  `NOTICE.md` and `Credits.md` under `lib/ui/droplet/`; installer tests and the
  `dart test` run passed in the coherent snapshot.
- **Factual staleness in the package NOTICE (outside this review's edit
  scope; owner/root decision):**
  - Distortion Waves paragraph still names `liquid_sweep_decorations.dart`
    (the shipped 0.2 file is `droplet_sweep_decorations.dart`).
  - Flutter dependency paragraph says resolved `material_ui 1.13.0` and
    `cupertino_ui 1.1.8`; the current lock resolves `material_ui 1.14.0` and
    `cupertino_ui 1.1.8`.
  - The header and glimm section still state that the inventory is not a
    completed transitive dependency/legal review, that the exact glimm
    website/demo lineage is unresolved, and that the notice "does not
    establish permission for all inherited material or authorize
    distribution" / "Before distribution, complete the remaining provenance
    review...". This is the owner's existing notice wording; publication is
    explicitly authorized by the user for this release, and no reviewer gate
    is invented here, but the owner may want to update the stale file/version
    references and decide how to word the provenance caveat before upload.
  - `intl` is a normal resolved runtime dependency (fetched by pub with its own
    license) and is not vendored in the archive; it is not listed in NOTICE.

## 5. Credentials / authorization check (no secrets printed)

- `dart pub token list`: "You do not have any secret tokens for package
  repositories." (expected when publishing uses OAuth login rather than a
  manual token).
- OAuth credentials file exists at
  `~/Library/Application Support/dart/pub-credentials.json` (mode `600`,
  1499 bytes, modified Dec 24 16:33). Keys present: `accessToken`,
  `refreshToken`, `idToken`, `tokenEndpoint` (accounts.google.com),
  `scopes` (`openid`, `https://www.googleapis.com/auth/userinfo.email`),
  `expiration`. No values were printed.
- `accessToken` expiration is `2026-12-24T15:32:49.825Z`, which is **expired**
  relative to the 2026-12-29 review date; a non-empty `refreshToken` is
  present. `dart pub publish` may refresh automatically; if pub rejects the
  session, a human must run `dart pub login` in a browser. No auth browser
  flow or secret call was attempted here.
- No `PUB_*`, `DART_*`, `TOKEN` or `SECRET` environment variables are set.
- Publisher permission (`makerr.site` was the verified publisher for the 0.1
  releases per `docs/PUBLICATION.md`) is enforced by pub.dev at upload time;
  it cannot be verified locally without authenticating.

## 6. Source coherence checks executed

| Check | Command | Result |
| --- | --- | --- |
| Core clean-snapshot dry-run | `cd pkg/droplets_ui && dart pub publish --dry-run` | exit 0, 0 warnings, 1 hint (breaking version), 447 KB compressed |
| CLI clean-snapshot dry-run | `cd pkg/droplets_ui_cli && dart pub publish --dry-run` | exit 0, 0 warnings, 1 hint, 458 KB compressed |
| Core dry-run mid-edit | same at 14:04 | exit 65; 1 warning (16 modified git files; two transient analyze warnings at 14:03 cleared), 1 hint, 472 KB |
| CLI dry-run mid-edit | same at 14:04 | exit 65; 1 warning (3 modified git files), 1 hint, 459 KB |
| Registry freshness | `python3 pkg/droplets_ui_cli/tool/build_registry.py --check` | passed in clean snapshot; fails at 14:04 on in-flight `droplet_carousel_edge.dart` shader family |
| Gallery recipes freshness | `python3 pkg/droplets_ui_cli/tool/gallery_recipes.py --check` | passed in clean snapshot; fails at 14:04 as above |
| CLI analyze | `cd pkg/droplets_ui_cli && dart analyze` | No issues found (clean snapshot) |
| CLI tests | `cd pkg/droplets_ui_cli && dart test` | +25: All tests passed (clean snapshot) |
| CLI registry decode | decode `registryArchive` in `lib/src/registry.g.dart` | revision hash matches; 38 items (30/4/4); 185 payload files; 37 shaders matching core; LICENSE/NOTICE/Credits per item; `intl` only for 3 recipes |
| Core analyze | `cd pkg/droplets_ui && flutter analyze` | 2 warnings in excluded `example/lib/component_catalog.dart` (`_categories`, `_categoryDescriptions` unused); plus in-flight lib warnings noted in §3.1 |

The docs/CHANGELOG edits in this review did not change runtime source, registry,
recipes, pubspecs or licenses. No full `flutter test` suite was rerun by this
review; the clean-snapshot runtime state includes the earlier passing evidence
plus the active runtime agents' own runs. Re-run the relevant package tests
after those edits settle.

## 7. Documentation changes made in this review (owned files)

- `pkg/droplets_ui/README.md`: Hosted install (`flutter pub add
  droplets_ui:^0.2.0-dev.1` and `droplets_ui: ^0.2.0-dev.1`) with checkout
  path dependency kept as an alternative; intro now calls 0.2.0-dev.1 a
  development prerelease (not only a source preview) and states the breaking
  rename/no-alias policy; explains designed defaults (frosted `DropletCard`
  default, `DropletButton` `size`/`variant`/`styleFrom`, built-in action
  feedback, reduced-motion/high-contrast handling); documents current callback
  APIs (`Future`-returning `onPressed`/`onConfirm`, `onStarted`, `onCompleted`,
  `onError(error, stackTrace)`, `contentBuilder` with `DropletActionPhase`,
  shared `DropletActionController` + `ValueListenableBuilder`, `resetKey`);
  names the explicit `Animated` helpers (`DropletAnimatedSwap`,
  `DropletAnimatedCounter`, `DropletAnimatedReveal`, `DropletAnimatedLens<T>`,
  `DropletAnimatedMorph`, `DropletAnimatedSweep`, `DropletAnimatedGather`);
  adds an "Upgrading from 0.1" section noting no deprecated aliases and
  `DropletCard.liquidMaterial(brightness)` replacing `referenceMaterial` with
  the card default now frosted; corrects `shaders/optics.glsl` reference to
  `shaders/*.frag`; adds migration guide link.
- `pkg/droplets_ui_cli/README.md`: Hosted install (`dart install
  droplets_ui_cli@0.2.0-dev.1`) with checkout path alternative; explains the
  shadcn/ui-style owned-source workflow (real canonical Dart + shaders copied
  once into your app, then owned/edited by you, no runtime dependency on
  `droplets_ui`, Node, or a registry server); states the breaking 0.2
  `Droplet*` / `lib/ui/droplet/` / no-alias change and migrate flow; notes
  registry contents 38 items (30 components, 4 motion, 4 blocks); clarifies
  `LICENSE`/`NOTICE.md`/`Credits.md` copy to `lib/ui/droplet/`; labels
  maintainer commands repo-checkout-only; points generated-commands link at
  GitHub `main`.
- `pkg/droplets_ui/CHANGELOG.md` and `pkg/droplets_ui_cli/CHANGELOG.md`:
  expanded `0.2.0-dev.1` sections with breaking rename/motion naming/card
  factory/source-path changes, callback APIs, blocks/motion, registry/v2
  receipt/migration, and shared optics; removed the stale `Unreleased` bullets
  that still used `LiquidGroup`/`LiquidScene` names (they describe current 0.2
  APIs `DropletGroup.disjoint`/`DropletScene.painted`) and corrected CLI shader
  count wording to avoid a fixed number while the runtime shader set is
  changing.
- `.pubignore` files: reviewed, left unchanged (already match the verified
  payload scope).

### Coordination needed from root / other agents (outside this review's owned files)

- Root README still presents published `0.1.0-dev.2` / `0.1.0-dev.3` as the
  hosted versions; after publication update the version badge/links and
  mention the new `docs/publishing-2026-12-29.md` review; keep the
  `docs/migration-0.2.md` link. Root README and package README links point at
  GitHub `main`; `docs/migration-0.2.md` does not exist on `main` yet (only on
  `feature/droplet-0.2`), so merge the release changes to `main` before or
  with publication so hosted README links resolve. Other root-README target
  files checked (`docs/public-api.md`, `flutter-api-compatibility.md`,
  `performance.md`, `adr/0001-renderer-selection.md`, `STATUS.md`,
  `fidelity-overhaul-status.md`, `scene-performance.md`, `README.md`,
  `third-party-license-ledger.md`, `experiments/results/README.md`,
  `docs/media/gallery-button.png`, demo links) exist on the current branch
  (the checked subset on `main` exists except `docs/migration-0.2.md`).
- `llms.txt` (identical in both packages and shipped in both payloads) still
  pins raw GitHub links to branch `feature/droplet-0.2` for
  `gallery_commands.json`, both package READMEs, `STATUS.md`, `LICENSE` and
  `NOTICE.md`. The live site pages `/agents/getting-started.md` and
  `/agents/components/accordion.md` returned HTTP 200 at review time, and the
  branch raw URLs currently resolve, but branch-pinned links will break if
  the branch is renamed/deleted; switch to `main` (or published docs pages)
  after merge.
- Main Gallery docs agent owns `catalog_reference_content` and the CLI
  recipes. `pkg/droplets_ui_cli/gallery_commands.json` is already modified by
  that agent (uncommitted, `gallery_recipes.py` updated for new carousel/tabs
  recipes); its `--check` must be run after the final runtime/registry update.
- Root should append the new 0.2.0-dev.1 entries and archive SHA-256 hashes to
  `docs/PUBLICATION.md` after actual upload (archives are immutable; docs-only
  follow-ups do not require re-upload).

## 8. Root publish commands (after the in-flight changes settle)

Run only after finishing/committing the runtime, CLI registry, recipes and
docs agents' work; the git tree must be clean and the pubspec shader entries
complete.

```sh
export PATH="/opt/homebrew/bin:$PATH"
cd /Users/youssefdawoud/Documents/work/developments/experimentation/liquidglass_ui_public

# 1. Root: declare the final shader set in pkg/droplets_ui/pubspec.yaml
#    (currently missing shaders/carousel_edge.frag), then regenerate and verify:
python3 pkg/droplets_ui_cli/tool/build_registry.py
python3 pkg/droplets_ui_cli/tool/gallery_recipes.py
python3 pkg/droplets_ui_cli/tool/build_registry.py --check
python3 pkg/droplets_ui_cli/tool/gallery_recipes.py --check
(cd pkg/droplets_ui_cli && dart analyze && dart test)
(cd pkg/droplets_ui && flutter analyze)   # expect no lib issues; clean example warnings if kept

# 2. Commit everything first; dry-runs must be run on the committed source.
git status --short
(cd pkg/droplets_ui && dart pub publish --dry-run)       # expect 0 warnings, 1 breaking hint
(cd pkg/droplets_ui_cli && dart pub publish --dry-run)   # expect 0 warnings, 1 breaking hint

# 3. Actual publication (root only; explicitly authorized by user).
# If pub reports an expired OAuth session: dart pub login  (browser, human)
(cd pkg/droplets_ui && dart pub publish --force)
(cd pkg/droplets_ui_cli && dart pub publish --force)
# Drop --force if you prefer pub's interactive y/N confirmation.

# 4. Post-publish verification (read-only):
for p in droplets_ui droplets_ui_cli; do
  curl -s "https://pub.dev/api/packages/$p" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["latest"]["version"], d["latest"]["archive_url"])'
done
# Download each archive_url, sha256sum it, record in docs/PUBLICATION.md.
# Optionally smoke-test resolution in a disposable app:
#   dart pub cache add droplets_ui --version 0.2.0-dev.1
#   dart pub cache add droplets_ui_cli --version 0.2.0-dev.1
#   (or flutter pub add droplets_ui:^0.2.0-dev.1 in a clean Flutter app)
```

## 9. Bottom line

- Versions are conflict-free; metadata, licenses, notices (with the owner-text
  caveats noted above), `.pubignore` scope, CLI embedded-source/shaders/licenses
  and no-path-dependency requirements all check out in the coherent snapshot,
  which had **0 dry-run warnings** and a clean secret/private-path scan.
- **Do not publish the 14:04 working tree as-is:** parallel runtime edits added
  `carousel_edge.frag` without a pubspec declaration (38 shader files exist in
  `shaders/`, 37 are declared), making the CLI registry stale
  (`build_registry.py --check` and `gallery_recipes.py --check` both fail on
  `droplet_carousel_edge.dart`), and leaving modified checked-in files (16
  core, 3 CLI) that the dry-run now flags. Resolve §3.1, commit, then re-run
  the §8 commands and expect 0 warnings.
- Auth: OAuth credentials file exists but its access token is expired; a
  refresh token is present, so the first `dart pub publish` may work or may
  require a human `dart pub login`. No token values were printed or stored.
- No actual publish, commit, push, auth-browser flow, secret call, worktree or
  delegation was performed by this review.
