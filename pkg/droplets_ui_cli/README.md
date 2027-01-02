# Droplets UI source installer (development prerelease)

[Explore the live interactive Droplets UI Gallery and documentation](https://droplets.makerr.site).

Use the ordinary [droplets_ui](https://pub.dev/packages/droplets_ui) Flutter package when you want a versioned dependency. Use this tool when you want to own and edit the actual widget source. The workflow is shadcn/ui-style for Flutter: the CLI copies the real canonical Dart files and the fragment shaders they load into your existing app once, and from then on that source in your repository is yours to read, edit and commit. No runtime dependency on `droplets_ui`, Node toolchain or registry server is added.

Install the public CLI once (Dart 3.14.4+; Flutter 3.50.4+ for consuming apps):

```sh
dart install droplets_ui_cli@0.2.0-dev.5
```

Then run `droplet` commands from your Flutter app directory. To install a checkout of this repository instead, run this from the repository root:

```sh
dart install "droplets_ui_cli@{path: $PWD/pkg/droplets_ui_cli}"
```

`0.2.0-dev.5` is a breaking update from the 0.1 packages: runtime APIs, installed exports and source paths use the `Droplet*` names and `lib/ui/droplet/`, with no deprecated aliases. If you have a 0.1 project, keep its old dependencies resolved, run `droplet migrate --dry-run`, review the list, then run `droplet migrate`. Migration stops if a local edit conflicts. The local backup under `.droplet/` may contain private code; keep it out of version control.

## Blocks and motion

The registry contains 38 editable items: 30 components, 4 explicitly named `animated-*` motion helpers and 4 composable blocks. Run `droplet list` (optionally with `--type component`, `motion` or `block`) to inspect the current set.

```sh
droplet list --type block
droplet view settings-card
droplet add settings-card --example
flutter run -t lib/ui/droplet/examples/settings_card.dart
droplet add media-toolbar checkout-confirmation gallery-carousel
droplet add animated-counter animated-swap animated-reveal animated-lens
droplet diff settings-card
droplet update settings-card --dry-run
droplet remove settings-card --dry-run
```

Blocks include editable interaction state and callback wiring. Each block can include a runnable example with `--example`. Shared files are installed once. The optional `droplet init` and `droplet doctor` commands help inspect a project. The component catalog continues below.

Then, in the consuming Flutter app:

```sh
droplet add button                # or: droplet add button date-reel
```

The command prints the import matching your real app name. For a package named `shop`:

```dart
import 'package:shop/ui/droplet/button.dart';

DropletButton(onPressed: save, child: const Text('Save changes'))
```

The original 22 component families remain available alongside `surface`, `carousel`, the four motion items, the four blocks above and six shared ingredients:

```text
accordion      action-button  badge      button        button-group   card
checkbox       date-reel      dialog     dropdown-menu input          menu
popover        range-slider   search     select        slide-to-confirm
slider         sweep          switch     tabs          toast
```

For example `droplet add range-slider` prints an import like
`package:shop/ui/droplet/range_slider.dart`. Compound demos can use additional
ingredients in the same command, such as `droplet add toast progress button`.
The six shared ingredients are `action-target`, `app-bar`, `glyph`, `group`,
`progress` and `tooltip`. See [the generated commands for every actual Gallery
source example](https://github.com/joedexdev/droplets_ui/blob/main/pkg/droplets_ui_cli/gallery_commands.json). These commands install the real,
editable widget implementations and supporting runtime sources; demonstration-only
backgrounds, icons, fonts, helpers and example state are not component dependencies
and are not installed. Source recipes that use localized date labels (`date-reel` and
the Gallery `card` example) get `intl` automatically. Any fragment programs a widget
loads are copied into the host and registered in its pubspec: no hand-written shaders.
No Node, CLI package, whole Droplets UI library, Material UI, Cupertino UI or snippet
highlighter is added to the runtime.

Read the [agent index](llms.txt) in this checkout or fetch [the Gallery’s plain-text index](https://droplets.makerr.site/llms.txt). It links each supported control to its install command and real Dart usage; no JavaScript is required.

### Ownership & repeatability

- Stable public entrypoints live in `lib/ui/droplet/<id_with_underscores>.dart`. The full editable widget implementations live under `lib/src/droplet/` (and the unchanged legacy Button/Date Reel paths in `lib/ui/droplet/controls/`). Shared type identity is retained; shader sources are in `shaders/droplet/`. Canonical sources remain in `pkg/droplets_ui/`, not a template fork. Only imported controls are exposed; shared sources are written once.
- `droplet list`: list available components. `droplet add button --dry-run`: preview without writing. `droplet diff button`: read-only status of new, changed and user-edited paths; use your ordinary Git diff for line-level comparison. `--cwd DIR` targets a specific app, `--no-pub` skips dependency resolution.
- Identical reinstall is a no-op. A local customization is kept. If both sides changed, an unknown file conflicts, or the dependency constraint conflicts, preflight aborts without applying the plan. Do not delete `.droplet/registry.lock.json` if you want this behavior. Commit installed code and receipt to the consumer’s own repo. There is no background update or automatic merge.
- The receipt records original installed-source digests, the component registry revision and the optical reference pin. Existing top-level pubspec content/comments and other shaders are preserved. A failed dependency resolution does not silently roll back your source: command exits non-zero and tells you to retry `flutter pub get`.
- Original Flutter project code is MIT licensed (see LICENSE); third-party terms are preserved in NOTICE.md and attributions in Credits.md. The installer copies LICENSE, NOTICE.md and Credits.md into `lib/ui/droplet/` in the consumer’s source set so installed code stays with its notices. No public registry or server is involved.

### Maintainers

Run these steps from a source repository checkout (the `tool/`, `integration/` and `test/` harnesses are not part of the pub package).

1. Update the canonical controls on a reviewed revision. `python3 pkg/droplets_ui_cli/tool/build_registry.py` builds the bundled, deterministic registry from actual Dart dependencies; `--check` detects stale output. The catalog is embedded so the installed executable works outside the source checkout without a network registry.
2. The exporter relocates Dart URI paths and the package-prefixed shader asset keys. It declares shader **families** selected at runtime and rejects unknown dependency kinds instead of silently omitting files. The original drawing code and shader bytes are not rewritten for appearance.
3. `python3 pkg/droplets_ui_cli/tool/gallery_recipes.py` regenerates the per-example command manifest; `--check` detects drift. Run `cd pkg/droplets_ui_cli && dart pub get && dart analyze && dart test`.
4. From repo root: `python3 pkg/droplets_ui_cli/integration/verify.py /absolute/output` (Python with Pillow), or `uv run --no-project --with pillow python pkg/droplets_ui_cli/integration/verify.py /absolute/output`. Builds two independent consumer projects in a temporary area, invokes the compiled CLI, verifies source-installed dependency tree, explicitly loads all required shader programs, tests button interaction, and compares renders. Does not publish or install a global executable.
5. See [native visual evidence](https://github.com/joedexdev/droplets_ui/blob/main/experiments/results/README.md) and [contact sheet](https://github.com/joedexdev/droplets_ui/blob/main/experiments/results/README.md). These fixtures compare the accepted Flutter widget and its source-installed counterpart, not the entire catalog, React reference, or every platform.

### Optional browser proof

After the native verifier prints its fixture workspace, run `python3 pkg/droplets_ui_cli/integration/web_verify.py <that-workspace> <output>`. The test-only Node environment needs Playwright, pngjs and Chromium; set `NODE_PATH` and optionally `CHROME_PATH` if they are not in default locations. The harness builds both Flutter Web release apps with local CanvasKit resources, waits for all 34 shader programs and for real app semantics, and compares a populated, fixed-frame image. Measured in this checkpoint: [web metrics](https://github.com/joedexdev/droplets_ui/blob/main/experiments/results/README.md), 0 of 175,680 pixels different in Chromium. This is a settled-frame proof, not a cross-browser benchmark.

### Full catalog verification

`uv run --no-project --with pillow python pkg/droplets_ui_cli/integration/catalog_verify.py /absolute/output` runs the real AOT installer in disposable Flutter apps outside the repository, resolves each distinct recipe from an empty app, and compiles/mounts the actual Gallery Dart demos against only the requested local exports. It checks no original package in the source dependency graph, unchanged user edits/idempotent reinstall, and loads the declared shader programs. It separately renders the package implementation and records fixed-frame pixel differences. A matching resting frame is not a claim about all gestures, timings, or platforms.

[Measured on the Mac](https://github.com/joedexdev/droplets_ui/blob/main/experiments/results/README.md):
The earlier 0.1 comparison covered 35 distinct real commands, 77 Gallery placements, 56 unique demo sources, all
37 shader programs loaded in each consumer. The package and CLI installations
produced identical pixels for all 56 captured frames with the same demo clock.
The test copies freeze wall time; the production clock and every installed widget remain unchanged. See [four paired examples](https://github.com/joedexdev/droplets_ui/blob/main/experiments/results/README.md)
and [the 22-family index](https://github.com/joedexdev/droplets_ui/blob/main/experiments/results/README.md).
The [separate button interaction check](https://github.com/joedexdev/droplets_ui/blob/main/experiments/results/README.md)
also compares a real held press. These are Flutter-to-Flutter comparisons, not
a guarantee of parity with React or a physical-device performance measurement.

## Credits and licenses

Original project code is MIT licensed (Youssef Dawoud, 2026). See [Credits & attribution](Credits.md) for the people and projects behind the Flutter port and their source links, and NOTICE.md for applicable third-party terms. See the license ledger for source provenance. This is a development prerelease.
