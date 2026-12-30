# Droplets UI for Flutter

**Glass that bends, blends and reacts.** Native Flutter widgets for expressive optical interfaces, with calibrated refraction, editable source components, and a real documentation Gallery.

> **Development prerelease** — [Flutter package · 0.2.0-dev.1](https://pub.dev/packages/droplets_ui) and [source CLI · 0.2.0-dev.1](https://pub.dev/packages/droplets_ui_cli). This is not a production/RC1 claim.

## Droplet API preview

The examples on this branch target **0.2.0-dev.1**. The previous 0.1 releases use Liquid names. Try `droplet add settings-card --example` with the checkout CLI.

## Visual demos

[![Droplets UI — click to watch the Floating Glass film](pkg/droplets_ui/example/web/social/droplets-ui-card-v2.jpg)](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/films/floating-glass.mp4)

**[Watch Floating Glass (50.4 s)](https://raw.githubusercontent.com/joedexdev/droplets_ui/main/demo/films/floating-glass.mp4)** — 15 native Flutter components in action.

[Browse component demos and Dart source](demo/README.md#individual-components) · [All films and shorter cuts](demo/README.md#films) · [Try the live Gallery](https://droplets.makerr.site/)

**New on main** · [Rendering guide and device measurements](docs/scene-performance.md)
cover shared backdrops, painted scenes and regional capture. The
[Gallery](https://droplets.makerr.site/) runs the source preview. The
commands below use this checkout. See the [0.2 migration guide](docs/migration-0.2.md) for the breaking API changes.

## Two ways to use it

**Import the package.** In your Flutter app (Flutter **3.50.4 / Dart 3.14.4** tested baseline):

```sh
flutter pub add droplets_ui --path=/absolute/path/to/droplets_ui/pkg/droplets_ui
```

```yaml
dependencies:
  droplets_ui:
    path: /absolute/path/to/droplets_ui/pkg/droplets_ui
```

Run `flutter pub get`. The runtime uses native Flutter Widgets, not Material or Cupertino.

```dart
import 'package:flutter/widgets.dart';
import 'package:droplets_ui/droplets_ui.dart';

// Inside your DropletTheme and DropletScene:
DropletButton(
  onPressed: () {},
  child: const Text('Continue'),
)
```

See the [standalone hosted example](examples/hosted_demo) and [complete widget guide](pkg/droplets_ui/README.md).

**Own the source instead.** The separate CLI copies real component Dart and shader dependencies into your app. From the repository root install the preview CLI once.

```sh
dart install "droplets_ui_cli@{path: $PWD/pkg/droplets_ui_cli}"
```

Then from the existing Flutter app's root:

```sh
droplet add button date-reel
droplet list
```

Use the import printed by the installer and edit the source in your own app. The tool protects local edits and includes four editable blocks and four motion primitives. [Source CLI guide](pkg/droplets_ui_cli/README.md).

Read the [agent index](llms.txt) in this checkout or fetch [the Gallery’s plain-text index](https://droplets.makerr.site/llms.txt). It links each supported control to its install command and real Dart usage; no JavaScript is required.

## Explore the Gallery

[![Droplets UI Gallery: the Button preview and its copied droplet add button command](docs/media/gallery-button.png)](https://droplets.makerr.site/)

**[Open the live Gallery](https://droplets.makerr.site/)** to try the controls, inspect the Dart source, and copy the CLI commands. To run the same documentation locally:

```sh
cd pkg/droplets_ui/example
flutter pub get
flutter run -d macos -t lib/main.dart
```

The full development Gallery deliberately resolves local package source, so it verifies the current checkout rather than a frozen hosted release. 77 routes/placements: live demo previews, Shiki-highlighted source, copyable installation commands, and credits. Web: `flutter run -d chrome -t lib/main.dart`.

## Repository

| Path | Purpose |
|---|---|
| [pkg/droplets_ui](pkg/droplets_ui) | Native Widgets-only runtime, controls and shader optics |
| [pkg/droplets_ui_cli](pkg/droplets_ui_cli) | Editable-source installer and deterministic registry |
| [pkg/droplets_ui_gpu](pkg/droplets_ui_gpu) | Optional experimental Flutter GPU implementation |
| [experiments](experiments) | Consumer fixtures, GPU probes and production candidate |
| [experiments/archive](experiments/archive) | Historical performance experiment and owned benchmark source |
| [experiments/results](experiments/results) | Curated historical measured data and evidence hashes |
| [tool](tool) | Shader generation, verification and benchmark tooling |
| [docs](docs/README.md) | API, architecture, evaluations and next steps |
| [demo](demo/README.md) | Launch films, individual interaction videos and Dart source links |

## Develop and verify

Install Flutter/Dart, Node 24 and Python 3.13, then run `bash tool/verify_all.sh` at the root. See [Contributing](CONTRIBUTING.md) and [current status](docs/STATUS.md). The native macOS, Chromium and iOS simulator evidence is limited to the recorded configurations; physical mobile, Windows/Linux native and sustained performance/thermal acceptance remain open. No blanket visual parity claim is made.

## Credit and license

Inspired by Bilal Abdullah Gürşen's [React Liquid Glass](https://github.com/bilalgursen/liquid-glass). See [Credits](Credits.md) and [NOTICE](NOTICE.md) for the people and projects behind this work and applicable third-party terms.

Original project code: [MIT](LICENSE), copyright Youssef Dawoud. Historical own experiment source and publishable numeric results are available. Raw private captures, unverified reference media and the old private Git history are not included.
