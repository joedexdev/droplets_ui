## 0.2.0-dev.5

- Refresh editable components and their shaders to match droplets_ui 0.2.0-dev.5.
- Preserve comments, import prefixes and nested action slots during migration. Parse changed Dart files before returning a migration plan.
- Report unsupported overrides, ambiguous imports and enclosing constant contexts before writing changes. Reject malformed installation records.

## 0.2.0-dev.4

- Match Slide-to-confirm hybrid resting optics and continuous face-to-lens transition.
- Match floating-tab selected ink and magnified foreground while reusing static control, shadow and text work.
- Improve Carousel motion and edge composition with source-derived behavior.

## 0.2.0-dev.3

- Correct enabled text-editor semantics and verify Input typing and Select Search filtering through real browser inputs.

## 0.2.0-dev.2

- Match floating-bar flex and settling to one authoritative spring system, with correct release grace, TickerMode and validated external lens geometry.
- Preserve blur sharing across cloned sources and high-contrast fallback; avoid regional-demand work for full-scene capture.
- Audit all 33 Gallery pages, 92 placements, 71 editable sources and shader recipes; preserve article docs on variant routes.
- Strengthen real Wasm/worker deployment attestation, benchmark contention and interaction coverage gates, and native profiling tools.
- Add optical resource, source ownership, Widgets selection-menu and page-host contract regression coverage.
## 0.2.0-dev.1

Development prerelease. Breaking update from the 0.1 packages; the executable remains `droplet`.

### Breaking changes

- Bundled sources, installed exports and shader locations follow the runtime 0.2 `Droplet*` API: entries install to `lib/ui/droplet/<id>.dart`, shared implementation files live under `lib/src/droplet/`, and shaders live under `shaders/droplet/`. No `Liquid*` aliases are installed.
- New source installs use a version 2 receipt (`.droplet/registry.lock.json`) recording source digests, the registry revision and the optical reference pin. Existing version 1 receipts (`.liquid/registry.lock.json`) are detected so `droplet migrate` can update 0.1 source trees.
- For a 0.1 project, install this CLI, keep the old dependencies resolved, review `droplet migrate --dry-run`, then run `droplet migrate`. Conflicting local edits stop migration; `.droplet/` backups may contain private code and should stay out of version control.

### Added and changed

- Four installable blocks with editable state and callbacks: `settings-card`, `media-toolbar`, `checkout-confirmation` and `gallery-carousel`. Add `--example` for a runnable entry and `flutter run -t <printed path>`.
- Four motion items: `animated-counter`, `animated-swap`, `animated-reveal` and `animated-lens`; the registry now has 38 items (30 components, 4 motion, 4 blocks) and embeds the complete runtime shader set.
- Commands: `droplet list --type component|motion|block`, `droplet view <id>`, `droplet update`, `droplet diff`, `droplet remove`, `droplet add --example`, plus the optional `droplet init` and `droplet doctor`.
- Registry synchronized with runtime 0.2.0-dev.1, including the new scene, action, button-preset and animated-control sources. Every item carries `LICENSE`, `NOTICE.md` and `Credits.md` into `lib/ui/droplet/`; `intl` is added only for the localized `card`, `date-reel` and `settings-card` recipes, and no path dependencies are introduced.
- `gallery_commands.json` regenerated for the current Gallery source examples; `--dry-run`, `--no-pub`, `--cwd` and conflict-safe idempotent reinstall remain available.

## 0.1.0-dev.3

- Synchronize the source registry with runtime 0.1.0-dev.2, including the smooth icon-button label size transition. The installed executable remains `droplet`.

## 0.1.0-dev.2

- Rename the executable from `liquid` to `droplet`. Reinstall this CLI version and use `droplet add button`; no changes to runtime APIs, source paths, shaders or existing installation receipts are required.
- Align help, errors, Gallery copy commands and guides with the new executable.

## 0.1.0-dev.1

- Initial public development prerelease of droplets_ui_cli; executable remains liquid.
- 28 offline source entries: 22 component families and six shared ingredients.
- Real editable source and shaders; idempotent install, conflict-safe preflight, local changes preserved, dry-run and diff inspection.
- Requires Flutter 3.50.4 / Dart 3.14.4 consumer baseline. Not production acceptance.
